import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fly_narwhal/data/storage/preferences_manager.dart';
import 'package:fly_narwhal/ui/features/player/services/player_instance_context_service.dart';
import 'package:fly_narwhal/ui/features/player/services/windows_hwdec_capability_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('fly_narwhal/hwdec_capability_test');

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Map<String, Object> nvidiaChannelPayload() => {
    'apis': {
      'cuda': {
        'codecs': ['h264', 'hevc', 'vp9', 'av1'],
      },
      'd3d11va': {
        'codecs': ['h264', 'hevc', 'vp9'],
      },
      'nvdec': {
        'codecs': ['h264', 'hevc', 'vp9', 'av1'],
      },
      'empty-backend': {'codecs': <String>[]},
    },
    'adapters': ['NVIDIA GeForce RTX 4070 SUPER'],
    'cudaDriverInitialized': true,
    'nvcuvidAvailable': true,
  };

  group('normalizeHwdecVideoCodec', () {
    test('normalizes aliases and rejects unknown codecs', () {
      expect(normalizeHwdecVideoCodec('H264'), 'h264');
      expect(normalizeHwdecVideoCodec('avc'), 'h264');
      expect(normalizeHwdecVideoCodec('h265'), 'hevc');
      expect(normalizeHwdecVideoCodec('HEVC'), 'hevc');
      expect(normalizeHwdecVideoCodec('mpeg2'), 'mpeg2video');
      expect(normalizeHwdecVideoCodec('vc1'), 'vc1');
      expect(normalizeHwdecVideoCodec('av1'), 'av1');
      expect(normalizeHwdecVideoCodec('unknown_codec'), isNull);
      expect(normalizeHwdecVideoCodec(''), isNull);
      expect(normalizeHwdecVideoCodec(null), isNull);
    });
  });

  group('codec-filtered menu helpers', () {
    test('resolveHwdecFilterCodec prefers real player codec over metadata', () {
      expect(
        resolveHwdecFilterCodec(playerCodec: 'hevc', metadataCodec: 'h265'),
        'hevc',
      );
      expect(
        resolveHwdecFilterCodec(playerCodec: null, metadataCodec: 'h264'),
        'h264',
      );
      expect(
        resolveHwdecFilterCodec(playerCodec: 'auto', metadataCodec: ' av1 '),
        'av1',
      );
      expect(
        resolveHwdecFilterCodec(playerCodec: 'no', metadataCodec: ''),
        isNull,
      );
    });

    test(
      'filterSupportedHwdecApisByCodec narrows by codec and keeps order',
      () {
        const codecsByApi = {
          'd3d11va': ['h264', 'hevc'],
          'nvdec': ['h264', 'hevc', 'vp9'],
        };
        expect(
          filterSupportedHwdecApisByCodec(
            apis: ['d3d11va', 'nvdec', 'cuda'],
            codecsByApi: codecsByApi,
            codec: 'h265',
          ),
          ['d3d11va', 'nvdec'],
        );
        // cuda missing from map is dropped for known codec, kept for unknown.
        expect(
          filterSupportedHwdecApisByCodec(
            apis: ['d3d11va', 'nvdec', 'cuda'],
            codecsByApi: codecsByApi,
            codec: 'vp9',
          ),
          ['nvdec'],
        );
        expect(
          filterSupportedHwdecApisByCodec(
            apis: ['d3d11va', 'nvdec', 'cuda'],
            codecsByApi: codecsByApi,
            codec: 'theora',
          ),
          ['d3d11va', 'nvdec', 'cuda'],
        );
      },
    );

    test('resolveEffectiveHwdecMode falls back to auto without persisting', () {
      expect(
        resolveEffectiveHwdecMode(
          preferredMode: 'cuda',
          codecSupportedApis: ['d3d11va'],
        ),
        'auto',
      );
      expect(
        resolveEffectiveHwdecMode(
          preferredMode: 'cuda',
          codecSupportedApis: ['cuda'],
        ),
        'cuda',
      );
      for (final generic in ['auto', 'no', 'auto-copy', 'auto-unsafe']) {
        expect(
          resolveEffectiveHwdecMode(
            preferredMode: generic,
            codecSupportedApis: const [],
          ),
          generic,
        );
      }
    });
  });

  group('WindowsHwdecCapabilitySnapshot', () {
    test('parses channel response in stable UI order and drops empty APIs', () {
      final snapshot = WindowsHwdecCapabilitySnapshot.fromChannelResponse(
        nvidiaChannelPayload(),
      );

      expect(snapshot.probed, isTrue);
      expect(snapshot.codecsByApi.keys, ['d3d11va', 'nvdec', 'cuda']);
      expect(snapshot.supportedApis(), ['d3d11va', 'nvdec', 'cuda']);
      expect(snapshot.adapters, ['NVIDIA GeForce RTX 4070 SUPER']);
      expect(snapshot.cudaDriverInitialized, isTrue);
      expect(snapshot.nvcuvidAvailable, isTrue);
    });

    test('filters supported APIs by stream codec when codec is known', () {
      final snapshot = WindowsHwdecCapabilitySnapshot.fromChannelResponse(
        nvidiaChannelPayload(),
      );

      // d3d11va lacks AV1 in this fixture; nvdec/cuda support it.
      expect(snapshot.supportedApis(codec: 'av1'), ['nvdec', 'cuda']);
      expect(snapshot.supportedApis(codec: 'h265'), [
        'd3d11va',
        'nvdec',
        'cuda',
      ]);
      // Unknown codec keeps all machine-supported candidates.
      expect(snapshot.supportedApis(codec: 'weird_codec'), [
        'd3d11va',
        'nvdec',
        'cuda',
      ]);
      expect(snapshot.supportedApis(codec: null), ['d3d11va', 'nvdec', 'cuda']);
    });
  });

  group('WindowsHwdecCapabilityService.probeOnce', () {
    test(
      'invokes native probe once per service lifetime across callers',
      () async {
        var invokeCount = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              invokeCount++;
              expect(call.method, 'probeCapabilities');
              return nvidiaChannelPayload();
            });

        final service = WindowsHwdecCapabilityService(channel: channel);

        final concurrent = await Future.wait([
          service.probeOnce(),
          service.probeOnce(),
          service.probeOnce(),
        ]);
        expect(concurrent[1].codecsByApi, equals(concurrent[0].codecsByApi));
        expect(invokeCount, 1);

        final later = await service.probeOnce();
        expect(later.supportedApis(), ['d3d11va', 'nvdec', 'cuda']);
        expect(invokeCount, 1);
        expect(service.cachedSnapshot, same(later));
      },
    );

    test(
      'falls back to empty snapshot without throwing on PlatformException',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              throw PlatformException(code: 'boom', message: 'native failed');
            });

        final service = WindowsHwdecCapabilityService(channel: channel);
        final snapshot = await service.probeOnce();
        expect(snapshot.probed, isFalse);
        expect(snapshot.supportedApis(), isEmpty);
      },
    );

    test('PlayerInstanceContextService uses probe snapshot without writing SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final initialKeys = prefs.getKeys().toSet();

      var invokeCount = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            invokeCount++;
            return nvidiaChannelPayload();
          });

      final contextService = PlayerInstanceContextService(
        PreferencesManager(prefs),
        hwdecCapabilityService: WindowsHwdecCapabilityService(channel: channel),
      );

      final apis = await contextService.loadSupportedHwdecApis();
      final av1Apis = await contextService.loadSupportedHwdecApis(codec: 'av1');

      if (Platform.isWindows) {
        expect(apis, ['d3d11va', 'nvdec', 'cuda']);
        expect(av1Apis, ['nvdec', 'cuda']);
        expect(invokeCount, 1);
        expect(sanitizePlayerDecodeMode('nvdec', apis), 'nvdec');
        expect(sanitizePlayerDecodeMode('cuda', av1Apis), 'cuda');
      }
      expect(prefs.getKeys(), equals(initialKeys));
    });
  });
}
