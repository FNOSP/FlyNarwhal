import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../navigation/poster_transition.dart';
import 'glass_menu_flyout.dart';
import 'metadata_dialog.dart';
import 'overlay_glass.dart';
import 'manage_versions_dialog.dart';
import 'semi_icons.dart';
import 'rematched_poster.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../domain/entities/media_type.dart';
import '../../providers/providers.dart';
import '../shared/common/fn_cached_image.dart';
import '../shared/common/media_poster_placeholder.dart';
import '../shared/common/poster_resolution_tags.dart';
import 'g2_corner.dart';

// Accent color for watched state
const Color kAccentColorDefault = Color(0xFF2173DF);
// Danger color for favorite state
const Color kDangerDefaultColor = Color(0xFFFF0420);
const double _hoverOverlayBleed = 1.0;

class MoviePoster extends ConsumerStatefulWidget {
  final String? posterPath;

  /// How the artwork fills the poster frame.
  final BoxFit posterFit;

  final String title;
  final String? subtitle;
  final List<String>? resolutions;

  /// 海报最终布局宽度（逻辑像素）。调用方如需窗口缩放，须自行乘
  /// [scaleFactor] 后传入；响应式网格场景直接传网格列宽即可。
  final double width;

  /// 海报最终布局高度（逻辑像素），语义同 [width]。
  final double height;
  final double scaleFactor;
  final String? score;
  final bool isFavorite;
  final bool isWatched;
  final VoidCallback? onTap;
  final ValueChanged<PosterOrigin?>? onPlayTap;
  final VoidCallback? onFavoriteTap;
  final VoidCallback? onWatchedTap;
  final VoidCallback? onMoreTap;

  /// Additional per-item menu actions, anchored to this poster.
  final MenuFlyoutItem Function(BuildContext)? extraAction;

  /// 「更多」按钮的 flyout 锚点。调用方若用 FlyoutController 弹菜单，必须把该
  /// controller 传进来，否则 showFlyout 的 isAttached 断言会失败；每张海报须各
  /// 自持有一个 controller（flyout 一次只能 attach 一个 target）。
  final FlyoutController? moreFlyoutController;

  /// Optional server resize width in physical pixels. When null, keeps the
  /// existing 400 px request used by shared poster grids.
  final int? imagePixelWidth;
  final String? type;
  final String? guid;
  final String? trimId;
  final String? mediaTitle;
  final int? seasonNumber;
  final Function(
    String guid,
    bool currentState,
    Function(bool success) callback,
  )?
  onFavoriteToggle;
  final Function(
    String guid,
    bool currentState,
    Function(bool success) callback,
  )?
  onWatchedToggle;

  const MoviePoster({
    super.key,
    this.posterPath,
    this.posterFit = BoxFit.fitWidth,
    required this.title,
    this.subtitle,
    this.resolutions,
    this.width = 150,
    this.height = 225,
    this.scaleFactor = 1,
    this.score,
    this.isFavorite = false,
    this.isWatched = false,
    this.onTap,
    this.onPlayTap,
    this.onFavoriteTap,
    this.onWatchedTap,
    this.onMoreTap,
    this.extraAction,
    this.moreFlyoutController,
    this.type,
    this.guid,
    this.trimId,
    this.mediaTitle,
    this.seasonNumber,
    this.imagePixelWidth,
    this.onFavoriteToggle,
    this.onWatchedToggle,
  });

  @override
  ConsumerState<MoviePoster> createState() => _MoviePosterState();
}

class _MoviePosterState extends ConsumerState<MoviePoster>
    with SingleTickerProviderStateMixin {
  final _coverKey = GlobalKey();
  bool _isPlayButtonHovered = false;
  bool _isFavorite = false;
  bool _isWatched = false;

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.isFavorite;
    _isWatched = widget.isWatched;
  }

  @override
  void didUpdateWidget(covariant MoviePoster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isFavorite != widget.isFavorite) {
      _isFavorite = widget.isFavorite;
    }
    if (oldWidget.isWatched != widget.isWatched) {
      _isWatched = widget.isWatched;
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesManagerProvider);
    final baseUrl = prefs.getBaseUrl();
    final resolvedPosterPath = widget.posterPath?.trim();
    final hasValidPath =
        resolvedPosterPath != null &&
        resolvedPosterPath.isNotEmpty &&
        baseUrl != null;
    final theme = FluentTheme.of(context);
    final formattedScore = formatVoteAverage(widget.score);
    final showScore = formattedScore != '0.0';
    final scaleFactor = widget.scaleFactor;
    final pixelRatio = MediaQuery.of(context).devicePixelRatio;
    double snap(double v) => (v * pixelRatio).roundToDouble() / pixelRatio;
    // Snap poster dimensions to physical pixels to avoid a 1px seam between
    // the image and the semi-transparent overlay at fractional DPI boundaries.
    // width/height 已是最终布局尺寸（调用方自行负责缩放），此处仅做像素对齐。
    final scaledWidth = snap(widget.width);
    final scaledHeight = snap(widget.height);
    final mediaType = MediaType.tryParse(widget.type);
    final showFavoriteButton = mediaType != MediaType.season;
    // 目录不可播放：无论调用方是否误传 onPlayTap，均不渲染播放按钮。
    final showPlayButton =
        mediaType != MediaType.directory &&
        (mediaType == MediaType.movie ||
            mediaType == MediaType.video ||
            widget.onPlayTap != null);
    final actionInset = 8.0 * scaleFactor;
    // Web's poster card lifts the play button 12px above the card's vertical
    // center (play-mask__btn--with-offset), clearing the icon row below it.
    final playButtonOffset = -12.0 * scaleFactor;

    // Play button sizes (matching Kotlin implementation)
    final normalPlayButtonSize = 48.0 * scaleFactor;
    final hoveredPlayButtonSize = 56.0 * scaleFactor;
    final playButtonSize = _isPlayButtonHovered
        ? hoveredPlayButtonSize
        : normalPlayButtonSize;

    return RematchedPoster(
      guid: widget.guid,
      coverHeight: scaledHeight,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: HoverButton(
          onPressed: widget.onTap ?? () => _handleNavigation(context, ref),
          builder: (context, states) {
            final isHovered = states.isHovered;
            return SizedBox(
              width: scaledWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    height: scaledHeight,
                    width: scaledWidth,
                    child: G2ClipRRect(
                      key: _coverKey,
                      borderRadius: BorderRadius.circular(14 * scaleFactor),
                      clipBehavior: Clip.antiAlias,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Colors.grey[160].withValues(alpha: 0.6),
                          ),
                          color: Colors.grey[160],
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (hasValidPath)
                              FnCachedImage(
                                posterPath: resolvedPosterPath,
                                fit: widget.posterFit,
                                width: widget.imagePixelWidth == null
                                    ? 400
                                    : null,
                                requestWidth: widget.imagePixelWidth,
                                errorWidget: MediaPosterPlaceholder(
                                  type: mediaType,
                                ),
                              )
                            else
                              Center(
                                child: MediaPosterPlaceholder(type: mediaType),
                              ),
                            // 目录封面左上角文件夹角标，镜像 Web 文件夹视图。
                            if (mediaType == MediaType.directory &&
                                hasValidPath)
                              Positioned(
                                top: 8 * scaleFactor,
                                left: 8 * scaleFactor,
                                child: Container(
                                  width: 28 * scaleFactor,
                                  height: 28 * scaleFactor,
                                  decoration: g2Decoration(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    borderRadius: BorderRadius.circular(
                                      6 * scaleFactor,
                                    ),
                                  ),
                                  child: Icon(
                                    FluentIcons.folder_open,
                                    size: 16 * scaleFactor,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            if (showScore)
                              Positioned(
                                top: 4,
                                left: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  decoration: g2Decoration(
                                    color: Colors.black.withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    formattedScore,
                                    style: const TextStyle(
                                      color: Color(0xFFFBBF24),
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 200),
                                opacity: isHovered ? 0 : 1,
                                child: Container(
                                  height: scaledHeight / 2,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [
                                        const Color(0xFF1C1C1C)
                                            .withValues(alpha: 0.8),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              right: 6,
                              bottom: 6,
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 200),
                                opacity: isHovered ? 0 : 1,
                                child: PosterResolutionTags(
                                  resolutions: widget.resolutions,
                                  scaleFactor: scaleFactor,
                                ),
                              ),
                            ),
                            Positioned.fill(
                              left: -_hoverOverlayBleed,
                              top: -_hoverOverlayBleed,
                              right: -_hoverOverlayBleed,
                              bottom: -_hoverOverlayBleed,
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 200),
                                opacity: isHovered ? 1 : 0,
                                child: ColoredBox(
                                  color: const Color(0xFF1C1C1C)
                                      .withValues(alpha: 0.5),
                                ),
                              ),
                            ),
                            // Show play button for playable types only
                            if (showPlayButton)
                              Align(
                                alignment: Alignment.center,
                                child: Transform.translate(
                                  offset: Offset(0, playButtonOffset),
                                  child: AnimatedOpacity(
                                    duration: const Duration(milliseconds: 200),
                                    opacity: isHovered ? 1 : 0,
                                    child: MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      onEnter: (_) => setState(
                                        () => _isPlayButtonHovered = true,
                                      ),
                                      onExit: (_) => setState(
                                        () => _isPlayButtonHovered = false,
                                      ),
                                      child: GestureDetector(
                                        key: ValueKey(
                                          'poster-play-${widget.guid}',
                                        ),
                                        onTap: () {
                                          final origin = PosterOrigin.capture(
                                            _coverKey,
                                            resolvedPosterPath,
                                            14 * scaleFactor,
                                            width: 400,
                                          );
                                          final play = widget.onPlayTap;
                                          if (play != null) {
                                            play(origin);
                                          } else {
                                            _handlePlay(context, origin);
                                          }
                                        },
                                        child: AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 200,
                                          ),
                                          width: playButtonSize,
                                          height: playButtonSize,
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
                            // 遮罩底部居中：已观看 / 收藏 / 更多（与 Web 的
                            // absolute bottom-2 居中图标行一致）。
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: actionInset,
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 200),
                                opacity: isHovered ? 1 : 0,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      PosterIconButton(
                                        svgAssetPath: _isWatched
                                            ? 'assets/images/watched_fill.svg'
                                            : 'assets/images/watched.svg',
                                        isActive: _isWatched,
                                        activeColor: overlayAccentColor(
                                          context,
                                          fallback: kAccentColorDefault,
                                        ),
                                        scaleFactor: scaleFactor,
                                        onPressed: _handleWatchedToggle,
                                      ),
                                      if (showFavoriteButton) ...[
                                        SizedBox(width: 12 * scaleFactor),
                                        PosterIconButton(
                                          svgAssetPath: _isFavorite
                                              ? 'assets/images/favorite_fill.svg'
                                              : 'assets/images/favorite.svg',
                                          isActive: _isFavorite,
                                          activeColor: kDangerDefaultColor,
                                          scaleFactor: scaleFactor,
                                          onPressed: _handleFavoriteToggle,
                                        ),
                                      ],
                                      SizedBox(width: 12 * scaleFactor),
                                      _PosterMenu(
                                        posterGuid: widget.guid,
                                        trimId: widget.trimId,
                                        title: widget.title,
                                        type: widget.type,
                                        scale: scaleFactor,
                                        controller: widget.moreFlyoutController,
                                        onTap: widget.onMoreTap,
                                        extra: widget.extraAction,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 8 * scaleFactor),
                  SizedBox(
                    width: scaledWidth,
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: theme.typography.caption?.copyWith(
                        fontWeight: FontWeight.normal,
                        fontSize: 12 * scaleFactor,
                        color: isHovered
                            ? const Color(0xFF2073DF)
                            : theme.typography.body?.color,
                      ),
                    ),
                  ),
                  if (widget.subtitle != null &&
                      widget.subtitle!.isNotEmpty) ...[
                    SizedBox(height: 4 * scaleFactor),
                    SizedBox(
                      width: scaledWidth,
                      child: Text(
                        widget.subtitle!,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typography.caption?.copyWith(
                          fontWeight: FontWeight.normal,
                          fontSize: 11 * scaleFactor,
                          color: theme.typography.caption?.color?.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _handleNavigation(BuildContext context, WidgetRef ref) {
    if (widget.guid == null || widget.guid!.isEmpty) return;

    // 目录项进入文件夹视图，无需预取详情。
    if (MediaType.tryParse(widget.type) == MediaType.directory) {
      // Push (instead of go) so the source page stays mounted underneath
      // and keeps its scroll position on return.
      context.push('/folder/${widget.guid}');
      return;
    }

    // 预取详情数据到缓存，使进入详情页时近乎秒开。
    unawaited(
      ref.read(mediaRemoteDataSourceProvider).prefetchItemDetail(widget.guid!),
    );

    final mediaType = MediaType.tryParse(widget.type);
    // Push (instead of go) so the source page stays mounted underneath the
    // detail page and keeps its scroll position on return.
    switch (mediaType) {
      case MediaType.movie:
      case MediaType.video:
        ref.read(navigationStackProvider.notifier).pushPath('/home');
        context.push('/movie/${widget.guid}');
        break;
      case MediaType.tv:
        ref.read(navigationStackProvider.notifier).pushPath('/home');
        context.push('/tv/${widget.guid}');
        break;
      case MediaType.season:
        context.push('/tv/season/${widget.guid}');
        break;
      case MediaType.liveChannel:
        ref
            .read(navigationStackProvider.notifier)
            .playerSourcePath = GoRouterState.of(context).uri
            .toString();
        // Push (instead of go) so the source page stays mounted under the
        // fullscreen player and keeps its scroll position on return.
        context.push('/live/${widget.guid}');
        break;
      case MediaType.directory:
        context.push('/folder/${widget.guid}');
        break;
      case MediaType.episode:
      case null:
        break;
    }
  }

  void _handlePlay(BuildContext context, PosterOrigin? origin) {
    if (widget.guid == null || widget.guid!.isEmpty) return;

    final mediaType = MediaType.tryParse(widget.type);
    if (mediaType == MediaType.movie || mediaType == MediaType.video) {
      ref.read(navigationStackProvider.notifier).playerSourcePath =
          ref.read(navigationStackProvider).lastOrNull ?? '/home';
      // Push (instead of go) so the source page stays mounted under the
      // fullscreen player and keeps its scroll position on return.
      context.push('/player/${widget.guid}', extra: origin);
    }
  }

  void _handleFavoriteToggle() {
    if (widget.guid == null) return;
    widget.onFavoriteToggle?.call(widget.guid!, _isFavorite, (success) {
      if (success) {
        setState(() {
          _isFavorite = !_isFavorite;
        });
      }
    });
    widget.onFavoriteTap?.call();
  }

  void _handleWatchedToggle() {
    if (widget.guid == null) return;
    widget.onWatchedToggle?.call(widget.guid!, _isWatched, (success) {
      if (success) {
        setState(() {
          _isWatched = !_isWatched;
        });
      }
    });
    widget.onWatchedTap?.call();
  }
}

// 媒体库“横幅海报”组件：16:9 横幅封面卡，普通媒体库与直播（IPTV）库共用，
// 镜像 Web `/library/:id` 的横幅布局。封面用 contain 保持原比例（与 Web 的
// object-contain 一致，不裁剪、不变形）；悬停时叠加半透明遮罩 + 居中播放按钮，
// 遮罩右下角按场景显示 已观看/收藏/更多 按钮——普通库三者齐全，直播库仅 收藏
// （直播台无已观看/智能分析状态）。标题不在组件内渲染，由调用方在横幅下方居中展示。
class BannerPoster extends StatefulWidget {
  final String? posterPath;
  final String? score;
  final String? type;
  final String? guid;
  final String? trimId;
  final String? title;
  final bool isFavorite;
  final bool isWatched;
  final double scaleFactor;
  // 封面图四周内边距：直播库台标传 12*scaleFactor 让方形 logo 不贴边，普通库传 0。
  final double contentPadding;
  final VoidCallback? onTap;
  final ValueChanged<PosterOrigin?>? onPlayTap;
  final VoidCallback? onMoreTap;

  /// Additional per-item menu actions, anchored to this poster.
  final MenuFlyoutItem Function(BuildContext)? extraAction;
  final Function(
    String guid,
    bool currentState,
    Function(bool success) callback,
  )?
  onFavoriteToggle;
  // 直播台没有“已观看”概念，直播库不传 → 不渲染已观看按钮。
  final Function(
    String guid,
    bool currentState,
    Function(bool success) callback,
  )?
  onWatchedToggle;

  const BannerPoster({
    super.key,
    this.posterPath,
    this.score,
    this.type,
    this.guid,
    this.trimId,
    this.title,
    this.isFavorite = false,
    this.isWatched = false,
    this.scaleFactor = 1,
    this.contentPadding = 0,
    this.onTap,
    this.onPlayTap,
    this.onMoreTap,
    this.extraAction,
    this.onFavoriteToggle,
    this.onWatchedToggle,
  });

  @override
  State<BannerPoster> createState() => _BannerPosterState();
}

class _BannerPosterState extends State<BannerPoster> {
  final _coverKey = GlobalKey();
  bool _isPlayButtonHovered = false;
  bool _isFavorite = false;
  bool _isWatched = false;

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.isFavorite;
    _isWatched = widget.isWatched;
  }

  @override
  void didUpdateWidget(covariant BannerPoster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isFavorite != widget.isFavorite) {
      _isFavorite = widget.isFavorite;
    }
    if (oldWidget.isWatched != widget.isWatched) {
      _isWatched = widget.isWatched;
    }
  }

  void _handleFavoriteToggle() {
    if (widget.guid == null) return;
    widget.onFavoriteToggle?.call(widget.guid!, _isFavorite, (success) {
      if (success && mounted) {
        setState(() => _isFavorite = !_isFavorite);
      }
    });
  }

  void _handleWatchedToggle() {
    if (widget.guid == null) return;
    widget.onWatchedToggle?.call(widget.guid!, _isWatched, (success) {
      if (success && mounted) {
        setState(() => _isWatched = !_isWatched);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final scaleFactor = widget.scaleFactor;
    final hasPoster = widget.posterPath?.trim().isNotEmpty == true;
    final mediaType = MediaType.tryParse(widget.type);
    final formattedScore = formatVoteAverage(widget.score);
    final showScore = formattedScore != '0.0';
    final showFavoriteButton = mediaType != MediaType.season;
    final showWatchedButton = widget.onWatchedToggle != null;
    final showMoreButton =
        widget.onMoreTap != null ||
        widget.extraAction != null ||
        (mediaType != MediaType.liveChannel && widget.guid != null);
    final actionInset = 8.0 * scaleFactor;
    // Web's banner card lifts the play button 12px above the card's vertical
    // center (play-mask__btn--with-offset), clearing the icon row below it.
    final playButtonOffset = -12.0 * scaleFactor;
    final playButtonSize = _isPlayButtonHovered
        ? 56.0 * scaleFactor
        : 48.0 * scaleFactor;

    return RematchedPoster(
      guid: widget.guid,
      coverHeight: null,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: HoverButton(
          onPressed: widget.onTap,
          builder: (context, states) {
            final isHovered = states.isHovered;
            return DecoratedBox(
              decoration: g2Decoration(
                borderRadius: BorderRadius.circular(8 * scaleFactor),
                side: BorderSide(
                  color: Colors.grey[160].withValues(alpha: 0.6),
                ),
              ),
              child: G2ClipRRect(
                key: _coverKey,
                borderRadius: BorderRadius.circular(7 * scaleFactor),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // 占位底 + 封面图：封面保持原比例居中（contain），
                    // 与 Web 端 object-contain 一致，不裁剪、不变形。
                    Container(
                      color: theme.resources.controlStrokeColorSecondary,
                      child: hasPoster
                          ? (widget.contentPadding > 0
                                ? Padding(
                                    padding: EdgeInsets.all(
                                      widget.contentPadding,
                                    ),
                                    child: FnCachedImage(
                                      posterPath: widget.posterPath!,
                                      fit: BoxFit.contain,
                                      errorWidget: MediaPosterPlaceholder(
                                        type: mediaType,
                                      ),
                                    ),
                                  )
                                : FnCachedImage(
                                    posterPath: widget.posterPath!,
                                    fit: BoxFit.contain,
                                    errorWidget: MediaPosterPlaceholder(
                                      type: mediaType,
                                    ),
                                  ))
                          : Center(
                              child: MediaPosterPlaceholder(type: mediaType),
                            ),
                    ),
                    if (showScore)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: g2Decoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            formattedScore,
                            style: const TextStyle(
                              color: Color(0xFFFBBF24),
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    // 悬停半透明遮罩。
                    Positioned.fill(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: isHovered ? 1 : 0,
                        child: ColoredBox(
                          color: const Color(0xFF1C1C1C).withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                    // 播放按钮：悬停时放大，垂直位置比卡片中心高 12px（与 Web
                    // play-mask__btn--with-offset 一致），避免与底部图标行贴太近。
                    if (widget.onPlayTap != null)
                      Align(
                        alignment: Alignment.center,
                        child: Transform.translate(
                          offset: Offset(0, playButtonOffset),
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            opacity: isHovered ? 1 : 0,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              onEnter: (_) =>
                                  setState(() => _isPlayButtonHovered = true),
                              onExit: (_) =>
                                  setState(() => _isPlayButtonHovered = false),
                              child: GestureDetector(
                                key: ValueKey('poster-play-${widget.guid}'),
                                onTap: () => widget.onPlayTap?.call(
                                  PosterOrigin.capture(
                                    _coverKey,
                                    widget.posterPath,
                                    7 * scaleFactor,
                                  ),
                                ),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  width: playButtonSize,
                                  height: playButtonSize,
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
                    // 遮罩底部居中：已观看 / 收藏 / 更多（与 Web 的
                    // absolute bottom-2 居中图标行一致）。
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: actionInset,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: isHovered ? 1 : 0,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (showWatchedButton)
                              PosterIconButton(
                                svgAssetPath: _isWatched
                                    ? 'assets/images/watched_fill.svg'
                                    : 'assets/images/watched.svg',
                                isActive: _isWatched,
                                activeColor: overlayAccentColor(
                                  context,
                                  fallback: kAccentColorDefault,
                                ),
                                scaleFactor: scaleFactor,
                                onPressed: _handleWatchedToggle,
                              ),
                            if (showFavoriteButton) ...[
                              SizedBox(width: 12 * scaleFactor),
                              PosterIconButton(
                                svgAssetPath: _isFavorite
                                    ? 'assets/images/favorite_fill.svg'
                                    : 'assets/images/favorite.svg',
                                isActive: _isFavorite,
                                activeColor: kDangerDefaultColor,
                                scaleFactor: scaleFactor,
                                onPressed: _handleFavoriteToggle,
                              ),
                            ],
                            if (showMoreButton) ...[
                              SizedBox(width: 12 * scaleFactor),
                              _PosterMenu(
                                posterGuid: widget.guid,
                                trimId: widget.trimId,
                                title: widget.title,
                                type: widget.type,
                                scale: scaleFactor,
                                onTap: widget.onMoreTap,
                                extra: widget.extraAction,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// Poster icon button with hover effect. Shared with the media-library
// banner poster card and the home "recently watched" row so all hover
// overlays use the same circular icon-button styling.
class PosterIconButton extends StatefulWidget {
  final IconData? icon;
  final String? svgAssetPath;
  final bool isActive;
  final Color activeColor;
  final double scaleFactor;
  final VoidCallback? onPressed;

  const PosterIconButton({
    super.key,
    this.icon,
    this.svgAssetPath,
    required this.isActive,
    required this.activeColor,
    required this.scaleFactor,
    this.onPressed,
  });

  @override
  State<PosterIconButton> createState() => PosterIconButtonState();
}

class PosterIconButtonState extends State<PosterIconButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final iconSize = 20.0 * widget.scaleFactor;
    final buttonSize = 36.0 * widget.scaleFactor;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        // onPressed 为 null 时用空回调兜底：否则 GestureDetector 不注册点击
        // 识别器，点击会穿透到外层卡片的 HoverButton 上、误触发「进入详情页」。
        onTap: widget.onPressed ?? () {},
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: buttonSize,
          height: buttonSize,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Hover background
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: buttonSize,
                height: buttonSize,
                decoration: BoxDecoration(
                  color: _isHovered
                      ? Colors.black.withValues(alpha: 0.5)
                      : Colors.transparent,
                  shape: BoxShape.circle,
                ),
              ),
              // Icon
              if (widget.svgAssetPath != null)
                SvgPicture.asset(
                  widget.svgAssetPath!,
                  width: iconSize,
                  height: iconSize,
                  colorFilter: ColorFilter.mode(
                    widget.isActive ? widget.activeColor : Colors.white,
                    BlendMode.srcIn,
                  ),
                )
              else if (widget.icon != null)
                Icon(
                  widget.icon,
                  size: iconSize,
                  color: widget.isActive ? widget.activeColor : Colors.white,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String formatVoteAverage(String? value) {
  if (value == null || value.trim().isEmpty) {
    return '0.0';
  }
  final parsed = double.tryParse(value.trim());
  if (parsed == null) {
    return '0.0';
  }
  return parsed.toStringAsFixed(1);
}

double resolveWindowScaleFactor(BuildContext context) {
  final windowWidth = MediaQuery.of(context).size.width;
  final windowScaleFactor = windowWidth / 1280.0;
  if (windowScaleFactor == 1) {
    return 1;
  }
  final scaled = 1 + (windowScaleFactor - 1) * 0.3;
  return scaled.clamp(1.0, 1.1);
}

class _PosterMenu extends ConsumerStatefulWidget {
  const _PosterMenu({
    required this.posterGuid,
    required this.trimId,
    required this.title,
    required this.type,
    required this.scale,
    this.controller,
    this.onTap,
    this.extra,
  });
  final String? posterGuid;
  final String? trimId;
  final String? title;
  final String? type;
  final double scale;
  final FlyoutController? controller;
  final VoidCallback? onTap;
  final MenuFlyoutItem Function(BuildContext)? extra;
  @override
  ConsumerState<_PosterMenu> createState() => _PosterMenuState();
}

class _PosterMenuState extends ConsumerState<_PosterMenu> {
  final controller = FlyoutController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final guid = widget.posterGuid ?? '';
    final anchor = widget.controller ?? controller;
    void open() {
      if (anchor.isOpen) {
        anchor.close();
        return;
      }
      if (widget.extra == null &&
          (guid.isEmpty ||
              MediaType.tryParse(widget.type) == null ||
              widget.type == 'LiveChannel' ||
              ref.read(userInfoProvider).valueOrNull?.isAdmin != 1)) {
        return;
      }
      anchor.showFlyout<void>(
        placementMode: FlyoutPlacementMode.bottomRight,
        builder: (menu) => GlassMenuFlyout(
          items: [
            if ((widget.type == 'Movie' || widget.type == 'Episode') &&
                widget.trimId?.isNotEmpty == true &&
                ref.read(userInfoProvider).valueOrNull?.isAdmin == 1)
              MenuFlyoutItem(
                key: ValueKey('manage-versions-$guid'),
                leading: SemiIcons.manageVersions(
                  color: FluentTheme.of(context).typography.body?.color,
                ),
                text: Text(AppLocalizations.of(context).manageVersionsTitle),
                onPressed: () {
                  Flyout.of(menu).close();
                  openManageVersions(context, guid, widget.title ?? '');
                },
              ),
            ...metadataActions(
              context,
              menu,
              guid,
              widget.type,
              onMatched: () {
                ref.read(rematchedPosterProvider(guid).notifier).state = true;
              },
            ),
            if (widget.extra case final extra?) extra(menu),
          ],
        ),
      );
    }

    return FlyoutTarget(
      controller: anchor,
      child: PosterIconButton(
        key: ValueKey('poster-more-$guid'),
        icon: FluentIcons.more,
        isActive: false,
        activeColor: Colors.white,
        scaleFactor: widget.scale,
        onPressed: widget.onTap ?? open,
      ),
    );
  }
}
