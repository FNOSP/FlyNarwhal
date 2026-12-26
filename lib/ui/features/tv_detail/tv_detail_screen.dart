import '../../shared/metadata_dialog.dart';
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    as cache_manager;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../shared/common/app_load_error_view.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../shared/common/content_area_clip.dart';

import '../../../data/models/movie_detail_models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../data/models/season_list_response.dart';
import '../../../providers/global_refresh.dart';
import '../../../providers/providers.dart';
import '../../../providers/smart_analysis_controller.dart';
import '../layout/animated_painting.dart' show PaintingScene;
import '../movie_detail/detail_components.dart';
import '../../shared/glass_menu_flyout.dart';
import '../../shared/movie_poster.dart';
import '../../shared/toast.dart';
import '../../navigation/poster_transition.dart';
import 'tv_detail_view_model.dart';

String _buildImageUrl(String baseUrl, String path) {
  if (baseUrl.isEmpty || path.isEmpty) return '';
  final normalizedBaseUrl = baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;
  return '$normalizedBaseUrl/v/api/v1/sys/img$path';
}

class TvDetailScreen extends ConsumerWidget {
  final String guid;

  const TvDetailScreen({super.key, required this.guid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Consume each global refresh request once for the current TV detail page.
    ref.listen<GlobalRefreshRequest?>(
      currentGlobalRefreshRequestProvider,
      (_, next) {
        unawaited(
          ref.read(globalRefreshManagerProvider).handleRefresh(
                consumerId: 'tv-detail:$guid',
                request: next,
                onRefresh: () =>
                    ref.read(tvDetailNotifierProvider(guid).notifier).refresh(),
              ),
        );
      },
    );
    final detailState = ref.watch(tvDetailNotifierProvider(guid));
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

    final theme = FluentTheme.of(context);
    final scaffoldBackgroundColor = theme.brightness == Brightness.dark
        ? const Color(0xFF282828)
        : theme.scaffoldBackgroundColor;

    return FluentTheme(
      data: theme.copyWith(scaffoldBackgroundColor: scaffoldBackgroundColor),
      child: ContentAreaClip(
        child: ScaffoldPage(
          padding: EdgeInsets.zero,
          content: detailState.when(
            data: (state) => _TvDetailContent(
              state: state,
              baseUrl: baseUrl,
              guid: guid,
              httpHeaders: httpHeaders,
              cacheManager: cacheManager,
            ),
            loading: () => const Center(child: AppLoadingProgressRing()),
            error: (error, stack) => AppLoadErrorView(
              error: error,
              onRetry: () => ref
                  .read(tvDetailNotifierProvider(guid).notifier)
                  .refresh(),
            ),
          ),
        ),
      ),
    );
  }
}

class _TvDetailContent extends ConsumerStatefulWidget {
  final TvDetailState state;
  final String baseUrl;
  final String guid;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;

  const _TvDetailContent({
    required this.state,
    required this.baseUrl,
    required this.guid,
    required this.httpHeaders,
    required this.cacheManager,
  });

  @override
  ConsumerState<_TvDetailContent> createState() => _TvDetailContentState();
}

class _TvDetailContentState extends ConsumerState<_TvDetailContent> {
  late final FlyoutController _moreController = FlyoutController();

  /// Evicts this item's cached detail responses so re-entering the page always
  /// refetches instead of replaying the data source's 5-minute cache.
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
    _moreController.dispose();
    super.dispose();
  }

  Future<void> _handleToggleFavorite() async {
    final result = await ref
        .read(tvDetailNotifierProvider(widget.guid).notifier)
        .toggleFavorite();
    if (!mounted) return;
    ref.read(toastManagerProvider.notifier).showToast(
          result.success
              ? result.message
              : AppLocalizations.of(context)
                  .toastOperationFailedReason(result.message),
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'favorite:${widget.guid}',
        );
  }

  Future<void> _handleToggleWatched() async {
    final result = await ref
        .read(tvDetailNotifierProvider(widget.guid).notifier)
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

  Future<bool> _handleToggleSeasonWatched(
      String seasonGuid, bool isWatched) async {
    final result = await ref
        .read(tvDetailNotifierProvider(widget.guid).notifier)
        .toggleSeasonWatched(seasonGuid, isWatched);
    if (!mounted) return false;
    ref.read(toastManagerProvider.notifier).showToast(
          result.success
              ? result.message
              : AppLocalizations.of(context)
                  .toastOperationFailedReason(result.message),
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'season-watched:$seasonGuid',
        );
    return result.success;
  }

  Future<void> _playMedia(PosterOrigin? origin) async {
    final playInfo = widget.state.playInfo;
    if (playInfo == null) return;

    final targetGuid =
        playInfo.item.guid.isNotEmpty ? playInfo.item.guid : widget.guid;
    ref.read(navigationStackProvider.notifier).playerSourcePath =
        '/tv/${widget.guid}';
    context.push('/player/$targetGuid', extra: origin);
  }

  void _showDescriptionDialog(ItemResponse item) {
    final l10n = AppLocalizations.of(context);
    showDialog(
      context: context,
      builder: (_) => MediaDescriptionDialog(
        title: l10n.tvDetailDescriptionTitle,
        content: (item.overview ?? l10n.mediaInfoNoOverview)
            .replaceAll('\n\n', '\n'),
      ),
    );
  }

  Future<void> _handleAnalyzeTv(ItemResponse item) async {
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
        .analyzeTv(widget.guid, item.title);
  }

  Future<void> _handleAnalyzeSeason(SeasonListResponse season) async {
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
        .analyzeSeason(season.guid, season.tvTitle, season.seasonNumber);
  }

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

  /// Liquid glass variant of the "more" menu: the trigger button morphs into
  /// the menu panel expanding down and to the right.
  Widget _buildGlassMoreMenu(ItemResponse item, AppLocalizations l10n) {
    final textColor = FluentTheme.of(context).typography.body?.color;
    return Consumer(
      builder: (_, ref, _) {
        final submitting = ref.watch(
          smartAnalysisControllerProvider.select(
            (s) => s.isSubmitting(SmartAnalysisTargetType.tv, widget.guid),
          ),
        );
        final serverEnabled =
            ref.watch(settingsProvider).flyNarwhalServerEnabled;
        return PaintingGlassMenu(
          triggerBuilder: (_, toggle) => CircleIconButton(
            icon: FluentIcons.more,
            iconColor: textColor,
            tooltip: l10n.actionMore,
            onPressed: toggle,
          ),
          items: [
            ...metadataGlassActions(context, widget.guid, 'TV'),
            if (serverEnabled)
              GlassMenuItem(
                key: const ValueKey('tv-smart-analysis'),
                title: l10n.tvDetailSmartAnalysis,
                titleStyle: paintingGlassMenuItemTitleStyle(context),
                enabled: !submitting,
                onTap: () => _handleAnalyzeTv(item),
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
          ...metadataActions(this.context, context, widget.guid, 'TV'),
          if (ref.read(settingsProvider).flyNarwhalServerEnabled)
            MenuFlyoutItem(
              key: const ValueKey('tv-smart-analysis'),
              text: Text(AppLocalizations.of(context).tvDetailSmartAnalysis),
              onPressed: ref
                      .read(smartAnalysisControllerProvider)
                      .isSubmitting(SmartAnalysisTargetType.tv, widget.guid)
                  ? null
                  : () {
                      Flyout.of(context).close();
                      _handleAnalyzeTv(item);
                    },
            )
        ],
      ),
    );
  }

  String _buildPlayButtonText() {
    final l10n = AppLocalizations.of(context);
    final playInfo = widget.state.playInfo;
    if (playInfo == null) return l10n.actionPlay;

    if (widget.state.seasonList.length == 1) {
      return l10n.tvDetailEpisodeNumber('${playInfo.item.episodeNumber}');
    }

    return l10n.tvDetailSeasonEpisodeNumbers(
      '${playInfo.item.seasonNumber}',
      '${playInfo.item.episodeNumber}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.state.item;
    if (item == null) {
      return Center(child: Text(AppLocalizations.of(context).tvDetailNotFound));
    }

    ref.listen<AsyncValue<String>?>(
      smartAnalysisControllerProvider.select(
        (state) => state.submissionFor(
          SmartAnalysisTargetType.tv,
          widget.guid,
        ),
      ),
      (previous, next) => _showAnalysisToast(
        AppLocalizations.of(context),
        SmartAnalysisTargetType.tv,
        widget.guid,
        previous,
        next,
      ),
    );
    for (final season in widget.state.seasonList) {
      // Smart analysis of a season is also triggered from the season page
      // (/tv/season/:guid), which owns its own toast listener. Both pages stay
      // mounted under the shell route, so listening here as well would show
      // every submission result twice.
      if (ModalRoute.of(context)?.isCurrent == false) continue;
      ref.listen<AsyncValue<String>?>(
        smartAnalysisControllerProvider.select(
          (state) => state.submissionFor(
            SmartAnalysisTargetType.season,
            season.guid,
          ),
        ),
        (previous, next) => _showAnalysisToast(
          AppLocalizations.of(context),
          SmartAnalysisTargetType.season,
          season.guid,
          previous,
          next,
        ),
      );
    }

    final isolateBackdrop = defaultTargetPlatform == TargetPlatform.macOS &&
        ref.watch(settingsProvider.select(
          (settings) => PaintingScene.forTheme(settings.appearanceTheme) != null,
        ));
    final windowHeight = MediaQuery.of(context).size.height;
    final pixelRatio = MediaQuery.of(context).devicePixelRatio;
    // Round to physical pixels to avoid a visible seam under the hero backdrop.
    final backdropHeight =
        (windowHeight * 0.5 * pixelRatio).roundToDouble() / pixelRatio;
    final backdropPath =
        (item.backdrops?.isNotEmpty ?? false) ? item.backdrops! : item.posters;
    final backdropUrl = _buildImageUrl(widget.baseUrl, backdropPath);
    final logoUrl =
        item.logos != null ? _buildImageUrl(widget.baseUrl, item.logos!) : '';

    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SizedBox(
                height: backdropHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (backdropUrl.isNotEmpty)
                      Positioned.fill(
                        // Isolate only the artwork: a page-wide saveLayer
                        // prevents glass controls from sampling the painting.
                        child: ContentAreaClip(
                          clipBehavior: isolateBackdrop
                              ? Clip.antiAliasWithSaveLayer
                              : Clip.antiAlias,
                          child: FadingBackdrop(
                            child: Image(
                              image: CachedNetworkImageProvider(
                                backdropUrl,
                                headers: widget.httpHeaders,
                                cacheManager: widget.cacheManager,
                              ),
                              fit: BoxFit.cover,
                              alignment: Alignment.topCenter,
                              filterQuality: FilterQuality.high,
                            ),
                          ),
                        ),
                      ),
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(48, 0, 48, 24),
                        child: logoUrl.isNotEmpty
                            ? _LogoTitle(
                                url: logoUrl,
                                title: item.title,
                                httpHeaders: widget.httpHeaders,
                                cacheManager: widget.cacheManager,
                              )
                            : Text(
                                item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: FluentTheme.of(context)
                                    .typography
                                    .titleLarge
                                    ?.copyWith(
                                      fontSize: 60,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                      height: 1.1,
                                    ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(48, 24, 48, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildActionRow(context, item),
                    if (item.overview != null && item.overview!.isNotEmpty) ...[
                      const SizedBox(height: 32),
                      MediaDescription(
                        overview: item.overview!,
                        onMore: () => _showDescriptionDialog(item),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.state.seasonList.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(48, 32, 48, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocalizations.of(context).tvDetailSeasonListTitle,
                        style: FluentTheme.of(context)
                            .typography
                            .subtitle
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 24),
                      _SeasonListGrid(
                        seasons: widget.state.seasonList,
                        itemTitle: item.title,
                        scaleFactor: 1.0,
                        showSmartAnalysis:
                            ref.watch(settingsProvider).flyNarwhalServerEnabled,
                        onAnalyze: _handleAnalyzeSeason,
                        isSeasonSubmitting: (seasonGuid) => ref
                            .read(smartAnalysisControllerProvider)
                            .isSubmitting(
                              SmartAnalysisTargetType.season,
                              seasonGuid,
                            ),
                        onWatchedToggle: (guid, isWatched) async {
                          return _handleToggleSeasonWatched(guid, isWatched);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            if (item.imdbId != null && item.imdbId!.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(48, 24, 48, 48),
                  child: ImdbLink(imdbId: item.imdbId!),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionRow(BuildContext context, ItemResponse item) {
    final l10n = AppLocalizations.of(context);
    final textColor = FluentTheme.of(context).typography.body?.color;
    final resolvedTextColor = textColor ?? Colors.white;
    final accentColor = overlayAccentColor(context, fallback: kAccentColor);
    final isFavorite = item.isFavorite == 1;
    final isWatched = item.isWatched == 1;
    final playButtonText = _buildPlayButtonText();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The action buttons share one Impeller backdrop read.
        GlassBackdropGroup(
          child: Row(
            children: [
              DetailPlayButton(
                key: const ValueKey('tv-detail-play'),
                text: playButtonText,
                onPressed: _playMedia,
              ),
              const SizedBox(width: 16),
              CircleIconButton(
                icon: item.isFavorite == 1
                    ? FluentIcons.heart_fill
                    : FluentIcons.heart,
                iconColor: textColor,
                iconWidget: SvgPicture.asset(
                  isFavorite
                      ? 'assets/images/favorite_fill.svg'
                      : 'assets/images/favorite.svg',
                  width: 22,
                  height: 22,
                  colorFilter: ColorFilter.mode(
                    isFavorite ? const Color(0xFFFF0420) : resolvedTextColor,
                    BlendMode.srcIn,
                  ),
                ),
                tooltip: item.isFavorite == 1
                    ? l10n.actionFavoriteRemove
                    : l10n.actionFavoriteAdd,
                onPressed: _handleToggleFavorite,
              ),
              const SizedBox(width: 16),
              CircleIconButton(
                icon: FluentIcons.check_mark,
                iconColor: isWatched ? accentColor : textColor,
                iconWidget: SvgPicture.asset(
                  item.isWatched == 1
                      ? 'assets/images/watched_fill.svg'
                      : 'assets/images/watched.svg',
                  width: 22,
                  height: 22,
                  colorFilter: ColorFilter.mode(
                    isWatched ? accentColor : resolvedTextColor,
                    BlendMode.srcIn,
                  ),
                ),
                tooltip: item.isWatched == 1
                    ? l10n.actionMarkUnwatched
                    : l10n.actionMarkWatched,
                onPressed: _handleToggleWatched,
              ),
              const SizedBox(width: 16),
              if (OverlayGlass.of(context))
                _buildGlassMoreMenu(item, l10n)
              else
                FlyoutTarget(
                  controller: _moreController,
                  child: CircleIconButton(
                    icon: FluentIcons.more,
                    iconColor: textColor,
                    tooltip: l10n.actionMore,
                    onPressed: () => _showMoreFlyout(item),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 96),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              DetailTags(
                item: item,
                iso3166Map: widget.state.iso3166,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SeasonListGrid extends StatefulWidget {
  final List<SeasonListResponse> seasons;
  final String itemTitle;
  final double scaleFactor;
  final bool showSmartAnalysis;
  final ValueChanged<SeasonListResponse> onAnalyze;
  final Future<bool> Function(String guid, bool isWatched) onWatchedToggle;
  final bool Function(String seasonGuid) isSeasonSubmitting;

  const _SeasonListGrid({
    required this.seasons,
    required this.itemTitle,
    this.scaleFactor = 1.0,
    required this.showSmartAnalysis,
    required this.onAnalyze,
    required this.onWatchedToggle,
    required this.isSeasonSubmitting,
  });

  @override
  State<_SeasonListGrid> createState() => _SeasonListGridState();
}

class _SeasonListGridState extends State<_SeasonListGrid> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final availableWidth = constraints.maxWidth;
      final posterMinWidth = 128.0 * widget.scaleFactor;
      final posterMaxWidth = 190.0 * widget.scaleFactor;
      const spacing = 16.0;

      final itemsPerRow =
          ((availableWidth + spacing) / (posterMinWidth + spacing))
              .floor()
              .clamp(1, 10);
      double itemWidth;
      if (itemsPerRow >= 4) {
        final totalSpacing = spacing * (itemsPerRow - 1);
        itemWidth = ((availableWidth - totalSpacing) / itemsPerRow)
            .clamp(posterMinWidth, posterMaxWidth);
      } else {
        itemWidth = posterMinWidth;
      }
      final itemHeight = itemWidth * 1.5;

      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: widget.seasons.map((season) {
          // Mirror the web layout subheading builder for Season items:
          //   if (local_number_of_episodes) => "共 l 集"
          //   elif season_number > 0        => "第 a 季"
          //   then append the air_date year.
          final List<String> parts = [];
          if (season.localNumberOfEpisodes > 0) {
            parts.add(l10n.tvDetailEpisodeCount(
                '${season.localNumberOfEpisodes}'));
          } else if (season.seasonNumber > 0) {
            parts.add(l10n.tvDetailSeasonNumber('${season.seasonNumber}'));
          }
          if (season.airDate != null && season.airDate!.length >= 4) {
            parts.add(season.airDate!.substring(0, 4));
          }
          final subtitle = parts.join(' · ');

          return SizedBox(
            width: itemWidth,
            // 海报下方标题/副标题文字区预留高度，与网格页保持一致。
            height: itemHeight + 64 * widget.scaleFactor,
            child: _SeasonPosterCard(
              season: season,
              subtitle: subtitle,
              itemWidth: itemWidth,
              itemHeight: itemHeight,
              scaleFactor: widget.scaleFactor,
              itemTitle: widget.itemTitle,
              showSmartAnalysis: widget.showSmartAnalysis,
              onAnalyze: widget.onAnalyze,
              onWatchedToggle: widget.onWatchedToggle,
              isSeasonSubmitting: widget.isSeasonSubmitting,
            ),
          );
        }).toList(),
      );
    });
  }
}

/// 单个剧季海报卡。每张卡持有自己的 FlyoutController 并包在 FlyoutTarget 里，
/// 因为 fluent_ui 的 FlyoutController 一次只能 attach 一个 target——共用同一个
/// controller 会让「更多」菜单错误地锚定到最后构建的那张卡上。
class _SeasonPosterCard extends StatefulWidget {
  final SeasonListResponse season;
  final String subtitle;
  final double itemWidth;
  final double itemHeight;
  final double scaleFactor;
  final String itemTitle;
  final bool showSmartAnalysis;
  final ValueChanged<SeasonListResponse> onAnalyze;
  final Future<bool> Function(String guid, bool isWatched) onWatchedToggle;
  final bool Function(String seasonGuid) isSeasonSubmitting;

  const _SeasonPosterCard({
    required this.season,
    required this.subtitle,
    required this.itemWidth,
    required this.itemHeight,
    required this.scaleFactor,
    required this.itemTitle,
    required this.showSmartAnalysis,
    required this.onAnalyze,
    required this.onWatchedToggle,
    required this.isSeasonSubmitting,
  });

  @override
  State<_SeasonPosterCard> createState() => _SeasonPosterCardState();
}

class _SeasonPosterCardState extends State<_SeasonPosterCard> {
  final FlyoutController _moreController = FlyoutController();

  @override
  void dispose() {
    _moreController.dispose();
    super.dispose();
  }

  void _showSeasonFlyout() {
    if (_moreController.isOpen) {
      _moreController.close();
      return;
    }
    final season = widget.season;
    _moreController.showFlyout<void>(
      placementMode: FlyoutPlacementMode.bottomCenter,
      builder: (context) => GlassMenuFlyout(
        items: [
          ...metadataActions(this.context, context, season.guid, season.type),
          MenuFlyoutItem(
            key: ValueKey('season-smart-analysis-${season.guid}'),
            text: Text(AppLocalizations.of(context).tvDetailSmartAnalysis),
            onPressed: widget.isSeasonSubmitting(season.guid)
                ? null
                : () {
                    Flyout.of(context).close();
                    widget.onAnalyze(season);
                  },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final season = widget.season;
    final l10n = AppLocalizations.of(context);
    return MoviePoster(
      key: ValueKey('tv-season-poster-${season.guid}'),
      posterPath: season.poster,
      posterFit: BoxFit.cover,
      title: switch (season.seasonNumber) {
        < 0 => l10n.tvDetailUnknownSeason,
        0 => l10n.tvDetailSpecials,
        final number => l10n.tvDetailSeasonNumber('$number'),
      },
      subtitle: widget.subtitle,
      score: season.voteAverage,
      isFavorite: season.isFavorite == 1,
      isWatched: season.watched == 1,
      width: widget.itemWidth,
      height: widget.itemHeight,
      scaleFactor: widget.scaleFactor,
      type: season.type,
      guid: season.guid,
      mediaTitle: widget.itemTitle,
      seasonNumber: season.seasonNumber,
      onMoreTap: widget.showSmartAnalysis ? _showSeasonFlyout : null,
      moreFlyoutController: widget.showSmartAnalysis ? _moreController : null,
      onWatchedToggle: (guid, currentState, callback) async {
        final success = await widget.onWatchedToggle(guid, currentState);
        callback(success);
      },
      resolutions: season.mediaStream.resolutions,
      onPlayTap: (_) {
        context.go('/tv/season/${season.guid}');
      },
    );
  }
}

class _LogoTitle extends StatefulWidget {
  final String url;
  final String title;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;

  const _LogoTitle({
    required this.url,
    required this.title,
    required this.httpHeaders,
    required this.cacheManager,
  });

  @override
  State<_LogoTitle> createState() => _LogoTitleState();
}

class _LogoTitleState extends State<_LogoTitle> {
  double _width = 280.0;
  double _height = 90.0;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void initState() {
    super.initState();
    _resolveImageSize();
  }

  @override
  void didUpdateWidget(covariant _LogoTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _resolveImageSize();
    }
  }

  @override
  void dispose() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    super.dispose();
  }

  void _resolveImageSize() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    final provider = CachedNetworkImageProvider(
      widget.url,
      headers: widget.httpHeaders,
      cacheManager: widget.cacheManager,
    );
    final stream = provider.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((info, _) {
      final imgWidth = info.image.width.toDouble();
      final imgHeight = info.image.height.toDouble();
      // Keep the title box stable before the logo finishes loading.
      final aspectRatio = imgHeight > 0 ? imgWidth / imgHeight : 1.0;
      final nextHeight =
          aspectRatio > 0 && aspectRatio < 280.0 / 90.0 ? 150.0 : 90.0;
      final nextWidth = aspectRatio * nextHeight;
      if (mounted) {
        setState(() {
          _height = nextHeight;
          _width = nextWidth;
        });
      }
    });
    stream.addListener(listener);
    _stream = stream;
    _listener = listener;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _width,
      height: _height,
      child: CachedNetworkImage(
        imageUrl: widget.url,
        httpHeaders: widget.httpHeaders,
        cacheManager: widget.cacheManager,
        height: _height,
        fit: BoxFit.fitHeight,
        errorWidget: (context, url, error) => Text(
          widget.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: FluentTheme.of(context).typography.titleLarge?.copyWith(
                fontSize: 60,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                height: 1.1,
              ),
        ),
      ),
    );
  }
}
