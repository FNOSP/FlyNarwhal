import '../../shared/metadata_dialog.dart';
import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../data/models/home_models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../domain/entities/media_type.dart';
import '../../../providers/global_refresh.dart';
import '../../../providers/providers.dart';
import '../../../providers/smart_analysis_controller.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../shared/filter_box.dart';
import '../../shared/glass_menu_flyout.dart';
import '../../shared/movie_poster.dart';
import '../../shared/responsive_poster_grid_delegate.dart';
import '../../shared/sort_flyout.dart';
import '../../shared/toast.dart';
import '../home/home_view_model.dart';
import 'favorites_view_model.dart';

class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  static const String _globalRefreshConsumerId = 'favorites-screen';
  static const Duration _tabSwitchAnimationDuration =
      Duration(milliseconds: 300);

  FavoritesTab _selectedTab = favoritesTabs.first;
  int _selectedTabIndex = 0;
  int _tabSwitchDirection = 1;
  bool _enableTabAnimation = false;
  bool _isFilterOpen = false;
  Timer? _tabAnimationTimer;

  final Map<String, ScrollController> _scrollControllers = {};
  final Map<String, Function(bool success)> _pendingFavoriteCallbacks = {};
  final Map<String, Function(bool success)> _pendingWatchedCallbacks = {};

  @override
  void initState() {
    super.initState();
    ref.read(favoritesBrowseNotifierProvider.notifier);
  }

  @override
  void dispose() {
    _tabAnimationTimer?.cancel();
    for (final controller in _scrollControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _enableOneShotTabAnimation() {
    _tabAnimationTimer?.cancel();
    _enableTabAnimation = true;
    _tabAnimationTimer = Timer(_tabSwitchAnimationDuration, () {
      if (!mounted) {
        return;
      }
      setState(() {
        _enableTabAnimation = false;
      });
    });
  }

  void _disableTabAnimation() {
    _tabAnimationTimer?.cancel();
    _tabAnimationTimer = null;
    _enableTabAnimation = false;
  }

  ScrollController _getScrollController(String cacheKey) {
    return _scrollControllers.putIfAbsent(cacheKey, ScrollController.new);
  }

  Future<void> _scrollToTop() async {
    final scrollController = _getScrollController(
      ref.read(favoritesBrowseNotifierProvider).query.selectedCacheKey,
    );
    if (!scrollController.hasClients) {
      return;
    }
    await scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  Future<void> _handleGlobalRefresh(GlobalRefreshRequest request) async {
    if (request.metadata case final update?) {
      final notifier = ref.read(favoritesBrowseNotifierProvider.notifier);
      if (update.fields != null) {
        notifier.applyMetadata(update);
      } else {
        await notifier.refreshCurrent();
      }
      return;
    }
    await request.runBaseMediaLibraryRefresh();
    if (!mounted) {
      return;
    }

    setState(() {
      _disableTabAnimation();
      _isFilterOpen = false;
    });
    await _scrollToTop();
    await ref.read(favoritesBrowseNotifierProvider.notifier).refreshAll(
          resetFilters: true,
        );
  }

  void _handleFavoriteToggle(
    String guid,
    bool currentFavoriteState,
    Function(bool success) callback,
  ) {
    _pendingFavoriteCallbacks[guid] = callback;
    ref
        .read(favoriteNotifierProvider.notifier)
        .toggleFavorite(guid, currentFavoriteState);
  }

  void _handleWatchedToggle(
    String guid,
    bool currentWatchedState,
    Function(bool success) callback,
  ) {
    _pendingWatchedCallbacks[guid] = callback;
    ref
        .read(watchedNotifierProvider.notifier)
        .toggleWatched(guid, currentWatchedState);
  }

  void _handleFavoriteResult(FavoriteActionResult? result) {
    if (result == null) {
      return;
    }

    ref.read(toastManagerProvider.notifier).showToast(
          result.message,
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'favorite:${result.guid}',
        );

    _pendingFavoriteCallbacks[result.guid]?.call(result.success);
    _pendingFavoriteCallbacks.remove(result.guid);

    if (result.success) {
      unawaited(
        ref
            .read(favoritesBrowseNotifierProvider.notifier)
            .handleFavoriteSuccess(),
      );
    }

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        ref.read(favoriteNotifierProvider.notifier).clear();
      }
    });
  }

  void _handleWatchedResult(WatchedActionResult? result) {
    if (result == null) {
      return;
    }

    ref.read(toastManagerProvider.notifier).showToast(
          result.message,
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'watched:${result.guid}',
        );

    _pendingWatchedCallbacks[result.guid]?.call(result.success);
    _pendingWatchedCallbacks.remove(result.guid);

    if (result.success) {
      unawaited(
        ref
            .read(favoritesBrowseNotifierProvider.notifier)
            .handleWatchedSuccess(),
      );
    }

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        ref.read(watchedNotifierProvider.notifier).clear();
      }
    });
  }

  // Show smart analysis flyout for Season/TV items.
  // controller 由每张海报卡自持（见 _FavoritePosterCard），不能共用。
  void _showSmartAnalysisFlyout(
    MediaItem item,
    FlyoutController controller,
  ) {
    if (controller.isOpen) {
      controller.close();
      return;
    }
    final isSeason = MediaType.tryParse(item.type) == MediaType.season;
    final isSubmitting = ref.read(smartAnalysisControllerProvider).isSubmitting(
          isSeason
              ? SmartAnalysisTargetType.season
              : SmartAnalysisTargetType.tv,
          item.guid,
        );
    controller.showFlyout<void>(
      placementMode: FlyoutPlacementMode.bottomCenter,
      builder: (context) => GlassMenuFlyout(
        items: [
          ...metadataActions(this.context, context, item.guid, item.type),
          MenuFlyoutItem(
            key: ValueKey('smart-analysis-${item.guid}'),
            text: Text(AppLocalizations.of(context).tvDetailSmartAnalysis),
            onPressed: isSubmitting
                ? null
                : () {
                    Flyout.of(context).close();
                    _handleSmartAnalysis(item);
                  },
          ),
        ],
      ),
    );
  }

  // Trigger smart analysis for a Season or TV item
  Future<void> _handleSmartAnalysis(MediaItem item) async {
    final settings = ref.read(settingsProvider);
    if (!settings.isFlyNarwhalServerAvailable) {
      ref.read(toastManagerProvider.notifier).showToast(
            buildFlyNarwhalConfigWarning(
              AppLocalizations.of(context),
              missingUrl: settings.flyNarwhalServerBaseUrl.isEmpty,
              missingAuthCode: !settings.hasFlyNarwhalAuthCode,
            ),
            type: ToastType.warning,
            category: 'fly-narwhal-config',
          );
      return;
    }

    if (MediaType.tryParse(item.type) == MediaType.season) {
      final tvTitle = (item.ancestorName?.isNotEmpty == true)
          ? item.ancestorName!
          : item.title;
      await ref
          .read(smartAnalysisControllerProvider.notifier)
          .analyzeSeason(item.guid, tvTitle, item.seasonNumber);
    } else {
      await ref
          .read(smartAnalysisControllerProvider.notifier)
          .analyzeTv(item.guid, item.title);
    }
  }

  // Show toast for smart analysis submission result
  void _showAnalysisToast(
    AppLocalizations l10n,
    SmartAnalysisTargetType targetType,
    String targetGuid,
    AsyncValue<String>? previous,
    AsyncValue<String>? next,
  ) {
    if (next == null || identical(previous, next)) return;
    final baseCategory = 'smart-analysis:${targetType.name}:$targetGuid';
    if (next.isLoading) {
      // Immediate feedback while the slow collection/submit runs (KMP parity).
      ref.read(toastManagerProvider.notifier).showToast(
            l10n.smartAnalysisQueuedLoading,
            type: ToastType.success,
            category: baseCategory,
          );
      return;
    }
    next.when(
      data: (message) {
        ref.read(toastManagerProvider.notifier).showToast(
              message,
              type: ToastType.success,
              category: '$baseCategory:result',
            );
      },
      loading: () {},
      error: (error, stackTrace) {
        final isSubmissionFailure =
            error is SmartAnalysisSubmissionException &&
                error.preparingStarted;
        ref.read(toastManagerProvider.notifier).showToast(
              isSubmissionFailure
                  ? l10n.smartSkipAnalysisFailedRetry
                  : error is SmartAnalysisUserMessageException
                      ? error.message
                      : error.toString(),
              type: ToastType.failed,
              category: '$baseCategory:result',
            );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final globalRefreshManager = ref.read(globalRefreshManagerProvider);
    final favoritesState = ref.watch(favoritesBrowseNotifierProvider);
    final favoritesNotifier =
        ref.read(favoritesBrowseNotifierProvider.notifier);

    ref.listen<GlobalRefreshRequest?>(currentGlobalRefreshRequestProvider, (
      previous,
      next,
    ) {
      if (!globalRefreshManager.consumeOnce(
        consumerId: _globalRefreshConsumerId,
        request: next,
      )) {
        return;
      }
      unawaited(_handleGlobalRefresh(next!));
    });

    ref.listen<FavoriteActionResult?>(favoriteNotifierProvider, (
      previous,
      next,
    ) {
      _handleFavoriteResult(next);
    });

    ref.listen<WatchedActionResult?>(watchedNotifierProvider, (previous, next) {
      _handleWatchedResult(next);
    });

    final scaleFactor = resolveWindowScaleFactor(context);
    final items = favoritesState.items;

    final smartAnalysisEnabled =
        ref.watch(settingsProvider).flyNarwhalServerEnabled;
    for (final item in items) {
      final mediaType = MediaType.tryParse(item.type);
      if (mediaType != MediaType.season && mediaType != MediaType.tv) {
        continue;
      }
      final targetType = mediaType == MediaType.season
          ? SmartAnalysisTargetType.season
          : SmartAnalysisTargetType.tv;
      ref.listen<AsyncValue<String>?>(
        smartAnalysisControllerProvider.select(
          (state) => state.submissionFor(targetType, item.guid),
        ),
        (previous, next) =>
            _showAnalysisToast(l10n, targetType, item.guid, previous, next),
      );
    }

    final selectedFilters = favoritesState.query.selectedFilters;
    final headerTitle = favoritesState.mdbName ?? l10n.navFavorites;
    final selectedCacheKey = favoritesState.query.selectedCacheKey;
    final scrollController = _getScrollController(selectedCacheKey);
    final contentKey = favoritesState.isInitializing ||
            (favoritesState.isRefreshingSelected && items.isEmpty)
        ? ValueKey('favorites-loading-$_selectedTab')
        : items.isEmpty
            ? const ValueKey('favorites-empty')
            : ValueKey('favorites-grid-$selectedCacheKey');

    return ScaffoldPage(
      header: PageHeader(title: Text(headerTitle)),
      content: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (scrollInfo) {
              if (scrollInfo.metrics.pixels >=
                  scrollInfo.metrics.maxScrollExtent - 200) {
                if (favoritesState.isLoadingMore || !favoritesState.hasMore) {
                  return false;
                }
                unawaited(favoritesNotifier.loadMore());
              }
              return false;
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: [
                      ...favoritesTabs.map((tab) {
                        final isSelected = tab == _selectedTab;
                        return Padding(
                          padding: const EdgeInsets.only(right: 48),
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: HoverButton(
                              onPressed: () {
                                if (_selectedTab == tab) {
                                  return;
                                }
                                setState(() {
                                  _enableOneShotTabAnimation();
                                  final selectedTabIndex =
                                      favoritesTabs.indexOf(tab);
                                  _tabSwitchDirection =
                                      selectedTabIndex >= _selectedTabIndex
                                          ? 1
                                          : -1;
                                  _selectedTabIndex = selectedTabIndex;
                                  _selectedTab = tab;
                                  _isFilterOpen = false;
                                });
                                unawaited(favoritesNotifier.switchTab(tab));
                              },
                              builder: (context, states) => Text(
                                favoritesTabLabel(l10n, tab),
                                style: TextStyle(
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  color: isSelected
                                      ? const Color(0xFF2073DF)
                                      : FluentTheme.of(context)
                                          .typography
                                          .body
                                          ?.color
                                          ?.withValues(alpha: 0.8),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 24),
                  height: 1,
                  color: FluentTheme.of(context)
                      .resources
                      .controlStrokeColorDefault
                      .withValues(alpha: 0.1),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  // The filter / sort capsules share one Impeller backdrop read.
                  child: GlassBackdropGroup(
                    child: Row(
                      children: [
                        if (_selectedTab != FavoritesTab.person)
                          FilterButton(
                            isSelected: _isFilterOpen,
                            selectedFilters: selectedFilters,
                            onFilterClear: (title) {
                              unawaited(favoritesNotifier.clearFilter(title));
                            },
                            onClick: () =>
                                setState(() => _isFilterOpen = !_isFilterOpen),
                          ),
                        const SizedBox(width: 8),
                        SortFlyout(
                          onSortTypeSelected: (type) {
                            unawaited(favoritesNotifier.updateSortColumn(type));
                          },
                          onSortOrderSelected: (order) {
                            unawaited(favoritesNotifier.updateSortOrder(order));
                          },
                          sortOptions: [
                            SortItem(l10n.sortAddedDate, 'create_time'),
                            SortItem(l10n.sortReleaseYear, 'release_date'),
                            SortItem(l10n.sortTitle, 'sort_title'),
                            SortItem(l10n.sortScore, 'vote_average'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) {
                    return ClipRect(
                      child: SizeTransition(
                        sizeFactor: animation,
                        alignment: AlignmentDirectional.topCenter,
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                    );
                  },
                  child: _isFilterOpen
                      ? Padding(
                          key: const ValueKey('filter-box'),
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: FilterBox(
                            tagList: favoritesState.selectedTagList,
                            genres: favoritesState.genres,
                            iso3166: favoritesState.iso3166,
                            initialSelectedFilters: selectedFilters,
                            onFilterChanged: (filters) {
                              unawaited(
                                  favoritesNotifier.applyFilters(filters));
                            },
                            onCollapse: () =>
                                setState(() => _isFilterOpen = false),
                          ),
                        )
                      : const SizedBox(key: ValueKey('filter-box-empty')),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: _enableTabAnimation
                        ? _tabSwitchAnimationDuration
                        : Duration.zero,
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, animation) {
                      if (!_enableTabAnimation) {
                        return child;
                      }
                      final curved = CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOut,
                        reverseCurve: Curves.easeIn,
                      );
                      final childKey = child.key;
                      final isIncomingChild = childKey == contentKey;
                      final slideBeginOffset = Offset(
                        _tabSwitchDirection.toDouble(),
                        0,
                      );

                      if (!isIncomingChild) {
                        return FadeTransition(opacity: curved, child: child);
                      }

                      final slideAnimation = Tween<Offset>(
                        begin: slideBeginOffset,
                        end: Offset.zero,
                      ).animate(curved);
                      return SlideTransition(
                        position: slideAnimation,
                        child: FadeTransition(opacity: curved, child: child),
                      );
                    },
                    child: favoritesState.isInitializing ||
                            (favoritesState.isRefreshingSelected &&
                                items.isEmpty)
                        ? Center(
                            key: ValueKey('favorites-loading-$_selectedTab'),
                            child: const AppLoadingProgressRing(),
                          )
                        : items.isEmpty
                            ? Center(
                                key: const ValueKey('favorites-empty'),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SvgPicture.asset(
                                      'assets/images/empty_folder.svg',
                                      width: 160 * scaleFactor,
                                      height: 150 * scaleFactor,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(l10n.personNoData),
                                  ],
                                ),
                              )
                            : GridView.builder(
                                key: ValueKey(
                                    'favorites-grid-$selectedCacheKey'),
                                controller: scrollController,
                                padding: EdgeInsets.all(16 * scaleFactor),
                                // 复刻 Web 竖幅网格响应式规则：列数随可用宽度
                                // 变化，海报填满列宽，横向间距固定 20px
                                //（与 Web 一致）。
                                gridDelegate: ResponsivePosterGridDelegate(
                                  textBlockExtent: 64 * scaleFactor,
                                ),
                                itemCount: items.length,
                                itemBuilder: (context, index) {
                                  final l10n =
                                      AppLocalizations.of(context);
                                  final item = items[index];
                                  return LayoutBuilder(
                                      builder: (context, constraints) {
                                    return _FavoritePosterCard(
                                      showSmartAnalysis: smartAnalysisEnabled &&
                                          (item.type == 'Season' ||
                                              item.type == 'TV'),
                                      builder: (moreFlyoutController) =>
                                          MoviePoster(
                                    title: item.title,
                                    subtitle: buildPosterSubtitle(item, l10n),
                                    posterPath: item.effectivePoster,
                                    score: item.voteAverage,
                                    resolutions: item.mediaStream?.resolutions,
                                    isFavorite: item.isFavorite == 1,
                                    isWatched: (item.watched ?? 0) == 1,
                                    width: constraints.maxWidth,
                                    height: constraints.maxWidth * 3 / 2,
                                    scaleFactor: scaleFactor,
                                    type: item.type,
                                    guid: item.guid,
                                    trimId: item.trimId,
                                    onTap: () {
                                      // Push (instead of go) so the favorites
                                      // page keeps its scroll position on
                                      // return.
                                      if (item.type == 'TV') {
                                        context.push('/tv/${item.guid}');
                                      } else if (item.type == 'Season') {
                                        context.push('/tv/season/${item.guid}');
                                      } else if (item.type == 'Directory') {
                                        context.push('/folder/${item.guid}');
                                      } else if (item.type == 'LiveChannel') {
                                        // 直播频道没有可进的内容详情页：与播放
                                        // 按钮一致，点击非播放区域也直接进直播
                                        // 播放器。
                                        ref
                                            .read(navigationStackProvider
                                                .notifier)
                                            .playerSourcePath =
                                            GoRouterState.of(context)
                                                .uri
                                                .toString();
                                        context.push('/live/${item.guid}');
                                      } else {
                                        context.push('/movie/${item.guid}');
                                      }
                                    },
                                    onPlayTap:
                                        item.type == 'Directory'
                                            ? null
                                            : (origin) {
                                                // Record the source page for
                                                // the player's back button
                                                // (VOD and live).
                                                ref
                                                    .read(
                                                        navigationStackProvider
                                                            .notifier)
                                                    .playerSourcePath =
                                                    GoRouterState.of(context)
                                                        .uri
                                                        .toString();
                                                if (item.type ==
                                                    MediaType
                                                        .liveChannel.value) {
                                                  context
                                                      .push('/live/${item.guid}');
                                                } else {
                                                  context.push(
                                                    '/player/${item.guid}',
                                                    extra: origin,
                                                  );
                                                }
                                              },
                                    onFavoriteToggle: _handleFavoriteToggle,
                                    onWatchedToggle: _handleWatchedToggle,
                                    onMoreTap: smartAnalysisEnabled &&
                                                (item.type == 'Season' ||
                                                    item.type == 'TV') &&
                                                moreFlyoutController != null
                                        ? () => _showSmartAnalysisFlyout(
                                            item, moreFlyoutController)
                                        : null,
                                    moreFlyoutController: moreFlyoutController,
                                  ),
                                    );
                                  });
                                },
                              ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 收藏页单张海报卡。每张卡各持有一个 FlyoutController 并传给 MoviePoster 作为
/// 「更多」按钮的 flyout 锚点，因为 fluent_ui 的 FlyoutController 一次只能
/// attach 一个 target——共用会让菜单锚定到最后构建的那张卡上。
class _FavoritePosterCard extends StatefulWidget {
  final bool showSmartAnalysis;
  final Widget Function(FlyoutController? moreFlyoutController) builder;

  const _FavoritePosterCard({
    required this.showSmartAnalysis,
    required this.builder,
  });

  @override
  State<_FavoritePosterCard> createState() => _FavoritePosterCardState();
}

class _FavoritePosterCardState extends State<_FavoritePosterCard> {
  FlyoutController? _moreController;

  @override
  void initState() {
    super.initState();
    if (widget.showSmartAnalysis) {
      _moreController = FlyoutController();
    }
  }

  @override
  void didUpdateWidget(covariant _FavoritePosterCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showSmartAnalysis != widget.showSmartAnalysis) {
      _moreController?.dispose();
      _moreController =
          widget.showSmartAnalysis ? FlyoutController() : null;
    }
  }

  @override
  void dispose() {
    _moreController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(_moreController);
  }
}
