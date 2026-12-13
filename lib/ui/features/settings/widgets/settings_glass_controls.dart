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

/// Places a glass reset action beside the first section's heading.
class SettingsRestoreSection extends StatelessWidget {
  /// A null callback disables the action without moving the heading.
  const SettingsRestoreSection({
    super.key,
    required this.buttonKey,
    required this.label,
    required this.onPressed,
    required this.child,
  });

  /// Half of the Fluent button padding and stroke above the title line.
  static const double restoreInset = 6.5;

  /// Identifies the reset action independently of the section.
  final Key buttonKey;

  /// Localized action label.
  final String label;

  /// Restores defaults for the entire page.
  final VoidCallback? onPressed;

  /// The first section, including its title.
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Padding(
        padding: const EdgeInsets.only(top: restoreInset),
        child: child,
      ),
      PositionedDirectional(
        top: 0,
        end: 0,
        child: SettingsGlassTheme(
          child: GlassButton.custom(
            key: buttonKey,
            enabled: onPressed != null,
            onTap: () => onPressed?.call(),
            useOwnLayer: true,
            quality: GlassQuality.standard,
            shape: const LiquidRoundedSuperellipse(borderRadius: 5),
            child: Padding(
              padding: kDefaultButtonPadding.add(const EdgeInsets.all(1)),
              child: Text(
                label,
                style: FluentTheme.of(context).typography.body,
              ),
            ),
          ),
        ),
      ),
    ],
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
