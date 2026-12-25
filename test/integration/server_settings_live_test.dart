@Tags(['live'])
library;

import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_remote_data_source.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/index.dart';
import 'package:flutter_test/flutter_test.dart';

// The scan test deliberately changes global settings. Point this suite only
// at a disposable, locally bound server/database, not an existing NAS.
const _url = String.fromEnvironment('LIVE_AUTOSAVE_URL');
const _code = String.fromEnvironment('LIVE_AUTH_CODE');
const _skip = _url == '' || _code == '';

void main() {
  late FlyNarwhalRemoteDataSource ds;
  setUp(() {
    expect(Uri.parse(_url).host, anyOf('127.0.0.1', 'localhost', '::1'));
    ds = FlyNarwhalRemoteDataSource(
      getToken: () => '',
      getCookie: () => '',
      getFnBaseUrl: () => _url,
      getFlyNarwhalBaseUrl: () => _url,
      getFlyNarwhalServerEnabled: () => true,
      getAuthCode: () => _code,
      getClientVersion: () => '9.9.9',
    );
  });

  test(
    'each smart detection field persists without altering the others',
    () async {
      const guid = 'autosave-e2e';
      Future<SmartSkipConfig> read() async =>
          (await ds.getSmartSkipConfig(userGuid: guid)).getOrThrow().data!;
      final original = await read();
      final changes = <SmartSkipConfig Function(SmartSkipConfig)>[
        (c) => c.copyWith(scanIntroduction: !c.scanIntroduction),
        (c) => c.copyWith(scanCredits: !c.scanCredits),
        (c) => c.copyWith(scanRecap: !c.scanRecap),
        (c) => c.copyWith(scanPreview: !c.scanPreview),
        (c) => c.copyWith(scanCommercial: !c.scanCommercial),
        (c) => c.copyWith(minimumIntroDuration: c.minimumIntroDuration + 5),
        (c) => c.copyWith(maximumIntroDuration: c.maximumIntroDuration + 5),
        (c) => c.copyWith(minimumCreditsDuration: c.minimumCreditsDuration + 5),
        (c) => c.copyWith(maximumCreditsDuration: c.maximumCreditsDuration + 5),
        (c) => c.copyWith(introStartOffset: c.introStartOffset + 1),
        (c) => c.copyWith(introEndOffset: c.introEndOffset + 1),
        (c) => c.copyWith(creditsEndOffset: c.creditsEndOffset + 1),
        (c) => c.copyWith(preferChromaprint: !c.preferChromaprint),
        (c) => c.copyWith(
          useAlternativeBlackFrameAnalyzer: !c.useAlternativeBlackFrameAnalyzer,
        ),
        (c) => c.copyWith(animeDetection: !c.animeDetection),
        (_) => const SmartSkipConfig(),
      ];
      Future<void> save(SmartSkipConfig config) async {
        final result = await ds.saveSmartSkipConfig(
          request: SaveSmartSkipConfigRequest(userGuid: guid, config: config),
        );
        expect(result.getOrThrow().isSuccess(), isTrue);
      }

      try {
        var config = original;
        for (final change in changes) {
          final expected = change(config);
          await save(expected);
          config = await read();
          expect(config.toJson(), expected.toJson());
        }
      } finally {
        await save(original);
      }
    },
    skip: _skip,
  );

  test('GPU enable, device and CPU fallback each persist', () async {
    Future<GpuDecodeConfig> read() async =>
        (await ds.getGpuDecodeConfig()).getOrThrow().data!;
    Future<void> save(GpuDecodeConfig config) async {
      final result = await ds.saveGpuDecodeConfig(
        hwAccel: config.hwAccel,
        hwAccelEnabled: config.hwAccelEnabled,
        hwAccelCpuFallback: config.hwAccelCpuFallback,
      );
      expect(result.getOrThrow().isSuccess(), isTrue);
    }

    final original = await read();
    try {
      var config = original;
      for (final next in [
        config.copyWith(hwAccelEnabled: !config.hwAccelEnabled),
        config.copyWith(
          hwAccelEnabled: !config.hwAccelEnabled,
          hwAccel: 'none',
        ),
        config.copyWith(
          hwAccelEnabled: !config.hwAccelEnabled,
          hwAccel: 'none',
          hwAccelCpuFallback: !config.hwAccelCpuFallback,
        ),
      ]) {
        await save(next);
        config = await read();
        expect(config.hwAccel, next.hwAccel);
        expect(config.hwAccelEnabled, next.hwAccelEnabled);
        expect(config.hwAccelCpuFallback, next.hwAccelCpuFallback);
      }
    } finally {
      await save(original);
    }
  }, skip: _skip);

  test('official danmu ID, secret and enable each persist', () async {
    Future<DandanAccount> read() async =>
        (await ds.getDanmuSourceConfig()).getOrThrow().data!.dandanAccount;
    Future<void> save(DandanAccount account) async {
      expect(
        (await ds.saveDandanAccount(account: account)).getOrThrow().isSuccess(),
        isTrue,
      );
    }

    final original = await read();
    try {
      final withId = original.copyWith(appId: 'autosave-test-id');
      await save(withId);
      expect((await read()).toJson(), withId.toJson());
      final withSecret = withId.copyWith(appSecret: 'autosave-test-secret');
      await save(withSecret);
      expect((await read()).toJson(), withSecret.toJson());
      final toggled = withSecret.copyWith(enabled: !withSecret.enabled);
      await save(toggled);
      expect((await read()).toJson(), toggled.toJson());
    } finally {
      await save(original);
    }
  }, skip: _skip);

  test('scan directory, cron, schedule and manual scan persist', () async {
    Future<ThumbnailScanConfig> read() async =>
        (await ds.getThumbnailScanConfig()).getOrThrow().data!;
    final original = await read();
    const dir = '/nonexistent/autosave-e2e';
    const cron = '0 0 3 * * ?';
    try {
      expect(
        (await ds.saveThumbnailScanDirs(dirs: [dir])).getOrThrow().isSuccess(),
        isTrue,
      );
      expect((await read()).dirs, [dir]);
      expect(
        (await ds.saveThumbnailScanConfig(
          enabled: false,
          cron: cron,
          dirs: [dir],
        )).getOrThrow().isSuccess(),
        isTrue,
      );
      expect((await read()).cron, cron);
      expect(
        (await ds.saveThumbnailScanConfig(
          enabled: true,
          cron: cron,
          dirs: [dir],
        )).getOrThrow().isSuccess(),
        isTrue,
      );
      final enabled = await read();
      expect(enabled.enabled, isTrue);
      expect(enabled.nextRunTime, isNotNull);
      expect(
        (await ds.triggerThumbnailScan(dirs: [dir])).getOrThrow().isSuccess(),
        isTrue,
      );
      expect((await read()).lastRunId, isNotNull);
      expect(
        (await ds.saveThumbnailScanConfig(
          enabled: false,
          cron: cron,
          dirs: [dir],
        )).getOrThrow().isSuccess(),
        isTrue,
      );
      expect((await read()).enabled, isFalse);
      expect(
        (await ds.saveThumbnailScanConfig(
          enabled: false,
          cron: cron,
          dirs: [],
        )).getOrThrow().isSuccess(),
        isTrue,
      );
      expect((await read()).dirs, isEmpty);
    } finally {
      await ds.saveThumbnailScanConfig(
        enabled: original.enabled,
        cron: original.cron,
        dirs: original.dirs,
      );
    }
  }, skip: _skip);
}
