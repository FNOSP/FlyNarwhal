import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import '../../../navigation/poster_transition.dart';
import '../../../../l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import '../../../../data/models/home_models.dart';
import '../../../../domain/entities/media_type.dart';
import '../../../../providers/providers.dart';
import '../../../shared/common/fn_cached_image.dart';
import '../../../shared/common/media_poster_placeholder.dart';
import '../../../shared/common/scroll_row.dart';
import '../../../shared/overlay_glass.dart';
import 'continue_watching_more_menu.dart';

// Accent color for watched state
const Color kAccentColorDefault = Color(0xFF2173DF);
// Danger color for favorite state
const Color kDangerDefaultColor = Color(0xFFFF0420);
const double _hoverOverlayBleed = 1.0;

class RecentlyWatched extends ConsumerStatefulWidget {
  final String title;
  final List<PlayDetailResponse> items;
  final double itemHeight;
  final EdgeInsetsGeometry padding;
  final Function(
          String guid, bool currentState, Function(bool success) callback)?
      onFavoriteToggle;
  final Function(
          String guid, bool currentState, Function(bool success) callback)?
      onWatchedToggle;
  final Function(String guid)? onItemRemoved;
  /// Removes a card from the viewing history.
  final ValueChanged<PlayDetailResponse>? onRemove;

  /// Requests confirmation before deleting the video.
  final ValueChanged<PlayDetailResponse>? onDelete;

  const RecentlyWatched({
    super.key,
    required this.title,
    required this.items,
    this.itemHeight = 190,
    this.padding = const EdgeInsets.symmetric(horizontal: 32),
    this.onFavoriteToggle,
    this.onWatchedToggle,
    this.onItemRemoved,
    this.onRemove,
    this.onDelete,
  });

  @override
  ConsumerState<RecentlyWatched> createState() => _RecentlyWatchedState();
}

class _RecentlyWatchedState extends ConsumerState<RecentlyWatched> {
  final _controller = ScrollController();
  final _firstCover = GlobalKey();
  PlayDetailResponse? _justPlayed;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _play(PlayDetailResponse item, PosterOrigin? origin,
      {bool restart = false}) async {
    final guid = item.guid.trim();
    if (guid.isEmpty) return;
    ref.read(navigationStackProvider.notifier).playerSourcePath = '/home';
    if (item.type == MediaType.liveChannel.value) {
      context.push('/live/$guid');
      return;
    }
    await context.push<void>(
      '/player/$guid${restart ? '?from_beginning=1' : ''}',
      extra: origin,
    );
    if (!mounted) return;
    // The push future resolves at pop, before the reverse animation finishes.
    if (_controller.hasClients) {
      _controller.jumpTo(_controller.position.minScrollExtent);
    }
    setState(() => _justPlayed = item);
  }

  void _handleAction(
    ContinueWatchAction action,
    PlayDetailResponse item,
    PosterOrigin? origin,
  ) {
    switch (action) {
      case ContinueWatchAction.removeFromContinue:
        widget.onRemove?.call(item);
      case ContinueWatchAction.deleteVideo:
        widget.onDelete?.call(item);
      case ContinueWatchAction.resume:
      case ContinueWatchAction.restart:
        unawaited(_play(
          item,
          origin,
          restart: action == ContinueWatchAction.restart,
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Only promote the old response while the exit refresh is in flight.
    // A fresh response owns the order and may omit a completed movie.
    final items = widget.items.toList();
    final index = items.indexWhere((item) => identical(item, _justPlayed));
    if (index > 0) items.insert(0, items.removeAt(index));
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }
    final scaleFactor = resolveWindowScaleFactor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 32, bottom: 12),
          child:
              Text(widget.title, style: FluentTheme.of(context).typography.subtitle),
        ),
        ScrollRow(
          controller: _controller,
          height: widget.itemHeight * scaleFactor,
          padding: widget.padding,
          itemSpacing: 16 * scaleFactor,
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            return RecentlyWatchedItem(
              key: ValueKey('recently-watched-item-$index'),
              item: item,
              itemIndex: index,
              onFavoriteToggle: widget.onFavoriteToggle,
              onWatchedToggle: widget.onWatchedToggle,
              onItemRemoved: widget.onItemRemoved,
              firstCover: _firstCover,
              onAction: _handleAction,
            );
          },
        ),
      ],
    );
  }
}

class RecentlyWatchedItem extends ConsumerStatefulWidget {
  final PlayDetailResponse item;
  final int itemIndex;

  /// Stable destination shared by all cards in this row.
  final GlobalKey firstCover;

  /// Includes the launch geometry for playback actions only.
  final void Function(
    ContinueWatchAction action,
    PlayDetailResponse item,
    PosterOrigin? origin,
  ) onAction;

  final Function(
          String guid, bool currentState, Function(bool success) callback)?
      onFavoriteToggle;
  final Function(
          String guid, bool currentState, Function(bool success) callback)?
      onWatchedToggle;
  final Function(String guid)? onItemRemoved;

  const RecentlyWatchedItem({
    super.key,
    required this.item,
    required this.itemIndex,
    required this.firstCover,
    required this.onAction,
    this.onFavoriteToggle,
    this.onWatchedToggle,
    this.onItemRemoved,
  });

  @override
  ConsumerState<RecentlyWatchedItem> createState() =>
      _RecentlyWatchedItemState();
}

class _RecentlyWatchedItemState extends ConsumerState<RecentlyWatchedItem>
    with SingleTickerProviderStateMixin {
  final _localCover = GlobalKey();
  GlobalKey get _coverKey =>
      widget.itemIndex == 0 ? widget.firstCover : _localCover;
  bool _isPlayButtonHovered = false;
  bool _isFavorite = false;
  bool _isWatched = false;
  bool _isVisible = true;
  bool _isRemoved = false;
  Timer? _removeTimer;
  final FlyoutController _moreMenuController = FlyoutController();

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.item.isFavorite == 1;
    _isWatched = widget.item.watched == 1;
  }

  @override
  void didUpdateWidget(covariant RecentlyWatchedItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.guid != widget.item.guid) {
      _isFavorite = widget.item.isFavorite == 1;
      _isWatched = widget.item.watched == 1;
      _isVisible = true;
      _isRemoved = false;
      _removeTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _removeTimer?.cancel();
    _moreMenuController.dispose();
    super.dispose();
  }

  void _handleFavoriteToggle() {
    widget.onFavoriteToggle?.call(
      widget.item.guid,
      _isFavorite,
      (success) {
        if (success) {
          setState(() {
            _isFavorite = !_isFavorite;
          });
        }
      },
    );
  }

  void _handleWatchedToggle() {
    widget.onWatchedToggle?.call(
      widget.item.guid,
      _isWatched,
      (success) {
        if (success && !_isWatched) {
          // Mark as watched, trigger remove animation
          setState(() {
            _isWatched = true;
            _isVisible = false;
          });
          // Wait for animation then remove
          _removeTimer = Timer(const Duration(milliseconds: 500), () {
            widget.onItemRemoved?.call(widget.item.guid);
            setState(() {
              _isRemoved = true;
            });
          });
        } else if (success) {
          setState(() {
            _isWatched = !_isWatched;
          });
        }
      },
    );
  }

  void _onAction(ContinueWatchAction action) {
    if (!mounted) return;
    final plays = action == ContinueWatchAction.resume ||
        action == ContinueWatchAction.restart;
    final origin = plays
        ? PosterOrigin.capture(
            _coverKey,
            widget.item.poster?.trim(),
            14 * resolveWindowScaleFactor(context),
            width: 400,
            returnKey: widget.firstCover,
          )
        : null;
    widget.onAction(action, widget.item, origin);
  }

  void _showMoreMenu() {
    showContinueWatchMenu(
      context: context,
      controller: _moreMenuController,
      item: widget.item,
      onAction: _onAction,
    );
  }

  void _handleItemNavigation(BuildContext context) {
    final itemGuid = widget.item.guid.trim();
    if (itemGuid.isEmpty) {
      return;
    }

    switch (widget.item.type?.trim()) {
      case 'Movie':
      case 'Video':
        ref.read(navigationStackProvider.notifier).pushPath('/home');
        // Push (instead of go) so the home page stays mounted underneath and
        // keeps its scroll position on return.
        context.push('/movie/$itemGuid');
        return;
      case 'Episode':
        final parentGuid = widget.item.parentGuid?.trim();
        if (parentGuid == null || parentGuid.isEmpty) {
          return;
        }
        context.push('/tv/season/$parentGuid');
        return;
      case 'LiveChannel':
        // 直播频道没有可进的内容详情页：与海报卡片一致，点击非播放区域
        // 也直接进直播播放器，而不是落到 default 变成无响应。
        ref.read(navigationStackProvider.notifier).playerSourcePath = '/home';
        context.push('/live/$itemGuid');
        return;
      default:
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isRemoved) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final prefs = ref.watch(preferencesManagerProvider);
    final baseUrl = prefs.getBaseUrl();
    final resolvedPosterPath = widget.item.poster?.trim();
    final hasValidPath = resolvedPosterPath != null &&
        resolvedPosterPath.isNotEmpty &&
        baseUrl != null;
    final watchedTs = widget.item.ts ?? 0;
    final duration = widget.item.duration ?? 0;
    final progress =
        duration > 0 ? (watchedTs / duration).clamp(0.0, 1.0) : 0.0;
    final displayTitle = buildPlayDetailTitle(widget.item);
    final displaySubtitle = buildPlayDetailSubtitle(widget.item, l10n);
    final scaleFactor = resolveWindowScaleFactor(context);
    final isLiveChannel = widget.item.type == MediaType.liveChannel.value;
    final posterFit = isLiveChannel ? BoxFit.contain : BoxFit.cover;
    final posterContentPadding = isLiveChannel ? 12.0 * scaleFactor : 0.0;
    final pixelRatio = MediaQuery.of(context).devicePixelRatio;
    double snap(double v) => (v * pixelRatio).roundToDouble() / pixelRatio;
    final posterWidth = snap(240 * scaleFactor);
    final posterHeight = snap(posterWidth * 9 / 16);
    final normalPlayButtonSize = 48.0 * scaleFactor;
    final hoveredPlayButtonSize = 56.0 * scaleFactor;
    final playButtonSize =
        _isPlayButtonHovered ? hoveredPlayButtonSize : normalPlayButtonSize;

    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity: _isVisible ? 1.0 : 0.0,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: HoverButton(
            onPressed: () => _handleItemNavigation(context),
            builder: (context, states) {
              final isHovered = states.isHovered;

              return SizedBox(
                width: posterWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: posterWidth,
                      height: posterHeight,
                      child: ClipRRect(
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
                                Padding(
                                  padding: EdgeInsets.all(posterContentPadding),
                                  child: FnCachedImage(
                                    posterPath: resolvedPosterPath,
                                    fit: posterFit,
                                    width: 400,
                                    errorWidget: MediaPosterPlaceholder(
                                      type:
                                          MediaType.fromString(widget.item.type),
                                      widthFactor: isLiveChannel ? 0.65 : 0.45,
                                    ),
                                  ),
                                )
                              else
                                Center(
                                  child: MediaPosterPlaceholder(
                                    type:
                                        MediaType.fromString(widget.item.type),
                                    widthFactor: isLiveChannel ? 0.65 : 0.45,
                                  ),
                                ),
                              if (!isLiveChannel)
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: SizedBox(
                                    width: double.infinity,
                                    height: 76 * scaleFactor,
                                    child: const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.bottomCenter,
                                          end: Alignment.topCenter,
                                          colors: [
                                            Color(0xB3000000),
                                            Color(0x00000000),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              if (!isLiveChannel)
                                Align(
                                  alignment: Alignment.bottomLeft,
                                  child: SizedBox(
                                    width: double.infinity,
                                    height: 5,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(2.5),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          Container(
                                              color: Colors.white
                                                  .withValues(alpha: 0.05)),
                                          if (progress > 0)
                                            FractionallySizedBox(
                                              widthFactor: progress,
                                              alignment: Alignment.centerLeft,
                                              child: Container(
                                                decoration: const BoxDecoration(
                                                  color: Color(0xFF2073DF),
                                                  borderRadius:
                                                      BorderRadius.only(
                                                    topRight:
                                                        Radius.circular(2.5),
                                                    bottomRight:
                                                        Radius.circular(2.5),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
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
                              Align(
                                alignment: Alignment.center,
                                child: Transform.translate(
                                  offset: Offset(0, -12 * scaleFactor),
                                  child: AnimatedOpacity(
                                    duration: const Duration(milliseconds: 200),
                                    opacity: isHovered ? 1 : 0,
                                    child: MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      onEnter: (_) => setState(
                                          () => _isPlayButtonHovered = true),
                                      onExit: (_) => setState(
                                          () => _isPlayButtonHovered = false),
                                      child: GestureDetector(
                                        key: ValueKey(
                                          'recently-watched-play-${widget.itemIndex}',
                                        ),
                                        onTap: () => _onAction(
                                          ContinueWatchAction.resume,
                                        ),
                                        child: AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 200),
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
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 8 * scaleFactor,
                                height: 36 * scaleFactor,
                                child: AnimatedOpacity(
                                  duration: const Duration(milliseconds: 200),
                                  opacity: isHovered ? 1 : 0,
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.center,
                                    children: [
                                      _PosterIconButton(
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
                                      SizedBox(width: 12 * scaleFactor),
                                      _PosterIconButton(
                                        svgAssetPath: _isFavorite
                                            ? 'assets/images/favorite_fill.svg'
                                            : 'assets/images/favorite.svg',
                                        isActive: _isFavorite,
                                        activeColor: kDangerDefaultColor,
                                        scaleFactor: scaleFactor,
                                        onPressed: _handleFavoriteToggle,
                                      ),
                                      SizedBox(width: 12 * scaleFactor),
                                      FlyoutTarget(
                                        controller: _moreMenuController,
                                        child: _PosterIconButton(
                                          key: ValueKey(
                                            'recently-watched-more-${widget.itemIndex}',
                                          ),
                                          icon: FluentIcons.more,
                                          isActive: false,
                                          activeColor: Colors.white,
                                          scaleFactor: scaleFactor,
                                          onPressed: _showMoreMenu,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: posterWidth,
                      child: Text(
                        displayTitle,
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typography.caption?.copyWith(
                          fontWeight: FontWeight.normal,
                          fontSize: 12,
                          color: isHovered
                              ? const Color(0xFF2073DF)
                              : theme.typography.body?.color,
                        ),
                      ),
                    ),
                    if (displaySubtitle != null) ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        width: posterWidth,
                        child: Text(
                          displaySubtitle,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: theme.typography.caption?.copyWith(
                            fontWeight: FontWeight.normal,
                            fontSize: 12,
                            color: theme.typography.caption?.color
                                ?.withValues(alpha: 0.7),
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
      ),
    );
  }
}

// Poster icon button with hover effect
class _PosterIconButton extends StatefulWidget {
  final IconData? icon;
  final String? svgAssetPath;
  final bool isActive;
  final Color activeColor;
  final double scaleFactor;
  final VoidCallback? onPressed;

  const _PosterIconButton({
    super.key,
    this.icon,
    this.svgAssetPath,
    required this.isActive,
    required this.activeColor,
    required this.scaleFactor,
    this.onPressed,
  });

  @override
  State<_PosterIconButton> createState() => _PosterIconButtonState();
}

class _PosterIconButtonState extends State<_PosterIconButton> {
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
        onTap: widget.onPressed,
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

double resolveWindowScaleFactor(BuildContext context) {
  final windowWidth = MediaQuery.of(context).size.width;
  final windowScaleFactor = windowWidth / 1280.0;
  if (windowScaleFactor == 1) {
    return 1;
  }
  final scaled = 1 + (windowScaleFactor - 1) * 0.3;
  return scaled.clamp(1.0, 1.3);
}
