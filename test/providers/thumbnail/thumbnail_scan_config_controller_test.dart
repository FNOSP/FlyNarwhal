import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/thumbnail_scan_config_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';

import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_remote_data_source.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/index.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations_en.dart';
import 'package:fly_narwhal/providers/thumbnail/thumbnail_scan_config_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockDataSource extends Mock implements FlyNarwhalRemoteDataSource {}

void main() {
  late _MockDataSource dataSource;
  final l10n = AppLocalizationsEn();

  ThumbnailScanConfigController controller() =>
      ThumbnailScanConfigController(dataSource, getL10n: () => l10n);

  setUp(() {
    dataSource = _MockDataSource();
  });

  test('a rejection on the failure path is localized', () async {
    when(
      () => dataSource.saveThumbnailScanConfig(
        enabled: any(named: 'enabled'),
        cron: any(named: 'cron'),
        dirs: any(named: 'dirs'),
      ),
    ).thenAnswer(
      (_) async => ResultFailure<SmartAnalysisResult<ThumbnailScanConfig>>(
        FailureInfo.fromResponse(code: 500, msg: 'cron expression is required'),
      ),
    );
    final c = controller();

    final ok = await c.save(
      enabled: true,
      cron: '',
      dirs: const ['/vol1/media'],
    );

    expect(ok, isFalse);
    expect(c.actionError, l10n.thumbnailScanDialogCronRequired);
    expect(c.actionErrorRaw, 'cron expression is required');
  });

  test(
    'a read started before saving cannot overwrite the saved cron',
    () async {
      const cron = '0 45 4 * * ?';
      final oldRead =
          Completer<ApiResult<SmartAnalysisResult<ThumbnailScanConfig>>>();
      when(dataSource.getThumbnailScanConfig).thenAnswer((_) => oldRead.future);
      when(
        () => dataSource.saveThumbnailScanConfig(
          enabled: false,
          cron: cron,
          dirs: const [],
        ),
      ).thenAnswer(
        (_) async => const Success(
          SmartAnalysisResult<ThumbnailScanConfig>(
            data: ThumbnailScanConfig(
              enabled: false,
              cron: cron,
              dirs: [],
              cronValid: true,
            ),
          ),
        ),
      );
      final c = controller();
      addTearDown(c.dispose);
      late ThumbnailScanConfigState snapshot;
      c.addListener((state) => snapshot = state);
      final pending = c.load();
      expect(await c.save(enabled: false, cron: cron, dirs: const []), isTrue);
      oldRead.complete(
        const Success(
          SmartAnalysisResult<ThumbnailScanConfig>(
            data: ThumbnailScanConfig(
              enabled: false,
              cron: '',
              dirs: [],
              cronValid: true,
            ),
          ),
        ),
      );
      await pending;
      expect(snapshot.config.valueOrNull?.cron, cron);
    },
  );

  testWidgets(
    'reopened scan page displays the saved cron in the same container',
    (tester) async {
      const cron = '0 45 4 * * ?';
      const blank = ThumbnailScanConfig(
        enabled: false,
        cron: '',
        dirs: [],
        cronValid: true,
      );
      const saved = ThumbnailScanConfig(
        enabled: false,
        cron: cron,
        dirs: [],
        cronValid: true,
      );
      var serverConfig = blank;
      when(dataSource.getThumbnailScanConfig).thenAnswer(
        (_) async => Success(SmartAnalysisResult(data: serverConfig)),
      );
      when(
        () => dataSource.saveThumbnailScanConfig(
          enabled: false,
          cron: cron,
          dirs: const [],
        ),
      ).thenAnswer((_) async {
        serverConfig = saved;
        return const Success(SmartAnalysisResult(data: saved));
      });
      final c = controller();
      final container = ProviderContainer(
        overrides: [
          thumbnailScanConfigControllerProvider.overrideWith((_) => c),
        ],
      );
      addTearDown(container.dispose);
      final open = ValueNotifier(true);
      addTearDown(open.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ScaffoldPage(
              content: ValueListenableBuilder<bool>(
                valueListenable: open,
                builder: (_, visible, _) => visible
                    ? const SingleChildScrollView(
                        child: ThumbnailScanConfigDialog(inline: true),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      );
      final field = find.byKey(const ValueKey('thumbnail-scan-cron-input'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(field).controller!.text, isEmpty);
      open.value = false;
      await tester.pumpAndSettle();
      expect(await c.save(enabled: false, cron: cron, dirs: const []), isTrue);
      open.value = true;
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(field).controller!.text, cron);
    },
  );

  test('saveDirs persists folders without saving the schedule', () async {
    when(() => dataSource.saveThumbnailScanDirs(dirs: any(named: 'dirs')))
        .thenAnswer(
          (_) async => const Success(
            SmartAnalysisResult<ThumbnailScanConfig>(
              data: ThumbnailScanConfig(
                enabled: false,
                cron: '',
                dirs: ['/vol1/drafts'],
                cronValid: true,
              ),
            ),
          ),
        );

    final ok = await controller().saveDirs(dirs: const ['/vol1/drafts']);

    expect(ok, isTrue);
    verify(() => dataSource.saveThumbnailScanDirs(dirs: ['/vol1/drafts']))
        .called(1);
    verifyNever(
      () => dataSource.saveThumbnailScanConfig(
        enabled: any(named: 'enabled'),
        cron: any(named: 'cron'),
        dirs: any(named: 'dirs'),
      ),
    );
  });
}
