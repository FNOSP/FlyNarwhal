import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/data/storage/preferences_manager.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/features/layout/main_layout.dart';
import 'package:fly_narwhal/ui/features/layout/shell_sidebar.dart';
import 'package:fly_narwhal/ui/settings/settings_page.dart';
import 'package:fly_narwhal/ui/settings/settings_section.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'returning from settings preserves the detail page sidebar selection',
    () {
      for (final (origin, expected) in [
        ('/library/movies', 'media-movies'),
        ('/favorites', 'nav-favorites'),
        ('/home', 'nav-home'),
        ('/category/tv', 'category-tv'),
      ]) {
        String? selected;
        for (final path in [
          origin,
          '/movie/42',
          '/settings',
          '/settings/account',
          '/movie/42',
        ]) {
          selected = MainLayout.resolveMainNavigationKey(path, selected);
          expect(selected, expected, reason: '$origin: $path');
        }
        expect(
          MainLayout.resolveMainNavigationKey('/library/other', selected),
          'media-other',
        );
      }
    },
  );

  test('settings paths preserve legacy deep links and parent hierarchy', () {
    expect(
      SettingsSection.fromUri(Uri.parse('/settings?section=server')),
      SettingsSection.server,
    );
    expect(
      SettingsSection.fromUri(Uri.parse(SettingsPage.cron.path)),
      SettingsSection.server,
    );
    expect(SettingsPage.cron.parentPath, SettingsPage.thumbnailScan.path);
    expect(
      SettingsPage.values.map((page) => page.path).toSet(),
      hasLength(SettingsPage.values.length),
    );
    expect(SettingsSection.playback.path, '/settings/playback');
    expect(
      SettingsSection.fromUri(Uri.parse('/settings/playback')),
      SettingsSection.playback,
    );
    expect(
      SettingsSection.fromUri(Uri.parse('/settings?section=playback')),
      SettingsSection.playback,
    );
    expect(
      SettingsPage.values.any(
        (page) => page.path == '/settings/general/playback',
      ),
      isFalse,
    );
    expect(
      SettingsSection.fromUri(Uri.parse('/settings/unknown')),
      SettingsSection.account,
    );
    expect(SettingsSection.fromUri(Uri.parse('/home')), isNull);
  });

  testWidgets('sidebar items use hand cursor without changing resize cursor', (
    tester,
  ) async {
    await tester.pumpWidget(_host(collapsed: false, onSettings: () {}));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    for (final target in [
      find.byKey(const ValueKey('nav-home')),
      find.text('Library 1'),
      find.byKey(const ValueKey('nav-settings')),
    ]) {
      await mouse.moveTo(tester.getCenter(target));
      await tester.pump();
      expect(
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.click,
      );
    }
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('sidebar-resize-handle'))),
    );
    await tester.pump();
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.resizeLeftRight,
    );
  });

  testWidgets('expanded shell keeps footer outside the library scroll', (
    tester,
  ) async {
    var settingsOpened = false;
    await tester.pumpWidget(
      _host(collapsed: false, onSettings: () => settingsOpened = true),
    );
    expect(tester.getSize(find.byType(ShellSidebar)).width, 272);
    final footer = find.byKey(const ValueKey('nav-settings'));
    final position = tester.getTopLeft(footer);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(footer), position);
    await tester.tap(footer);
    await tester.pump(const Duration(milliseconds: 150));
    expect(settingsOpened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sidebar expands without overflowing intermediate frames', (
    tester,
  ) async {
    await tester.pumpWidget(_host(collapsed: true, onSettings: () {}));
    await tester.pumpWidget(_host(collapsed: false, onSettings: () {}));
    for (var frame = 0; frame < 14; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull);
    }
    expect(tester.getSize(find.byType(ShellSidebar)).width, 272);
  });

  testWidgets('expanded width can be dragged and survives collapse', (
    tester,
  ) async {
    await tester.pumpWidget(_host(collapsed: false, onSettings: () {}));
    final handle = find.byKey(const ValueKey('sidebar-resize-handle'));
    final sidebar = find.byType(ShellSidebar);
    await tester.drag(handle, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(sidebar).width, 332);
    await tester.pumpWidget(_host(collapsed: true, onSettings: () {}));
    await tester.pumpAndSettle();
    expect(handle, findsNothing);
    expect(tester.getSize(sidebar).width, 78);
    await tester.pumpWidget(_host(collapsed: false, onSettings: () {}));
    await tester.pumpAndSettle();
    expect(tester.getSize(sidebar).width, 332);
    await tester.drag(handle, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(sidebar).width, 180);
  });

  testWidgets('drag saves and restores each account width on switch', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'alice::sidebar_width': 300.0,
      'bob::sidebar_width': 220.0,
    });
    final preferences = PreferencesManager(
      await SharedPreferences.getInstance(),
    );
    Future<void>? saving;

    Widget accountSidebar(String guid) => _host(
      collapsed: false,
      onSettings: () {},
      sidebarKey: ValueKey(guid),
      initialWidth: preferences.getSidebarWidth(userGuid: guid),
      onWidthChanged: (width) {
        saving = preferences.saveSidebarWidth(width, userGuid: guid);
      },
    );

    await tester.pumpWidget(accountSidebar('alice'));
    expect(tester.getSize(find.byType(ShellSidebar)).width, 300);
    await tester.drag(
      find.byKey(const ValueKey('sidebar-resize-handle')),
      const Offset(35, 0),
    );
    await tester.pumpAndSettle();
    await saving;
    expect(preferences.getSidebarWidth(userGuid: 'alice'), 335);

    await tester.pumpWidget(accountSidebar('bob'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ShellSidebar)).width, 220);
    await tester.drag(
      find.byKey(const ValueKey('sidebar-resize-handle')),
      const Offset(30, 0),
    );
    await tester.pumpAndSettle();
    await saving;
    expect(preferences.getSidebarWidth(userGuid: 'bob'), 250);

    await tester.pumpWidget(accountSidebar('alice'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ShellSidebar)).width, 335);
    expect(preferences.getSidebarWidth(userGuid: 'bob'), 250);
  });

  testWidgets('restored width respects window and absolute bounds', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      _host(collapsed: false, onSettings: () {}, initialWidth: 900),
    );
    expect(tester.getSize(find.byType(ShellSidebar)).width, 280);
    await tester.drag(
      find.byKey(const ValueKey('sidebar-resize-handle')),
      const Offset(200, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ShellSidebar)).width, 280);
  });

  testWidgets('compact shell opens a library flyout that Escape closes', (
    tester,
  ) async {
    await tester.pumpWidget(_host(collapsed: true, onSettings: () {}));
    expect(tester.getSize(find.byType(ShellSidebar)).width, 78);
    expect(find.text('Library 1'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('sidebar-group-0')));
    await tester.pumpAndSettle();
    expect(find.text('Libraries'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('sidebar-group-1')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.text('Categories'), findsOneWidget);
    expect(find.text('Libraries'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Categories'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Widget _host({
  required bool collapsed,
  Key? sidebarKey,
  double initialWidth = 272,
  ValueChanged<double>? onWidthChanged,
  required VoidCallback onSettings,
}) => FluentApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: ScaffoldPage(
    content: Align(
      alignment: Alignment.centerLeft,
      child: ShellSidebar(
        key: sidebarKey,
        initialWidth: initialWidth,
        onWidthChanged: onWidthChanged,
        collapsed: collapsed,
        selectedKey: 'nav-home',
        primary: [
          PaneItem(
            key: const ValueKey('nav-home'),
            icon: const Icon(FluentIcons.home),
            title: const Text('Home'),
            body: const SizedBox(),
            onTap: () {},
          ),
        ],
        groups: [
          PaneItemExpander(
            icon: const Icon(FluentIcons.folder),
            title: const Text('Libraries'),
            body: const SizedBox(),
            items: [
              for (var index = 0; index < 25; index++)
                PaneItem(
                  icon: const Icon(FluentIcons.folder),
                  title: Text('Library $index'),
                  trailing: const Text('123456'),
                  body: const SizedBox(),
                  onTap: () {},
                ),
            ],
          ),
          PaneItemExpander(
            icon: const Icon(FluentIcons.video),
            title: const Text('Categories'),
            body: const SizedBox(),
            items: [
              PaneItem(
                title: const Text('Films'),
                body: const SizedBox(),
                onTap: () {},
              ),
            ],
          ),
        ],
        footer: PaneItem(
          key: const ValueKey('nav-settings'),
          icon: const Icon(FluentIcons.settings),
          title: const Text('Settings'),
          body: const SizedBox(),
          onTap: onSettings,
        ),
      ),
    ),
  ),
);
