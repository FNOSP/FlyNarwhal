import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';

import '../../tooling/driver_test_mode.dart';
import 'poster_transition.dart';
import '../features/home/home_screen.dart';
import '../features/home/home_view_model.dart';
import '../features/layout/main_layout.dart';
import '../features/login/login_screen.dart';
import '../features/media_library/media_library_screen.dart';
import '../features/folder/folder_screen.dart';
import '../features/favorites/favorites_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/settings/settings_subpage.dart';
import '../settings/settings_page.dart';
import '../settings/settings_section.dart';
import '../features/movie_detail/movie_detail_screen.dart';
import '../features/tv_detail/tv_detail_screen.dart';
import '../features/tv_detail/tv_season_detail_screen.dart';
import '../features/person_detail/person_detail_screen.dart';
import '../features/player/player_screen.dart';
import '../features/player/live_player_screen.dart';
import '../../core/utils/log/app_talker.dart';
import '../../providers/providers.dart';
import '../../services/watch_time_tracker.dart';
import '../shared/support_author_dialog.dart';

// Driver-only: opens a specific route on launch (e.g. /player/<guid>) so
// automated verification can bypass hover/tap navigation on static screens.
// Ignored in production builds.
const String _driverInitialRoute = String.fromEnvironment(
  'DRIVER_INITIAL_ROUTE',
);

/// Re-fetches the home "recently watched" list whenever the fullscreen player
/// route is exited, so the home page shows the updated playback progress.
///
/// The player/live routes are declared OUTSIDE the [ShellRoute] (so they can
/// render fullscreen without the app chrome) while /home lives inside it. With
/// that nesting, a [RouteAware] on the home page never receives `didPopNext`
/// when the player pops — the popped route's `previousRoute` is the shell
/// wrapper route, not /home (verified via a debug [NavigatorObserver]).
/// Observing the root [Navigator] directly catches every player exit
/// regardless of the shell nesting.
class _PlayerExitPlayListRefreshObserver extends NavigatorObserver {
  _PlayerExitPlayListRefreshObserver(this._ref);

  final Ref _ref;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _maybeRefresh(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _maybeRefresh(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) {
      _maybeRefresh(oldRoute);
    }
  }

  void _maybeRefresh(Route<dynamic> route) {
    final name = route.settings.name ?? '';
    if (name != '/player/:guid' && name != '/live/:guid') return;
    _ref.read(playListNotifierProvider.notifier).refresh();
  }
}

/// Key of the root [Navigator], so code outside the widget tree (navigator
/// observers, timers) can present dialogs above every route, including the
/// fullscreen player routes that live outside the ShellRoute.
final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Shows the "支持作者" dialog two seconds after a player exit once the user's
/// accumulated watch time reaches three hours. Afterwards the dialog re-shows
/// per additional watch time since the previous prompt: every 20 hours if the
/// user's last response was "我已赞赏", otherwise (稍后再说 / open repo /
/// dismissed) every 10 hours.
///
/// Public so widget tests can drive the observer against a test navigator.
class SupportAuthorPromptObserver extends NavigatorObserver {
  SupportAuthorPromptObserver(this._ref);

  static const _promptDelay = Duration(seconds: 2);

  final Ref _ref;
  Timer? _pendingPrompt;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _maybePrompt(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _maybePrompt(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) {
      _maybePrompt(oldRoute);
    }
  }

  void _maybePrompt(Route<dynamic> route) {
    final name = route.settings.name ?? '';
    if (name != '/player/:guid' && name != '/live/:guid') return;

    // Flush the in-flight session first so the last playing stretch counts
    // toward the threshold.
    final tracker = _ref.read(watchTimeTrackerProvider);
    tracker.stopSession();

    final prefs = _ref.read(preferencesManagerProvider);
    final userGuid = _ref.read(currentUserGuidProvider);
    final totalSeconds = tracker.totalSeconds(userGuid: userGuid);
    final donated = prefs.isDonationSupportDonated(userGuid: userGuid);
    final prompted = prefs.isDonationSupportPrompted(userGuid: userGuid);
    // First prompt at the 3h threshold; afterwards the watch time accrued
    // since the previous prompt must reach the interval matching the user's
    // last response: 20h after "我已赞赏", 10h otherwise.
    final repromptInterval = donated
        ? WatchTimeTracker.donatedRepromptInterval
        : WatchTimeTracker.laterRepromptInterval;
    final sinceLastPrompt =
        totalSeconds -
        prefs.getDonationSupportLastPromptSeconds(userGuid: userGuid);
    final due = prompted
        ? sinceLastPrompt >= repromptInterval.inSeconds
        : totalSeconds >= WatchTimeTracker.supportAuthorThreshold.inSeconds;
    AppTalker.info(
      'SupportAuthor',
      'playerExit userGuid=$userGuid total=${totalSeconds}s '
          'threshold=${WatchTimeTracker.supportAuthorThreshold.inSeconds}s '
          'donated=$donated prompted=$prompted '
          'sinceLastPrompt=${sinceLastPrompt}s '
          'interval=${repromptInterval.inSeconds}s due=$due',
    );
    if (!due) return;

    // Mark before scheduling so a crash in the gap doesn't re-prompt. The
    // baseline advances to the current total, so two prompts are always at
    // least one full interval of watch time apart.
    unawaited(prefs.markDonationSupportPrompted(userGuid: userGuid));
    unawaited(
      prefs.setDonationSupportLastPromptSeconds(
        totalSeconds,
        userGuid: userGuid,
      ),
    );
    _pendingPrompt?.cancel();
    _pendingPrompt = Timer(_promptDelay, () {
      final context = rootNavigatorKey.currentContext;
      if (context == null) return;
      unawaited(showSupportAuthorDialog(context));
    });
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final prefs = ref.watch(preferencesManagerProvider);
  ref.watch(authRefreshProvider);

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    observers: [
      _PlayerExitPlayListRefreshObserver(ref),
      SupportAuthorPromptObserver(ref),
    ],
    initialLocation: (kDriverTestMode && _driverInitialRoute.isNotEmpty)
        ? _driverInitialRoute
        : '/login',
    redirect: (context, state) {
      final token = prefs.getToken();
      final baseUrl = prefs.getBaseUrl();
      final isLoggedIn = token != null && baseUrl != null;
      final isOnLogin = state.matchedLocation == '/login';
      AppTalker.info(
        'Router',
        'location="${state.matchedLocation}" token=${token != null} tokenLength=${token?.length ?? 0} baseUrl=${baseUrl != null} isLoggedIn=$isLoggedIn',
      );

      if (!isLoggedIn) {
        return isOnLogin ? null : '/login';
      }

      return isOnLogin ? '/home' : null;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      // Locally downloaded video playback route (offline-capable). Declared
      // before `/player/:guid` so it is not captured as guid == "local".
      GoRoute(
        path: '/player/local',
        pageBuilder: (context, state) => playerPage(
          key: state.pageKey,
          origin: switch (state.extra) {
            final PosterOrigin origin => origin,
            _ => null,
          },
          // Downloads expand from the cover on entry but close instantly.
          animateExit: false,
          child: PlayerScreen.local(
            path: state.uri.queryParameters['path'] ?? '',
            itemGuid: state.uri.queryParameters['item_guid'],
            mediaGuid: state.uri.queryParameters['media_guid'],
            danmakuFile: state.uri.queryParameters['danmaku'],
            danmakuRequestJson: state.uri.queryParameters['request'],
          ),
        ),
      ),
      // Player route - outside ShellRoute for fullscreen
      GoRoute(
        path: '/player/:guid',
        pageBuilder: (context, state) => playerPage(
          key: state.pageKey,
          origin: switch (state.extra) {
            final PosterOrigin origin => origin,
            _ => null,
          },
          child: PlayerScreen(
            guid: state.pathParameters['guid'] ?? '',
            mediaGuid: state.uri.queryParameters['media_guid'],
            audioGuid: state.uri.queryParameters['audio_guid'],
            subtitleGuid: state.uri.queryParameters['subtitle_guid'],
            // `from_beginning=1` skips the server-side resume point and starts at
            // zero, mirroring the web "从头开始播放" menu action.
            initialPositionMs:
                state.uri.queryParameters['from_beginning'] == '1' ? 0 : null,
          ),
        ),
      ),
      // IPTV live-channel player route.
      GoRoute(
        path: '/live/:guid',
        builder: (context, state) =>
            LivePlayerScreen(guid: state.pathParameters['guid'] ?? ''),
      ),
      // Locally downloaded video playback route (offline-capable).
      ShellRoute(
        builder: (context, state, child) {
          return MainLayout(state: state, child: child);
        },
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: '/favorites',
            builder: (context, state) => const FavoritesScreen(),
          ),
          GoRoute(
            path: '/library/:id',
            builder: (context, state) =>
                MediaLibraryScreen(id: state.pathParameters['id']),
          ),
          // 文件夹视图（Web /v/folder/:guid）：目录项（fv_*）钻取浏览。
          GoRoute(
            path: '/folder/:guid',
            builder: (context, state) =>
                FolderScreen(guid: state.pathParameters['guid'] ?? ''),
          ),
          GoRoute(
            path: '/category/:type',
            builder: (context, state) =>
                MediaLibraryScreen(categoryType: state.pathParameters['type']),
          ),
          GoRoute(
            path: '/settings',
            redirect: (context, state) =>
                SettingsSection.fromUri(state.uri)!.path,
          ),
          for (final section in SettingsSection.values)
            GoRoute(
              path: section.path,
              builder: (context, state) => SettingsScreen(section: section),
              routes: [
                if (section == SettingsSection.general)
                  GoRoute(
                    path: 'playback',
                    redirect: (context, state) => SettingsSection.playback.path,
                  ),
                for (final page in SettingsPage.values)
                  if (page.section == section && page.parent == null)
                    _settingsPageRoute(page),
              ],
            ),
          for (final pattern in [
            '/settings/:section',
            '/settings/:section/:page',
            '/settings/:section/:page/:nested',
          ])
            GoRoute(
              path: pattern,
              redirect: (context, state) => SettingsSection.account.path,
            ),
          GoRoute(
            path: '/movie/:guid',
            builder: (context, state) =>
                MovieDetailScreen(guid: state.pathParameters['guid'] ?? ''),
          ),
          GoRoute(
            path: '/tv/:guid',
            builder: (context, state) =>
                TvDetailScreen(guid: state.pathParameters['guid'] ?? ''),
          ),
          GoRoute(
            path: '/tv/season/:guid',
            builder: (context, state) =>
                TvSeasonDetailScreen(guid: state.pathParameters['guid'] ?? ''),
          ),
          // 集详情页（Web /v/tv/episode/:guid）：从选集海报空白区进入，
          // 复用电影详情页，由内容自行识别 Episode 类型渲染剧集布局。
          GoRoute(
            path: '/tv/episode/:guid',
            builder: (context, state) =>
                MovieDetailScreen(guid: state.pathParameters['guid'] ?? ''),
          ),
          GoRoute(
            path: '/person/:guid',
            builder: (context, state) =>
                PersonDetailScreen(guid: state.pathParameters['guid'] ?? ''),
          ),
        ],
      ),
    ],
  );
  if (kDriverTestMode) {
    driverProbeHandlers['appRouter'] = (command, arguments) {
      if (command == 'go') {
        final location = arguments['location'] as String;
        router.go(location);
        return <String, Object?>{'location': location};
      }
      return <String, Object?>{'error': 'unknown command $command'};
    };
  }
  return router;
});

GoRoute _settingsPageRoute(SettingsPage page) => GoRoute(
  path: page.segment,
  builder: (context, state) => SettingsSubpage(page: page, state: state),
  routes: [
    for (final child in SettingsPage.values)
      if (child.parent == page) _settingsPageRoute(child),
  ],
);
