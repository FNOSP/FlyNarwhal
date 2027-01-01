import 'package:fluent_ui/fluent_ui.dart';
import 'package:material_ui/material_ui.dart' as material;
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/features/update/update_markdown_view.dart';

void main() {
  testWidgets('markdown headings use Fluent body text color in dark theme', (
    tester,
  ) async {
    final fluentTheme = FluentThemeData.dark();
    await tester.pumpWidget(
      FluentApp(
        theme: fluentTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        // Simulate a Material theme whose heading styles default to dark ink.
        builder: (context, child) => material.Theme(
          data: material.ThemeData.light(),
          child: child!,
        ),
        home: ScaffoldPage(
          content: UpdateMarkdownView(
            markdown: '## Added\n\n- item\n\n### Changed\n\n- other',
            releaseUrl: Uri.parse('https://example.com/release'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final expectedColor = fluentTheme.typography.body?.color ??
        fluentTheme.resources.textFillColorPrimary;
    var matched = 0;
    for (final editable in tester.widgetList<EditableText>(
      find.byType(EditableText),
    )) {
      final text = editable.controller.text.trim();
      if (text != 'Added' && text != 'Changed') continue;
      expect(editable.style.color, expectedColor);
      expect(editable.style.fontWeight, FontWeight.w600);
      matched++;
    }
    expect(matched, 2);
  });
}
