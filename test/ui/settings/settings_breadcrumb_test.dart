import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/features/settings/settings_subpage.dart';
import 'package:fly_narwhal/ui/settings/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('breadcrumb ancestors navigate and current page is plain text', (
    tester,
  ) async {
    final page = SettingsPage.cron;
    final router = GoRouter(
      initialLocation: page.path,
      routes: [
        GoRoute(
          path: page.path,
          builder: (_, _) =>
              ScaffoldPage(content: SettingsBreadcrumb(page: page)),
        ),
        GoRoute(
          path: page.parentPath,
          builder: (_, _) => const ScaffoldPage(content: Text('parent route')),
        ),
        GoRoute(
          path: page.section.path,
          builder: (_, _) =>
              const ScaffoldPage(content: Text('category route')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      FluentApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HyperlinkButton), findsNWidgets(3));
    expect(find.byIcon(FluentIcons.chevron_right), findsNWidgets(3));
    await tester.tap(find.byKey(const ValueKey('settings-breadcrumb-2')));
    await tester.pumpAndSettle();
    expect(find.text('parent route'), findsOneWidget);
    router.go(page.path);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-breadcrumb-1')));
    await tester.pumpAndSettle();
    expect(find.text('category route'), findsOneWidget);
  });
}
