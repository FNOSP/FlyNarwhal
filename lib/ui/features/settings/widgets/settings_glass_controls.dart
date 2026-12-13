import 'package:fluent_ui/fluent_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Keeps Liquid Glass controls in sync with the app's Fluent appearance.
class SettingsGlassTheme extends StatelessWidget {
  /// Applies the settings glass theme to [child].
  const SettingsGlassTheme({super.key, required this.child});

  /// The glass control to theme.
  final Widget child;

  @override
  Widget build(BuildContext context) => GlassTheme(
    data: GlassThemeData.ios26(brightness: FluentTheme.of(context).brightness),
    child: child,
  );
}

/// A glass switch that can retain the settings row's visible status label.
class SettingsGlassSwitch extends StatelessWidget {
  /// Creates a controlled switch. A null [onChanged] disables it.
  const SettingsGlassSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.content,
    this.semanticLabel,
  });

  /// Whether the switch is on.
  final bool value;

  /// Receives the next value, or null when changes are not available.
  final ValueChanged<bool>? onChanged;

  /// Optional visible label or status, displayed after the switch.
  final Widget? content;

  /// Accessibility name for the setting controlled by the switch.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final toggle = GlassSwitch(
      value: value,
      onChanged: onChanged,
      activeColor: theme.accentColor,
      semanticLabel: semanticLabel,
      useOwnLayer: true,
      quality: GlassQuality.standard,
      enableHaptics: false,
      width: 52,
    );
    final label = content;
    return SettingsGlassTheme(
      child: label == null
          ? toggle
          : MergeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  toggle,
                  const SizedBox(width: 8),
                  MouseRegion(
                    cursor: onChanged == null
                        ? MouseCursor.defer
                        : SystemMouseCursors.click,
                    child: GestureDetector(
                      excludeFromSemantics: true,
                      onTap: onChanged == null
                          ? null
                          : () => onChanged?.call(!value),
                      child: label,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
