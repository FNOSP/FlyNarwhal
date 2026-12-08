import 'package:fluent_ui/fluent_ui.dart';

class SettingsFormSection extends StatelessWidget {
  const SettingsFormSection({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?) ...[
            Text(title, style: FluentTheme.of(context).typography.bodyStrong),
            const SizedBox(height: 8),
          ],
          Card(
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, child) in children.indexed) ...[
                  if (index > 0) const Divider(),
                  child,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsFormActions extends StatelessWidget {
  const SettingsFormActions({super.key, this.leading, required this.primary});

  final Widget? leading;
  final Widget primary;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerEnd,
    child: Wrap(spacing: 8, runSpacing: 8, children: [?leading, primary]),
  );
}
