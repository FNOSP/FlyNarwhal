import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Reads a single mpv property by name, returning `null` if unavailable.
typedef MpvPropertyReader = Future<String?> Function(String name);

/// Point-in-time playback telemetry shown by [PlaybackDebugOverlay].
@immutable
class PlaybackDebugSnapshot {
  final double? estimatedVfFps;
  final double? containerFps;
  final double? displayFps;
  final int? voDroppedFrames;
  final int? decoderDroppedFrames;
  final int? voDelayedFrames;
  final int? mistimedFrames;
  final double? voDropRatePerSec;
  final double? effectiveRenderFps;
  final double? avSyncSeconds;
  final String? currentVo;
  final String? voConfigured;
  final String? hwdecRequested;
  final String? hwdecCurrent;
  final String? hwdecInterop;
  final String? videoFormat;
  final String? videoCodec;
  final String? pixelFormat;
  final String? hwPixelFormat;
  final int? videoWidth;
  final int? videoHeight;
  final int? outputWidth;
  final int? outputHeight;
  final int? textureWidth;
  final int? textureHeight;
  final double? videoBitrateBps;
  final String? audioCodec;
  final double? audioBitrateBps;
  final int? audioSampleRate;
  final int? audioChannels;
  final double? cacheDurationSeconds;
  final bool? pausedForCache;
  final double? uiFps;
  final double? uiBuildMs;
  final double? uiRasterMs;
  final double? picturePeakNits;
  final double? pictureAverageNits;
  final double? masteringMinNits;
  final double? masteringMaxNits;
  final double? maxContentLightNits;
  final double? maxFrameAverageLightNits;
  final int? dolbyVisionProfile;
  final int? dolbyVisionLevel;
  final String? colorTransfer;
  final String? colorPrimaries;

  const PlaybackDebugSnapshot({
    this.estimatedVfFps,
    this.containerFps,
    this.displayFps,
    this.voDroppedFrames,
    this.decoderDroppedFrames,
    this.voDelayedFrames,
    this.mistimedFrames,
    this.voDropRatePerSec,
    this.effectiveRenderFps,
    this.avSyncSeconds,
    this.currentVo,
    this.voConfigured,
    this.hwdecRequested,
    this.hwdecCurrent,
    this.hwdecInterop,
    this.videoFormat,
    this.videoCodec,
    this.pixelFormat,
    this.hwPixelFormat,
    this.videoWidth,
    this.videoHeight,
    this.outputWidth,
    this.outputHeight,
    this.textureWidth,
    this.textureHeight,
    this.videoBitrateBps,
    this.audioCodec,
    this.audioBitrateBps,
    this.audioSampleRate,
    this.audioChannels,
    this.cacheDurationSeconds,
    this.pausedForCache,
    this.uiFps,
    this.uiBuildMs,
    this.uiRasterMs,
    this.picturePeakNits,
    this.pictureAverageNits,
    this.masteringMinNits,
    this.masteringMaxNits,
    this.maxContentLightNits,
    this.maxFrameAverageLightNits,
    this.dolbyVisionProfile,
    this.dolbyVisionLevel,
    this.colorTransfer,
    this.colorPrimaries,
  });

  /// Whether hardware decoding is actively engaged (not software `'no'`).
  bool get isHardwareDecodingActive {
    final active = hwdecCurrent?.trim().toLowerCase();
    return active != null && active.isNotEmpty && active != 'no';
  }

  /// Whether hardware decoding is using a copy-back variant (e.g. `vaapi-copy`),
  /// which downloads decoded frames from GPU VRAM back to system RAM.
  bool get isCopyBackHwdec {
    final active = hwdecCurrent?.trim().toLowerCase();
    return active != null && active.endsWith('-copy');
  }

  /// Whether real-time video render FPS is lagging materially behind container
  /// FPS (either decoder output slowed down or VO is actively dropping frames).
  bool get isLowVideoFps {
    final actual = effectiveRenderFps ?? estimatedVfFps;
    final target = containerFps;
    if ((voDropRatePerSec ?? 0) >= 0.5) {
      return true;
    }
    if (actual == null || target == null || target <= 0) {
      return false;
    }
    return actual < target * 0.85;
  }

  /// Whether the current video track is Dolby Vision.
  bool get isDolbyVision =>
      dolbyVisionProfile != null && dolbyVisionProfile! > 0;

  /// Total dropped frames reported by mpv VO and decoder.
  int get totalDroppedFrames =>
      (voDroppedFrames ?? 0) + (decoderDroppedFrames ?? 0);

  /// Collects a snapshot from an [MpvPropertyReader] (typically `NativePlayer.getProperty`).
  static Future<PlaybackDebugSnapshot> collect(
    MpvPropertyReader readProperty, {
    String? fallbackHwdecRequested,
    int? previousVoDroppedFrames,
    double? elapsedSeconds,
    int? textureWidth,
    int? textureHeight,
    double? uiFps,
    double? uiBuildMs,
    double? uiRasterMs,
    int? dolbyVisionProfileFallback,
  }) async {
    Future<String?> safeRead(String name) async {
      try {
        final value = await readProperty(name);
        if (value == null) return null;
        final trimmed = value.trim();
        return trimmed.isEmpty ? null : trimmed;
      } catch (_) {
        return null;
      }
    }

    final values = await Future.wait<String?>([
      safeRead('estimated-vf-fps'),
      safeRead('container-fps'),
      safeRead('display-fps'),
      safeRead('frame-drop-count'),
      safeRead('decoder-frame-drop-count'),
      safeRead('vo-delayed-frame-count'),
      safeRead('mistimed-frame-count'),
      safeRead('avsync'),
      safeRead('current-vo'),
      safeRead('vo-configured'),
      safeRead('hwdec'),
      safeRead('hwdec-current'),
      safeRead('hwdec-interop'),
      safeRead('video-format'),
      safeRead('video-codec'),
      safeRead('video-params/pixelformat'),
      safeRead('video-params/hw-pixelformat'),
      safeRead('video-params/w'),
      safeRead('video-params/h'),
      safeRead('video-out-params/dw'),
      safeRead('video-out-params/dh'),
      safeRead('video-bitrate'),
      safeRead('audio-codec-name'),
      safeRead('audio-bitrate'),
      safeRead('audio-params/samplerate'),
      safeRead('audio-params/channel-count'),
      safeRead('demuxer-cache-duration'),
      safeRead('paused-for-cache'),
      safeRead('video-params/max-pq-y'),
      safeRead('video-out-params/max-pq-y'),
      safeRead('video-params/avg-pq-y'),
      safeRead('video-out-params/avg-pq-y'),
      safeRead('video-params/max-cll'),
      safeRead('video-out-params/max-cll'),
      safeRead('video-params/max-fall'),
      safeRead('video-out-params/max-fall'),
      safeRead('video-params/max-luma'),
      safeRead('video-out-params/max-luma'),
      safeRead('video-params/min-luma'),
      safeRead('video-out-params/min-luma'),
      safeRead('video-params/gamma'),
      safeRead('video-params/primaries'),
      safeRead('video-params/scene-max-r'),
      safeRead('video-out-params/scene-max-r'),
      safeRead('video-params/scene-max-g'),
      safeRead('video-out-params/scene-max-g'),
      safeRead('video-params/scene-max-b'),
      safeRead('video-out-params/scene-max-b'),
      safeRead('video-params/scene-avg'),
      safeRead('video-out-params/scene-avg'),
      safeRead('current-tracks/video/dolby-vision-profile'),
      safeRead('current-tracks/video/dolby-vision-level'),
      safeRead('track-list/0/dolby-vision-profile'),
      safeRead('track-list/0/dolby-vision-level'),
      safeRead('track-list/1/dolby-vision-profile'),
      safeRead('track-list/1/dolby-vision-level'),
      safeRead('track-list/2/dolby-vision-profile'),
      safeRead('track-list/2/dolby-vision-level'),
    ]);

    final estimatedVfFps = _parseDouble(values[0]);
    final voDroppedFrames = _parseInt(values[3]);
    double? voDropRatePerSec;
    if (voDroppedFrames != null &&
        previousVoDroppedFrames != null &&
        elapsedSeconds != null &&
        elapsedSeconds > 0 &&
        voDroppedFrames >= previousVoDroppedFrames) {
      voDropRatePerSec =
          (voDroppedFrames - previousVoDroppedFrames) / elapsedSeconds;
    }
    final double? effectiveRenderFps = estimatedVfFps == null
        ? null
        : (estimatedVfFps - (voDropRatePerSec ?? 0.0)).clamp(
            0.0,
            estimatedVfFps,
          );

    final maxPqY = _firstPositive([
      _parseDouble(values[28]),
      _parseDouble(values[29]),
    ]);
    final avgPqY = _firstPositive([
      _parseDouble(values[30]),
      _parseDouble(values[31]),
    ]);
    final maxContentLight = _firstPositive([
      _parseDouble(values[32]),
      _parseDouble(values[33]),
    ]);
    final maxFrameAverageLight = _firstPositive([
      _parseDouble(values[34]),
      _parseDouble(values[35]),
    ]);
    final masteringMax = _firstPositive([
      _parseDouble(values[36]),
      _parseDouble(values[37]),
    ]);
    final masteringMin = _firstPositive([
      _parseDouble(values[38]),
      _parseDouble(values[39]),
    ]);
    final colorTransfer = values[40];
    final colorPrimaries = values[41];

    // mpv's sig-peak is max_luma / MP_REF_WHITE (203 nit), not nits. Only use
    // static HDR10 metadata as the peak fallback; it is absolute luminance.
    double? picturePeakNits = _pqToNits(maxPqY);
    if (picturePeakNits == null) {
      final scenePeaks = [
        _firstPositive([_parseDouble(values[42]), _parseDouble(values[43])]),
        _firstPositive([_parseDouble(values[44]), _parseDouble(values[45])]),
        _firstPositive([_parseDouble(values[46]), _parseDouble(values[47])]),
      ].whereType<double>().toList(growable: false);
      if (scenePeaks.isNotEmpty) {
        picturePeakNits = scenePeaks.reduce(math.max);
      }
    }
    picturePeakNits ??= maxContentLight ?? masteringMax;

    double? pictureAverageNits = _pqToNits(avgPqY);
    pictureAverageNits ??= _firstPositive([
      _parseDouble(values[48]),
      _parseDouble(values[49]),
    ]);
    pictureAverageNits ??= maxFrameAverageLight;

    final dolbyVisionProfile = _firstPositiveInt([
      _parseInt(values[50]),
      _parseInt(values[52]),
      _parseInt(values[54]),
      _parseInt(values[56]),
    ]);
    final dolbyVisionLevel = _firstPositiveInt([
      _parseInt(values[51]),
      _parseInt(values[53]),
      _parseInt(values[55]),
      _parseInt(values[57]),
    ]);

    return PlaybackDebugSnapshot(
      estimatedVfFps: estimatedVfFps,
      containerFps: _parseDouble(values[1]),
      displayFps: _parseDouble(values[2]),
      voDroppedFrames: voDroppedFrames,
      decoderDroppedFrames: _parseInt(values[4]),
      voDelayedFrames: _parseInt(values[5]),
      mistimedFrames: _parseInt(values[6]),
      voDropRatePerSec: voDropRatePerSec,
      effectiveRenderFps: effectiveRenderFps,
      avSyncSeconds: _parseDouble(values[7]),
      currentVo: values[8],
      voConfigured: values[9],
      hwdecRequested: values[10] ?? fallbackHwdecRequested,
      hwdecCurrent: values[11],
      hwdecInterop: values[12],
      videoFormat: values[13],
      videoCodec: values[14],
      pixelFormat: values[15],
      hwPixelFormat: values[16],
      videoWidth: _parseInt(values[17]),
      videoHeight: _parseInt(values[18]),
      outputWidth: _parseInt(values[19]),
      outputHeight: _parseInt(values[20]),
      textureWidth: textureWidth,
      textureHeight: textureHeight,
      videoBitrateBps: _parseDouble(values[21]),
      audioCodec: values[22],
      audioBitrateBps: _parseDouble(values[23]),
      audioSampleRate: _parseInt(values[24]),
      audioChannels: _parseInt(values[25]),
      cacheDurationSeconds: _parseDouble(values[26]),
      pausedForCache: _parseBool(values[27]),
      uiFps: uiFps,
      uiBuildMs: uiBuildMs,
      uiRasterMs: uiRasterMs,
      picturePeakNits: picturePeakNits,
      pictureAverageNits: pictureAverageNits,
      masteringMinNits: masteringMin,
      masteringMaxNits: masteringMax,
      maxContentLightNits: maxContentLight,
      maxFrameAverageLightNits: maxFrameAverageLight,
      dolbyVisionProfile: dolbyVisionProfile ?? dolbyVisionProfileFallback,
      dolbyVisionLevel: dolbyVisionLevel,
      colorTransfer: colorTransfer,
      colorPrimaries: colorPrimaries,
    );
  }

  static double? _parseDouble(String? raw) {
    if (raw == null) return null;
    final parsed = double.tryParse(raw);
    if (parsed == null || !parsed.isFinite) return null;
    return parsed;
  }

  static int? _parseInt(String? raw) {
    if (raw == null) return null;
    return int.tryParse(raw) ?? double.tryParse(raw)?.round();
  }

  static bool? _parseBool(String? raw) {
    if (raw == null) return null;
    final lower = raw.toLowerCase();
    if (lower == 'yes' || lower == 'true' || lower == '1') return true;
    if (lower == 'no' || lower == 'false' || lower == '0') return false;
    return null;
  }

  static double? _firstPositive(List<double?> values) {
    for (final value in values) {
      if (value != null && value.isFinite && value > 0) {
        return value;
      }
    }
    return null;
  }

  static int? _firstPositiveInt(List<int?> values) {
    for (final value in values) {
      if (value != null && value > 0) {
        return value;
      }
    }
    return null;
  }

  static double? _pqToNits(double? pq) {
    if (pq == null || !pq.isFinite || pq <= 0) return null;
    const m1 = 2610 / 16384;
    const m2 = 2523 / 4096 * 128;
    const c1 = 3424 / 4096;
    const c2 = 2413 / 4096 * 32;
    const c3 = 2392 / 4096 * 32;
    final p = pq.clamp(0.0, 1.0);
    final pPow = math.pow(p, 1 / m2);
    final numerator = math.max(pPow - c1, 0.0);
    final denominator = c2 - c3 * pPow;
    if (denominator <= 0) return null;
    final linear = math.pow(numerator / denominator, 1 / m1);
    final nits = linear * 10000;
    return nits.isFinite && nits > 0 ? nits.toDouble() : null;
  }
}

/// Real-time video playback diagnostics overlay (FPS, dropped frames, hwdec,
/// VO, pixel format, resolution, bitrate, A/V sync, cache, Flutter UI FPS).
///
/// Updates via an internal [ValueNotifier] so 500ms polling never triggers
/// rebuilds in the enclosing player screen.
class PlaybackDebugOverlay extends StatefulWidget {
  final Player? player;
  final VideoController? videoController;
  final bool visible;
  final String? requestedDecodeMode;
  final Duration pollInterval;
  final PlaybackDebugSnapshot? debugSnapshotOverride;
  final int? dolbyVisionProfileFallback;

  const PlaybackDebugOverlay({
    super.key,
    required this.player,
    this.videoController,
    required this.visible,
    this.requestedDecodeMode,
    this.pollInterval = const Duration(milliseconds: 500),
    this.debugSnapshotOverride,
    this.dolbyVisionProfileFallback,
  });

  @override
  State<PlaybackDebugOverlay> createState() => _PlaybackDebugOverlayState();
}

class _PlaybackDebugOverlayState extends State<PlaybackDebugOverlay> {
  static const Duration _uiFpsWindow = Duration(seconds: 1);

  final ValueNotifier<PlaybackDebugSnapshot> _snapshot =
      ValueNotifier<PlaybackDebugSnapshot>(const PlaybackDebugSnapshot());
  final Queue<({int timestampUs, double buildMs, double rasterMs})>
  _recentFrames = Queue<({int timestampUs, double buildMs, double rasterMs})>();

  Timer? _pollTimer;
  bool _isPolling = false;
  bool _timingsRegistered = false;
  int? _lastVoDroppedFrames;
  int? _lastPollTimestampUs;

  @override
  void initState() {
    super.initState();
    _syncMonitoring();
  }

  @override
  void didUpdateWidget(covariant PlaybackDebugOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible != widget.visible ||
        oldWidget.player != widget.player ||
        oldWidget.debugSnapshotOverride != widget.debugSnapshotOverride ||
        oldWidget.pollInterval != widget.pollInterval ||
        oldWidget.dolbyVisionProfileFallback !=
            widget.dolbyVisionProfileFallback) {
      _syncMonitoring();
    }
  }

  @override
  void dispose() {
    _stopMonitoring();
    _snapshot.dispose();
    super.dispose();
  }

  void _syncMonitoring() {
    final override = widget.debugSnapshotOverride;
    if (override != null) {
      _stopMonitoring();
      _snapshot.value = override;
      return;
    }

    if (!widget.visible) {
      _stopMonitoring();
      return;
    }

    _startMonitoring();
  }

  void _startMonitoring() {
    if (!_timingsRegistered) {
      SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
      _timingsRegistered = true;
    }
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(widget.pollInterval, (_) {
      unawaited(_pollOnce());
    });
    unawaited(_pollOnce());
  }

  void _stopMonitoring() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (_timingsRegistered) {
      SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
      _timingsRegistered = false;
    }
    _recentFrames.clear();
    _lastVoDroppedFrames = null;
    _lastPollTimestampUs = null;
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (!mounted || !widget.visible) return;
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    for (final timing in timings) {
      _recentFrames.add((
        timestampUs: nowUs,
        buildMs: timing.buildDuration.inMicroseconds / 1000.0,
        rasterMs: timing.rasterDuration.inMicroseconds / 1000.0,
      ));
    }
    _pruneOldFrames(nowUs);
  }

  void _pruneOldFrames(int nowUs) {
    final cutoffUs = nowUs - _uiFpsWindow.inMicroseconds;
    while (_recentFrames.isNotEmpty &&
        _recentFrames.first.timestampUs < cutoffUs) {
      _recentFrames.removeFirst();
    }
  }

  ({double? fps, double? buildMs, double? rasterMs}) _computeUiStats() {
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    _pruneOldFrames(nowUs);
    if (_recentFrames.isEmpty) {
      return (fps: null, buildMs: null, rasterMs: null);
    }
    final count = _recentFrames.length;
    var totalBuild = 0.0;
    var totalRaster = 0.0;
    for (final frame in _recentFrames) {
      totalBuild += frame.buildMs;
      totalRaster += frame.rasterMs;
    }
    final fps = count / (_uiFpsWindow.inMilliseconds / 1000.0);
    return (
      fps: fps,
      buildMs: totalBuild / count,
      rasterMs: totalRaster / count,
    );
  }

  Future<void> _pollOnce() async {
    if (_isPolling || !mounted || !widget.visible) return;
    _isPolling = true;
    try {
      final nowUs = DateTime.now().microsecondsSinceEpoch;
      final elapsedSeconds = _lastPollTimestampUs == null
          ? null
          : (nowUs - _lastPollTimestampUs!) / 1000000.0;
      final uiStats = _computeUiStats();
      final rect = widget.videoController?.rect.value;
      final texWidth = rect != null && rect.width > 0
          ? rect.width.round()
          : null;
      final texHeight = rect != null && rect.height > 0
          ? rect.height.round()
          : null;
      final platform = widget.player?.platform;
      if (platform is NativePlayer) {
        final next = await PlaybackDebugSnapshot.collect(
          platform.getProperty,
          fallbackHwdecRequested: widget.requestedDecodeMode,
          previousVoDroppedFrames: _lastVoDroppedFrames,
          elapsedSeconds: elapsedSeconds,
          textureWidth: texWidth,
          textureHeight: texHeight,
          uiFps: uiStats.fps,
          uiBuildMs: uiStats.buildMs,
          uiRasterMs: uiStats.rasterMs,
          dolbyVisionProfileFallback: widget.dolbyVisionProfileFallback,
        );
        _lastVoDroppedFrames = next.voDroppedFrames;
        _lastPollTimestampUs = nowUs;
        if (mounted && widget.visible) {
          _snapshot.value = next;
        }
      } else {
        _lastPollTimestampUs = nowUs;
        if (mounted && widget.visible) {
          _snapshot.value = PlaybackDebugSnapshot(
            hwdecRequested: widget.requestedDecodeMode,
            textureWidth: texWidth,
            textureHeight: texHeight,
            uiFps: uiStats.fps,
            uiBuildMs: uiStats.buildMs,
            uiRasterMs: uiStats.rasterMs,
            dolbyVisionProfile: widget.dolbyVisionProfileFallback,
          );
        }
      }
    } finally {
      _isPolling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) {
      return const SizedBox.shrink();
    }

    return IgnorePointer(
      child: ValueListenableBuilder<PlaybackDebugSnapshot>(
        valueListenable: _snapshot,
        builder: (context, data, _) {
          return Container(
            key: const ValueKey('player-debug-overlay'),
            constraints: const BoxConstraints(maxWidth: 380),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xC2000000),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: DefaultTextStyle(
              style: const TextStyle(
                color: Color(0xFFE5E7EB),
                fontSize: 12,
                height: 1.4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Playback Debug',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '[F3]',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  _buildRow(
                    'Render FPS',
                    _formatVideoFps(data),
                    valueColor: data.isLowVideoFps
                        ? const Color(0xFFF87171)
                        : const Color(0xFF4ADE80),
                  ),
                  _buildRow('UI Refresh', _formatUiFps(data)),
                  _buildRow(
                    'Dropped',
                    _formatDrops(data),
                    valueColor: (data.voDropRatePerSec ?? 0) >= 0.5
                        ? const Color(0xFFF87171)
                        : data.totalDroppedFrames > 0
                        ? const Color(0xFFFBBF24)
                        : null,
                  ),
                  _buildRow(
                    'HWDec',
                    _formatHwdec(data),
                    valueColor: !data.isHardwareDecodingActive
                        ? const Color(0xFFF87171)
                        : data.isCopyBackHwdec
                        ? const Color(0xFFFBBF24)
                        : const Color(0xFF4ADE80),
                  ),
                  _buildRow('VO', _formatVo(data)),
                  _buildRow('Codec', _formatCodec(data)),
                  _buildRow('PixelFmt', _formatPixelFormat(data)),
                  _buildRow('Resolution', _formatResolution(data)),
                  _buildRow('Brightness', _formatBrightness(data)),
                  _buildRow('HDRMeta', _formatHdrMetadata(data)),
                  _buildRow('HDR', _formatHdr(data)),
                  if (data.isDolbyVision)
                    _buildRow('DolbyVision', _formatDolbyVision(data)),
                  _buildRow(
                    'Texture',
                    _formatTexture(data),
                    valueColor:
                        data.videoWidth != null &&
                            data.textureWidth != null &&
                            data.textureWidth! < data.videoWidth!
                        ? const Color(0xFFFBBF24)
                        : null,
                  ),
                  _buildRow('Bitrate', _formatBitrates(data)),
                  _buildRow('A/V Sync', _formatAvSync(data)),
                  _buildRow('Cache', _formatCache(data)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRow(String label, String value, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              '$label:',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.65)),
            ),
          ),
          Flexible(
            child: Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: valueColor ?? Colors.white,
                fontWeight: valueColor != null ? FontWeight.w600 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _formatVideoFps(PlaybackDebugSnapshot data) {
    final effective = data.effectiveRenderFps ?? data.estimatedVfFps;
    final actual = effective != null ? effective.toStringAsFixed(2) : '--';
    final container = data.containerFps != null
        ? data.containerFps!.toStringAsFixed(2)
        : '--';
    final extras = <String>[];
    if (data.estimatedVfFps != null &&
        data.effectiveRenderFps != null &&
        (data.estimatedVfFps! - data.effectiveRenderFps!).abs() >= 0.05) {
      extras.add('vf ${data.estimatedVfFps!.toStringAsFixed(2)}');
    }
    if (data.displayFps != null) {
      extras.add('disp ${data.displayFps!.toStringAsFixed(1)}');
    }
    final suffix = extras.isEmpty ? '' : ' (${extras.join(', ')})';
    return '$actual / $container fps$suffix';
  }

  static String _formatUiFps(PlaybackDebugSnapshot data) {
    if (data.uiFps == null) return '--';
    final fps = data.uiFps!.toStringAsFixed(1);
    final build = data.uiBuildMs?.toStringAsFixed(1) ?? '--';
    final raster = data.uiRasterMs?.toStringAsFixed(1) ?? '--';
    return '$fps fps (build ${build}ms, raster ${raster}ms)';
  }

  static String _formatDrops(PlaybackDebugSnapshot data) {
    final vo = data.voDroppedFrames ?? 0;
    final dec = data.decoderDroppedFrames ?? 0;
    final delayed = data.voDelayedFrames ?? 0;
    final mistimed = data.mistimedFrames ?? 0;
    final rate = data.voDropRatePerSec != null && data.voDropRatePerSec! > 0
        ? ' (+${data.voDropRatePerSec!.toStringAsFixed(1)}/s)'
        : '';
    return 'vo=$vo$rate dec=$dec delayed=$delayed mistimed=$mistimed';
  }

  static String _formatHwdec(PlaybackDebugSnapshot data) {
    final active = data.hwdecCurrent ?? 'no';
    final req = data.hwdecRequested ?? '--';
    final interop = data.hwdecInterop;
    final interopSuffix = interop != null && interop.isNotEmpty
        ? ', interop: $interop'
        : '';
    return '$active (cfg: $req$interopSuffix)';
  }

  static String _formatTexture(PlaybackDebugSnapshot data) {
    if (data.textureWidth == null || data.textureHeight == null) {
      return '--';
    }
    final tex = '${data.textureWidth}x${data.textureHeight}';
    if (data.videoWidth != null && data.textureWidth! < data.videoWidth!) {
      return '$tex (downscaled / SW cap)';
    }
    return tex;
  }

  static String _formatVo(PlaybackDebugSnapshot data) {
    final vo = data.currentVo ?? '--';
    final cfg = data.voConfigured;
    return cfg != null ? '$vo (configured: $cfg)' : vo;
  }

  static String _formatCodec(PlaybackDebugSnapshot data) {
    final video = data.videoCodec ?? data.videoFormat ?? '--';
    final audio = data.audioCodec;
    if (audio == null) return video;
    final sr = data.audioSampleRate != null
        ? ' ${(data.audioSampleRate! / 1000).toStringAsFixed(1)}kHz'
        : '';
    final ch = data.audioChannels != null ? ' ${data.audioChannels}ch' : '';
    return '$video | $audio$sr$ch';
  }

  static String _formatPixelFormat(PlaybackDebugSnapshot data) {
    final pix = data.pixelFormat ?? '--';
    final hw = data.hwPixelFormat;
    if (hw != null && hw.isNotEmpty) {
      return '$hw [$pix]';
    }
    return pix;
  }

  static String _formatResolution(PlaybackDebugSnapshot data) {
    final src = (data.videoWidth != null && data.videoHeight != null)
        ? '${data.videoWidth}x${data.videoHeight}'
        : '--';
    final out = (data.outputWidth != null && data.outputHeight != null)
        ? '${data.outputWidth}x${data.outputHeight}'
        : null;
    if (out != null && out != src) {
      return '$src -> $out';
    }
    return src;
  }

  static String _formatBrightness(PlaybackDebugSnapshot data) {
    final peak = data.picturePeakNits != null
        ? _formatNits(data.picturePeakNits!)
        : '--';
    final average = data.pictureAverageNits != null
        ? _formatNits(data.pictureAverageNits!)
        : '--';
    return 'peak $peak  avg $average';
  }

  static String _formatHdrMetadata(PlaybackDebugSnapshot data) {
    final parts = <String>[];
    if (data.maxContentLightNits != null) {
      parts.add('CLL ${_formatNits(data.maxContentLightNits!)}');
    }
    if (data.maxFrameAverageLightNits != null) {
      parts.add('FALL ${_formatNits(data.maxFrameAverageLightNits!)}');
    }
    if (data.masteringMaxNits != null) {
      parts.add('master ${_formatNits(data.masteringMaxNits!)}');
    }
    if (data.masteringMinNits != null) {
      parts.add('min ${_formatNits(data.masteringMinNits!)}');
    }
    return parts.isEmpty ? '--' : parts.join('  ');
  }

  static String _formatHdr(PlaybackDebugSnapshot data) {
    final transfer = data.colorTransfer;
    final primaries = data.colorPrimaries;
    if (transfer == null && primaries == null) return '--';
    return '${transfer ?? '--'} / ${primaries ?? '--'}';
  }

  static String _formatDolbyVision(PlaybackDebugSnapshot data) {
    final profile = data.dolbyVisionProfile;
    if (profile == null) return '--';
    final level = data.dolbyVisionLevel;
    return level != null
        ? 'Profile $profile / Level $level'
        : 'Profile $profile';
  }

  static String _formatNits(double nits) {
    if (nits >= 10) {
      return '${nits.toStringAsFixed(0)} nit';
    }
    return '${nits.toStringAsFixed(1)} nit';
  }

  static String _formatBitrates(PlaybackDebugSnapshot data) {
    final v = _formatBitrate(data.videoBitrateBps);
    final a = _formatBitrate(data.audioBitrateBps);
    return 'V: $v  A: $a';
  }

  static String _formatBitrate(double? bps) {
    if (bps == null || bps <= 0) return '--';
    if (bps >= 1000000) {
      return '${(bps / 1000000).toStringAsFixed(2)} Mbps';
    }
    if (bps >= 1000) {
      return '${(bps / 1000).toStringAsFixed(0)} Kbps';
    }
    return '${bps.toStringAsFixed(0)} bps';
  }

  static String _formatAvSync(PlaybackDebugSnapshot data) {
    final sync = data.avSyncSeconds;
    if (sync == null) return '--';
    final ms = sync * 1000.0;
    final sign = ms >= 0 ? '+' : '';
    return '$sign${ms.toStringAsFixed(1)} ms';
  }

  static String _formatCache(PlaybackDebugSnapshot data) {
    final sec = data.cacheDurationSeconds != null
        ? '${data.cacheDurationSeconds!.toStringAsFixed(1)} s'
        : '--';
    if (data.pausedForCache == true) {
      return '$sec (buffering)';
    }
    return sec;
  }
}
