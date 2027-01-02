import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/ui/features/player/services/linux_hwdec_capability_service.dart';
import 'package:fly_narwhal/ui/features/player/services/windows_hwdec_capability_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('fly_narwhal/hwdec_capability_linux_test');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
  });

  Map<String, Object> vaapiPayload() => {
    'apis': {
      'nvdec': {
        'codecs': ['h264', 'hevc', 'vp9', 'mpeg2video', 'vc1'],
      },
      'vaapi': {
        'codecs': ['h264', 'hevc', 'vp9'],
      },
      'vdpau': {
        'codecs': ['h264'],
      },
    },
    'adapters': ['/dev/dri/renderD128: Mesa Intel(R) UHD Graphics'],
    'cudaDriverInitialized': true,
    'nvcuvidAvailable': true,
  };

  group('LinuxHwdecCapabilitySnapshot.fromChannelResponse', () {
    test('parses payload, normalizes aliases and drops unknown codecs', () {
      final snapshot = LinuxHwdecCapabilitySnapshot.fromChannelResponse({
        'apis': {
          'nvdec': {
            'codecs': ['hevc', 'av1'],
          },
          'vaapi': {
            'codecs': ['h264', 'h265', 'h264', 'theora', 123, null],
          },
          'vdpau': {'codecs': <String>[]},
          'broken': 'not-a-map',
        },
        'adapters': ['GPU A', '', null, 'GPU B'],
        'cudaDriverInitialized': true,
        'nvcuvidAvailable': false,
      });

      expect(snapshot.probed, isTrue);
      expect(snapshot.codecsByApi.keys, ['vaapi', 'nvdec']);
      // h265 normalizes to hevc; unknown/non-codec entries are dropped.
      expect(snapshot.codecsByApi['vaapi'], ['h264', 'hevc']);
      expect(snapshot.codecsByApi['nvdec'], ['hevc', 'av1']);
      expect(snapshot.adapters, ['GPU A', 'GPU B']);
      expect(snapshot.cudaDriverInitialized, isTrue);
      expect(snapshot.nvcuvidAvailable, isFalse);
    });

    test('handles empty map and malformed top-level types safely', () {
      final emptyMap = LinuxHwdecCapabilitySnapshot.fromChannelResponse(
        const {},
      );
      expect(emptyMap.codecsByApi, isEmpty);
      expect(emptyMap.supportedApis(), isEmpty);
      expect(emptyMap.probed, isTrue);

      for (final bad in <Object?>[null, 'string', 42, <String>[]]) {
        final snapshot = LinuxHwdecCapabilitySnapshot.fromChannelResponse(bad);
        expect(snapshot.codecsByApi, isEmpty);
        expect(snapshot.supportedApis(), isEmpty);
        expect(snapshot.adapters, isEmpty);
        expect(snapshot.cudaDriverInitialized, isFalse);
      }
    });
  });

  group('LinuxHwdecCapabilitySnapshot.supportedApis', () {
    test('returns fixed vaapi, vdpau, nvdec order and filters by codec', () {
      final snapshot = LinuxHwdecCapabilitySnapshot.fromChannelResponse(
        vaapiPayload(),
      );

      expect(snapshot.supportedApis(), ['vaapi', 'vdpau', 'nvdec']);
      expect(snapshot.supportedApis(codec: null), ['vaapi', 'vdpau', 'nvdec']);
      expect(snapshot.supportedApis(codec: 'h265'), ['vaapi', 'nvdec']);
      expect(snapshot.supportedApis(codec: 'h264'), [
        'vaapi',
        'vdpau',
        'nvdec',
      ]);
      expect(snapshot.supportedApis(codec: 'vc1'), ['nvdec']);
      expect(snapshot.supportedApis(codec: 'av1'), isEmpty);
      // Unknown codec does not guess-filter: keeps machine-supported APIs.
      expect(snapshot.supportedApis(codec: 'theora'), [
        'vaapi',
        'vdpau',
        'nvdec',
      ]);
    });
  });

  group('LinuxHwdecCapabilityService.probeOnce', () {
    test('is single-flight and caches the snapshot in memory only', () async {
      var invokeCount = 0;
      final responseGate = Completer<void>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        invokeCount++;
        expect(call.method, 'probeCapabilities');
        await responseGate.future;
        return vaapiPayload();
      });

      final service = LinuxHwdecCapabilityService(channel: channel);
      expect(service.cachedSnapshot, isNull);

      final f1 = service.probeOnce();
      final f2 = service.probeOnce();
      final f3 = service.probeOnce();
      await Future<void>.delayed(Duration.zero);
      responseGate.complete();

      final results = await Future.wait([f1, f2, f3]);
      expect(invokeCount, 1);
      expect(results[1].codecsByApi, equals(results[0].codecsByApi));
      expect(service.cachedSnapshot, same(results[0]));

      final later = await service.probeOnce();
      expect(later.supportedApis(), ['vaapi', 'vdpau', 'nvdec']);
      expect(invokeCount, 1);
    });

    test(
      'MissingPluginException yields unprobed empty snapshot without throwing',
      () async {
        messenger.setMockMethodCallHandler(channel, (call) async {
          throw MissingPluginException('no native handler');
        });

        final service = LinuxHwdecCapabilityService(channel: channel);
        final snapshot = await service.probeOnce();
        expect(snapshot.probed, isFalse);
        expect(snapshot.supportedApis(), isEmpty);
        expect(snapshot.codecsByApi, isEmpty);
      },
    );

    test(
      'PlatformException yields unprobed empty snapshot without throwing',
      () async {
        messenger.setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'probe_failed', message: 'va failed');
        });

        final service = LinuxHwdecCapabilityService(channel: channel);
        final snapshot = await service.probeOnce();
        expect(snapshot.probed, isFalse);
        expect(snapshot.supportedApis(), isEmpty);
      },
    );

    test('reuses pure codec filter helpers from windows service', () {
      final snapshot = LinuxHwdecCapabilitySnapshot.fromChannelResponse(
        vaapiPayload(),
      );
      final filtered = filterSupportedHwdecApisByCodec(
        apis: snapshot.supportedApis(),
        codecsByApi: snapshot.codecsByApi,
        codec: 'hevc',
      );
      expect(filtered, ['vaapi', 'nvdec']);
    });
  });
}
