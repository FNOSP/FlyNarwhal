import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/player/controllers/live_playback_error_policy.dart';

void main() {
  group('classifyLivePlaybackError', () {
    test('treats decoder probe/fallback errors as non-fatal', () {
      const nonFatalErrors = <String>[
        'Could not open codec.',
        'Failed to open codec',
        'Error initializing decoder',
        'Failed to initialize a decoder for codec',
        'Decoder init failed',
        'Hardware decoding failed',
        'Cannot load libcuda.so.1',
        '',
        '   ',
      ];

      for (final message in nonFatalErrors) {
        expect(
          classifyLivePlaybackError(message),
          LivePlaybackErrorKind.nonFatal,
          reason: 'Expected "$message" to be classified as non-fatal',
        );
      }
    });

    test('treats open, HTTP, and transport failures as fatal', () {
      const fatalErrors = <String>[
        'Failed to open http://example.com/live/index.m3u8.',
        'tcp: Connection to 192.0.2.1 failed: Connection refused',
        'HTTP error 404 Not Found',
        'Server returned 503 Service Unavailable',
        'Failed to recognize file format.',
        'Connection timed out',
        'No route to host',
        'Input/output error',
      ];

      for (final message in fatalErrors) {
        expect(
          classifyLivePlaybackError(message),
          LivePlaybackErrorKind.fatal,
          reason: 'Expected "$message" to be classified as fatal',
        );
      }
    });
  });
}
