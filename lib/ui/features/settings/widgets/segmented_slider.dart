import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'settings_glass_controls.dart';

/// A glass segmented control for an ordered set of localized setting values.
class SegmentedSlider<T> extends StatelessWidget {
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
  Widget build(BuildContext context) {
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
      child: SizedBox(
        width: segmentWidth * segments.length + 4,
        child: GlassSegmentedControl(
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
          quality: GlassQuality.standard,
        ),
      ),
    );
  }
}
