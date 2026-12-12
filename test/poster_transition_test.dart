import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/navigation/poster_transition.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets(
    'player expands from the cover and returns to its updated bounds',
    (tester) async {
      final cover = GlobalKey();
      final left = ValueNotifier(40.0);
      addTearDown(left.dispose);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => ValueListenableBuilder<double>(
              valueListenable: left,
              builder: (_, x, child) => Stack(
                children: [
                  Positioned(
                    left: x,
                    top: 60,
                    width: 120,
                    height: 180,
                    child: SizedBox(key: cover),
                  ),
                ],
              ),
            ),
          ),
          GoRoute(
            path: '/player/:guid',
            pageBuilder: (context, state) => playerPage(
              key: state.pageKey,
              origin: state.extra as PosterOrigin?,
              child: const SizedBox(key: ValueKey('video')),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(FluentApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      final origin = PosterOrigin.capture(cover, null, 14);
      expect(origin, isNotNull);
      router.push('/player/1', extra: origin);
      await tester.pump();
      await tester.pump();
      final clip = find
          .ancestor(
            of: find.byKey(const ValueKey('video')),
            matching: find.byType(ClipRRect),
          )
          .first;
      expect(tester.getRect(clip), tester.getRect(find.byKey(cover)));
      await tester.pump(const Duration(milliseconds: 150));
      final expandedWidth = tester.getSize(clip).width;
      expect(expandedWidth, inExclusiveRange(460, 800));
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.getSize(clip).width, inExclusiveRange(expandedWidth, 800));
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.getSize(clip), const Size(800, 600));
      left.value = 200;
      router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      final shrinkingWidth = tester.getSize(clip).width;
      expect(shrinkingWidth, inExclusiveRange(120, 460));
      await tester.pump(const Duration(milliseconds: 150));
      final settlingWidth = tester.getSize(clip).width;
      expect(settlingWidth, inExclusiveRange(120, shrinkingWidth));
      expect(settlingWidth - 120, lessThan(shrinkingWidth - settlingWidth));
      await tester.pump(const Duration(milliseconds: 140));
      expect(tester.getRect(clip).left, closeTo(200, 2));
      await tester.pump(const Duration(milliseconds: 26));
      await tester.pump();
      expect(find.byKey(cover), findsOneWidget);
      expect(find.byKey(const ValueKey('video')), findsNothing);
    },
  );

  testWidgets('reduced motion skips cover animation', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: SizedBox(key: key),
      ),
    );
    expect(PosterOrigin.capture(key, null, 14), isNull);
    expect(
      playerPage(key: const ValueKey('route'), child: const SizedBox()),
      isA<NoTransitionPage<void>>(),
    );
  });
}
