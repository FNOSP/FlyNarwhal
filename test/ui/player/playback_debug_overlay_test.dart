import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/storage/preferences_manager.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/player/widgets/playback_debug_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('PlaybackDebugSnapshot.collect', () {
    test('parses mpv zero-copy hardware decoding and fps telemetry cleanly',
        () async {
      final props = <String, String>{
        'estimated-vf-fps': '59.94',
        'container-fps': '60.0',
        'display-fps': '60.0',
        'frame-drop-count': '0',
        'decoder-frame-drop-count': '0',
        'vo-delayed-frame-count': '0',
        'mistimed-frame-count': '1',
        'avsync': '-0.0042',
        'current-vo': 'libmpv',
        'vo-configured': 'yes',
        'hwdec': 'vaapi',
        'hwdec-current': 'vaapi',
        'hwdec-interop': 'vaapi',
        'video-format': 'hevc',
        'video-codec': 'hevc (HEVC)',
        'video-params/pixelformat': 'nv12',
        'video-params/hw-pixelformat': 'vaapi',
        'video-params/w': '3840',
        'video-params/h': '2160',
        'video-out-params/dw': '3840',
        'video-out-params/dh': '2160',
        'video-bitrate': '18500000',
        'audio-codec-name': 'aac',
        'audio-bitrate': '192000',
        'audio-params/samplerate': '48000',
        'audio-params/channel-count': '2',
        'demuxer-cache-duration': '12.5',
        'paused-for-cache': 'no',
      };

      final snapshot = await PlaybackDebugSnapshot.collect(
        (name) async => props[name],
        previousVoDroppedFrames: 0,
        elapsedSeconds: 0.5,
        textureWidth: 3840,
        textureHeight: 2160,
        uiFps: 59.8,
        uiBuildMs: 1.2,
        uiRasterMs: 3.4,
      );

      expect(snapshot.estimatedVfFps, closeTo(59.94, 0.001));
      expect(snapshot.effectiveRenderFps, closeTo(59.94, 0.001));
      expect(snapshot.containerFps, closeTo(60.0, 0.001));
      expect(snapshot.isHardwareDecodingActive, isTrue);
      expect(snapshot.isCopyBackHwdec, isFalse);
      expect(snapshot.isLowVideoFps, isFalse);
      expect(snapshot.totalDroppedFrames, 0);
      expect(snapshot.hwdecCurrent, 'vaapi');
      expect(snapshot.hwdecInterop, 'vaapi');
      expect(snapshot.textureWidth, 3840);
      expect(snapshot.textureHeight, 2160);
    });

    test('computes effective render fps from VO drop rate and flags copy-back',
        () async {
      final props = <String, String>{
        'estimated-vf-fps': '25.0',
        'container-fps': '25.0',
        'frame-drop-count': '24',
        'decoder-frame-drop-count': '0',
        'vo-delayed-frame-count': '5',
        'hwdec-current': 'vaapi-copy',
        'paused-for-cache': 'no',
      };

      final snapshot = await PlaybackDebugSnapshot.collect(
        (name) async {
          if (name == 'display-fps') {
            throw StateError('property unavailable');
          }
          return props[name];
        },
        fallbackHwdecRequested: 'auto',
        previousVoDroppedFrames: 19,
        elapsedSeconds: 0.5,
        textureWidth: 1920,
        textureHeight: 1080,
      );

      expect(snapshot.isHardwareDecodingActive, isTrue);
      expect(snapshot.isCopyBackHwdec, isTrue);
      expect(snapshot.voDropRatePerSec, closeTo(10.0, 0.01));
      expect(snapshot.effectiveRenderFps, closeTo(15.0, 0.01));
      expect(snapshot.isLowVideoFps, isTrue);
      expect(snapshot.voDelayedFrames, 5);
      expect(snapshot.hwdecRequested, 'auto');
    });
  });

  group('PlaybackDebugOverlay widget', () {
    testWidgets('renders effective render fps, drop rate, hwdec, and texture',
        (tester) async {
      const snapshot = PlaybackDebugSnapshot(
        estimatedVfFps: 25.0,
        effectiveRenderFps: 15.0,
        containerFps: 25.0,
        voDroppedFrames: 24,
        decoderDroppedFrames: 0,
        voDelayedFrames: 3,
        mistimedFrames: 0,
        voDropRatePerSec: 10.0,
        avSyncSeconds: 0.005,
        currentVo: 'libmpv',
        voConfigured: 'yes',
        hwdecRequested: 'auto',
        hwdecCurrent: 'vaapi-copy',
        hwdecInterop: 'none',
        videoCodec: 'h264',
        pixelFormat: 'nv12',
        videoWidth: 3840,
        videoHeight: 2160,
        outputWidth: 3840,
        outputHeight: 2160,
        textureWidth: 1920,
        textureHeight: 1080,
        videoBitrateBps: 14230000,
        audioCodec: 'aac',
        audioBitrateBps: 135000,
        audioSampleRate: 44100,
        audioChannels: 2,
        cacheDurationSeconds: 14.1,
        pausedForCache: false,
        uiFps: 2.0,
        uiBuildMs: 7.4,
        uiRasterMs: 3.3,
      );

      await tester.pumpWidget(
        const FluentApp(
          home: Stack(
            children: [
              Positioned(
                top: 64,
                left: 16,
                child: PlaybackDebugOverlay(
                  player: null,
                  visible: true,
                  debugSnapshotOverride: snapshot,
                ),
              ),
            ],
          ),
        ),
      );

      expect(find.byKey(const ValueKey('player-debug-overlay')), findsOneWidget);
      expect(find.text('15.00 / 25.00 fps (vf 25.00)'), findsOneWidget);
      expect(
        find.text('vo=24 (+10.0/s) dec=0 delayed=3 mistimed=0'),
        findsOneWidget,
      );
      expect(find.text('vaapi-copy (cfg: auto, interop: none)'), findsOneWidget);
      expect(find.text('1920x1080 (downscaled / SW cap)'), findsOneWidget);
    });

    testWidgets('hides completely when visible is false', (tester) async {
      await tester.pumpWidget(
        const FluentApp(
          home: PlaybackDebugOverlay(
            player: null,
            visible: false,
            debugSnapshotOverride: PlaybackDebugSnapshot(
              estimatedVfFps: 24.0,
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('player-debug-overlay')), findsNothing);
    });
  });

  group('Video debug setting persistence and state', () {
    test('defaults to disabled and persists toggles via SettingsNotifier',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(settingsProvider).videoDebugEnabled, isFalse);

      await container
          .read(settingsProvider.notifier)
          .setVideoDebugEnabled(true);
      expect(container.read(settingsProvider).videoDebugEnabled, isTrue);
      expect(PreferencesManager(prefs).getVideoDebugEnabled(), isTrue);

      await container
          .read(settingsProvider.notifier)
          .setVideoDebugEnabled(false);
      expect(container.read(settingsProvider).videoDebugEnabled, isFalse);
      expect(PreferencesManager(prefs).getVideoDebugEnabled(), isFalse);
    });
  });
}
