import 'dart:async';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    as cache_manager;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../navigation/poster_transition.dart';
import '../../shared/common/app_load_error_view.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../shared/common/content_area_clip.dart';
import '../../shared/common/episode_view_mode_toggle.dart';

import '../../../data/models/movie_detail_models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../data/models/episode_list_response.dart';
import '../../../data/models/season_list_response.dart';
import '../../../data/models/fly_narwhal/index.dart';
import '../../../data/storage/preferences_manager.dart';
import '../../../domain/entities/media_type.dart';
import '../../../providers/global_refresh.dart';
import '../../../providers/providers.dart';
import '../../../providers/season_analysis_status_controller.dart';
import '../../../providers/smart_analysis_controller.dart';
import '../../shared/common/fn_cached_image.dart';
import '../../shared/common/media_poster_placeholder.dart';
import '../../shared/cast_scroll_row.dart';
import '../../shared/glass_menu_flyout.dart';
import '../../shared/common/poster_resolution_tags.dart';
import '../../shared/common/scroll_row.dart';
import '../../shared/toast.dart';
import '../movie_detail/detail_components.dart';
import '../../shared/semi_icons.dart';
import 'tv_season_detail_view_model.dart';
import 'package:fly_narwhal/ui/shared/app_button.dart';
import '../../shared/g2_corner.dart';

String _buildImageUrl(String baseUrl, String path) {
  if (baseUrl.isEmpty || path.isEmpty) return '';
  final normalizedBaseUrl = baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;
  return '$normalizedBaseUrl/v/api/v1/sys/img$path';
}

const double _episodePosterHeight = 140;
const double _episodePosterWidth = _episodePosterHeight * 16 / 9;
const double _episodeCardSpacing = 16;
const double _episodeRowHeight = 244;
// Nudge the season selection dialog scrollbar right so it stops hugging the
// season cards' trailing edge (negative crossAxisMargin shifts right).
const double _seasonDialogScrollbarOffset = 8;

class TvSeasonDetailScreen extends ConsumerWidget {
  final String guid;

  const TvSeasonDetailScreen({super.key, required this.guid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Consume each global refresh request once for the current season page.
    ref.listen<GlobalRefreshRequest?>(
      currentGlobalRefreshRequestProvider,
      (_, next) {
        unawaited(
          ref.read(globalRefreshManagerProvider).handleRefresh(
                consumerId: 'tv-season-detail:$guid',
                request: next,
                onRefresh: () => ref
                    .read(tvSeasonDetailNotifierProvider(guid).notifier)
                    .refresh(),
              ),
        );
      },
    );
    final detailState = ref.watch(tvSeasonDetailNotifierProvider(guid));
    final prefsManager = ref.watch(preferencesManagerProvider);
    final baseUrl = prefsManager.getBaseUrl() ?? '';
    final token = prefsManager.getToken();
    final cookie = prefsManager.getCookie();
    final httpHeaders = token != null || (cookie != null && cookie.isNotEmpty)
        ? {
            'Authorization': ?token,
            if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
          }
        : null;
    final cacheManager = ref.watch(imageCacheManagerProvider);

    return ContentAreaClip(
      child: ScaffoldPage(
        padding: EdgeInsets.zero,
        content: detailState.when(
          data: (state) => _TvSeasonDetailContent(
            state: state,
            baseUrl: baseUrl,
            guid: guid,
            httpHeaders: httpHeaders,
            cacheManager: cacheManager,
            prefsManager: prefsManager,
          ),
          loading: () => const Center(child: AppLoadingProgressRing()),
          error: (error, stack) => AppLoadErrorView(
            error: error,
            onRetry: () => ref
                .read(tvSeasonDetailNotifierProvider(guid).notifier)
                .refresh(),
          ),
        ),
      ),
    );
  }
}

class _TvSeasonDetailContent extends ConsumerStatefulWidget {
  final TvSeasonDetailState state;
  final String baseUrl;
  final String guid;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;
  final PreferencesManager prefsManager;

  const _TvSeasonDetailContent({
    required this.state,
    required this.baseUrl,
    required this.guid,
    required this.httpHeaders,
    required this.cacheManager,
    required this.prefsManager,
  });

  @override
  ConsumerState<_TvSeasonDetailContent> createState() =>
      _TvSeasonDetailContentState();
}

class _TvSeasonDetailContentState
    extends ConsumerState<_TvSeasonDetailContent> {
  late final FlyoutController _moreController = FlyoutController();
  late final SeasonAnalysisStatusController _seasonAnalysisStatusController;

  final ScrollController _castScrollController = ScrollController();
  bool _castScrollRestoreDone = false;

  @override
  void initState() {
    super.initState();
    _seasonAnalysisStatusController =
        ref.read(seasonAnalysisStatusControllerProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Only poll when the Fly Narwhal backend service is fully configured
      if (!ref.read(settingsProvider).isFlyNarwhalServerAvailable) return;
      unawaited(
        _seasonAnalysisStatusController.startPolling(widget.guid),
      );
    });
  }

  /// Evicts this season's cached detail responses so re-entering the page
  /// always refetches instead of replaying the data source's 5-minute cache.
  ///
  /// Runs in [deactivate] rather than [dispose]: Riverpod has already torn this
  /// element's `ref` down by the time `dispose` runs, so reading a provider
  /// there throws `StateError: Cannot use "ref" after the widget was disposed`
  /// and aborts the unmount, leaving the tree half-finalized.
  @override
  void deactivate() {
    ref.read(mediaRemoteDataSourceProvider).invalidateDetailCache(widget.guid);
    super.deactivate();
  }

  @override
  void dispose() {
    _seasonAnalysisStatusController.stopPolling(
      widget.guid,
      notifyListeners: false,
    );
    _moreController.dispose();
    _castScrollController.dispose();
    super.dispose();
  }

  Future<void> _handleToggleWatched() async {
    final result = await ref
        .read(tvSeasonDetailNotifierProvider(widget.guid).notifier)
        .toggleWatched();
    if (!mounted) return;
    ref.read(toastManagerProvider.notifier).showToast(
          result.success
              ? result.message
              : AppLocalizations.of(context)
                  .toastOperationFailedReason(result.message),
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'watched:${widget.guid}',
        );
  }

  void _showDescriptionDialog(BuildContext context, ItemResponse item) {
    final l10n = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (_) => MediaDescriptionDialog(
        title: l10n.tvDetailDescriptionTitle,
        content: item.overview ?? l10n.mediaInfoNoOverview,
      ),
    );
  }

  Future<void> _handleAnalyzeSeason(ItemResponse item) async {
    final settings = ref.read(settingsProvider);
    // Guard: require full FlyNarwhal config before triggering analysis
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
    await ref
        .read(smartAnalysisControllerProvider.notifier)
        .analyzeSeason(widget.guid, item.tvTitle, item.seasonNumber);
  }

  /// Liquid glass variant of the "more" menu: the trigger button morphs into
  /// the menu panel expanding down and to the right.
  Widget _buildGlassMoreMenu(ItemResponse item, AppLocalizations l10n) {
    return Consumer(
      builder: (_, ref, _) {
        final submitting = ref.watch(
          smartAnalysisControllerProvider.select(
            (s) => s.isSubmitting(SmartAnalysisTargetType.season, widget.guid),
          ),
        );
        return PaintingGlassMenu(
          triggerBuilder: (_, toggle) => CircleIconButton(
            icon: FluentIcons.more,
            tooltip: l10n.actionMore,
            onPressed: toggle,
          ),
          items: [
            GlassMenuItem(
              key: const ValueKey('season-detail-smart-analysis'),
              title: l10n.tvDetailSmartAnalysis,
              titleStyle: paintingGlassMenuItemTitleStyle(context),
              enabled: !submitting,
              onTap: () => _handleAnalyzeSeason(item),
            ),
          ],
        );
      },
    );
  }

  void _showMoreFlyout(ItemResponse item) {
    if (_moreController.isOpen) {
      _moreController.close();
      return;
    }
    _moreController.showFlyout<void>(
      placementMode: FlyoutPlacementMode.bottomCenter,
      builder: (context) => GlassMenuFlyout(
        items: [
          MenuFlyoutItem(
            key: const ValueKey('season-detail-smart-analysis'),
            text: Text(AppLocalizations.of(context).tvDetailSmartAnalysis),
            onPressed: ref.read(smartAnalysisControllerProvider).isSubmitting(
                      SmartAnalysisTargetType.season,
                      widget.guid,
                    )
                ? null
                : () {
                    Flyout.of(context).close();
                    _handleAnalyzeSeason(item);
                  },
          ),
        ],
      ),
    );
  }

  String _buildSeasonStatusText() {
    final l10n = AppLocalizations.of(context);
    // Subscribe to this season's entry only: other seasons poll through the
    // same controller, and their updates must not rebuild this page.
    final entry = ref.watch(
      seasonAnalysisStatusControllerProvider
          .select((entries) => entries[widget.guid]),
    );
    if (entry == null ||
        entry.phase == SeasonAnalysisViewPhase.initial ||
        entry.phase == SeasonAnalysisViewPhase.loading) {
      return l10n.tvDetailAnalysisFetching;
    }
    if (entry.phase == SeasonAnalysisViewPhase.notDetected) {
      return l10n.tvDetailAnalysisNotDetected;
    }
    if (entry.phase == SeasonAnalysisViewPhase.failed) {
      return l10n.tvDetailAnalysisFailed;
    }
    return switch (entry.status) {
      AnalysisStatus.preparing => l10n.tvDetailAnalysisPreparing,
      AnalysisStatus.pending => l10n.tvDetailAnalysisPending,
      AnalysisStatus.inProgress => l10n.tvDetailAnalysisInProgress,
      AnalysisStatus.partialSuccess => l10n.tvDetailAnalysisPartialSuccess,
      AnalysisStatus.completed => l10n.tvDetailAnalysisCompleted,
      AnalysisStatus.failed => l10n.tvDetailAnalysisStatusFailed,
      null => l10n.tvDetailAnalysisFailed,
    };
  }

  String _buildPlayButtonText() {
    final l10n = AppLocalizations.of(context);
    final playInfo = widget.state.playInfo;
    if (playInfo == null) return l10n.actionPlay;
    return l10n.tvDetailEpisodeNumber('${playInfo.item.episodeNumber}');
  }

  /// When this page is re-entered by going back from a cast member's person
  /// detail page, scroll the cast row so that member is positioned at the
  /// leading edge again — mirroring the fnOS Web behavior.
  void _maybeRestoreCastScroll() {
    if (_castScrollRestoreDone) return;
    final target = ref.read(castScrollReturnTargetProvider);
    if (target == null) return;
    if (Uri.parse(target.mediaPath).path != '/tv/season/${widget.guid}') {
      return;
    }
    final index = widget.state.personList
        .indexWhere((p) => p.personGuid == target.personGuid);
    _castScrollRestoreDone = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(castScrollReturnTargetProvider.notifier).state = null;
      if (index < 0 || !_castScrollController.hasClients) return;
      final position = _castScrollController.position;
      final offset =
          index * (CastScrollRow.itemWidth + CastScrollRow.defaultItemSpacing);
      _castScrollController.jumpTo(
        offset.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final item = widget.state.item;
    if (item == null) {
      return Center(
          child: Text(AppLocalizations.of(context).tvDetailSeasonNotFound));
    }

    _maybeRestoreCastScroll();

    // Start or stop polling when the Fly Narwhal server availability changes
    ref.listen<bool>(
      settingsProvider.select((s) => s.isFlyNarwhalServerAvailable),
      (previous, next) {
        if (previous == next) return;
        if (next) {
          unawaited(
            _seasonAnalysisStatusController.startPolling(widget.guid),
          );
        } else {
          _seasonAnalysisStatusController.stopPolling(widget.guid);
        }
      },
    );

    ref.listen<AsyncValue<String>?>(
      smartAnalysisControllerProvider.select(
        (state) => state.submissionFor(
          SmartAnalysisTargetType.season,
          widget.guid,
        ),
      ),
      (previous, next) {
        if (next == null || identical(previous, next)) return;
        if (next.isLoading) {
          // Immediate feedback while the slow collection/submit runs (KMP parity).
          ref.read(toastManagerProvider.notifier).showToast(
                AppLocalizations.of(context).smartAnalysisQueuedLoading,
                type: ToastType.success,
                category: 'smart-analysis:season:${widget.guid}',
              );
          return;
        }
        next.when(
          data: (message) {
            ref.read(toastManagerProvider.notifier).showToast(
                  message,
                  type: ToastType.success,
                  category: 'smart-analysis:season:${widget.guid}:result',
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
                  category: 'smart-analysis:season:${widget.guid}:result',
                );
          },
        );
      },
    );

    final windowHeight = MediaQuery.of(context).size.height;
    final pixelRatio = MediaQuery.of(context).devicePixelRatio;
    // Round header height to physical pixels to avoid a 1px seam between the
    // backdrop image and the gradient overlay at fractional DPI boundaries.
    final headerHeight =
        (windowHeight * 0.5 * pixelRatio).roundToDouble() / pixelRatio;
    // Also snap the width so the header Stack has integer-physical-pixel
    // dimensions on both axes, preventing a 1px seam on the left/right edges.
    final headerWidth =
        (MediaQuery.of(context).size.width * pixelRatio).roundToDouble() /
            pixelRatio;
    final posterUrl = _buildImageUrl(widget.baseUrl, item.posters);
    // Header backdrop source mirrors the web season page: the parent TV item's
    // backdrops (seasons usually have none of their own), falling back to the
    // season's own images only if the parent has nothing.
    final parentItem = widget.state.parentItem;
    final backdropPath = (parentItem?.backdrops?.isNotEmpty ?? false)
        ? parentItem!.backdrops!
        : (item.backdrops?.isNotEmpty ?? false)
            ? item.backdrops!
            : item.posters;
    final backdropUrl = _buildImageUrl(widget.baseUrl, backdropPath);
    final isWatched = item.isWatched == 1;
    final textColor = FluentTheme.of(context).typography.body?.color;
    final resolvedTextColor = textColor ?? Colors.white;

    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SizedBox(
                width: headerWidth,
                height: headerHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (backdropUrl.isNotEmpty)
                      ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: Image(
                          image: fnCachedImageProvider(ref, backdropUrl),
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.06),
                            Colors.black.withValues(alpha: 0.2),
                            Colors.black.withValues(alpha: 0.4),
                            FluentTheme.of(context).scaffoldBackgroundColor,
                          ],
                          stops: const [0.0, 0.48, 0.72, 1.0],
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.08),
                      ),
                    ),
                    Positioned(
                      left: 48,
                      bottom: 24,
                      right: 48,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (posterUrl.isNotEmpty)
                            Container(
                              decoration: g2Decoration(
                                borderRadius: BorderRadius.circular(16),
                                shadows: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.28),
                                    blurRadius: 24,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: G2ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  width: 180,
                                  height: 270,
                                  decoration: g2Decoration(
                                    side: BorderSide(
                                      color:
                                          Colors.white.withValues(alpha: 0.2),
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: CachedNetworkImage(
                                    imageUrl: posterUrl,
                                    httpHeaders: widget.httpHeaders,
                                    cacheManager: widget.cacheManager,
                                    fit: BoxFit.cover,
                                    errorWidget: (context, url, error) =>
                                        Container(
                                      color: Colors.grey[40],
                                      alignment: Alignment.center,
                                      child: const MediaPosterPlaceholder(
                                        type: MediaType.episode,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(width: 24),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.tvTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: FluentTheme.of(context)
                                      .typography
                                      .titleLarge
                                      ?.copyWith(
                                        fontSize: 48,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.white,
                                        height: 1.2,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  item.title,
                                  style: FluentTheme.of(context)
                                      .typography
                                      .subtitle
                                      ?.copyWith(
                                        fontSize: 24,
                                        color:
                                            Colors.white.withValues(alpha: 0.8),
                                      ),
                                ),
                                const SizedBox(height: 12),
                                _buildTags(context, item),
                                const SizedBox(height: 8),
                                // Only show smart analysis status when the backend service is fully configured
                                if (ref
                                    .watch(settingsProvider)
                                    .isFlyNarwhalServerAvailable) ...[
                                  Text(
                                    AppLocalizations.of(context)
                                        .tvDetailSmartAnalysisStatus(
                                            _buildSeasonStatusText()),
                                    key: const ValueKey(
                                      'season-analysis-status',
                                    ),
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.8),
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                ],
                                _buildActionButtons(
                                  context,
                                  item,
                                  isWatched,
                                  textColor,
                                  resolvedTextColor,
                                ),
                                if (item.overview != null &&
                                    item.overview!.isNotEmpty) ...[
                                  const SizedBox(height: 18),
                                  ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 920),
                                    child: MediaDescription(
                                      overview: item.overview!,
                                      onMore: () =>
                                          _showDescriptionDialog(context, item),
                                      isSeason: true,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 8, 32, 24),
                child: _EpisodeListSection(
                  episodes: widget.state.episodeList,
                  playInfo: widget.state.playInfo,
                  seasonList: widget.state.seasonList,
                  currentSeasonGuid: widget.guid,
                  tvTitle: item.tvTitle,
                  baseUrl: widget.baseUrl,
                  httpHeaders: widget.httpHeaders,
                  cacheManager: widget.cacheManager,
                  prefsManager: widget.prefsManager,
                  userGuid: ref.watch(currentUserGuidProvider),
                  onEpisodePlay: (episode, origin) {
                    // Navigate to player screen for this episode
                    ref
                        .read(navigationStackProvider.notifier)
                        .playerSourcePath = '/tv/season/${widget.guid}';
                    context.push(
                      '/player/${episode.guid}',
                      extra: origin,
                    );
                  },
                  onEpisodeOpenDetail: (episode) {
                    // 点击海报空白区/标题区进入集详情页（复刻 Web）。
                    context.go('/tv/episode/${episode.guid}');
                  },
                  onFavoriteToggle: (guid, isFavorite) {
                    return ref
                        .read(tvSeasonDetailNotifierProvider(widget.guid)
                            .notifier)
                        .toggleEpisodeFavorite(guid, isFavorite);
                  },
                  onWatchedToggle: (guid, isWatched) {
                    return ref
                        .read(tvSeasonDetailNotifierProvider(widget.guid)
                            .notifier)
                        .toggleEpisodeWatched(guid, isWatched);
                  },
                ),
              ),
            ),
            if (widget.state.personList.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: CastScrollRow(
                    persons: widget.state.personList,
                    baseUrl: widget.baseUrl,
                    httpHeaders: widget.httpHeaders,
                    cacheManager: widget.cacheManager,
                    controller: _castScrollController,
                  ),
                ),
              ),
            if (item.imdbId != null && item.imdbId!.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(48, 24, 48, 48),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ImdbLink(imdbId: item.imdbId!),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildTags(BuildContext context, ItemResponse item) {
    // The web season detail header shows only score + year — no "共 x 集" tag,
    // so we deliberately omit the episode-count tag here to mirror the web.
    final List<Widget> items = [];

    final voteAverage = double.tryParse(item.voteAverage) ?? 0.0;
    if (voteAverage > 0) {
      items.add(Text(
        AppLocalizations.of(context)
            .tvDetailScore(voteAverage.toStringAsFixed(1)),
        style: const TextStyle(
          color: Color(0xFFFACC15),
          fontSize: 14,
        ),
      ));
    }

    if (item.airDate != null && item.airDate!.length >= 4) {
      items.add(Text(
        item.airDate!.substring(0, 4),
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.8),
          fontSize: 14,
        ),
      ));
    }

    final List<Widget> displayItems = [];
    for (int i = 0; i < items.length; i++) {
      displayItems.add(items[i]);
      if (i < items.length - 1) {
        displayItems.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          child: Text(
            '/',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.5),
              fontSize: 14,
            ),
          ),
        ));
      }
    }

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 8,
      children: displayItems,
    );
  }

  Widget _buildActionButtons(
    BuildContext context,
    ItemResponse item,
    bool isWatched,
    Color? textColor,
    Color resolvedTextColor,
  ) {
    final l10n = AppLocalizations.of(context);
    final accent = overlayAccentColor(context, fallback: kAccentColor);
    final playInfo = widget.state.playInfo;
    final playButtonText = _buildPlayButtonText();

    // The action buttons share one Impeller backdrop read.
    return GlassBackdropGroup(
      child: Row(
        children: [
          DetailPlayButton(
            text: playButtonText,
            onPressed: (origin) async {
              if (playInfo != null) {
                final targetGuid = playInfo.item.guid.isNotEmpty
                    ? playInfo.item.guid
                    : widget.guid;
                ref.read(navigationStackProvider.notifier).playerSourcePath =
                    '/tv/season/${widget.guid}';
                context.push('/player/$targetGuid', extra: origin);
              }
            },
          ),
          const SizedBox(width: 16),
          CircleIconButton(
            icon: FluentIcons.check_mark,
            iconColor: isWatched ? accent : textColor,
            iconWidget: SvgPicture.asset(
              item.isWatched == 1
                  ? 'assets/images/watched_fill.svg'
                  : 'assets/images/watched.svg',
              width: 22,
              height: 22,
              colorFilter: ColorFilter.mode(
                isWatched ? accent : resolvedTextColor,
                BlendMode.srcIn,
              ),
            ),
            tooltip: item.isWatched == 1
                ? l10n.actionMarkUnwatched
                : l10n.actionMarkWatched,
            onPressed: _handleToggleWatched,
          ),
          if (ref.watch(settingsProvider).flyNarwhalServerEnabled) ...[
            const SizedBox(width: 16),
            if (OverlayGlass.of(context))
              _buildGlassMoreMenu(item, l10n)
            else
              FlyoutTarget(
                controller: _moreController,
                child: CircleIconButton(
                  icon: FluentIcons.more,
                  tooltip: l10n.actionMore,
                  onPressed: () => _showMoreFlyout(item),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _EpisodeListSection extends StatefulWidget {
  final List<EpisodeListResponse> episodes;
  final PlayInfoResponse? playInfo;
  final List<SeasonListResponse> seasonList;
  final String currentSeasonGuid;
  final String tvTitle;
  final String baseUrl;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;
  final PreferencesManager prefsManager;
  final String? userGuid;
  final void Function(EpisodeListResponse, PosterOrigin?) onEpisodePlay;
  final ValueChanged<EpisodeListResponse> onEpisodeOpenDetail;
  final Future<bool> Function(String guid, bool isFavorite) onFavoriteToggle;
  final Future<bool> Function(String guid, bool isWatched) onWatchedToggle;

  const _EpisodeListSection({
    required this.episodes,
    required this.playInfo,
    required this.seasonList,
    required this.currentSeasonGuid,
    required this.tvTitle,
    required this.baseUrl,
    required this.httpHeaders,
    required this.cacheManager,
    required this.prefsManager,
    this.userGuid,
    required this.onEpisodePlay,
    required this.onEpisodeOpenDetail,
    required this.onFavoriteToggle,
    required this.onWatchedToggle,
  });

  @override
  State<_EpisodeListSection> createState() => _EpisodeListSectionState();
}

class _EpisodeListSectionState extends State<_EpisodeListSection> {
  late final ScrollController _scrollController = ScrollController();
  int? _lastPositionedEpisodeNumber;
  // 视图模式：'card' | 'button'，初始从持久化读取，镜像 Web playlist view_type。
  late bool _isButtonView;

  @override
  void initState() {
    super.initState();
    _isButtonView = widget.prefsManager.getEpisodeListViewType(
          userGuid: widget.userGuid,
        ) ==
        'button';
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _positionToCurrentEpisode());
  }

  @override
  void didUpdateWidget(covariant _EpisodeListSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episodes != widget.episodes ||
        oldWidget.playInfo != widget.playInfo) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _positionToCurrentEpisode());
    }
  }

  void _positionToCurrentEpisode() {
    if (!_scrollController.hasClients || widget.episodes.isEmpty) return;
    final currentEpisodeNumber = widget.playInfo?.item.episodeNumber;
    if (currentEpisodeNumber == null ||
        _lastPositionedEpisodeNumber == currentEpisodeNumber) {
      return;
    }
    final currentEpisodeIndex = widget.episodes.indexWhere(
      (episode) => episode.episodeNumber == currentEpisodeNumber,
    );
    if (currentEpisodeIndex < 0) return;
    final targetOffset =
        currentEpisodeIndex * (_episodePosterWidth + _episodeCardSpacing);
    final maxExtent = _scrollController.position.maxScrollExtent;
    _scrollController.jumpTo(targetOffset.clamp(0, maxExtent));
    _lastPositionedEpisodeNumber = currentEpisodeNumber;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String _buildSeasonSelectorLabel() {
    final l10n = AppLocalizations.of(context);
    final currentSeason = widget.seasonList.firstWhere(
      (s) => s.guid == widget.currentSeasonGuid,
      orElse: () => widget.seasonList.isNotEmpty
          ? widget.seasonList.first
          : throw StateError('season list is empty'),
    );
    if (currentSeason.seasonNumber > 0) {
      return l10n.tvDetailSeasonNumber('${currentSeason.seasonNumber}');
    }
    final title = currentSeason.title.trim();
    return title.isNotEmpty ? title : l10n.tvDetailUnknownSeason;
  }

  void _showSeasonSelectionDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => _SeasonSelectionDialog(
        tvTitle: widget.tvTitle,
        seasons: widget.seasonList,
        currentSeasonGuid: widget.currentSeasonGuid,
        baseUrl: widget.baseUrl,
        httpHeaders: widget.httpHeaders,
        cacheManager: widget.cacheManager,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.episodes.isEmpty) {
      return const SizedBox.shrink();
    }
    final currentEpisodeNumber = widget.playInfo?.item.episodeNumber;
    final hasMultipleSeasons = widget.seasonList.length > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (hasMultipleSeasons)
              _SeasonSelectorButton(
                key: const ValueKey('season-selector-button'),
                label: _buildSeasonSelectorLabel(),
                onPressed: () => _showSeasonSelectionDialog(context),
              )
            else
              Expanded(
                child: Text(
                  AppLocalizations.of(context).tvDetailEpisodeSectionTitle,
                  style: FluentTheme.of(context).typography.subtitle?.copyWith(
                        fontWeight: FontWeight.normal,
                        fontSize: 20,
                      ),
                ),
              ),
            if (hasMultipleSeasons) const Spacer(),
            EpisodeViewModeToggle(
              isButtonView: _isButtonView,
              onChanged: _handleToggleView,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_isButtonView)
          _EpisodeButtonGrid(
            episodes: widget.episodes,
            currentEpisodeNumber: currentEpisodeNumber,
            // 序号视图点击某集进入集详情页（与卡片视图点击海报空白区一致）。
            onEpisodeTap: widget.onEpisodeOpenDetail,
          )
        else
          ScrollRow(
            controller: _scrollController,
            height: _episodeRowHeight,
            itemCount: widget.episodes.length,
            itemSpacing: _episodeCardSpacing,
            scrollFactor: 0.9,
            itemBuilder: (context, index) {
              final episode = widget.episodes[index];
              return _EpisodeCard(
                episode: episode,
                baseUrl: widget.baseUrl,
                httpHeaders: widget.httpHeaders,
                cacheManager: widget.cacheManager,
                isCurrent: episode.episodeNumber == currentEpisodeNumber,
                onPlay: (origin) => widget.onEpisodePlay(episode, origin),
                onOpenDetail: () => widget.onEpisodeOpenDetail(episode),
                onFavoriteToggle: (currentState) =>
                    widget.onFavoriteToggle(episode.guid, currentState),
                onWatchedToggle: (currentState) =>
                    widget.onWatchedToggle(episode.guid, currentState),
              );
            },
          ),
      ],
    );
  }

  void _handleToggleView(bool isButtonView) {
    if (_isButtonView == isButtonView) return;
    setState(() => _isButtonView = isButtonView);
    widget.prefsManager.saveEpisodeListViewType(
      isButtonView ? 'button' : 'card',
      userGuid: widget.userGuid,
    );
  }
}

class _EpisodeCard extends StatefulWidget {
  final EpisodeListResponse episode;
  final String baseUrl;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;
  final bool isCurrent;
  final ValueChanged<PosterOrigin?> onPlay;
  final VoidCallback onOpenDetail;
  final Future<bool> Function(bool currentState) onFavoriteToggle;
  final Future<bool> Function(bool currentState) onWatchedToggle;

  const _EpisodeCard({
    required this.episode,
    required this.baseUrl,
    required this.httpHeaders,
    required this.cacheManager,
    required this.isCurrent,
    required this.onPlay,
    required this.onOpenDetail,
    required this.onFavoriteToggle,
    required this.onWatchedToggle,
  });

  @override
  State<_EpisodeCard> createState() => _EpisodeCardState();
}

class _EpisodeCardState extends State<_EpisodeCard> {
  bool _hovered = false;
  final _coverKey = GlobalKey();
  bool _isPlayButtonHovered = false;
  bool _isFavorite = false;
  bool _isWatched = false;
  final FlyoutController _moreController = FlyoutController();

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.episode.isFavorite == 1;
    _isWatched = widget.episode.watched == 1;
  }

  @override
  void didUpdateWidget(covariant _EpisodeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episode.isFavorite != widget.episode.isFavorite) {
      _isFavorite = widget.episode.isFavorite == 1;
    }
    if (oldWidget.episode.watched != widget.episode.watched) {
      _isWatched = widget.episode.watched == 1;
    }
  }

  @override
  void dispose() {
    _moreController.dispose();
    super.dispose();
  }

  Future<void> _handleFavoriteToggle() async {
    final previousValue = _isFavorite;
    setState(() => _isFavorite = !previousValue);
    final success = await widget.onFavoriteToggle(previousValue);
    if (!mounted || success) return;
    setState(() => _isFavorite = previousValue);
  }

  Future<void> _handleWatchedToggle() async {
    final previousValue = _isWatched;
    setState(() => _isWatched = !previousValue);
    final success = await widget.onWatchedToggle(previousValue);
    if (!mounted || success) return;
    setState(() => _isWatched = previousValue);
  }

  void _showMoreFlyout() {
    if (_moreController.isOpen) {
      _moreController.close();
      return;
    }
    final l10n = AppLocalizations.of(context);
    _moreController.showFlyout<void>(
      placementMode: FlyoutPlacementMode.bottomCenter,
      builder: (context) => GlassMenuFlyout(
        items: [
          MenuFlyoutItem(
            text: Text(l10n.tvDetailPlayEpisode),
            onPressed: () {
              Flyout.of(context).close();
              widget.onPlay(null);
            },
          ),
          MenuFlyoutItem(
            text: Text(_isWatched
                ? l10n.actionMarkUnwatched
                : l10n.actionMarkWatched),
            onPressed: () {
              Flyout.of(context).close();
              _handleWatchedToggle();
            },
          ),
          MenuFlyoutItem(
            text: Text(_isFavorite
                ? l10n.actionFavoriteRemove
                : l10n.actionFavoriteAdd),
            onPressed: () {
              Flyout.of(context).close();
              _handleFavoriteToggle();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final l10n = AppLocalizations.of(context);
    final posterUrl = widget.episode.poster != null
        ? _buildImageUrl(widget.baseUrl, widget.episode.poster!)
        : '';
    final borderColor = _hovered
        ? Colors.white.withValues(alpha: 0.3)
        : Colors.white.withValues(alpha: 0.1);
    final playButtonSize = _isPlayButtonHovered ? 56.0 : 48.0;
    // Web's episode card lifts the play button 12px above the card's vertical
    // center (play-mask__btn--with-offset), leaving room above the icon row.
    const playButtonOffset = -12.0;
    const actionBottom = 8.0;
    final progress = widget.episode.duration > 0
        ? (widget.episode.ts / widget.episode.duration).clamp(0.0, 1.0)
        : 0.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onOpenDetail,
        child: SizedBox(
          width: _episodePosterWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                height: _episodePosterHeight,
                width: _episodePosterWidth,
                decoration: g2Decoration(
                  side: BorderSide(
                    color: borderColor,
                    width: 1,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: G2ClipRRect(
                        key: _coverKey,
                        borderRadius: BorderRadius.circular(7),
                        child: posterUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: posterUrl,
                                httpHeaders: widget.httpHeaders,
                                cacheManager: widget.cacheManager,
                                fit: BoxFit.cover,
                                errorWidget: (context, url, error) => Container(
                                  color: Colors.grey[40],
                                  alignment: Alignment.center,
                                  child: const MediaPosterPlaceholder(
                                    type: MediaType.episode,
                                  ),
                                ),
                              )
                            : Container(
                                color: Colors.grey[40],
                                alignment: Alignment.center,
                                child: const MediaPosterPlaceholder(
                                  type: MediaType.episode,
                                ),
                              ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _hovered ? 0 : 1,
                        child: Container(
                          height: 76,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [
                                const Color(0xFF1C1C1C).withValues(alpha: 0.8),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 6,
                      bottom: 11,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _hovered ? 0 : 1,
                        child: PosterResolutionTags(
                          resolutions: widget.episode.mediaStream.resolutions,
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _hovered ? 1 : 0,
                        child: DecoratedBox(
                          decoration: g2Decoration(
                            color: const Color(0xFF1C1C1C).withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: SizedBox(
                        height: 3,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(
                              color: Colors.white.withValues(alpha: 0.05),
                            ),
                            if (progress > 0)
                              FractionallySizedBox(
                                widthFactor: progress,
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  color: const Color(0xFF2073DF),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.center,
                      child: Transform.translate(
                        offset: const Offset(0, playButtonOffset),
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 200),
                          opacity: _hovered ? 1 : 0,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            onEnter: (_) =>
                                setState(() => _isPlayButtonHovered = true),
                            onExit: (_) =>
                                setState(() => _isPlayButtonHovered = false),
                            child: GestureDetector(
                              key: ValueKey('episode-play-${widget.episode.guid}'),
                              onTap: () => widget.onPlay(PosterOrigin.capture(
                                _coverKey,
                                posterUrl,
                                7,
                              )),
                              behavior: HitTestBehavior.opaque,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: playButtonSize,
                                height: playButtonSize,
                                alignment: Alignment.center,
                                child: SvgPicture.asset(
                                  'assets/images/play_circle.svg',
                                  width: playButtonSize,
                                  height: playButtonSize,
                                  colorFilter: const ColorFilter.mode(
                                    Colors.white,
                                    BlendMode.srcIn,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: actionBottom,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _hovered ? 1 : 0,
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _EpisodePosterActionButton(
                                svgAssetPath: _isWatched
                                    ? 'assets/images/watched_fill.svg'
                                    : 'assets/images/watched.svg',
                                isActive: _isWatched,
                                activeColor: overlayAccentColor(
                                  context,
                                  fallback: const Color(0xFF2173DF),
                                ),
                                onPressed: _handleWatchedToggle,
                              ),
                              const SizedBox(width: 12),
                              _EpisodePosterActionButton(
                                svgAssetPath: _isFavorite
                                    ? 'assets/images/favorite_fill.svg'
                                    : 'assets/images/favorite.svg',
                                isActive: _isFavorite,
                                activeColor: const Color(0xFFFF0420),
                                onPressed: _handleFavoriteToggle,
                              ),
                              const SizedBox(width: 12),
                              FlyoutTarget(
                                controller: _moreController,
                                child: _EpisodePosterActionButton(
                                  icon: FluentIcons.more,
                                  isActive: false,
                                  activeColor: Colors.white,
                                  onPressed: _showMoreFlyout,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.tvDetailEpisodeNumberTitle(
                            '${widget.episode.episodeNumber}',
                            widget.episode.title),
                        style: theme.typography.bodyStrong?.copyWith(
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.episode.overview?.trim().isNotEmpty == true
                            ? widget.episode.overview!.trim()
                            : l10n.tvDetailEpisodeNoneOverview,
                        style: theme.typography.caption?.copyWith(
                          color: theme.typography.caption?.color
                              ?.withValues(alpha: 0.78),
                          fontSize: 14,
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      const Spacer(),
                      Row(
                        children: [
                          Text(
                            widget.episode.runtime != null &&
                                    widget.episode.runtime! > 0
                                ? l10n.tvDetailEpisodeRuntime(
                                    '${widget.episode.runtime}')
                                : l10n.tvDetailRuntimeUnknown,
                            style: theme.typography.caption?.copyWith(
                              fontSize: 12,
                              color: theme.typography.caption?.color
                                  ?.withValues(alpha: 0.65),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EpisodePosterActionButton extends StatefulWidget {
  final IconData? icon;
  final String? svgAssetPath;
  final bool isActive;
  final Color activeColor;
  final VoidCallback onPressed;

  const _EpisodePosterActionButton({
    this.icon,
    this.svgAssetPath,
    required this.isActive,
    required this.activeColor,
    required this.onPressed,
  });

  @override
  State<_EpisodePosterActionButton> createState() =>
      _EpisodePosterActionButtonState();
}

class _EpisodePosterActionButtonState
    extends State<_EpisodePosterActionButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 36,
          height: 36,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _isHovered
                      ? Colors.black.withValues(alpha: 0.5)
                      : Colors.transparent,
                  shape: BoxShape.circle,
                ),
              ),
              if (widget.svgAssetPath != null)
                SvgPicture.asset(
                  widget.svgAssetPath!,
                  width: 20,
                  height: 20,
                  colorFilter: ColorFilter.mode(
                    widget.isActive ? widget.activeColor : Colors.white,
                    BlendMode.srcIn,
                  ),
                )
              else if (widget.icon != null)
                Icon(
                  widget.icon,
                  size: 20,
                  color: widget.isActive ? widget.activeColor : Colors.white,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 序号按钮视图，镜像 Web 端 `grid-cols-[repeat(auto-fill,52px)] gap-2` 的
/// 52×52 方形数字按钮网格。当前集高亮，未知集号（片花/预告等）按标题展示。
class _EpisodeButtonGrid extends StatefulWidget {
  final List<EpisodeListResponse> episodes;
  final int? currentEpisodeNumber;
  final ValueChanged<EpisodeListResponse> onEpisodeTap;

  const _EpisodeButtonGrid({
    required this.episodes,
    required this.currentEpisodeNumber,
    required this.onEpisodeTap,
  });

  @override
  State<_EpisodeButtonGrid> createState() => _EpisodeButtonGridState();
}

class _EpisodeButtonGridState extends State<_EpisodeButtonGrid> {
  @override
  Widget build(BuildContext context) {
    final currentEpisodeNumber = widget.currentEpisodeNumber;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final episode in widget.episodes)
          _EpisodeNumberButton(
            episode: episode,
            isCurrent: episode.episodeNumber == currentEpisodeNumber,
            onTap: () => widget.onEpisodeTap(episode),
          ),
      ],
    );
  }
}

class _EpisodeNumberButton extends StatefulWidget {
  final EpisodeListResponse episode;
  final bool isCurrent;
  final VoidCallback onTap;

  const _EpisodeNumberButton({
    required this.episode,
    required this.isCurrent,
    required this.onTap,
  });

  @override
  State<_EpisodeNumberButton> createState() => _EpisodeNumberButtonState();
}

class _EpisodeNumberButtonState extends State<_EpisodeNumberButton> {
  bool _hovered = false;

  String get _label {
    final number = widget.episode.episodeNumber;
    if (number > 0) return '$number';
    final title = widget.episode.title.trim();
    return title.isNotEmpty ? title : '?';
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final textColor = theme.typography.body?.color ?? Colors.white;
    final hasNumber = widget.episode.episodeNumber > 0;
    final accent = overlayAccentColor(
      context,
      fallback: const Color(0xFF2173DF),
    );

    final Color background;
    final Color border;
    final Color labelColor;
    if (widget.isCurrent) {
      background = accent;
      border = accent;
      labelColor = foregroundOnAccent(accent);
    } else if (_hovered) {
      background = textColor.withValues(alpha: 0.08);
      border = textColor.withValues(alpha: 0.3);
      labelColor = textColor;
    } else {
      background = Colors.transparent;
      border = textColor.withValues(alpha: 0.12);
      labelColor = textColor;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: g2Decoration(
            color: background,
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: border),
          ),
          child: Text(
            _label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.typography.body?.copyWith(
              fontSize: hasNumber ? 14 : 11,
              color: labelColor,
            ),
          ),
        ),
      ),
    );
  }
}

/// 分季切换按钮：镜像 Web 端剧集详情页「第 x 季 ⌄」胶囊下拉入口。
class _SeasonSelectorButton extends StatefulWidget {
  final String label;
  final VoidCallback onPressed;

  const _SeasonSelectorButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  @override
  State<_SeasonSelectorButton> createState() => _SeasonSelectorButtonState();
}

class _SeasonSelectorButtonState extends State<_SeasonSelectorButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final textColor = theme.typography.body?.color ?? Colors.white;
    final borderColor = textColor.withValues(alpha: _hovered ? 0.3 : 0.15);
    final backgroundColor =
        _hovered ? textColor.withValues(alpha: 0.06) : Colors.transparent;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: g2Decoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                style: TextStyle(
                  color: textColor,
                  fontSize: 15,
                ),
              ),
              const SizedBox(width: 8),
              SemiIcons.chevronDown(
                size: 16,
                color: textColor.withValues(alpha: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 选季弹窗：参考「剧集简介」弹窗（MediaDescriptionDialog）的 ContentDialog
/// 样式，列出父剧集下的所有季，点击切换到对应季页面。
class _SeasonSelectionDialog extends StatefulWidget {
  final String tvTitle;
  final List<SeasonListResponse> seasons;
  final String currentSeasonGuid;
  final String baseUrl;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;

  const _SeasonSelectionDialog({
    required this.tvTitle,
    required this.seasons,
    required this.currentSeasonGuid,
    required this.baseUrl,
    this.httpHeaders,
    required this.cacheManager,
  });

  @override
  State<_SeasonSelectionDialog> createState() => _SeasonSelectionDialogState();
}

class _SeasonSelectionDialogState extends State<_SeasonSelectionDialog> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String _buildSeasonLabel(SeasonListResponse season) {
    final l10n = AppLocalizations.of(context);
    if (season.seasonNumber > 0) {
      return l10n.tvDetailSeasonNumber('${season.seasonNumber}');
    }
    final title = season.title.trim();
    return title.isNotEmpty ? title : l10n.tvDetailUnknownSeason;
  }

  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              AppLocalizations.of(context).tvDetailSeasonTitleSummary(
                  widget.tvTitle, '${widget.seasons.length}'),
              style: FluentTheme.of(context).typography.subtitle,
            ),
          ),
          AppIconButton(
            icon: const Icon(FluentIcons.chrome_close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      // On macOS the app's ScrollBehavior attaches a CupertinoScrollbar, which
      // hard-codes its cross-axis margin and ignores ScrollbarThemeData.
      // Disable that scrollbar and attach a fluent Scrollbar so crossAxisMargin
      // can nudge the thumb right, off the season cards' trailing edge.
      content: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Scrollbar(
          // Desktop scroll views do not attach to the PrimaryScrollController,
          // so the scrollbar needs an explicit controller.
          controller: _scrollController,
          // Match the CupertinoScrollbar's show-while-scrolling-then-fade
          // behavior; fluent Scrollbar defaults to an always-visible thumb.
          thumbVisibility: false,
          style: const ScrollbarThemeData(
            crossAxisMargin: -_seasonDialogScrollbarOffset,
            hoveringCrossAxisMargin: -_seasonDialogScrollbarOffset,
          ),
          child: SingleChildScrollView(
            controller: _scrollController,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final season in widget.seasons)
                  _SeasonSelectionItem(
                    season: season,
                    posterUrl:
                        _buildImageUrl(widget.baseUrl, season.poster ?? ''),
                    httpHeaders: widget.httpHeaders,
                    cacheManager: widget.cacheManager,
                    label: _buildSeasonLabel(season),
                    isCurrent: season.guid == widget.currentSeasonGuid,
                    onTap: () {
                      Navigator.of(context).pop();
                      context.go('/tv/season/${season.guid}');
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    ).withOverlayGlass();
  }
}

class _SeasonSelectionItem extends StatefulWidget {
  final SeasonListResponse season;
  final String posterUrl;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;
  final String label;
  final bool isCurrent;
  final VoidCallback onTap;

  const _SeasonSelectionItem({
    required this.season,
    required this.posterUrl,
    this.httpHeaders,
    required this.cacheManager,
    required this.label,
    required this.isCurrent,
    required this.onTap,
  });

  @override
  State<_SeasonSelectionItem> createState() => _SeasonSelectionItemState();
}

class _SeasonSelectionItemState extends State<_SeasonSelectionItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final l10n = AppLocalizations.of(context);
    final textColor = theme.typography.body?.color ?? Colors.white;
    final voteAverage = double.tryParse(widget.season.voteAverage) ?? 0.0;

    final backgroundColor = widget.isCurrent
        ? textColor.withValues(alpha: 0.08)
        : _hovered
            ? textColor.withValues(alpha: 0.05)
            : Colors.transparent;

    return MouseRegion(
      key: ValueKey('season-selection-item:${widget.season.guid}'),
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: g2Decoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              G2ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 72,
                  height: 108,
                  child: widget.posterUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: widget.posterUrl,
                          httpHeaders: widget.httpHeaders,
                          cacheManager: widget.cacheManager,
                          fit: BoxFit.cover,
                          errorWidget: (context, url, error) => Container(
                            color: Colors.grey[40],
                            alignment: Alignment.center,
                            child: const MediaPosterPlaceholder(
                              type: MediaType.episode,
                            ),
                          ),
                        )
                      : Container(
                          color: Colors.grey[40],
                          alignment: Alignment.center,
                          child: const MediaPosterPlaceholder(
                            type: MediaType.episode,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.label,
                      style: theme.typography.bodyStrong?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (widget.season.airDate != null &&
                            widget.season.airDate!.length >= 4)
                          Text(
                            widget.season.airDate!.substring(0, 4),
                            style: TextStyle(
                              color: textColor.withValues(alpha: 0.7),
                              fontSize: 14,
                            ),
                          ),
                        if (voteAverage > 0) ...[
                          const SizedBox(width: 12),
                          Text(
                            l10n.tvDetailScore(voteAverage.toStringAsFixed(1)),
                            style: const TextStyle(
                              color: Color(0xFFFACC15),
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      (widget.season.overview ?? l10n.mediaInfoNoOverview)
                          .replaceAll('\n\n', '\n'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: textColor.withValues(alpha: 0.7),
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
