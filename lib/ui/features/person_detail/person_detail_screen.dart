import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../core/network/api_result.dart';
import '../../../data/models/person_models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/global_refresh.dart';
import '../../../providers/providers.dart';
import '../../shared/common/fn_cached_image.dart';
import '../../shared/common/app_load_error_view.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../shared/common/content_area_clip.dart';
import '../../shared/dialogs/app_dialog.dart';
import '../../shared/glass_menu_flyout.dart';
import '../../shared/metadata_dialog.dart';
import '../../shared/movie_poster.dart';
import '../../shared/overlay_glass.dart';
import '../../shared/person_placeholder.dart';
import '../../shared/toast.dart';
import '../movie_detail/detail_components.dart';
import 'person_detail_view_model.dart';
import '../../shared/g2_corner.dart';

/// Person detail page: avatar, name, biography and works grouped by job.
/// Built to mirror Compose PersonDetailScreen.
class PersonDetailScreen extends ConsumerWidget {
  final String guid;

  const PersonDetailScreen({super.key, required this.guid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Consume each global refresh request once for the current person detail page.
    ref.listen<GlobalRefreshRequest?>(
      currentGlobalRefreshRequestProvider,
      (_, next) {
        unawaited(
          ref.read(globalRefreshManagerProvider).handleRefresh(
                consumerId: 'person-detail:$guid',
                request: next,
                onRefresh: () => ref
                    .read(personDetailNotifierProvider(guid).notifier)
                    .refresh(),
              ),
        );
      },
    );
    final detailState = ref.watch(personDetailNotifierProvider(guid));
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
            data: (state) => _PersonDetailContent(state: state),
            loading: () => const Center(child: AppLoadingProgressRing()),
            error: (error, stack) {
              // The server has no record for this person (e.g. a credits entry
              // whose person row was never scraped); the web client shows its
              // generic empty state instead of an error, so mirror that.
              if (error is PersonNotFoundException) {
                return const _PersonNoData();
              }
              final message = error is FailureInfo
                  ? (error.displayMessage.isEmpty
                      ? error.message
                      : error.displayMessage)
                  : '$error';
              return AppLoadErrorView(
                error: FailureInfo.fromMessage(message),
                onRetry: () => ref
                    .read(personDetailNotifierProvider(guid).notifier)
                    .refresh(),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Empty state shown when the server has no record for the person, matching
/// the web client's generic "无数据" placeholder (same artwork as favorites).
class _PersonNoData extends StatelessWidget {
  const _PersonNoData();

  @override
  Widget build(BuildContext context) {
    final scaleFactor = resolveWindowScaleFactor(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            'assets/images/empty_folder.svg',
            width: 160 * scaleFactor,
            height: 150 * scaleFactor,
          ),
          const SizedBox(height: 12),
          Text(
            AppLocalizations.of(context).personNoData,
            style: FluentTheme.of(context).typography.body?.copyWith(
                  color:
                      FluentTheme.of(context).resources.textFillColorSecondary,
                ),
          ),
        ],
      ),
    );
  }
}

class _PersonDetailContent extends ConsumerWidget {
  final PersonDetailState state;

  const _PersonDetailContent({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final person = state.person;
    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(48, 56, 48, 24),
                child: _PersonHeader(person: person),
              ),
            ),
            if (state.actorWorks.isNotEmpty)
              _buildSection(context, ref, l10n.personSectionActor,
                  state.actorWorks),
            if (state.directorWorks.isNotEmpty)
              _buildSection(context, ref, l10n.personSectionDirector,
                  state.directorWorks),
            if (state.screenplayWorks.isNotEmpty)
              _buildSection(context, ref, l10n.personSectionWriter,
                  state.screenplayWorks),
            if (state.producerWorks.isNotEmpty)
              _buildSection(context, ref, l10n.personSectionProducer,
                  state.producerWorks),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ],
    );
  }

  Widget _buildSection(
    BuildContext context,
    WidgetRef ref,
    String title,
    List<PersonItemList> works,
  ) {
    final theme = FluentTheme.of(context);
    final posterRequestWidth =
        (130 * MediaQuery.devicePixelRatioOf(context)).round();
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(48, 8, 48, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.typography.subtitle,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final work in works)
                  MoviePoster(
                    posterPath: work.poster,
                    title: work.title,
                    subtitle: _takeYear(work.releaseDate),
                    score: work.voteAverage,
                    resolutions: work.mediaStream?.resolutions,
                    isFavorite: work.isFavorite == 1,
                    isWatched: work.watched == 1,
                    type: work.type,
                    guid: work.guid,
                    width: 130,
                    height: 195,
                    imagePixelWidth: posterRequestWidth,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String? _takeYear(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final t = value.trim();
    return t.length >= 4 ? t.substring(0, 4) : t;
  }
}

class _PersonHeader extends ConsumerStatefulWidget {
  final PersonResponse person;

  const _PersonHeader({required this.person});

  @override
  ConsumerState<_PersonHeader> createState() => _PersonHeaderState();
}

class _PersonHeaderState extends ConsumerState<_PersonHeader> {
  final _moreFlyoutController = FlyoutController();

  @override
  void dispose() {
    _moreFlyoutController.dispose();
    super.dispose();
  }

  Future<void> _handleToggleFavorite() async {
    final result = await ref
        .read(personDetailNotifierProvider(widget.person.guid).notifier)
        .toggleFavorite();
    if (!mounted) return;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          result.success
              ? result.message
              : AppLocalizations.of(
                  context,
                ).toastOperationFailedReason(result.message),
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'favorite:${widget.person.guid}',
        );
  }

  void _showMoreMenu() {
    if (_moreFlyoutController.isOpen) {
      _moreFlyoutController.close();
      return;
    }
    final person = widget.person;
    _moreFlyoutController.showFlyout<void>(
      placementMode: FlyoutPlacementMode.bottomLeft,
      builder: (flyoutContext) => GlassMenuFlyout(
        items: personMetadataActions(context, flyoutContext, person),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final person = widget.person;
    final theme = FluentTheme.of(context);
    final l10n = AppLocalizations.of(context);
    final isAdmin = ref.watch(userInfoProvider).valueOrNull?.isAdmin == 1;
    final isFavorite = person.isFavorite == 1;
    final textColor = theme.typography.body?.color;
    final resolvedTextColor = textColor ?? Colors.white;
    final hasBiography =
        person.biography != null && person.biography!.trim().isNotEmpty;
    final avatarRequestWidth =
        (180 * MediaQuery.devicePixelRatioOf(context)).round();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Avatar, 2:3 ratio
        G2ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 180,
            height: 270,
            child: ColoredBox(
              color: personPlaceholderBackgroundColor(context),
              child: person.profile != null && person.profile!.isNotEmpty
                  ? FnCachedImage(
                      posterPath: person.profile!,
                      requestWidth: avatarRequestWidth,
                      placeholderSize: 28,
                      placeholder: const PersonPlaceholder(iconSize: 96),
                      errorWidget: const PersonPlaceholder(iconSize: 96),
                      imageBuilder: (context, imageProvider) =>
                          PersonAvatarImage(
                            imageProvider: imageProvider,
                            iconSize: 96,
                          ),
                    )
                  : const PersonPlaceholder(iconSize: 96),
            ),
          ),
        ),
        const SizedBox(width: 32),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                person.name,
                style: theme.typography.title,
              ),
              if (person.originalName != null &&
                  person.originalName!.trim().isNotEmpty &&
                  person.originalName != person.name) ...[
                const SizedBox(height: 4),
                Text(
                  person.originalName!,
                  style: theme.typography.body?.copyWith(
                    color: theme.resources.textFillColorSecondary,
                  ),
                ),
              ],
              if (hasBiography) ...[
                const SizedBox(height: 16),
                _BiographyText(biography: person.biography!),
              ],
              const SizedBox(height: 16),
              // The action buttons share one Impeller backdrop read.
              GlassBackdropGroup(
                child: Row(
                  children: [
                    CircleIconButton(
                      key: ValueKey('person-favorite-${person.guid}'),
                      icon: isFavorite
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
                          isFavorite
                              ? const Color(0xFFFF0420)
                              : resolvedTextColor,
                          BlendMode.srcIn,
                        ),
                      ),
                      tooltip: isFavorite
                          ? l10n.actionFavoriteRemove
                          : l10n.actionFavoriteAdd,
                      onPressed: _handleToggleFavorite,
                    ),
                    if (isAdmin) ...[
                      const SizedBox(width: 16),
                      if (OverlayGlass.of(context))
                        PaintingGlassMenu(
                          triggerBuilder: (_, toggle) => CircleIconButton(
                            key: ValueKey('person-more-${person.guid}'),
                            icon: FluentIcons.more,
                            tooltip: l10n.actionMore,
                            onPressed: toggle,
                          ),
                          items: personMetadataGlassActions(context, person),
                        )
                      else
                        FlyoutTarget(
                          controller: _moreFlyoutController,
                          child: CircleIconButton(
                            key: ValueKey('person-more-${person.guid}'),
                            icon: FluentIcons.more,
                            tooltip: l10n.actionMore,
                            onPressed: _showMoreMenu,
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
    );
  }
}

/// Biography truncated to a fixed number of visual lines like the web person
/// page: when the text overflows, a blue "更多" link is inlined at the end of
/// the last visible line (its width reserved) and tapping it opens the full
/// text in a dialog. No expand/collapse in place.
class _BiographyText extends StatefulWidget {
  final String biography;

  const _BiographyText({required this.biography});

  // Mirrors the web person page (lines: 7, 15px/23px).
  static const _maxLines = 7;
  static const _textStyle = TextStyle(fontSize: 14, height: 20 / 14);
  static const _moreStyle = TextStyle(
    fontSize: 14,
    height: 20 / 14,
    color: appDialogPrimaryColor,
  );

  @override
  State<_BiographyText> createState() => _BiographyTextState();
}

class _BiographyTextState extends State<_BiographyText> {
  final _dialogScrollController = ScrollController();
  String? _visibleText;
  bool _overflowed = false;

  @override
  void dispose() {
    _dialogScrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_BiographyText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.biography != widget.biography) {
      _visibleText = null;
      _overflowed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _measure(constraints.maxWidth);
        return Text.rich(
          TextSpan(
            style: _BiographyText._textStyle,
            children: [
              TextSpan(text: _visibleText ?? widget.biography),
              if (_overflowed)
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      key: const ValueKey('person-biography-more'),
                      onTap: () => _showFullBiography(context),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(AppLocalizations.of(context).personMore,
                            style: _BiographyText._moreStyle),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Measures the biography against [maxWidth] and computes the truncated
  /// text that fits [_BiographyText._maxLines] lines including the inline
  /// "更多" link on the last line.
  void _measure(double maxWidth) {
    if (maxWidth <= 0 || !maxWidth.isFinite) return;
    final painter = TextPainter(
      text: TextSpan(text: widget.biography, style: _BiographyText._textStyle),
      textDirection: TextDirection.ltr,
      maxLines: _BiographyText._maxLines,
    )..layout(maxWidth: maxWidth);
    if (!painter.didExceedMaxLines) {
      _visibleText = widget.biography;
      _overflowed = false;
      return;
    }

    final morePainter = TextPainter(
      text: TextSpan(
          text: AppLocalizations.of(context).personMore,
          style: _BiographyText._moreStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    final reserved = morePainter.width + 4; // 4px gap before the link.

    final lines = painter.computeLineMetrics();
    final lastLine = lines.last;
    final lastLineEnd = painter
        .getPositionForOffset(
          Offset(lastLine.left + lastLine.width, lastLine.baseline),
        )
        .offset;

    // If the last rendered line still has room for the link, keep it whole;
    // otherwise cut the last line so text + link fit.
    var end = lastLineEnd;
    if (lastLine.left + lastLine.width + reserved > maxWidth) {
      final target = maxWidth - reserved;
      var lo = 0, hi = lastLineEnd;
      final probe = TextPainter(textDirection: TextDirection.ltr);
      while (lo < hi) {
        final mid = (lo + hi + 1) ~/ 2;
        probe.text = TextSpan(
          text: widget.biography.substring(0, mid),
          style: _BiographyText._textStyle,
        );
        probe.layout(maxWidth: maxWidth);
        final probeLines = probe.computeLineMetrics();
        final probeLast = probeLines.last;
        final lastWidth = probeLast.left + probeLast.width;
        if (probeLines.length <= _BiographyText._maxLines &&
            lastWidth <= target) {
          lo = mid;
        } else {
          hi = mid - 1;
        }
      }
      end = lo;
    }
    _visibleText = widget.biography.substring(0, end);
    _overflowed = true;
  }

  void _showFullBiography(BuildContext context) {
    // Like the changelog dialog: build AppDialog directly so the close button
    // pops with the dialog's own context (showAppDialog's builder discards it).
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AppDialog<void>(
        title: AppLocalizations.of(dialogContext).personBiographyTitle,
        constraints: const BoxConstraints(
          minWidth: 560,
          maxWidth: 744,
          maxHeight: 720,
        ),
        onClose: () => Navigator.of(dialogContext).pop(),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 640),
          // Reserve a right gutter so the scrollbar sits beside the text rather
          // than over it; macOS' default Cupertino scrollbar is replaced by
          // fluent_ui's own so the gutter and theming stay consistent.
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(dialogContext)
                .copyWith(scrollbars: false),
            child: Scrollbar(
              controller: _dialogScrollController,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _dialogScrollController,
                primary: false,
                padding: const EdgeInsets.only(right: 16),
                child:
                    Text(widget.biography, style: _BiographyText._textStyle),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
