import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'settings_glass_controls.dart';

// Windows keeps the lighter standard glass tier on the settings page;
// every other platform keeps the premium tier unchanged.
bool get _isWindows =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

/// A glass segmented control for an ordered set of localized setting values.
class SegmentedSlider<T> extends StatefulWidget {
  /// Creates a control with two to six segments.
  const SegmentedSlider({
    super.key,
    required this.values,
    required this.selected,
    required this.labelBuilder,
    required this.onChanged,
  });

  /// Values in display order.
  final List<T> values;

  /// Current value; an unrecognized value displays the first segment.
  final T selected;

  /// Builds the visible label for a segment.
  final String Function(T value) labelBuilder;

  /// Receives a different value, or null to disable selection.
  final ValueChanged<T>? onChanged;

  @override
  State<SegmentedSlider<T>> createState() => _SegmentedSliderState<T>();
}

class _SegmentedSliderState<T> extends State<SegmentedSlider<T>> {
  ScrollPosition? _position;
  Key _controlKey = UniqueKey();
  bool _checkPending = false;
  bool _trackpadPanZoomActive = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (_position != null && position != _position) _watchScroll(position);
  }

  @override
  void didUpdateWidget(SegmentedSlider<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      _watchScroll(Scrollable.maybeOf(context)?.position);
      _scheduleCheck();
    }
  }

  void _watchScroll(ScrollPosition? position) {
    _position?.removeListener(_scheduleCheck);
    _position = position;
    position?.addListener(_scheduleCheck);
  }

  void _scheduleCheck() {
    if (_checkPending || _position == null) return;
    _checkPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPending = false;
      if (!mounted || _position == null) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) return;
      final bounds = MatrixUtils.transformRect(
        box.getTransformTo(viewport),
        Offset.zero & box.size,
      );
      if (viewport.paintBounds.overlaps(bounds)) return;

      // The settings list keeps the whole section mounted. Discard the glass
      // control's transient spring state only once it is fully out of view.
      _watchScroll(null);
      setState(() => _controlKey = UniqueKey());
    });
  }

  /// liquid_glass_widgets only clears its pressed state from `onDragCancel`
  /// when the horizontal drag was accepted. A trackpad two-finger pan-zoom
  /// that the enclosing scrollable claims cancels the drag while it is still
  /// pending, leaving the glass lens lifted indefinitely. Recreating the
  /// control once the gesture ends drops that stale pressed state.
  void _resetAfterTrackpadGesture() {
    _trackpadPanZoomActive = false;
    if (!mounted) return;
    setState(() => _controlKey = UniqueKey());
  }

  @override
  void dispose() {
    _watchScroll(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SegmentedSlider(:values, :selected, :labelBuilder, :onChanged) =
        widget;
    final theme = FluentTheme.of(context);
    final labelStyle =
        theme.typography.body ?? DefaultTextStyle.of(context).style;
    final selectedStyle = labelStyle.copyWith(fontWeight: FontWeight.w600);
    final scaler = MediaQuery.textScalerOf(context);
    final segments = [
      for (final value in values)
        GlassSegment(id: value, label: labelBuilder(value)),
    ];
    final selectedIndex = math.max(0, values.indexOf(selected));
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
    );
    // Reserve the same width for each label in either selection state.
    var widestLabel = 0.0;
    for (final segment in segments) {
      painter.text = TextSpan(text: segment.label, style: selectedStyle);
      painter.layout();
      widestLabel = math.max(widestLabel, painter.width);
    }
    painter.dispose();

    final segmentWidth = (widestLabel.ceilToDouble() + 20).clamp(44.0, 120.0);
    return SettingsGlassTheme(
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerPanZoomStart: (_) => _trackpadPanZoomActive = true,
        onPointerPanZoomEnd: (_) {
          if (_trackpadPanZoomActive) _resetAfterTrackpadGesture();
        },
        child: SizedBox(
          width: segmentWidth * segments.length + 4,
          child: GlassSegmentedControl(
            key: _controlKey,
            segments: segments,
            selectedIndex: selectedIndex,
            enabled: onChanged != null,
            onSegmentSelected: (index) {
              if (index != selectedIndex) onChanged?.call(values[index]);
            },
            height: math.max(28, scaler.scale(labelStyle.fontSize ?? 14) + 12),
            selectedTextStyle: selectedStyle,
            unselectedTextStyle: labelStyle,
            useOwnLayer: true,
            quality: _isWindows ? GlassQuality.standard : GlassQuality.premium,
            indicatorPinchStrength: 0.72,
            indicatorSettings: const LiquidGlassSettings(
              blur: 0,
              refractiveIndex: 1.32,
              lightIntensity: 2.0,
              ambientRim: 0.13,
            ),
          ),
        ),
      ),
    );
  }
}
