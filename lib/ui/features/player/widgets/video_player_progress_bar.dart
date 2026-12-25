import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';

import '../../../../providers/thumbnail/player_thumbnail_controller.dart';
import '../models/resolved_skip_segments.dart';
import 'thumbnail_preview.dart';
import '../../../shared/g2_corner.dart';

const playerProgressBarKey = ValueKey('player-progress-bar');
const playerProgressBarCanvasKey = ValueKey('player-progress-bar-canvas');
const playerProgressBarTimestampKey = ValueKey('player-progress-bar-timestamp');
const _hoverTimestampMinWidth = 60.0;

// Format duration to HH:MM:SS or MM:SS
String formatDurationToDateTime(int milliseconds) {
  final totalSeconds = milliseconds ~/ 1000;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;

  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}

class VideoPlayerProgressBar extends StatefulWidget {
  const VideoPlayerProgressBar({
    super.key = playerProgressBarKey,
    required this.currentPosition,
    required this.totalDuration,
    this.buffered = 0.0,
    required this.onSeek,
    this.seekOnRelease = false,
    this.onInteractionStart,
    this.onInteractionEnd,
    this.onInteractionCancel,
    this.segments = const <SkipSegmentMarker>[],
    this.showHoverTimestamp = true,
    this.thumbnailResolver,
  });

  final int currentPosition;
  final int totalDuration;
  final double buffered;
  final ValueChanged<double> onSeek;

  /// Preview locally until release when seeking would reopen a remote stream.
  final bool seekOnRelease;

  final VoidCallback? onInteractionStart;
  final VoidCallback? onInteractionEnd;
  final VoidCallback? onInteractionCancel;

  /// Skip segments (intro/credits/recap/preview/commercial) drawn as markers on
  /// the track. Commercials get their own color; the rest share one style.
  final List<SkipSegmentMarker> segments;
  final bool showHoverTimestamp;

  /// Resolves the sprite frame under the hover position, or null when the
  /// media has no previews (not generated / stale / fetch failed).
  /// Each result transfers ownership of its image handle to this bar.
  final Future<SpritePreview?> Function(Duration hoverTime)? thumbnailResolver;

  @override
  State<VideoPlayerProgressBar> createState() => _VideoPlayerProgressBarState();
}

class _VideoPlayerProgressBarState extends State<VideoPlayerProgressBar> {
  bool _isHovered = false;
  bool _isDragging = false;
  bool _pointerCancelled = false;
  bool _hasActiveInteraction = false;
  double _hoverPositionX = 0.0;
  double _layoutWidth = 0.0;
  int? _measuredDuration;
  double _hoverTimestampWidth = _hoverTimestampMinWidth;
  String? _measuredLabel;
  double _pillWidth = 0;
  SpritePreview? _activePreview;
  int _previewToken = 0;

  /// Preview updates are throttled: a mouse sweep emits one hover event per
  /// pixel, but the sprite under the cursor only changes per 10s slot, and
  /// re-decoding sheets faster than the eye can follow them just starves the
  /// video render loop (see PlayerThumbnailController prefetch).
  int _lastResolveStartedAtMs = 0;
  static const int _resolveThrottleMs = 40;

  bool get _showDetails => _isHovered || _isDragging;

  double get _progress {
    if (widget.totalDuration <= 0) return 0.0;
    if (widget.seekOnRelease && _isDragging && _layoutWidth > 0) {
      return (_hoverPositionX / _layoutWidth).clamp(0.0, 1.0);
    }
    return widget.currentPosition / widget.totalDuration;
  }

  List<SkipSegmentMarkerRatio> get _segmentRangeRatios {
    final ranges = <SkipSegmentMarkerRatio>[];
    for (final segment in widget.segments) {
      final ratio = _calculateRangeRatio(segment.range);
      if (ratio != null) {
        ranges.add(SkipSegmentMarkerRatio(
          startRatio: ratio.$1,
          endRatio: ratio.$2,
          isCommercial: segment.isCommercial,
        ));
      }
    }
    return ranges;
  }

  (double, double)? _calculateRangeRatio(SkipSegmentMillis? segment) {
    if (widget.totalDuration <= 0 || segment == null) return null;
    final start = segment.startMilliseconds.clamp(0, widget.totalDuration);
    final end = segment.endMilliseconds.clamp(0, widget.totalDuration);
    if (end <= start) return null;
    return (start / widget.totalDuration, end / widget.totalDuration);
  }

  /// Measures the widest tooltip the hover label can take. Text length grows
  /// with the time value, so the longest string is the one at the end of the
  /// media; measuring it keeps the label centered on the cursor at every
  /// position instead of only at the end.
  double _measureHoverTimestampWidth(int totalDuration) {
    final text = formatDurationToDateTime(totalDuration);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width + 16;
    painter.dispose();
    return width > _hoverTimestampMinWidth ? width : _hoverTimestampMinWidth;
  }

  /// Measures the bounds the hover label's text will actually paint in for
  /// [text], matching the constraints the popup gives it: no line breaking
  /// and no ellipsis character inserted, so the area is exactly the glyphs'
  /// ink. Returns the text width without the pill's horizontal padding.
  double _measureTimestampTextWidth(String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  void _seekAt(double x, {bool released = false}) {
    if (widget.seekOnRelease != released || _layoutWidth <= 0) return;
    final progress = (x / _layoutWidth).clamp(0.0, 1.0);
    widget.onSeek(progress);
  }

  void _startInteraction() {
    if (_hasActiveInteraction) return;
    _hasActiveInteraction = true;
    widget.onInteractionStart?.call();
  }

  void _finishInteraction({required bool wasCancelled}) {
    if (!_hasActiveInteraction) return;
    _hasActiveInteraction = false;
    if (wasCancelled) {
      (widget.onInteractionCancel ?? widget.onInteractionEnd)?.call();
      return;
    }
    widget.onInteractionEnd?.call();
  }

  void _finishDrag({required bool wasCancelled}) {
    if (mounted) {
      setState(() => _isDragging = false);
    }
    if (!_isHovered) _clearPreview();
    _finishInteraction(wasCancelled: wasCancelled);
  }

  void _clearPreview() {
    _previewToken++;
    _activePreview?.image.dispose();
    _activePreview = null;
    _lastResolveStartedAtMs = 0;
  }

  @override
  void didUpdateWidget(VideoPlayerProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.thumbnailResolver != oldWidget.thumbnailResolver) _clearPreview();
  }

  @override
  void dispose() {
    _clearPreview();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final barHeight = _showDetails ? 6.0 : 3.0;
    final thumbRadius = _showDetails ? 8.0 : 0.0;

    final bar = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) {
        _clearPreview();
        setState(() => _isHovered = false);
      },
      onHover: (event) {
        setState(() => _hoverPositionX = event.localPosition.dx);
        _maybeResolvePreview();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) {
          _startInteraction();
          _seekAt(details.localPosition.dx);
        },
        onTapUp: (details) {
          _seekAt(details.localPosition.dx, released: true);
          _finishInteraction(wasCancelled: false);
        },
        onTapCancel: () => _finishInteraction(wasCancelled: true),
        onHorizontalDragStart: (details) {
          _startInteraction();
          setState(() {
            _isDragging = true;
            _hoverPositionX = details.localPosition.dx;
          });
          _maybeResolvePreview();
          _seekAt(details.localPosition.dx);
        },
        onHorizontalDragUpdate: (details) {
          setState(() => _hoverPositionX = details.localPosition.dx);
          _maybeResolvePreview();
          _seekAt(details.localPosition.dx);
        },
        onHorizontalDragEnd: (_) {
          final cancelled = widget.seekOnRelease && _pointerCancelled;
          if (!cancelled) _seekAt(_hoverPositionX, released: true);
          _finishDrag(wasCancelled: cancelled);
        },
        onHorizontalDragCancel: () => _finishDrag(wasCancelled: true),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              _layoutWidth = constraints.maxWidth;
              final showTime = _showDetails && widget.showHoverTimestamp && _layoutWidth > 0;
              if (showTime) {
                if (_measuredDuration != widget.totalDuration) {
                  _measuredDuration = widget.totalDuration;
                  _hoverTimestampWidth = _measureHoverTimestampWidth(widget.totalDuration);
                }
                final label = _hoverTimestampText;
                if (_measuredLabel != label) {
                  _measuredLabel = label;
                  _pillWidth = _measureTimestampTextWidth(label) + 16;
                }
              }
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  CustomPaint(
                    key: playerProgressBarCanvasKey,
                    size: Size(constraints.maxWidth, barHeight),
                    painter: _ProgressBarPainter(
                      progress: _progress,
                      buffered: widget.buffered,
                      segmentRangeRatios: _segmentRangeRatios,
                      showDetails: _showDetails,
                      barHeight: barHeight,
                      thumbRadius: thumbRadius,
                    ),
                  ),
                  if (showTime)
                    Positioned(
                      left: _calculateTimestampPosition(),
                      bottom: barHeight + 8,
                      child: SizedBox(
                        width: _calculateTimestampBoxWidth(),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: _HoverTimestamp(
                            key: playerProgressBarTimestampKey,
                            hoverProgress: _hoverPositionX / _layoutWidth,
                            totalDuration: widget.totalDuration,
                          ),
                        ),
                      ),
                    ),
                  if (_showDetails &&
                      _activePreview != null &&
                      _layoutWidth > 0)
                    Positioned(
                      left: _calculatePreviewPosition(),
                      // Sit above the hover timestamp tooltip.
                      bottom: barHeight + 8 + 30,
                      child: ThumbnailPreview(preview: _activePreview!),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
    if (!widget.seekOnRelease) return bar;
    // Flutter can end an accepted horizontal drag on pointer cancellation.
    return Listener(
      onPointerDown: (_) => _pointerCancelled = false,
      onPointerCancel: (_) => _pointerCancelled = true,
      child: bar,
    );
  }

  double _calculateTimestampBoxWidth() {
    final pillWidth = _pillWidth;
    if (pillWidth > _hoverTimestampWidth) return pillWidth;
    return _hoverTimestampWidth;
  }

  double _calculateTimestampPosition() {
    if (_layoutWidth <= 0) return 0;
    final boxWidth = _calculateTimestampBoxWidth();
    // Center the pill (not the box) on the cursor: a short `MM:SS` label makes
    // the box wider than the pill, and centering the box pushed the text off.
    final pillWidth = _pillWidth;
    final boxLeft = _hoverPositionX - boxWidth / 2;
    final pillLeft = (boxLeft + (boxWidth - pillWidth) / 2)
        .clamp(0.0, math.max(0.0, _layoutWidth - pillWidth));
    return pillLeft - (boxWidth - pillWidth) / 2;
  }

  String get _hoverTimestampText => formatDurationToDateTime(_hoverTimeMillis);

  double _calculatePreviewPosition() {
    if (_layoutWidth <= 0) return 0;
    final position = _hoverPositionX - kThumbnailPreviewWidth / 2;
    return position.clamp(0.0, math.max(0.0, _layoutWidth - kThumbnailPreviewWidth));
  }

  int get _hoverTimeMillis {
    if (_layoutWidth <= 0 || widget.totalDuration <= 0) return 0;
    return ((_hoverPositionX / _layoutWidth).clamp(0.0, 1.0) *
            widget.totalDuration)
        .toInt();
  }

  void _maybeResolvePreview() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastResolveStartedAtMs < _resolveThrottleMs) {
      return;
    }
    _lastResolveStartedAtMs = now;
    _resolvePreview();
  }

  Future<void> _resolvePreview() async {
    final resolver = widget.thumbnailResolver;
    if (resolver == null) return;
    final hoverTime = Duration(milliseconds: _hoverTimeMillis);
    final token = ++_previewToken;
    final preview = await resolver(hoverTime);
    if (!mounted || token != _previewToken || !_showDetails) {
      preview?.image.dispose();
      return;
    }
    _activePreview?.image.dispose();
    setState(() => _activePreview = preview);
  }
}

/// One skip-segment marker, projected onto the track as 0..1 ratios, plus the
/// flag that decides its color.
class SkipSegmentMarkerRatio {
  const SkipSegmentMarkerRatio({
    required this.startRatio,
    required this.endRatio,
    required this.isCommercial,
  });

  final double startRatio;
  final double endRatio;
  final bool isCommercial;

  @override
  bool operator ==(Object other) {
    return other is SkipSegmentMarkerRatio &&
        other.startRatio == startRatio &&
        other.endRatio == endRatio &&
        other.isCommercial == isCommercial;
  }

  @override
  int get hashCode => Object.hash(startRatio, endRatio, isCommercial);
}

class _ProgressBarPainter extends CustomPainter {
  final double progress;
  final double buffered;
  final List<SkipSegmentMarkerRatio> segmentRangeRatios;
  final bool showDetails;
  final double barHeight;
  final double thumbRadius;

  _ProgressBarPainter({
    required this.progress,
    required this.buffered,
    required this.segmentRangeRatios,
    required this.showDetails,
    required this.barHeight,
    required this.thumbRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final trackYCenter = size.height / 2;
    final trackStrokeWidth = barHeight;

    // 1. Background track (unplayed part)
    final bgPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.3)
      ..strokeWidth = trackStrokeWidth
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(0, trackYCenter),
      Offset(size.width, trackYCenter),
      bgPaint,
    );

    // 2. Skip segment markers (commercials colored separately)
    for (final range in segmentRangeRatios) {
      _drawSegmentMarker(canvas, size, range, trackYCenter, trackStrokeWidth);
    }

    // 4. Buffered progress
    final bufferedEndX = buffered.clamp(0.0, 1.0) * size.width;
    final activeEndX = progress.clamp(0.0, 1.0) * size.width;
    if (bufferedEndX > 0) {
      final bufferedPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.4)
        ..strokeWidth = trackStrokeWidth
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(
        Offset(0, trackYCenter),
        Offset(bufferedEndX, trackYCenter),
        bufferedPaint,
      );
    }

    // 5. Active progress (blue)
    if (activeEndX > 0) {
      final activePaint = Paint()
        ..color = const Color(0xFF3B82F6)
        ..strokeWidth = trackStrokeWidth
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(
        Offset(0, trackYCenter),
        Offset(activeEndX, trackYCenter),
        activePaint,
      );
    }

    // 6. Segment markers (vertical lines or dots)
    _drawSegmentMarkers(canvas, size, trackYCenter);

    // 7. Thumb (white circle)
    if (showDetails) {
      final thumbPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill;
      canvas.drawCircle(
        Offset(activeEndX, trackYCenter),
        thumbRadius / 2,
        thumbPaint,
      );
    }
  }

  void _drawSegmentMarker(
    Canvas canvas,
    Size size,
    SkipSegmentMarkerRatio range,
    double trackYCenter,
    double trackStrokeWidth,
  ) {
    // Commercials get an amber marker so ad breaks read differently from the
    // green intro/outro segments at a glance.
    final segmentColor =
        (range.isCommercial ? const Color(0xFFF59E0B) : const Color(0xFF22C55E))
            .withValues(alpha: 0.45);
    final startX = range.startRatio.clamp(0.0, 1.0) * size.width;
    final endX = range.endRatio.clamp(0.0, 1.0) * size.width;

    if (endX <= startX) return;

    final segmentPaint = Paint()
      ..color = segmentColor
      ..strokeWidth = trackStrokeWidth
      ..strokeCap = StrokeCap.butt
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(startX, trackYCenter),
      Offset(endX, trackYCenter),
      segmentPaint,
    );
  }

  void _drawSegmentMarkers(Canvas canvas, Size size, double trackYCenter) {
    final markerXList = <double>[];

    for (final range in segmentRangeRatios) {
      final startX = range.startRatio.clamp(0.0, 1.0) * size.width;
      final endX = range.endRatio.clamp(0.0, 1.0) * size.width;
      if (endX > startX) {
        markerXList.add(startX);
        markerXList.add(endX);
      }
    }

    for (final x in markerXList) {
      if (showDetails) {
        // Draw vertical line when expanded
        final linePaint = Paint()
          ..color = Colors.white
          ..strokeWidth = 2.0
          ..style = PaintingStyle.stroke;
        canvas.drawLine(
          Offset(x, 0),
          Offset(x, size.height),
          linePaint,
        );
      } else {
        // Draw small dot when collapsed
        final dotPaint = Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill;
        canvas.drawCircle(
          Offset(x, trackYCenter),
          1.0,
          dotPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ProgressBarPainter oldDelegate) {
    return progress != oldDelegate.progress ||
        buffered != oldDelegate.buffered ||
        !_listsEqual(segmentRangeRatios, oldDelegate.segmentRangeRatios) ||
        showDetails != oldDelegate.showDetails ||
        barHeight != oldDelegate.barHeight ||
        thumbRadius != oldDelegate.thumbRadius;
  }

  static bool _listsEqual(
    List<SkipSegmentMarkerRatio> current,
    List<SkipSegmentMarkerRatio> previous,
  ) {
    if (!identical(current, previous) && current.length != previous.length) {
      return false;
    }
    for (var i = 0; i < current.length; i++) {
      if (current[i] != previous[i]) return false;
    }
    return true;
  }
}

class _HoverTimestamp extends StatelessWidget {
  final double hoverProgress;
  final int totalDuration;

  const _HoverTimestamp({
    super.key,
    required this.hoverProgress,
    required this.totalDuration,
  });

  @override
  Widget build(BuildContext context) {
    final hoverTimeMillis =
        (hoverProgress.clamp(0.0, 1.0) * totalDuration).toInt();
    final timeText = formatDurationToDateTime(hoverTimeMillis);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: g2Decoration(
        color: Colors.black.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(4),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 2,
            offset: const Offset(1, 1),
          ),
        ],
      ),
      child: Text(
        timeText,
        maxLines: 1,
        softWrap: false,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
