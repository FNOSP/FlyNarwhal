import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/models/player_models.dart';
import 'package:fly_narwhal/ui/features/player/controllers/low_bandwidth_suggestion_policy.dart';

List<QualityResponse> buildOppenheimerQualities() => [
  QualityResponse(bitrate: 35546126, resolution: '4k'),
  QualityResponse(bitrate: 30000000, resolution: '4k'),
  QualityResponse(bitrate: 25000000, resolution: '4k'),
  QualityResponse(bitrate: 20000000, resolution: '4k'),
  QualityResponse(bitrate: 15000000, resolution: '4k'),
  QualityResponse(bitrate: 30000000, resolution: '1080'),
  QualityResponse(bitrate: 25000000, resolution: '1080'),
  QualityResponse(bitrate: 20000000, resolution: '1080'),
  QualityResponse(bitrate: 15000000, resolution: '1080'),
  QualityResponse(bitrate: 10000000, resolution: '1080'),
  QualityResponse(bitrate: 8000000, resolution: '1080'),
  QualityResponse(bitrate: 5000000, resolution: '1080'),
  QualityResponse(bitrate: 4000000, resolution: '1080'),
  QualityResponse(bitrate: 5000000, resolution: '720'),
  QualityResponse(bitrate: 4000000, resolution: '720'),
  QualityResponse(bitrate: 3000000, resolution: '720'),
  QualityResponse(bitrate: 2000000, resolution: '720'),
  QualityResponse(bitrate: 1000000, resolution: '720'),
  QualityResponse(bitrate: 3000000, resolution: '480'),
  QualityResponse(bitrate: 1000000, resolution: '480'),
  QualityResponse(bitrate: 500000, resolution: '480'),
  QualityResponse(bitrate: 500000, resolution: '360'),
  QualityResponse(bitrate: 200000, resolution: '360'),
  QualityResponse(bitrate: 8000000, resolution: '4k', isM3u8: true),
];

void main() {
  group('format helpers', () {
    test('formats resolution labels like quality flyout', () {
      expect(formatQualityResolutionLabel('720'), '720p');
      expect(formatQualityResolutionLabel('1080'), '1080p');
      expect(formatQualityResolutionLabel('4k'), '4k');
    });

    test('formats bitrate and measured throughput labels', () {
      expect(formatBitrateLabel(35546126), '35.5 Mbps');
      expect(formatBitrateLabel(1000000), '1 Mbps');
      expect(formatBitrateLabel(500000), '500 kbps');
      expect(formatMeasuredThroughputLabel(350000), '2.8 Mbps');
    });
  });

  group('LowBandwidthSuggestionPolicy', () {
    LowBandwidthQualitySuggestion? feed({
      required LowBandwidthSuggestionPolicy policy,
      required Duration elapsed,
      double? speedBps = 350000,
      double sourceBitrate = 35546126,
      double bufferLead = 0.2,
      bool pausedForCache = true,
      bool isMonitoredSession = true,
      List<QualityResponse>? qualities,
      QualityResponse? currentQuality,
    }) {
      return policy.sample(
        elapsed: elapsed,
        isMonitoredSession: isMonitoredSession,
        cacheSpeedBytesPerSecond: speedBps,
        sourceBitrateBps: sourceBitrate,
        bufferLeadSeconds: bufferLead,
        pausedForCache: pausedForCache,
        qualities: qualities ?? buildOppenheimerQualities(),
        currentQuality:
            currentQuality ??
            QualityResponse(bitrate: 35546126, resolution: '4k'),
      );
    }

    test('does not suggest during warmup even with very low throughput', () {
      final policy = LowBandwidthSuggestionPolicy();
      for (var sec = 1; sec <= 6; sec++) {
        expect(
          feed(
            policy: policy,
            elapsed: Duration(seconds: sec),
          ),
          isNull,
        );
      }
    });

    test(
      'requires two consecutive shortfall samples and respects cache lead',
      () {
        final policy = LowBandwidthSuggestionPolicy();
        expect(
          feed(policy: policy, elapsed: const Duration(seconds: 7)),
          isNull,
        );
        expect(
          feed(
            policy: policy,
            elapsed: const Duration(seconds: 9),
            bufferLead: 12,
            pausedForCache: false,
          ),
          isNull,
        );
        expect(
          feed(policy: policy, elapsed: const Duration(seconds: 11)),
          isNull,
        );
        final s = feed(policy: policy, elapsed: const Duration(seconds: 13));
        expect(s, isNotNull);
        expect(s!.quality.resolution, '720');
        expect(s.quality.bitrate, 1000000);
      },
    );

    test('recommends a higher quality when throughput is higher', () {
      final policy = LowBandwidthSuggestionPolicy();
      feed(policy: policy, elapsed: const Duration(seconds: 7), speedBps: 1e6);
      final s = feed(
        policy: policy,
        elapsed: const Duration(seconds: 9),
        speedBps: 1e6,
      );
      expect(s, isNotNull);
      expect(s!.quality.resolution, '1080');
      expect(s.quality.bitrate, 5000000);
    });

    test('never picks direct original, m3u8, or current quality', () {
      final policy = LowBandwidthSuggestionPolicy();
      expect(
        feed(
          policy: policy,
          elapsed: const Duration(seconds: 7),
          speedBps: 20 * 1024 * 1024,
        ),
        isNull,
      );
      expect(
        feed(
          policy: policy,
          elapsed: const Duration(seconds: 9),
          speedBps: 20 * 1024 * 1024,
        ),
        isNull,
      );

      final slowPolicy = LowBandwidthSuggestionPolicy();
      feed(
        policy: slowPolicy,
        elapsed: const Duration(seconds: 7),
        speedBps: 20 * 1024,
      );
      final s = feed(
        policy: slowPolicy,
        elapsed: const Duration(seconds: 9),
        speedBps: 20 * 1024,
      );
      expect(s, isNotNull);
      expect(s!.quality.bitrate, 200000);
      expect(s.quality.resolution, '360');
      expect(s.quality.isM3u8, isFalse);
    });

    test('emits at most once per policy lifetime', () {
      final policy = LowBandwidthSuggestionPolicy();
      feed(policy: policy, elapsed: const Duration(seconds: 7));
      final first = feed(policy: policy, elapsed: const Duration(seconds: 9));
      expect(first, isNotNull);

      for (var sec = 11; sec <= 43; sec += 2) {
        expect(
          feed(
            policy: policy,
            elapsed: Duration(seconds: sec),
          ),
          isNull,
        );
      }
    });

    test(
      'never emits after the startup window even if never emitted before',
      () {
        final policy = LowBandwidthSuggestionPolicy();
        for (var sec = 46; sec <= 60; sec += 2) {
          expect(
            feed(
              policy: policy,
              elapsed: Duration(seconds: sec),
            ),
            isNull,
          );
        }
      },
    );

    test('supports NAS transcode sessions and picks below current quality', () {
      final policy = LowBandwidthSuggestionPolicy();
      final current = QualityResponse(bitrate: 5000000, resolution: '1080');
      // Transcode stream bitrate is 5 Mbps, measured link ~2.8 Mbps.
      feed(
        policy: policy,
        elapsed: const Duration(seconds: 7),
        sourceBitrate: 5000000,
        currentQuality: current,
      );
      final s = feed(
        policy: policy,
        elapsed: const Duration(seconds: 9),
        sourceBitrate: 5000000,
        currentQuality: current,
      );
      expect(s, isNotNull);
      expect(s!.quality.bitrate, lessThan(5000000));
      expect(s.quality.isM3u8, isFalse);
    });

    test('ignores unmonitored sessions and zero source bitrate', () {
      final policy = LowBandwidthSuggestionPolicy();
      feed(policy: policy, elapsed: const Duration(seconds: 7));
      expect(
        feed(
          policy: policy,
          elapsed: const Duration(seconds: 9),
          isMonitoredSession: false,
        ),
        isNull,
      );
      expect(
        feed(
          policy: policy,
          elapsed: const Duration(seconds: 11),
          sourceBitrate: 0,
        ),
        isNull,
      );
    });
  });
}
