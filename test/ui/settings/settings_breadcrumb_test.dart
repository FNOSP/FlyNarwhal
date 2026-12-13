import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:fly_narwhal/ui/features/layout/shell_sidebar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/features/settings/settings_subpage.dart';
import 'package:fly_narwhal/ui/settings/settings_page.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/cron/cron_generator_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    final mouseTracker = RendererBinding.instance.mouseTracker;
    for (var index = 0; index < 3; index++) {
      final link = find.byKey(ValueKey('settings-breadcrumb-$index'));
      await mouse.moveTo(tester.getCenter(link));
      expect(mouseTracker.debugDeviceActiveCursor(1), SystemMouseCursors.click);
    }
    final currentPage = find.text(
      page.label(
        AppLocalizations.of(tester.element(find.byType(SettingsBreadcrumb))),
      ),
    );
    await mouse.moveTo(tester.getCenter(currentPage));
    expect(mouseTracker.debugDeviceActiveCursor(1), SystemMouseCursors.basic);
    await mouse.removePointer();
    await tester.tap(find.byKey(const ValueKey('settings-breadcrumb-2')));
    await tester.pumpAndSettle();
    expect(find.text('parent route'), findsOneWidget);
    router.go(page.path);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-breadcrumb-1')));
    await tester.pumpAndSettle();
    expect(find.text('category route'), findsOneWidget);
  });
  testWidgets('inline Cron keeps rules and conditional parameters apart', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: FluentApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ScaffoldPage(
            content: SingleChildScrollView(
              child: CronGeneratorDialog(
                inline: true,
                initialExpression: '* 0 3 * * ?',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final options = find.byKey(const ValueKey('settings-cron-options'));
    final gap = find.byKey(const ValueKey('settings-cron-rule-gap'));
    expect(options, findsOneWidget);
    expect(gap, findsNothing);
    await tester.tap(find.byKey(const ValueKey('cron-radio-range')));
    await tester.pumpAndSettle();
    expect(tester.getSize(gap).height, 12);
    expect(tester.getTopLeft(gap).dy, tester.getBottomLeft(options).dy);
  });
  testWidgets('settings sidebar groups preserve navigation in both widths', (
    tester,
  ) async {
    var activated = false;
    Widget app(bool collapsed) => FluentApp(
      home: ScaffoldPage(
        content: Align(
          alignment: Alignment.centerLeft,
          child: ShellSidebar(
            collapsed: collapsed,
            selectedKey: 'settings-server',
            primary: [
              PaneItem(
                key: const ValueKey('settings-server'),
                icon: const Icon(FluentIcons.server),
                title: const Text('Server'),
                body: const SizedBox.shrink(),
                onTap: () => activated = true,
              ),
            ],
            groups: const [],
            footer: null,
            settingsHeadings: const {'settings-server': 'Services & Security'},
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(false));
    expect(
      find.byKey(const ValueKey('settings-server-group-heading')),
      findsOneWidget,
    );
    await tester.pumpWidget(app(true));
    await tester.pumpAndSettle();
    expect(find.text('Services & Security'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('settings-server')));
    expect(activated, isTrue);
    await tester.pump(const Duration(milliseconds: 150));
  });
}
