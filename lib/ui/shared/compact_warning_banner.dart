import 'package:fluent_ui/fluent_ui.dart';

/// A compact, single-line warning strip.
///
/// Paints a full-width caution background with a warning icon, a bold [title],
/// a [message] and an optional [action], laid out as one horizontally centred
/// group. Meant for persistent notices that must stay visible without the
/// height of a regular [InfoBar], whose minimum height is 48.
///
/// Callers control the outer footprint: in the settings page the strip spans
/// the whole page width, while the home page insets it with its own padding.
class CompactWarningBanner extends StatelessWidget {
  const CompactWarningBanner({
    super.key,
    required this.title,
    required this.message,
    this.action,
  });

  /// Bold lead-in text.
  final String title;

  /// The explanatory text that follows [title].
  final String message;

  /// Optional trailing widget, e.g. a compact [HyperlinkButton].
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return ColoredBox(
      color: theme.resources.systemFillColorCautionBackground,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                FluentIcons.critical_error_solid,
                size: 16,
                color: theme.resources.systemFillColorCaution,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    Text(title, style: theme.typography.bodyStrong),
                    Text(message, style: theme.typography.body),
                    if (action != null) action!,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
