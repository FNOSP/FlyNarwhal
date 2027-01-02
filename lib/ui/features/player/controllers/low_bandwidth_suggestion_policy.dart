import '../../../../data/models/player_models.dart';

/// Formats a raw quality resolution (`720`, `1080`, `4k`) the same way the
/// quality flyout does (`720p`, `1080p`, `4k`).
String formatQualityResolutionLabel(String resolution) {
  final trimmed = resolution.trim();
  if (trimmed.isNotEmpty && trimmed.replaceAll(RegExp(r'[0-9]'), '').isEmpty) {
    return '${trimmed}p';
  }
  return trimmed;
}

/// Formats a bitrate in bits per second as a compact Mbps/kbps label.
String formatBitrateLabel(int bitrateBps) {
  if (bitrateBps >= 1000000) {
    final mbps = bitrateBps / 1000000;
    final text = mbps
        .toStringAsFixed(mbps >= 10 ? 1 : 2)
        .replaceAll(RegExp(r'\.?0+$'), '');
    return '$text Mbps';
  }
  return '${(bitrateBps / 1000).round()} kbps';
}

/// Formats measured download throughput in bytes per second as a Mbps label.
String formatMeasuredThroughputLabel(double bytesPerSecond) {
  final mbps = (bytesPerSecond * 8) / 1000000;
  final safe = mbps.isFinite && mbps >= 0 ? mbps : 0.0;
  final text = safe
      .toStringAsFixed(safe >= 10 ? 1 : 2)
      .replaceAll(RegExp(r'\.?0+$'), '');
  return '$text Mbps';
}

/// A concrete suggestion produced by [LowBandwidthSuggestionPolicy].
class LowBandwidthQualitySuggestion {
  const LowBandwidthQualitySuggestion({
    required this.quality,
    required this.measuredBytesPerSecond,
    required this.sourceBitrateBps,
  });

  /// The transcode quality the user can tap to switch to.
  final QualityResponse quality;

  /// Smoothed link download speed in bytes per second.
  final double measuredBytesPerSecond;

  /// Bitrate (in bits per second) of the stream currently being played.
  final double sourceBitrateBps;
}

/// Pure decision policy for low-bandwidth quality suggestions during startup.
///
/// Works for both original direct-link playback and NAS transcode (HLS)
/// playback. It NEVER switches quality by itself: at most ONE suggestion is
/// emitted per policy lifetime, and only inside the initial startup window
/// [startupWindow], so quality switches and steady playback never nag the user.
class LowBandwidthSuggestionPolicy {
  LowBandwidthSuggestionPolicy({
    this.warmup = const Duration(seconds: 6),
    this.startupWindow = const Duration(seconds: 45),
    this.requiredLowSamples = 2,
    this.targetBandwidthShare = 0.65,
    this.minBitrateToThroughputRatio = 1.5,
    this.lowBufferLeadSeconds = 3.0,
  });

  /// Time after playback opens before low-bandwidth samples count, so
  /// container header / MKV Cues random seeks are not misread as low
  /// steady-state throughput.
  final Duration warmup;

  /// Only the initial startup window is eligible for suggestions. Once this
  /// duration has elapsed, the policy never emits another suggestion.
  final Duration startupWindow;

  /// Number of consecutive shortfall samples required before suggesting.
  final int requiredLowSamples;

  /// Maximum fraction of measured throughput a recommended video bitrate may
  /// use. The remaining headroom absorbs audio bitrate and throughput jitter.
  final double targetBandwidthShare;

  /// Only treat throughput as insufficient when the current stream bitrate
  /// exceeds link throughput by at least this factor.
  final double minBitrateToThroughputRatio;

  /// Buffer lead below this many seconds is considered starving when paired
  /// with a throughput shortfall. Keeping this small avoids false positives
  /// during normal HLS segment-fetch gaps where throughput momentarily dips.
  final double lowBufferLeadSeconds;

  double? _smoothedBytesPerSecond;
  int _lowSampleStreak = 0;
  bool _hasEmitted = false;

  void reset() {
    _smoothedBytesPerSecond = null;
    _lowSampleStreak = 0;
    _hasEmitted = false;
  }

  LowBandwidthQualitySuggestion? sample({
    required Duration elapsed,
    required bool isMonitoredSession,
    required double? cacheSpeedBytesPerSecond,
    required double sourceBitrateBps,
    required double bufferLeadSeconds,
    required bool pausedForCache,
    required List<QualityResponse> qualities,
    required QualityResponse? currentQuality,
  }) {
    if (!isMonitoredSession ||
        _hasEmitted ||
        elapsed >= startupWindow ||
        sourceBitrateBps <= 0) {
      _lowSampleStreak = 0;
      if (!isMonitoredSession || _hasEmitted) {
        _smoothedBytesPerSecond = null;
      }
      return null;
    }

    if (cacheSpeedBytesPerSecond != null &&
        cacheSpeedBytesPerSecond.isFinite &&
        cacheSpeedBytesPerSecond >= 0) {
      final previous = _smoothedBytesPerSecond;
      _smoothedBytesPerSecond = previous == null
          ? cacheSpeedBytesPerSecond
          : previous * 0.5 + cacheSpeedBytesPerSecond * 0.5;
    }

    if (elapsed < warmup) return null;
    final measured = _smoothedBytesPerSecond;
    if (measured == null) return null;

    final linkBps = measured * 8;
    final insufficientBandwidth =
        sourceBitrateBps > linkBps * minBitrateToThroughputRatio;
    final cacheStarving =
        bufferLeadSeconds < lowBufferLeadSeconds || pausedForCache;

    if (insufficientBandwidth && cacheStarving) {
      _lowSampleStreak++;
    } else {
      _lowSampleStreak = 0;
    }

    if (_lowSampleStreak < requiredLowSamples) return null;

    final budgetBps = linkBps * targetBandwidthShare;
    final target = _pickSuggestedQuality(
      qualities: qualities,
      currentQuality: currentQuality,
      budgetBps: budgetBps,
      currentBitrateBps: sourceBitrateBps,
    );
    if (target == null) return null;

    _hasEmitted = true;
    _lowSampleStreak = 0;
    return LowBandwidthQualitySuggestion(
      quality: target,
      measuredBytesPerSecond: measured,
      sourceBitrateBps: sourceBitrateBps,
    );
  }

  /// Picks the highest-bitrate transcode quality that fits within [budgetBps]
  /// and is strictly lower in bitrate than [currentBitrateBps]; if none fits
  /// the budget, picks the lowest available candidate below the current
  /// bitrate. Never picks the original direct link or an m3u8 cloud item.
  static QualityResponse? _pickSuggestedQuality({
    required List<QualityResponse> qualities,
    required QualityResponse? currentQuality,
    required double budgetBps,
    required double currentBitrateBps,
  }) {
    if (qualities.isEmpty) return null;
    final original = qualities.first;

    bool isDirectOriginal(QualityResponse q) =>
        q.resolution == original.resolution && q.bitrate == original.bitrate;

    final candidates = <QualityResponse>[
      for (final q in qualities)
        if (!q.isM3u8 &&
            q.bitrate > 0 &&
            q.bitrate < currentBitrateBps &&
            !isDirectOriginal(q) &&
            !(currentQuality != null &&
                q.resolution == currentQuality.resolution &&
                q.bitrate == currentQuality.bitrate))
          q,
    ];
    if (candidates.isEmpty) return null;

    QualityResponse? bestAffordable;
    QualityResponse? lowestOverall;
    for (final q in candidates) {
      if (lowestOverall == null || q.bitrate < lowestOverall.bitrate) {
        lowestOverall = q;
      }
      if (q.bitrate <= budgetBps &&
          (bestAffordable == null || q.bitrate > bestAffordable.bitrate)) {
        bestAffordable = q;
      }
    }
    return bestAffordable ?? lowestOverall;
  }
}
