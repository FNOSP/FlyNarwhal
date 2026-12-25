import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/models/home_models.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/home/widgets/recently_watched.dart';
import 'package:fly_narwhal/ui/features/movie_detail/detail_components.dart';
import 'package:fly_narwhal/ui/navigation/poster_transition.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'continue watching returns to the first cover after horizontal scrolling',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final items = ValueNotifier(
        List.generate(
          12,
          (i) =>
              PlayDetailResponse(guid: '$i', title: 'Movie $i', type: 'Movie'),
        ),
      );
      addTearDown(items.dispose);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, state) => Align(
              alignment: Alignment.topLeft,
              child: ValueListenableBuilder(
                valueListenable: items,
                builder: (_, list, _) =>
                    RecentlyWatched(title: 'Continue', items: list),
              ),
            ),
          ),
          GoRoute(
            path: '/player/:guid',
            pageBuilder: (_, state) => playerPage(
              key: state.pageKey,
              origin: state.extra as PosterOrigin?,
              child: const SizedBox(key: ValueKey('video')),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: FluentApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.descendant(
        of: find.byType(RecentlyWatched),
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(row).position;
      final firstKey = tester
          .widget<RecentlyWatchedItem>(find.byType(RecentlyWatchedItem).first)
          .firstCover;
      final target = tester.getRect(find.byKey(firstKey));
      position.jumpTo(1000);
      await tester.pumpAndSettle();
      expect(find.byKey(firstKey), findsNothing);
      final play = find.byKey(const ValueKey('recently-watched-play-6'));
      final launchX = tester.getCenter(play).dx;
      await tester.tap(play);
      await tester.pump();
      await tester.pump();
      final clip = find
          .ancestor(
            of: find.byKey(const ValueKey('video')),
            matching: find.byType(ClipRSuperellipse),
          )
          .first;
      expect(tester.getRect(clip).center.dx, closeTo(launchX, 1));
      await tester.pumpAndSettle();
      router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(position.pixels, position.minScrollExtent);
      expect(
        tester
            .widget<RecentlyWatchedItem>(find.byType(RecentlyWatchedItem).first)
            .item
            .guid,
        '6',
      );
      await tester.pump(const Duration(milliseconds: 424));
      expect(tester.getRect(clip).left, closeTo(target.left, 1));
      expect(tester.getRect(clip).top, closeTo(target.top, 1));
      await tester.pumpAndSettle();
      items.value = [
        PlayDetailResponse(guid: '7', title: 'Movie 7', type: 'Movie'),
      ];
      await tester.pumpAndSettle();
      expect(find.text('Movie 6'), findsNothing);
      expect(find.text('Movie 7'), findsOneWidget);
    },
  );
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
            matching: find.byType(ClipRSuperellipse),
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

  testWidgets(
    'animateExit false expands from the cover but dismisses instantly',
    (tester) async {
      final cover = GlobalKey();
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Stack(
              children: [
                Positioned(
                  left: 40,
                  top: 60,
                  width: 120,
                  height: 180,
                  child: SizedBox(key: cover),
                ),
              ],
            ),
          ),
          GoRoute(
            path: '/player/:guid',
            pageBuilder: (context, state) => playerPage(
              key: state.pageKey,
              origin: state.extra as PosterOrigin?,
              animateExit: false,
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
            matching: find.byType(ClipRSuperellipse),
          )
          .first;
      expect(tester.getRect(clip), tester.getRect(find.byKey(cover)));
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.getSize(clip).width, inExclusiveRange(460, 800));
      router.pop();
      await tester.pump();
      expect(find.byKey(const ValueKey('video')), findsNothing);
      expect(find.byKey(cover), findsOneWidget);
    },
  );

  testWidgets('detail play button expands and collapses the player', (
    tester,
  ) async {
    PosterOrigin? captured;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Stack(
            children: [
              Positioned(
                left: 40,
                top: 60,
                child: DetailPlayButton(
                  text: 'Play',
                  onPressed: (origin) {
                    captured = origin;
                    context.push('/player/1', extra: origin);
                  },
                ),
              ),
            ],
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
    final buttonRect = tester.getRect(find.byType(DetailPlayButton));
    await tester.tap(find.byType(DetailPlayButton));
    await tester.pump();
    await tester.pump();
    expect(captured, isNotNull);
    final clip = find
        .ancestor(
          of: find.byKey(const ValueKey('video')),
          matching: find.byType(ClipRSuperellipse),
        )
        .first;
    expect(tester.getRect(clip), buttonRect);
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.getSize(clip).width, greaterThan(buttonRect.width));
    await tester.pumpAndSettle();
    expect(tester.getSize(clip), const Size(800, 600));
    router.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 424));
    expect(tester.getRect(clip).left, closeTo(buttonRect.left, 2));
    expect(tester.getRect(clip).top, closeTo(buttonRect.top, 2));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video')), findsNothing);
  });

  testWidgets('entry morph follows source that moves while transitioning', (
    tester,
  ) async {
    final key = GlobalKey();
    final left = ValueNotifier(40.0);
    addTearDown(left.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => ValueListenableBuilder<double>(
            valueListenable: left,
            builder: (_, x, child) => Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: EdgeInsets.only(left: x, top: 60),
                child: SizedBox(key: key, width: 120, height: 56),
              ),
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
    final origin = PosterOrigin.captureControl(key);
    expect(origin, isNotNull);
    router.push('/player/1', extra: origin);
    await tester.pump();
    await tester.pump();
    final clip = find
        .ancestor(
          of: find.byKey(const ValueKey('video')),
          matching: find.byType(ClipRSuperellipse),
        )
        .first;
    expect(tester.getRect(clip).left, closeTo(40, 1));
    left.value = 200;
    // The bounds read during build reflect the previous frame's layout, so
    // the relocated source is picked up on the following tick.
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getRect(clip).left, greaterThan(120));
    await tester.pumpAndSettle();
    expect(tester.getSize(clip), const Size(800, 600));
  });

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
