import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/app.dart';

void main() {
  testWidgets('top edge follows initial route, navigation and theme', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/player/test',
      routes: [
        for (final path in ['/home', '/player/test', '/live/test'])
          GoRoute(path: path, builder: (_, _) => Text(path)),
      ],
    );
    addTearDown(router.dispose);
    final shades = <int>[];
    Widget app(bool dark) => FluentApp.router(
      routeInformationParser: router.routeInformationParser,
      routerDelegate: router.routerDelegate,
      routeInformationProvider: router.routeInformationProvider,
      builder: (_, child) => MacosTopEdgeAppearance(
        router: router,
        isDark: dark,
        applyShade: (shade) async => shades.add(shade),
        child: child!,
      ),
    );
    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('/player/test'), findsOneWidget);
    expect(shades, [0x20]);
    router.go('/home');
    await tester.pumpAndSettle();
    expect(shades.last, 0xF3);
    router.go('/live/test');
    await tester.pumpAndSettle();
    expect(shades.last, 0x20);
    router.go('/home');
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(true));
    await tester.pumpAndSettle();
    expect(shades.last, 0x20);
    expect(tester.takeException(), isNull);
  });

  test('coalesces identical modes and serializes rapid changes', () async {
    final started = <String>[];
    final first = Completer<void>();
    final sync = ShellAppearanceSynchronizer((mode) async {
      started.add(mode);
      if (mode == 'dark') await first.future;
    });
    final dark = sync.sync('dark');
    final duplicate = sync.sync('dark');
    final light = sync.sync('light');
    final system = sync.sync('system');
    await Future<void>.delayed(Duration.zero);
    expect(started, ['dark']);
    first.complete();
    await Future.wait([dark, duplicate, light, system]);
    expect(started, ['dark', 'light', 'system']);
    await sync.sync('system');
    expect(started, ['dark', 'light', 'system']);
  });

  test('failed update can be retried', () async {
    var count = 0;
    final sync = ShellAppearanceSynchronizer((_) async {
      if (++count == 1) throw StateError('not ready');
    });
    await sync.sync('dark');
    await sync.sync('dark');
    expect(count, 2);
  });
}
