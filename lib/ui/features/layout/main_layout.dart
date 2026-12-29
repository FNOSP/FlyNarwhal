import 'dart:ui' as ui;

import '../../../core/config/appearance_theme.dart';
import 'appearance_background.dart';

import 'dart:io' show File, Platform;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart'
    hide DragToMoveArea, WindowCaption;

import '../../../l10n/generated/app_localizations.dart';
import '../downloads/downloads_button.dart';
import '../home/home_view_model.dart';
import '../../../providers/providers.dart';
import '../../../providers/fly_narwhal_client_auth.dart';
import '../../../providers/global_refresh.dart';
import '../../../data/storage/shortcut_settings_store.dart';
import '../../settings/ui_font_scale.dart';
import '../../settings/settings_section.dart';
import '../../settings/settings_page.dart';
import '../settings/settings_subpage.dart';
import '../../shared/app_button.dart';
import '../../shared/window_caption.dart';
import '../../shared/media_category_icon.dart';
import '../../shared/compact_warning_banner.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../shared/common/content_area_clip.dart';
import '../search/widgets/capsule_search_box.dart';
import '../update/update_badge.dart';
import 'shell_sidebar.dart';
import '../../shared/g2_corner.dart';

class MainLayout extends ConsumerStatefulWidget {
  final Widget child;
  final GoRouterState state;

  const MainLayout({super.key, required this.child, required this.state});

  /// Settings has its own sidebar. Like detail routes, it must preserve the
  /// main sidebar selection until another main destination is opened.
  static String? resolveMainNavigationKey(String path, String? previous) {
    return switch (path) {
      '/home' => 'nav-home',
      '/favorites' => 'nav-favorites',
      _ when path.startsWith('/library/') =>
        'media-${path.substring('/library/'.length)}',
      '/category/total' => 'category-total',
      '/category/tv' => 'category-tv',
      '/category/movie' => 'category-movie',
      '/category/live' => 'category-live',
      '/category/video' => 'category-video',
      _ => previous,
    };
  }

  @override
  ConsumerState<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends ConsumerState<MainLayout> with WindowListener {
  final FocusNode _searchFocusNode = FocusNode(debugLabel: 'global-search');
  final FocusNode _shortcutFocusNode = FocusNode(
    debugLabel: 'global-shortcuts',
  );

  /// Whether the macOS window is in native full screen. The traffic lights
  /// leave the title bar in full screen, so the compact caption buttons can
  /// pull left to fill the gap they leave behind.
  bool _isWindowFullScreen = false;

  bool _sidebarCollapsed = false;
  bool _requestedSettingsUserInfo = false;

  /// macOS standard "open preferences" shortcut (⌘,).
  static final ShortcutKeyBinding _openSettingsBinding = ShortcutKeyBinding(
    LogicalKeyboardKey.comma.keyId,
    meta: true,
  );

  @override
  void initState() {
    super.initState();
    // Register the focus-search shortcut as a global hardware-keyboard handler
    // so it fires no matter which node owns the focus. A Focus.onKeyEvent on
    // _shortcutFocusNode would stop receiving events once the primary focus
    // moves outside this widget's subtree — e.g. clicking a non-focusable area
    // parks focus on the shell route's ModalScope, an ANCESTOR of this tree.
    HardwareKeyboard.instance.addHandler(_handleFocusSearchKey);
    // Register the macOS "open preferences" shortcut as a global
    // hardware-keyboard handler so it fires no matter which widget owns the
    // focus (including right after launch, when nothing is focused yet).
    // The player pages (/player/:guid, /live/:guid) are pushed on top of the
    // shell, so MainLayout stays mounted underneath; the handler ignores
    // keys while a player page is on top.
    if (!kIsWeb && Platform.isMacOS) {
      HardwareKeyboard.instance.addHandler(_handleOpenSettingsKey);
      windowManager.addListener(this);
      _syncWindowFullScreenState();
    }
  }

  Future<void> _syncWindowFullScreenState() async {
    final isFullScreen = await windowManager.isFullScreen();
    if (mounted && isFullScreen != _isWindowFullScreen) {
      setState(() => _isWindowFullScreen = isFullScreen);
    }
  }

  @override
  void onWindowEnterFullScreen() {
    setState(() => _isWindowFullScreen = true);
  }

  @override
  void onWindowLeaveFullScreen() {
    setState(() => _isWindowFullScreen = false);
  }

  bool _handleFocusSearchKey(KeyEvent event) {
    // Only react to the initial key-down so holding the key focuses
    // once instead of on every key repeat.
    if (event is! KeyDownEvent) {
      return false;
    }
    final shortcutStore = ref.read(shortcutSettingsStoreProvider);
    // While the search input is focused, bare text-input keys must type into
    // the field instead of re-triggering the shortcut.
    if (_searchFocusNode.hasFocus &&
        shortcutStore.shouldSuppressFocusSearchInput(event)) {
      return false;
    }
    if (!shortcutStore.matches(event, ShortcutActionId.focusSearch)) {
      return false;
    }
    // Stay inactive while a fullscreen player page is pushed on top of the
    // shell (MainLayout remains mounted underneath). The player pages bind
    // their own keys (e.g. F = fullscreen) and must not be preempted.
    if (_isPlayerRouteOnTop()) {
      return false;
    }
    _searchFocusNode.requestFocus();
    return true;
  }

  /// The matched location of the top route, including routes pushed on top of
  /// the shell with `context.push` (e.g. the player pages).
  /// `currentConfiguration.uri` only reflects page-based (go) routes and keeps
  /// reporting the shell page while a pushed route is on top, so it must not
  /// be used to detect whether a player page is active.
  String _topRouteLocation() {
    final configuration = GoRouter.of(context)
        .routerDelegate
        .currentConfiguration;
    if (configuration.isEmpty) {
      return '';
    }
    return configuration.last.matchedLocation;
  }

  bool _isPlayerRouteOnTop() {
    final location = _topRouteLocation();
    return location.startsWith('/player/') || location.startsWith('/live/');
  }

  bool _handleOpenSettingsKey(KeyEvent event) {
    // Only react to the initial key-down so holding the keys navigates
    // once instead of on every key repeat.
    if (event is! KeyDownEvent || !_openSettingsBinding.matches(event)) {
      return false;
    }
    // Stay inactive while a fullscreen player page is pushed on top of the
    // shell (MainLayout remains mounted underneath).
    if (_isPlayerRouteOnTop()) {
      return false;
    }
    context.go('/settings');
    return true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleFocusSearchKey);
    if (!kIsWeb && Platform.isMacOS) {
      HardwareKeyboard.instance.removeHandler(_handleOpenSettingsKey);
      windowManager.removeListener(this);
    }
    _searchFocusNode.dispose();
    _shortcutFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mediaDbList = ref.watch(mediaDbListNotifierProvider);
    final mediaSumAsync = ref.watch(mediaSumNotifierProvider);
    final mediaSum = mediaSumAsync.asData?.value ?? const <String, int>{};
    final settings = ref.watch(settingsProvider);
    final userGuid = ref.watch(currentUserGuidProvider);
    final preferences = ref.watch(preferencesManagerProvider);
    final currentPath = widget.state.uri.toString();
    final currentRoutePath = widget.state.uri.path;
    final legacyAuthNotice = ref.watch(legacyAuthNoticeProvider);
    final globalRefreshManager = ref.read(globalRefreshManagerProvider);
    final titleBarRefreshVisibility = ref.watch(
      titleBarRefreshVisibilityProvider,
    );

    // Dispatch a single window-level refresh event to the active page.
    Future<void> triggerWindowRefresh() async {
      await globalRefreshManager.requestRefresh();
    }

    // Show the title bar back button only when a previous page exists.
    final navigationStack = ref.watch(navigationStackProvider);
    final settingsSection = SettingsSection.fromUri(widget.state.uri);
    final router = GoRouter.of(context);
    final settingsVisiblePath = settingsSection == null
        ? null
        : router
              .routerDelegate
              .currentConfiguration
              .lastOrNull
              ?.matchedLocation;
    final nestedSettings = SettingsPage.values
        .where((page) => page.path == settingsVisiblePath)
        .firstOrNull;
    final canGoBack = settingsSection != null || navigationStack.length > 1;

    // Pop the navigation stack and route to the previous page.
    void handleBackNavigation() {
      if (nestedSettings != null) {
        if (router.canPop()) {
          router.pop();
        } else {
          context.go(nestedSettings.parentPath);
        }
        return;
      }
      if (settingsSection != null) {
        context.go(
          ref.read(navigationStackProvider.notifier).leaveSettings() ?? '/home',
        );
        return;
      }
      final previousPath = ref.read(navigationStackProvider.notifier).pop();
      if (previousPath != null && previousPath.isNotEmpty) {
        context.go(previousPath);
      } else {
        context.go('/home');
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(navigationStackProvider.notifier).pushPath(currentPath);
      if (settingsSection == null) {
        _requestedSettingsUserInfo = false;
      } else if (!_requestedSettingsUserInfo &&
          ref.read(currentUserGuidProvider) == null) {
        _requestedSettingsUserInfo = true;
        ref.read(userInfoProvider.notifier).loadUserInfo();
      }
      globalRefreshManager.updateCurrentRoutePath(currentRoutePath);
      // Drop a pending cast-scroll target when the user moves on to an
      // unrelated page instead of returning to the originating detail page.
      final castTarget = ref.read(castScrollReturnTargetProvider);
      if (castTarget != null &&
          castTarget.mediaPath != currentPath &&
          !currentPath.startsWith('/person/')) {
        ref.read(castScrollReturnTargetProvider.notifier).state = null;
      }
    });

    Widget? buildCountText(int? count) {
      if (count == null) return null;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Text('$count'),
      );
    }

    Widget buildNavigationAssetIcon(String assetPath) {
      final theme = FluentTheme.of(context);
      final iconColor =
          IconTheme.of(context).color ?? theme.iconTheme.color ?? Colors.white;
      return SvgPicture.asset(
        assetPath,
        width: 14,
        height: 14,
        colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
      );
    }

    Widget buildCategoryIcon(String category) {
      final theme = FluentTheme.of(context);
      final iconColor =
          IconTheme.of(context).color ?? theme.iconTheme.color ?? Colors.white;
      return buildMediaCategoryIcon(
        category: category,
        size: 14,
        color: iconColor,
      );
    }

    List<NavigationPaneItem> buildMediaDbItems() {
      return mediaDbList.when(
        data: (list) {
          if (list.isEmpty) {
            return [
              PaneItem(
                title: Text(l10n.navNoMediaLibrary),
                icon: const Icon(FluentIcons.info),
                enabled: false,
                body: const SizedBox.shrink(),
              ),
            ];
          }
          return list.map((e) {
            return PaneItem(
              key: ValueKey('media-${e.guid}'),
              title: Text(e.title),
              body: const SizedBox.shrink(),
              icon: buildCategoryIcon(e.category),
            );
          }).toList();
        },
        loading: () => [
          PaneItem(
            title: Text(l10n.commonLoading),
            icon: const AppLoadingProgressRing(size: 16),
            enabled: false,
            body: const SizedBox.shrink(),
          ),
        ],
        error: (err, _) => [
          PaneItem(
            title: Text(l10n.loadFailedTitle),
            icon: const Icon(FluentIcons.error),
            enabled: false,
            body: const SizedBox.shrink(),
          ),
        ],
      );
    }

    List<NavigationPaneItem> buildCategoryItems() {
      return [
        PaneItem(
          key: const ValueKey('category-total'),
          title: Text(l10n.searchTabAll),
          body: const SizedBox.shrink(),
          icon: buildNavigationAssetIcon('assets/images/category_all.svg'),
          trailing: buildCountText(mediaSum['total']),
        ),
        PaneItem(
          key: const ValueKey('category-movie'),
          title: Text(l10n.mediaTypeMovie),
          body: const SizedBox.shrink(),
          icon: buildNavigationAssetIcon('assets/images/movie.svg'),
          trailing: buildCountText(mediaSum['movie']),
        ),
        PaneItem(
          key: const ValueKey('category-tv'),
          title: Text(l10n.mediaTypeTv),
          body: const SizedBox.shrink(),
          icon: buildNavigationAssetIcon('assets/images/tv.svg'),
          trailing: buildCountText(mediaSum['tv']),
        ),
        PaneItem(
          key: const ValueKey('category-live'),
          title: Text(l10n.mediaTypeLive),
          body: const SizedBox.shrink(),
          icon: buildNavigationAssetIcon('assets/images/live_tv.svg'),
          trailing: buildCountText(mediaSum['live']),
        ),
        PaneItem(
          key: const ValueKey('category-video'),
          title: Text(l10n.mediaTypeOther),
          body: const SizedBox.shrink(),
          icon: buildNavigationAssetIcon('assets/images/other_media.svg'),
          trailing: buildCountText(mediaSum['video']),
        ),
      ];
    }

    Widget buildFavoriteIcon() {
      return buildNavigationAssetIcon('assets/images/favorite.svg');
    }

    final mediaDbPaneItems = buildMediaDbItems();
    final categoryPaneItems = buildCategoryItems();
    final paneItems = <NavigationPaneItem>[
      PaneItem(
        key: const ValueKey('nav-home'),
        icon: const Icon(FluentIcons.home),
        title: Text(l10n.homeTitle),
        body: const SizedBox.shrink(),
        onTap: () => context.go('/home'),
      ),
      PaneItem(
        key: const ValueKey('nav-favorites'),
        icon: buildFavoriteIcon(),
        title: Text(l10n.navFavorites),
        body: const SizedBox.shrink(),
        trailing: buildCountText(mediaSum['favorite']),
        onTap: () => context.go('/favorites'),
      ),
      PaneItemExpander(
        icon: buildNavigationAssetIcon('assets/images/media_library.svg'),
        title: Text(l10n.homeMediaLibrary),
        body: const SizedBox.shrink(),
        items: mediaDbPaneItems.map((item) {
          if (item is PaneItem) {
            final key = item.key;
            if (key is ValueKey<String> && key.value.startsWith('media-')) {
              final guid = key.value.substring('media-'.length);
              return PaneItem(
                key: item.key,
                title: item.title,
                body: item.body,
                icon: item.icon,
                trailing: buildCountText(mediaSum[guid]),
                enabled: item.enabled,
                onTap: () => context.go('/library/$guid'),
              );
            }
          }
          return item;
        }).toList(),
      ),
      PaneItemExpander(
        icon: buildNavigationAssetIcon('assets/images/category.svg'),
        title: Text(l10n.navCategories),
        body: const SizedBox.shrink(),
        items: categoryPaneItems.map((item) {
          if (item is PaneItem) {
            final key = item.key;
            if (key is ValueKey<String>) {
              switch (key.value) {
                case 'category-total':
                  return PaneItem(
                    key: item.key,
                    title: item.title,
                    body: item.body,
                    icon: item.icon,
                    trailing: item.trailing,
                    enabled: item.enabled,
                    onTap: () => context.go('/category/total'),
                  );
                case 'category-tv':
                  return PaneItem(
                    key: item.key,
                    title: item.title,
                    body: item.body,
                    icon: item.icon,
                    trailing: item.trailing,
                    enabled: item.enabled,
                    onTap: () => context.go('/category/tv'),
                  );
                case 'category-movie':
                  return PaneItem(
                    key: item.key,
                    title: item.title,
                    body: item.body,
                    icon: item.icon,
                    trailing: item.trailing,
                    enabled: item.enabled,
                    onTap: () => context.go('/category/movie'),
                  );
                case 'category-live':
                  return PaneItem(
                    key: item.key,
                    title: item.title,
                    body: item.body,
                    icon: item.icon,
                    trailing: item.trailing,
                    enabled: item.enabled,
                    onTap: () => context.go('/category/live'),
                  );
                case 'category-video':
                  return PaneItem(
                    key: item.key,
                    title: item.title,
                    body: item.body,
                    icon: item.icon,
                    trailing: item.trailing,
                    enabled: item.enabled,
                    onTap: () => context.go('/category/video'),
                  );
              }
            }
          }
          return item;
        }).toList(),
      ),
    ];
    final footerPaneItems = <NavigationPaneItem>[
      PaneItem(
        key: const ValueKey('nav-settings'),
        icon: const Icon(FluentIcons.settings),
        title: Text(l10n.settingsTitle),
        body: const SizedBox.shrink(),
        onTap: () => context.go('/settings'),
      ),
    ];

    final lastSelectedKey = ref.watch(lastNavigationKeyProvider);
    final effectiveSelectedKey = MainLayout.resolveMainNavigationKey(
      widget.state.uri.path,
      lastSelectedKey,
    );
    if (effectiveSelectedKey != lastSelectedKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(lastNavigationKeyProvider.notifier).state =
            effectiveSelectedKey;
      });
    }
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final customToneDark = settings.appearanceMode.isDark(
      MediaQuery.platformBrightnessOf(context),
    );

    final isMacOS = !kIsWeb && Platform.isMacOS;
    final appearance = settings.appearanceTheme;
    final frosted = appearance == AppearanceTheme.frostedGlass;
    final contentBackground = Color(isDark ? 0xff2f2f30 : 0xfff2f5f8);
    final content = FluentTheme(
      data: theme.copyWith(
        micaBackgroundColor: frosted ? contentBackground : Colors.transparent,
      ),
      child: widget.child,
    );

    void handleNavToggle() =>
        setState(() => _sidebarCollapsed = !_sidebarCollapsed);

    // The focus-search shortcut is handled by _handleFocusSearchKey, a global
    // HardwareKeyboard handler registered in initState — a Focus.onKeyEvent
    // here would miss key events whenever the primary focus moves outside
    // this subtree (e.g. clicking a non-focusable area parks focus on the
    // shell route's ModalScope, an ancestor of this tree).

    // Traffic light buttons area dimensions for macOS
    const double kTrafficLightLeftPadding = 20.0;
    const double kTrafficLightTopPadding = 10.0;
    const double kTrafficLightAreaWidth = 70.0;
    const double kRefreshButtonLeftOffset = 10.0;
    // Horizontal breathing room between the back / pin / refresh buttons so
    // they don't sit flush against each other next to the traffic lights.
    const double kCaptionButtonSpacing = 4.0;
    // Nudge the refresh button slightly lower to match the traffic lights.
    const double kRefreshButtonTopPadding = kTrafficLightTopPadding + 6.0;
    const double kFullScreenCaptionButtonLeftEdge = 15.0;
    // Slide the caption buttons when the leading reservation changes on
    // entering or leaving full screen instead of jumping.
    const Duration kCaptionShiftDuration = Duration(milliseconds: 250);

    final bool pullCaptionButtonsForFullScreen = _isWindowFullScreen;
    final double captionLeadingWidth = pullCaptionButtonsForFullScreen
        ? kFullScreenCaptionButtonLeftEdge - kCaptionButtonSpacing
        : kTrafficLightLeftPadding +
              kTrafficLightAreaWidth -
              kRefreshButtonLeftOffset;

    final Widget titleBarSearch = settingsSection == null
        ? CapsuleSearchBox(
            focusNode: _searchFocusNode,
            onDismissed: _shortcutFocusNode.requestFocus,
          )
        : CapsuleSearchBox(
            key: ValueKey('settings-search-${settingsSection.name}'),
            focusNode: _searchFocusNode,
            onDismissed: _shortcutFocusNode.requestFocus,
            placeholder: l10n.settingsSearchPlaceholder,
            localDestinations: {
              for (final section in SettingsSection.values)
                section.path: section.label(l10n),
              for (final page in SettingsPage.values)
                if (page != SettingsPage.editServer &&
                    page != SettingsPage.failures &&
                    canOpenSettingsPage(ref, page) == true)
                  page.path: page.label(l10n),
            },
          );

    final Widget titleBarWidget = isMacOS
        ? SizedBox(
            height: kWindowTitleBarHeight,
            child: Stack(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedContainer(
                      duration: kCaptionShiftDuration,
                      curve: Curves.easeOut,
                      width: captionLeadingWidth,
                    ),
                    Padding(
                      // The nav toggle is a 20px compact button like its
                      // siblings, so it shares their vertical axis directly.
                      padding: const EdgeInsets.only(
                        top: kRefreshButtonTopPadding,
                        left: kCaptionButtonSpacing,
                        right: kCaptionButtonSpacing,
                      ),
                      child: WindowCaptionNavToggleButton.compact(
                        key: const ValueKey(
                          'macos-window-caption-nav-toggle-button',
                        ),
                        brightness: isDark ? Brightness.dark : Brightness.light,
                        onPressed: handleNavToggle,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(
                        top: kRefreshButtonTopPadding,
                        left: kCaptionButtonSpacing,
                        right: kCaptionButtonSpacing,
                      ),
                      child: WindowCaptionBackButton.compact(
                        key: const ValueKey('macos-window-caption-back-button'),
                        brightness: isDark ? Brightness.dark : Brightness.light,
                        onPressed: canGoBack ? handleBackNavigation : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(
                        top: kRefreshButtonTopPadding,
                        left: kCaptionButtonSpacing,
                        right: kCaptionButtonSpacing,
                      ),
                      child: WindowCaptionPinButton.compact(
                        key: const ValueKey('macos-window-caption-pin-button'),
                        brightness: isDark ? Brightness.dark : Brightness.light,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(
                        top: kRefreshButtonTopPadding,
                        left: kCaptionButtonSpacing,
                        right: kCaptionButtonSpacing,
                      ),
                      child: DownloadsButton(compact: true),
                    ),
                    if (titleBarRefreshVisibility.shouldShowRefreshAction)
                      Padding(
                        padding: const EdgeInsets.only(
                          top: kRefreshButtonTopPadding,
                          left: kCaptionButtonSpacing,
                          right: kCaptionButtonSpacing,
                        ),
                        child: WindowCaptionRefreshButton.compact(
                          key: const ValueKey(
                            'macos-window-caption-refresh-button',
                          ),
                          brightness: isDark
                              ? Brightness.dark
                              : Brightness.light,
                          onPressed: triggerWindowRefresh,
                        ),
                      ),
                    const Padding(
                      padding: EdgeInsets.only(
                        top: kRefreshButtonTopPadding,
                        left: kCaptionButtonSpacing,
                        right: kCaptionButtonSpacing,
                      ),
                      child: SharedUpdateBadge(
                        key: ValueKey('macos-titlebar-update-badge'),
                      ),
                    ),
                    Expanded(
                      child: DragToMoveArea(
                        child: Container(
                          height: double.infinity,
                          alignment: Alignment.centerLeft,
                        ),
                      ),
                    ),
                  ],
                ),
                Align(alignment: Alignment.center, child: titleBarSearch),
              ],
            ),
          )
        : WindowCaption(
            title: Text(l10n.appTitle),
            titleTrailing: const SharedUpdateBadge(
              key: ValueKey('titlebar-update-badge'),
            ),
            center: titleBarSearch,
            downloadAction: const DownloadsButton(),
            brightness: isDark ? Brightness.dark : Brightness.light,
            backgroundColor: Colors.transparent,
            showRefreshAction:
                titleBarRefreshVisibility.shouldShowRefreshAction,
            onRefreshPressed: triggerWindowRefresh,
            showBackButton: true,
            onBack: canGoBack ? handleBackNavigation : null,
            showNavToggle: true,
            onNavToggle: handleNavToggle,
            textScaleFactor: UiFontScale.factorFromValue(settings.uiFontScale),
          );

    return Focus(
      focusNode: _shortcutFocusNode,
      autofocus: true,
      child: _AppearanceSurface(
        appearance: appearance,
        dark: appearance == AppearanceTheme.custom ? customToneDark : isDark,
        custom: settings.selectedCustom,
        child: Column(
          children: [
            titleBarWidget,
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ShellSidebar(
                    // Recreate the local resize state on account changes so
                    // neither width nor an in-progress drag crosses users.
                    key: ValueKey<String?>(userGuid),
                    initialWidth: preferences.getSidebarWidth(
                      userGuid: userGuid,
                    ),
                    onWidthChanged: (width) async {
                      try {
                        await preferences.saveSidebarWidth(
                          width,
                          userGuid: userGuid,
                        );
                      } catch (error) {
                        debugPrint('Failed to save sidebar width: $error');
                      }
                    },
                    frosted: frosted,
                    useLegacyTint: frosted,
                    collapsed: _sidebarCollapsed,
                    selectedKey: settingsSection == null
                        ? effectiveSelectedKey
                        : "settings-${settingsSection.name}",
                    settingsHeadings: settingsSection == null
                        ? const {}
                        : {
                            'settings-general': l10n.settingsGroupClient,
                            'settings-server':
                                l10n.settingsGroupServiceSecurity,
                            'settings-about': l10n.settingsGroupAppInfo,
                          },
                    primary: settingsSection == null
                        ? paneItems.take(2).cast<PaneItem>().toList()
                        : [
                            for (final section in SettingsSection.values)
                              PaneItem(
                                key: ValueKey('settings-${section.name}'),
                                icon: section == SettingsSection.playback
                                    ? buildNavigationAssetIcon(
                                        'assets/icons/fluent/playback.svg',
                                      )
                                    : Icon(section.icon, size: 16),
                                title: Text(section.label(l10n)),
                                body: const SizedBox.shrink(),
                                onTap: () => context.go(section.path),
                              ),
                          ],
                    groups: settingsSection == null
                        ? paneItems.whereType<PaneItemExpander>().toList()
                        : const [],
                    footer: settingsSection == null
                        ? footerPaneItems.single as PaneItem
                        : null,
                  ),
                  Expanded(
                    child: G2ClipRRect(
                      borderRadius: const BorderRadius.only(
                        topLeft: kContentAreaTopLeftRadius,
                      ),
                      child: _AppearanceSurface(
                        appearance: appearance,
                        dark: appearance == AppearanceTheme.custom
                            ? customToneDark
                            : isDark,
                        custom: settings.selectedCustom,
                        content: true,
                        glassContentColor: contentBackground,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Global notice: the legacy-authorization warning shows on
                            // every page inside the shell — restricted servers get the
                            // "system updated" copy, still-allowed servers (>= 2.1.0) the
                            // deprecation-soon copy. The player/live routes are declared
                            // outside the ShellRoute, so they never render it.
                            if (legacyAuthNotice != LegacyAuthNotice.none)
                              CompactWarningBanner(
                                key: const ValueKey('app-legacy-auth-banner'),
                                title:
                                    legacyAuthNotice ==
                                        LegacyAuthNotice.restricted
                                    ? l10n.legacyAuthBannerTitle
                                    : l10n.legacyAuthDeprecatingBannerTitle,
                                message:
                                    legacyAuthNotice ==
                                        LegacyAuthNotice.restricted
                                    ? l10n.legacyAuthBannerBody
                                    : l10n.legacyAuthDeprecatingBannerBody,
                                // On the settings page the link would lead nowhere new.
                                action: settingsSection != null
                                    ? null
                                    : AppHyperlinkButton(
                                        key: const ValueKey(
                                          'app-legacy-auth-go-settings',
                                        ),
                                        style: const ButtonStyle(
                                          padding: WidgetStatePropertyAll(
                                            EdgeInsets.symmetric(horizontal: 4),
                                          ),
                                        ),
                                        // Deep-links straight to the server section,
                                        // where the authorization code is replaced.
                                        onPressed: () => context.go(
                                          '/settings?section='
                                          '${SettingsSection.server.name}',
                                        ),
                                        child: Text(
                                          l10n.legacyAuthPromptGoSettings,
                                        ),
                                      ),
                              ),
                            Expanded(child: content),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppearanceSurface extends StatelessWidget {
  const _AppearanceSurface({
    required this.appearance,
    required this.dark,
    this.content = false,
    this.glassContentColor,
    this.custom,
    required this.child,
  });
  final AppearanceTheme appearance;
  final bool dark, content;
  final Color? glassContentColor;
  final CustomAppearance? custom;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (appearance == AppearanceTheme.custom) {
      if (content) {
        return ColoredBox(
          color: (dark ? const Color(0xff333947) : const Color(0xfffafbff))
              .withValues(alpha: (custom?.opacity ?? 50) / 100),
          child: child,
        );
      }
      final image = custom;
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: dark ? const Color(0xff15191f) : const Color(0xfff6f6f7),
          ),
          if (image != null)
            ClipRect(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(
                  sigmaX: image.blur * .32,
                  sigmaY: image.blur * .32,
                  tileMode: TileMode.decal,
                ),
                child: Image.file(
                  File(image.path),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.expand(),
                ),
              ),
            ),
          ColoredBox(
            color: (dark ? const Color(0xff15191f) : const Color(0xfff6f6f7))
                .withValues(alpha: (custom?.opacity ?? 50) / 100),
          ),
          child,
        ],
      );
    }
    if (appearance == AppearanceTheme.frostedGlass) {
      return content
          ? ColoredBox(color: glassContentColor!, child: child)
          : ShellGlass(dark: dark, frosted: true, child: child);
    }
    return AppearanceBackground(
      theme: appearance,
      dark: dark,
      content: content,
      child: child,
    );
  }
}
