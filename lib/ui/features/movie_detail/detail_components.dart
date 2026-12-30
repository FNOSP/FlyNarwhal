import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/models/movie_detail_models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../data/utils/fn_data_convertor.dart';

import 'package:fly_narwhal/ui/shared/app_button.dart';
import 'package:fly_narwhal/ui/shared/media_category_icon.dart';

import '../../navigation/poster_transition.dart';
import '../../shared/g2_corner.dart';

const kAccentColor = Color(0xFF2173DF);

/// A detail-page backdrop that fades into the shell background near the
/// bottom edge instead of ending in a hard band.
///
/// The [child] — typically the backdrop image plus any contrast layers — is
/// masked out toward the bottom, while a theme-aware scrim over the lower half
/// keeps overlaid titles legible.
class FadingBackdrop extends StatelessWidget {
  const FadingBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final scrim = theme.resources.smokeFillColorDefault;
    // The shell may paint moving artwork rather than a solid scaffold color.
    // Fade the image and its contrast layer together, but not the title.
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          scrim.withAlpha(255),
          scrim.withAlpha(242),
          scrim.withAlpha(204),
          scrim.withAlpha(153),
          scrim.withAlpha(96),
          scrim.withAlpha(36),
          Colors.transparent,
        ],
        stops: theme.brightness == Brightness.light
            ? const [0.45, 0.64, 0.76, 0.84, 0.90, 0.96, 1.0]
            : const [0.45, 0.58, 0.69, 0.78, 0.86, 0.94, 1.0],
      ).createShader,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, scrim, scrim.withValues(alpha: 0.65)],
            stops: const [0.45, 0.82, 1.0],
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Primary play button shown in detail page headers.
///
/// Captures its own bounds on tap and hands them to [onPressed] as a
/// [PosterOrigin], so the player expands from — and collapses back to — this
/// button, mirroring the cover-launched transition on posters.
class DetailPlayButton extends StatefulWidget {
  final String text;
  final ValueChanged<PosterOrigin?> onPressed;

  const DetailPlayButton({
    super.key,
    required this.text,
    required this.onPressed,
  });

  @override
  State<DetailPlayButton> createState() => _DetailPlayButtonState();
}

class _DetailPlayButtonState extends State<DetailPlayButton> {
  final GlobalKey _buttonKey = GlobalKey();

  void _handlePressed() {
    widget.onPressed(PosterOrigin.captureControl(_buttonKey));
  }

  @override
  Widget build(BuildContext context) {
    final accent = overlayAccentColor(context, fallback: kAccentColor);
    final foreground = foregroundOnAccent(accent);
    return KeyedSubtree(
      key: _buttonKey,
      child: SizedBox(
        height: 56,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 160),
          child: AppFilledButton(
            onPressed: _handlePressed,
            style: ButtonStyle(
              backgroundColor: WidgetStatePropertyAll(accent),
              shape: const WidgetStatePropertyAll(StadiumBorder()),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 24),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SvgPicture.asset(
                  'assets/images/btn_play.svg',
                  width: 28,
                  height: 28,
                  colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
                ),
                const SizedBox(width: 8),
                Transform.translate(
                  offset: const Offset(0, 2),
                  child: Text(
                    widget.text,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                      height: 1.0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Separator extends StatelessWidget {
  const Separator({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0),
      child: Text(
        '/',
        style: TextStyle(
          color: FluentTheme.of(context).typography.caption?.color
              ?.withValues(alpha: 0.5),
          fontSize: 14,
        ),
      ),
    );
  }
}

/// Arranges detail-page actions beside metadata when space permits.
///
/// Narrow content areas stack the sections so selectors can wrap without
/// competing with the action buttons for horizontal space.
class DetailHeaderLayout extends StatelessWidget {
  /// Creates a responsive header with independently wrapping sections.
  const DetailHeaderLayout({
    super.key,
    required this.actions,
    required this.details,
    this.horizontalSpacing = 24,
  });

  /// Playback and secondary actions, typically arranged in a [Wrap].
  final Widget actions;

  /// Metadata and stream selectors.
  final Widget details;

  /// Gap between sections in the wide layout.
  final double horizontalSpacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 1000) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [actions, const SizedBox(height: 24), details],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            actions,
            SizedBox(width: horizontalSpacing),
            Expanded(child: details),
          ],
        );
      },
    );
  }
}

class DetailTags extends StatelessWidget {
  final ItemResponse item;
  final String? formatedTotalDuration;
  final Map<String, String> iso3166Map;
  final Map<int, String> genresMap;
  final String? smartAnalysisStatusText;

  /// Trickplay sprite task status, shown as the last "/"-separated tag
  /// (movies only; null hides it).
  final String? thumbnailStatusText;

  /// When set, the sprite status renders as a link opening its failure detail.
  final VoidCallback? onThumbnailStatusTap;

  /// 剧集详情页（Web /v/tv/episode/:guid）的标签栏仅展示「年份 / 时长」，
  /// 不含评分、分级、类型、地区与媒体库名——与 Web 一致。
  final bool isEpisode;

  const DetailTags({
    super.key,
    required this.item,
    this.formatedTotalDuration,
    this.iso3166Map = const {},
    this.genresMap = const {},
    this.smartAnalysisStatusText,
    this.thumbnailStatusText,
    this.onThumbnailStatusTap,
    this.isEpisode = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final List<Widget> items = [];

    final voteAverage = double.tryParse(item.voteAverage) ?? 0.0;
    if (!isEpisode && voteAverage > 0) {
      items.add(
        Text(
          l10n.tvDetailScore(voteAverage.toStringAsFixed(1)),
          style: const TextStyle(color: Color(0xFFFACC15), fontSize: 14),
        ),
      );
    }

    if (!isEpisode &&
        item.contentRatings != null &&
        item.contentRatings!.isNotEmpty) {
      items.add(
        Text(
          item.contentRatings!,
          style: TextStyle(
            color: FluentTheme.of(context).typography.body?.color
                ?.withValues(alpha: 0.8),
            fontSize: 14,
          ),
        ),
      );
    }

    if (item.airDate != null && item.airDate!.length >= 4) {
      items.add(
        Text(
          item.airDate!.substring(0, 4),
          style: TextStyle(
            color: FluentTheme.of(context).typography.body?.color
                ?.withValues(alpha: 0.8),
            fontSize: 14,
          ),
        ),
      );
    }

    if (!isEpisode && item.genres != null && item.genres!.isNotEmpty) {
      final genresText = item.genres!
          .map((id) => genresMap[id] ?? '')
          .where((s) => s.isNotEmpty)
          .join(' ');

      if (genresText.isNotEmpty) {
        items.add(
          Text(
            genresText,
            style: TextStyle(
              color: FluentTheme.of(context).typography.body?.color
                  ?.withValues(alpha: 0.8),
              fontSize: 14,
            ),
          ),
        );
      }
    }

    if (!isEpisode &&
        item.productionCountries != null &&
        item.productionCountries!.isNotEmpty) {
      final countriesText = item.productionCountries!
          .map((c) {
            final parts = c
                .split(RegExp(r'[^A-Za-z]+'))
                .where((p) => p.isNotEmpty);
            final converted = parts.map((p) => iso3166Map[p] ?? p).join(' ');
            return converted.isNotEmpty ? converted : c;
          })
          .where((c) => c.isNotEmpty)
          .join(' ');
      if (countriesText.isNotEmpty) {
        items.add(
          Text(
            countriesText,
            style: TextStyle(
              color: FluentTheme.of(context).typography.body?.color
                  ?.withValues(alpha: 0.8),
              fontSize: 14,
            ),
          ),
        );
      }
    }

    if (formatedTotalDuration != null && formatedTotalDuration!.isNotEmpty) {
      items.add(
        Text(
          formatedTotalDuration!,
          style: TextStyle(
            color: FluentTheme.of(context).typography.body?.color
                ?.withValues(alpha: 0.8),
            fontSize: 14,
          ),
        ),
      );
    }

    if (!isEpisode && item.ancestorName.isNotEmpty) {
      final ancestorTextStyle = TextStyle(
        color: FluentTheme.of(context).typography.body?.color
            ?.withValues(alpha: 0.8),
        fontSize: 14,
      );
      // 复刻 Web：媒体库名前显示按库 category 选择的图标
      // （Movie/TV/Mix/IPTV/Others，缺省按 Others）。
      items.add(
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            buildMediaCategoryIcon(
              category: item.ancestorCategory,
              size: 16,
              color: ancestorTextStyle.color,
            ),
            const SizedBox(width: 4),
            Text(item.ancestorName, style: ancestorTextStyle),
          ],
        ),
      );
    }

    if (!isEpisode &&
        smartAnalysisStatusText != null &&
        smartAnalysisStatusText!.isNotEmpty) {
      items.add(
        Text(
          l10n.movieDetailSmartAnalysisStatus(smartAnalysisStatusText!),
          style: TextStyle(
            color: FluentTheme.of(context).typography.body?.color
                ?.withValues(alpha: 0.8),
            fontSize: 14,
          ),
        ),
      );
    }

    if (!isEpisode &&
        thumbnailStatusText != null &&
        thumbnailStatusText!.isNotEmpty) {
      final statusStyle = TextStyle(
        color: FluentTheme.of(context).typography.body?.color
            ?.withValues(alpha: 0.8),
        fontSize: 14,
      );
      final label = l10n.movieDetailThumbnailStatus(thumbnailStatusText!);
      items.add(
        onThumbnailStatusTap == null
            ? Text(label, style: statusStyle)
            : _TagLink(
                label: label,
                style: statusStyle,
                onTap: onThumbnailStatusTap!,
              ),
      );
    }

    final List<Widget> displayItems = [];
    for (int i = 0; i < items.length; i++) {
      displayItems.add(items[i]);
      if (i < items.length - 1) {
        displayItems.add(const Separator());
      }
    }

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      children: displayItems,
    );
  }
}

/// A metadata tag that opens something on tap. Stateful only to own its
/// recognizer: building one per build would leak it.
class _TagLink extends StatefulWidget {
  const _TagLink({
    required this.label,
    required this.style,
    required this.onTap,
  });

  final String label;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  State<_TagLink> createState() => _TagLinkState();
}

class _TagLinkState extends State<_TagLink> {
  late final TapGestureRecognizer _recognizer = TapGestureRecognizer()
    ..onTap = () => widget.onTap();

  @override
  void dispose() {
    _recognizer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return Text.rich(
      TextSpan(
        text: widget.label,
        style: widget.style.copyWith(
          color: theme.accentColor.defaultBrushFor(theme.brightness),
          decoration: TextDecoration.underline,
        ),
        mouseCursor: SystemMouseCursors.click,
        recognizer: _recognizer,
      ),
    );
  }
}

class ImdbLink extends StatefulWidget {
  final String imdbId;

  const ImdbLink({super.key, required this.imdbId});

  @override
  State<ImdbLink> createState() => _ImdbLinkState();
}

class _ImdbLinkState extends State<ImdbLink> {
  bool isHovered = false;

  @override
  Widget build(BuildContext context) {
    if (widget.imdbId.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.linkLabel,
          style: TextStyle(
            color: FluentTheme.of(context).typography.body?.color
                ?.withValues(alpha: 0.8),
            fontSize: 14,
          ),
        ),
        MouseRegion(
          onEnter: (_) => setState(() => isHovered = true),
          onExit: (_) => setState(() => isHovered = false),
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () async {
              final url = 'https://www.imdb.com/title/${widget.imdbId}/';
              if (await canLaunchUrl(Uri.parse(url))) {
                await launchUrl(Uri.parse(url));
              }
            },
            child: Text(
              l10n.imdbLinkLabel,
              style: TextStyle(
                color: FluentTheme.of(context).typography.bodyStrong?.color,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                decoration: isHovered ? TextDecoration.underline : null,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class MediaDescription extends StatefulWidget {
  final String overview;
  final VoidCallback onMore;
  final bool isSeason;

  const MediaDescription({
    super.key,
    required this.overview,
    required this.onMore,
    this.isSeason = false,
  });

  @override
  State<MediaDescription> createState() => _MediaDescriptionState();
}

class _MediaDescriptionState extends State<MediaDescription> {
  static const double _moreGap = 4;
  // 测量与渲染布局差异的安全余量：避免“恰好填满”的临界状态
  // 把“更多”按钮挤到被 maxLines 裁掉的下一行。
  static const double _layoutSlack = 1.0;

  @override
  Widget build(BuildContext context) {
    final moreLabel = AppLocalizations.of(context).actionMore2;
    final maxLines = widget.isSeason ? 2 : 4;
    final processedOverview = widget.overview.replaceAll('\n\n', '\n');
    // 测量用样式必须与 Text.rich 实际渲染继承的字体一致（含 DefaultTextStyle
    // 的 fontFamily 等），否则 TextPainter 与 RenderParagraph 对同一文本的
    // 换行宽度不一致，“更多”按钮会在窄宽度下被挤出裁掉。
    final bodyStyle = DefaultTextStyle.of(context).style.merge(
      TextStyle(
        color: FluentTheme.of(context).typography.body?.color
            ?.withValues(alpha: 0.8),
        fontSize: 15,
        height: 1.5,
      ),
    );
    final moreStyle = TextStyle(
      color: overlayAccentColor(context, fallback: kAccentColor),
      fontSize: 15,
      height: 1.5,
    );
    final measuredMoreStyle = DefaultTextStyle.of(context).style
        .merge(moreStyle);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;

        // 参考 Web 端:按字符截断文本为“更多”按钮留出空间,
        // 按钮作为内联元素放在最后一行,避免渐变遮罩盖住文字造成重叠。
        final fullPainter = TextPainter(
          text: TextSpan(text: processedOverview, style: bodyStyle),
          maxLines: maxLines,
          textDirection: TextDirection.ltr,
        );
        fullPainter.layout(maxWidth: maxWidth);

        if (!fullPainter.didExceedMaxLines) {
          return Text(processedOverview, style: bodyStyle);
        }

        final moreWidth = (TextPainter(
          text: TextSpan(text: moreLabel, style: measuredMoreStyle),
          textDirection: TextDirection.ltr,
        )..layout()).width;
        final reservedWidth = moreWidth + _moreGap;

        bool fitsWithMore(int prefixLen) {
          final tp = TextPainter(
            text: TextSpan(
              text: '${processedOverview.substring(0, prefixLen)}...',
              style: bodyStyle,
            ),
            maxLines: maxLines,
            textDirection: TextDirection.ltr,
          );
          tp.layout(maxWidth: maxWidth);
          if (tp.didExceedMaxLines) return false;
          final lines = tp.computeLineMetrics();
          // 未占满 maxLines 时无需预留;占满则最后一行需为“更多”留出空间。
          // 注意:此处不能用 WidgetSpan 占位——裸 TextPainter 无法布局占位组件。
          return lines.length < maxLines ||
              lines.last.width + reservedWidth + _layoutSlack <= maxWidth;
        }

        // 二分查找能放下“更多”按钮的最长前缀
        int lo = 0;
        int hi = processedOverview.length;
        while (lo < hi) {
          final mid = (lo + hi + 1) >> 1;
          if (fitsWithMore(mid)) {
            lo = mid;
          } else {
            hi = mid - 1;
          }
        }
        final truncated = processedOverview.substring(0, lo).trimRight();

        // 将“更多”按钮推到最后一行右端,与 Web 端视觉一致
        final truncatedPainter = TextPainter(
          text: TextSpan(text: '$truncated...', style: bodyStyle),
          maxLines: maxLines,
          textDirection: TextDirection.ltr,
        );
        truncatedPainter.layout(maxWidth: maxWidth);
        final lastLineWidth =
            truncatedPainter.computeLineMetrics().lastOrNull?.width ?? 0.0;
        // 留出安全余量，避免“恰好填满”的临界宽度把按钮挤到被裁掉的下一行。
        final spacerWidth =
            (maxWidth - lastLineWidth - reservedWidth - _layoutSlack).clamp(
              0.0,
              maxWidth,
            );

        return Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '$truncated...', style: bodyStyle),
              WidgetSpan(
                alignment: PlaceholderAlignment.bottom,
                child: SizedBox(width: spacerWidth, height: 1),
              ),
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: widget.onMore,
                    child: Padding(
                      padding: const EdgeInsets.only(left: _moreGap),
                      child: Text(moreLabel, style: moreStyle),
                    ),
                  ),
                ),
              ),
            ],
          ),
          maxLines: maxLines,
          overflow: TextOverflow.clip,
        );
      },
    );
  }
}

class MediaDescriptionDialog extends StatelessWidget {
  final String title;
  final String content;

  const MediaDescriptionDialog({
    super.key,
    required this.title,
    required this.content,
  });

  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: FluentTheme.of(context).typography.subtitle),
          AppIconButton(
            icon: const Icon(FluentIcons.chrome_close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Text(
          content,
          style: TextStyle(
            fontSize: 15,
            height: 1.6,
            color: FluentTheme.of(context).typography.body?.color
                ?.withValues(alpha: 0.8),
          ),
        ),
      ),
    ).withOverlayGlass();
  }
}

class CircleIconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color? iconColor;
  final Widget? iconWidget;
  final double iconSize;

  const CircleIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconColor,
    this.iconWidget,
    this.iconSize = 22,
  });

  @override
  State<CircleIconButton> createState() => _CircleIconButtonState();
}

class _CircleIconButtonState extends State<CircleIconButton> {
  /// Minimum time the pressed effect stays visible, so a quick tap (trackpad
  /// tap-to-click, fast mouse click) still shows the press feedback.
  static const _minPressFeedback = Duration(milliseconds: 140);

  bool _hovered = false;
  bool _pressed = false;
  DateTime? _pressedAt;
  Timer? _releaseTimer;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  void _handlePointerDown() {
    _releaseTimer?.cancel();
    _releaseTimer = null;
    _pressedAt = DateTime.now();
    _setPressed(true);
  }

  void _handlePointerRelease() {
    final pressedAt = _pressedAt;
    final elapsed = pressedAt == null
        ? _minPressFeedback
        : DateTime.now().difference(pressedAt);
    final remaining = _minPressFeedback - elapsed;
    if (remaining <= Duration.zero) {
      _setPressed(false);
      return;
    }
    _releaseTimer?.cancel();
    _releaseTimer = Timer(remaining, () {
      _releaseTimer = null;
      if (mounted) _setPressed(false);
    });
  }

  @override
  void dispose() {
    _releaseTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glass = OverlayGlass.of(context);
    final isDark = FluentTheme.of(context).brightness == Brightness.dark;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: _hovered ? 0.3 : 0.1)
        : Colors.black.withValues(alpha: _hovered ? 0.4 : 0.22);
    final backgroundColor = _hovered
        ? Colors.white.withValues(alpha: 0.02)
        : Colors.transparent;
    final icon =
        widget.iconWidget ??
        Icon(widget.icon, color: widget.iconColor, size: widget.iconSize);
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Listener(
          onPointerDown: (_) => _handlePointerDown(),
          onPointerUp: (_) => _handlePointerRelease(),
          onPointerCancel: (_) => _handlePointerRelease(),
          child: GestureDetector(
            onTap: widget.onPressed,
            child: glass
                ? AnimatedScale(
                    scale: _pressed ? 1.12 : 1.0,
                    duration: Duration(milliseconds: _pressed ? 110 : 280),
                    curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
                    child: CircleGlassSurface(
                      hovered: _hovered,
                      pressed: _pressed,
                      child: icon,
                    ),
                  )
                : AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: backgroundColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: borderColor),
                    ),
                    child: Center(child: icon),
                  ),
          ),
        ),
      ),
    );
  }
}

class MediaQualityTag extends StatelessWidget {
  final String text;

  const MediaQualityTag({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();
    final raw = text.trim();
    const imageTags = {
      'DolbySurround': 'dolby_surround_logo.png',
      'DolbyVision': 'dolby_vision_logo.png',
      'DTS': 'dts_logo.png',
      'DolbyAtmos': 'dolby_atmos_logo.png',
    };
    if (imageTags.containsKey(raw)) {
      return Image.asset(
        'assets/images/${imageTags[raw]}',
        height: 24,
        color: Colors.white.withValues(alpha: 0.5),
        colorBlendMode: BlendMode.srcIn,
      );
    }
    final lower = raw.toLowerCase();
    final isResolution = lower.endsWith('k') || lower.endsWith('p');
    const textColor = Colors.white;
    final backgroundColor = Colors.white.withValues(alpha: 0.2);
    final borderColor = Colors.white.withValues(alpha: 0.5);

    if (isResolution) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: g2Decoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          raw.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: textColor,
            height: 1.1,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: g2Decoration(
        side: BorderSide(color: borderColor, width: 1.0),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        raw,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: textColor.withValues(alpha: 0.9),
          height: 1.1,
        ),
      ),
    );
  }
}

class VideoSelectionBox extends StatefulWidget {
  final String text;
  final VoidCallback onClick;
  final bool isSelected;

  const VideoSelectionBox({
    super.key,
    required this.text,
    required this.onClick,
    required this.isSelected,
  });

  @override
  State<VideoSelectionBox> createState() => _VideoSelectionBoxState();
}

class _VideoSelectionBoxState extends State<VideoSelectionBox> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = overlayAccentColor(context, fallback: kAccentColor);
    final textColor = widget.isSelected
        ? accent
        : theme.typography.body?.color ?? Colors.white;
    final borderColor = widget.isSelected
        ? accent
        : _isHovered
        ? Colors.white.withValues(alpha: 0.3)
        : Colors.white.withValues(alpha: 0.1);
    final backgroundColor = _isHovered
        ? Colors.white.withValues(alpha: 0.02)
        : Colors.transparent;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onClick,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 128,
          height: 36,
          alignment: Alignment.center,
          decoration: g2Decoration(
            color: backgroundColor,
            side: BorderSide(
              color: borderColor,
              width: widget.isSelected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            widget.text,
            style: TextStyle(
              color: textColor,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
      ),
    );
  }
}

class StreamOptionItem<T> {
  final String title;
  final String subtitle1;
  final String subtitle2;
  final String subtitle3;
  final T value;
  final bool isDefault;
  final bool isExternal;
  final bool isNoDisplay;

  StreamOptionItem({
    required this.title,
    required this.value,
    this.subtitle1 = '',
    this.subtitle2 = '',
    this.subtitle3 = '',
    this.isDefault = false,
    this.isExternal = false,
    this.isNoDisplay = false,
  });
}

/// Hover-open Fluent popover used by non-painting themes.
class _SelectorFluentPopover extends StatefulWidget {
  const _SelectorFluentPopover({
    required this.width,
    required this.triggerBuilder,
    required this.contentBuilder,
    this.onOpen,
    this.onClose,
  });

  final double width;
  final Widget Function(BuildContext context, VoidCallback toggle)
  triggerBuilder;
  final Widget Function(BuildContext context, VoidCallback close)
  contentBuilder;

  final VoidCallback? onOpen;
  final VoidCallback? onClose;

  @override
  State<_SelectorFluentPopover> createState() => _SelectorFluentPopoverState();
}

class _SelectorFluentPopoverState extends State<_SelectorFluentPopover> {
  final FlyoutController _controller = FlyoutController();
  Timer? _hideTimer;
  final _panelKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleControllerChanged);
  }

  void _handleControllerChanged() {
    if (_controller.isOpen) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_trackPointer);
      widget.onOpen?.call();
    } else {
      _stopTracking();
      widget.onClose?.call();
    }
  }

  void _stopTracking() {
    _hideTimer?.cancel();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_trackPointer);
  }

  @override
  void dispose() {
    _controller.removeListener(_handleControllerChanged);
    if (_controller.isOpen) _stopTracking();
    _controller.dispose();
    super.dispose();
  }

  void _show() {
    if (_controller.isOpen) return;
    _controller.showFlyout<void>(
      placementMode: FlyoutPlacementMode.auto,
      barrierDismissible: false,
      dismissOnPointerMoveAway: false,
      builder: (context) => FlyoutContent(
        key: _panelKey,
        child: SizedBox(
          width: widget.width,
          child: widget.contentBuilder(context, _controller.close),
        ),
      ),
    );
  }

  static bool _contains(BuildContext? context, Offset position) {
    final box = context?.findRenderObject();
    return box is RenderBox &&
        box.attached &&
        box.hasSize &&
        box.size.contains(box.globalToLocal(position));
  }

  // The modal route sends a synthetic exit to the trigger even when the
  // mouse is stationary. Track real movement across both route surfaces.
  void _trackPointer(PointerEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    if (event is PointerHoverEvent || event is PointerMoveEvent) {
      if (_contains(context, event.position) ||
          _contains(_panelKey.currentContext, event.position)) {
        _hideTimer?.cancel();
        return;
      }
    } else if (event is! PointerRemovedEvent) {
      return;
    }
    if (_hideTimer?.isActive ?? false) return;
    _hideTimer = Timer(const Duration(milliseconds: 160), () {
      if (mounted && _controller.isOpen) _controller.close();
    });
  }

  @override
  Widget build(BuildContext context) => FlyoutTarget(
    controller: _controller,
    child: MouseRegion(
      onEnter: (_) => _show(),
      child: widget.triggerBuilder(context, _show),
    ),
  );
}

// ===========================================================================
// macOS liquid-glass stream selectors (movie detail page only)
// ===========================================================================
//
// These selectors are intentionally isolated from the player's subtitle and
// audio controls. The player keeps its dark solid panel and Fluent styling;
// the detail page adopts the active painting's liquid glass with macOS popover
// motion. `SubtitleSelectionPanel` (shared with the player) is left untouched.

/// A detail-page selector popover using the same liquid-glass morph engine as
/// the web demo: [GlassPopover] drives the two-blob spring morph with the
/// active painting's glass settings, anchored centered on its trigger. The
/// vertical direction adapts to the available space: it opens downward when
/// the panel fits below, and upward when only the space above is sufficient.
class _SelectorLiquidPopover extends StatefulWidget {
  const _SelectorLiquidPopover({
    required this.width,
    required this.triggerBuilder,
    required this.contentBuilder,
    this.onOpen,
    this.onClose,
  });

  final double width;
  final Widget Function(BuildContext context, VoidCallback toggle)
  triggerBuilder;
  final Widget Function(BuildContext context, VoidCallback close)
  contentBuilder;
  final VoidCallback? onOpen;
  final VoidCallback? onClose;

  @override
  State<_SelectorLiquidPopover> createState() => _SelectorLiquidPopoverState();
}

class _SelectorLiquidPopoverState extends State<_SelectorLiquidPopover> {
  static const EdgeInsets _screenPadding = EdgeInsets.all(12);

  final GlassPopoverController _controller = GlassPopoverController();
  final GlobalKey _triggerKey = GlobalKey();
  double? _contentHeight;
  bool _openUpward = false;

  static void _ignoreClose() {}

  void _handleTriggerTap() {
    if (_controller.isOpen) return;
    final triggerBox =
        _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    final screenSize = MediaQuery.maybeSizeOf(context);
    final contentHeight = _contentHeight;
    var openUpward = false;
    if (triggerBox != null &&
        triggerBox.hasSize &&
        screenSize != null &&
        contentHeight != null) {
      final overlay = Overlay.maybeOf(context);
      final overlayBox = overlay?.context.findRenderObject() as RenderBox?;
      final position = overlayBox != null
          ? triggerBox.localToGlobal(Offset.zero, ancestor: overlayBox)
          : triggerBox.localToGlobal(Offset.zero);
      final view = View.of(context);
      final insets = EdgeInsets.fromViewPadding(
        view.padding,
        view.devicePixelRatio,
      );
      final spaceAbove = position.dy - _screenPadding.top - insets.top;
      final spaceBelow =
          screenSize.height -
          (position.dy + triggerBox.size.height) -
          _screenPadding.bottom -
          insets.bottom;
      final availableHeight =
          screenSize.height -
          _screenPadding.top -
          _screenPadding.bottom -
          insets.top -
          insets.bottom;
      final neededHeight = contentHeight > availableHeight
          ? availableHeight
          : contentHeight;
      openUpward =
          spaceBelow < neededHeight &&
          (spaceAbove >= neededHeight || spaceAbove > spaceBelow);
    }
    setState(() => _openUpward = openUpward);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.open();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PaintingGlassTheme(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          GlassPopover(
            controller: _controller,
            triggerBuilder: (context, _) => KeyedSubtree(
              key: _triggerKey,
              child: widget.triggerBuilder(context, _handleTriggerTap),
            ),
            contentBuilder: widget.contentBuilder,
            alignment: _openUpward
                ? GlassMenuAlignment.bottomCenter
                : GlassMenuAlignment.topCenter,
            autoAdjustToScreen: true,
            screenPadding: _screenPadding,
            popoverWidth: widget.width,
            popoverBorderRadius: 12,
            quality: GlassQuality.premium,
            settings: paintingPanelSettings(context),
            onOpen: widget.onOpen,
            onClose: widget.onClose,
          ),
          Positioned(
            left: 0,
            top: 0,
            child: IgnorePointer(
              child: Offstage(
                child: _SelectorContentMeasure(
                  onChange: (size) => _contentHeight = size.height,
                  child: SizedBox(
                    width: widget.width,
                    child: widget.contentBuilder(context, _ignoreClose),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectorContentMeasure extends SingleChildRenderObjectWidget {
  const _SelectorContentMeasure({required this.onChange, super.child});

  final ValueChanged<Size> onChange;

  @override
  _RenderSelectorContentMeasure createRenderObject(BuildContext context) =>
      _RenderSelectorContentMeasure(onChange);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSelectorContentMeasure renderObject,
  ) {
    renderObject.onChange = onChange;
  }
}

class _RenderSelectorContentMeasure extends RenderProxyBox {
  _RenderSelectorContentMeasure(this.onChange);

  ValueChanged<Size> onChange;
  Size? _lastSize;

  @override
  void performLayout() {
    super.performLayout();
    final size = child?.size ?? Size.zero;
    if (_lastSize != size) {
      _lastSize = size;
      onChange(size);
    }
  }
}

/// The entry pill (trigger) for a detail-page selector. Matches the app's
/// other painting-glass capsules when a painting theme is active and falls
/// back to a bordered Fluent pill otherwise.
Widget _buildSelectorEntryPill(
  BuildContext context, {
  required String label,
  required bool active,
  required bool isOpen,
}) {
  final theme = FluentTheme.of(context);
  final textColor = theme.typography.body?.color ?? Colors.white;

  final content = Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 14, color: textColor, height: 1.1),
        ),
      ),
      const SizedBox(width: 5),
      AnimatedRotation(
        turns: isOpen ? -0.5 : 0,
        duration: const Duration(milliseconds: 160),
        child: Icon(
          FluentIcons.chevron_down_small,
          size: 12,
          color: textColor.withValues(alpha: 0.6),
        ),
      ),
    ],
  );

  if (OverlayGlass.of(context)) {
    return PaintingGlassCapsule(
      active: active,
      height: 32,
      child: Padding(
        padding: const EdgeInsets.only(left: 12, right: 8),
        child: content,
      ),
    );
  }

  return IntrinsicWidth(
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 32,
      padding: const EdgeInsets.only(left: 12, right: 8),
      decoration: g2Decoration(
        color: active ? textColor.withValues(alpha: 0.08) : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: textColor.withValues(alpha: active ? 0.22 : 0.12),
        ),
      ),
      child: content,
    ),
  );
}

/// A macOS-style menu row used inside both selector panels. It paints a soft
/// rounded hover fill, an accent-coloured title with checkmark for the current
/// selection, and (for external subtitles) a hover-revealed delete action.
class _SelectorListTile extends StatefulWidget {
  const _SelectorListTile({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.isSelected = false,
    this.onDelete,
    this.footer,
  });

  final String title;
  final String? subtitle;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final Widget? footer;

  @override
  State<_SelectorListTile> createState() => _SelectorListTileState();
}

class _SelectorListTileState extends State<_SelectorListTile> {
  bool _hovered = false;
  bool _deleteHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = overlayAccentColor(context, fallback: kAccentColor);
    final textColor = theme.typography.body?.color ?? Colors.white;
    final secondaryColor = textColor.withValues(alpha: 0.62);
    final hoverFill = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.05);

    final titleColor = widget.isSelected ? accent : textColor;
    final subtitleColor = widget.isSelected
        ? accent.withValues(alpha: 0.78)
        : secondaryColor;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _deleteHovered = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: g2Decoration(
            borderRadius: BorderRadius.circular(8),
            color: _hovered ? hoverFill : Colors.transparent,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: titleColor,
                            fontSize: 14,
                            fontWeight: widget.isSelected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                        if (widget.subtitle != null &&
                            widget.subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: subtitleColor,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.isSelected)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Icon(
                        FluentIcons.check_mark,
                        size: 14,
                        color: accent,
                      ),
                    )
                  else if (widget.onDelete != null && _hovered)
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onEnter: (_) => setState(() => _deleteHovered = true),
                      onExit: (_) => setState(() => _deleteHovered = false),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onDelete,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _deleteHovered
                                ? hoverFill
                                : Colors.transparent,
                          ),
                          child: Icon(
                            FluentIcons.delete,
                            size: 12,
                            color: secondaryColor,
                          ),
                        ),
                      ),
                    )
                  else
                    const SizedBox(width: 26),
                ],
              ),
              if (widget.footer != null) ...[
                const SizedBox(height: 6),
                widget.footer!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The "download similar subtitles for other episodes" pill shown inside a
/// subtitle row.
class _PredownloadSimilarPill extends StatefulWidget {
  const _PredownloadSimilarPill({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_PredownloadSimilarPill> createState() =>
      _PredownloadSimilarPillState();
}

class _PredownloadSimilarPillState extends State<_PredownloadSimilarPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final textColor = theme.typography.body?.color ?? Colors.white;
    final accent = overlayAccentColor(context, fallback: kAccentColor);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: g2Decoration(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: textColor.withValues(alpha: _hovered ? 0.3 : 0.16),
            ),
            color: _hovered
                ? textColor.withValues(alpha: 0.06)
                : Colors.transparent,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgPicture.asset(
                'assets/images/subtitle_predownload.svg',
                width: 16,
                height: 16,
                colorFilter: ColorFilter.mode(accent, BlendMode.srcIn),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  l10n.playerSubtitleDownloadSimilarForEpisodes,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: accent, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A compact pill button used in a panel header ("添加" / add).
class _PanelHeaderButton extends StatefulWidget {
  const _PanelHeaderButton({
    required this.label,
    required this.onPressed,
    this.trailing,
  });

  final String label;
  final VoidCallback onPressed;
  final Widget? trailing;

  @override
  State<_PanelHeaderButton> createState() => _PanelHeaderButtonState();
}

class _PanelHeaderButtonState extends State<_PanelHeaderButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final textColor = theme.typography.body?.color ?? Colors.white;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: g2Decoration(
            color: _hovered
                ? textColor.withValues(alpha: 0.07)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: textColor.withValues(alpha: _hovered ? 0.28 : 0.16),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                style: TextStyle(color: textColor, fontSize: 12),
              ),
              if (widget.trailing != null) ...[
                const SizedBox(width: 4),
                widget.trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A single item in the subtitle add menu (search / NAS / local file).
class _SubtitleAddMenuItem extends StatefulWidget {
  const _SubtitleAddMenuItem({
    required this.label,
    required this.iconAsset,
    required this.onTap,
  });

  final String label;
  final String iconAsset;
  final VoidCallback onTap;

  @override
  State<_SubtitleAddMenuItem> createState() => _SubtitleAddMenuItemState();
}

class _SubtitleAddMenuItemState extends State<_SubtitleAddMenuItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = theme.typography.body?.color ?? Colors.white;
    final hoverFill = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.05);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: g2Decoration(
            color: _hovered ? hoverFill : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              SvgPicture.asset(
                widget.iconAsset,
                width: 16,
                height: 16,
                colorFilter: ColorFilter.mode(textColor, BlendMode.srcIn),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(color: textColor, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StreamSelector<T> extends StatefulWidget {
  final String? placeholder;
  final String? selectedLabel;
  final T? selectedValue;
  final List<StreamOptionItem<T>> items;
  final ValueChanged<T> onChanged;

  const StreamSelector({
    super.key,
    this.placeholder,
    this.selectedLabel,
    required this.selectedValue,
    required this.items,
    required this.onChanged,
  });

  @override
  State<StreamSelector<T>> createState() => _StreamSelectorState<T>();
}

class _StreamSelectorState<T> extends State<StreamSelector<T>> {
  bool _isHovered = false;
  bool _isOpen = false;

  StreamOptionItem<T>? _findSelectedItem() {
    for (final item in widget.items) {
      if (item.value == widget.selectedValue) return item;
    }
    return null;
  }

  void _setOpen(bool open) {
    if (!mounted || _isOpen == open) return;
    setState(() => _isOpen = open);
  }

  Widget _buildOptionItem(
    BuildContext context,
    StreamOptionItem<T> item,
    VoidCallback close,
  ) {
    final l10n = AppLocalizations.of(context);
    final titleText = item.isDefault
        ? l10n.defaultSuffix(item.title)
        : item.title;
    final subtitleText = [
      item.subtitle1,
      item.subtitle2,
      item.subtitle3,
    ].where((s) => s.isNotEmpty).join('  ');

    return _SelectorListTile(
      title: titleText,
      subtitle: item.isNoDisplay ? null : subtitleText,
      isSelected: item.value == widget.selectedValue,
      onTap: () {
        widget.onChanged(item.value);
        close();
      },
    );
  }

  Widget _buildPanel(BuildContext context, VoidCallback close) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final textColor = theme.typography.body?.color ?? Colors.white;

    final noDisplayItem = widget.items.where((i) => i.isNoDisplay).toList();
    final otherItems = widget.items.where((i) => !i.isNoDisplay).toList();
    final contentItems = <Widget>[];

    if (otherItems.isNotEmpty) {
      if (noDisplayItem.isNotEmpty) {
        contentItems.add(_buildOptionItem(context, noDisplayItem.first, close));
      }
      for (final item in otherItems) {
        contentItems.add(_buildOptionItem(context, item, close));
      }
    } else if (noDisplayItem.isNotEmpty) {
      contentItems.add(_buildOptionItem(context, noDisplayItem.first, close));
    } else {
      contentItems.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            l10n.mediaInfoNoContent,
            style: TextStyle(
              fontSize: 13,
              color: textColor.withValues(alpha: 0.7),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: 260,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 42,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.placeholder ?? l10n.movieDetailAudioLabel,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: textColor.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                height: 1,
                color: textColor.withValues(alpha: 0.1),
              ),
            ),
            const SizedBox(height: 4),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: contentItems,
                ),
              ),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedItem = _findSelectedItem();
    final label =
        widget.selectedLabel ??
        selectedItem?.title ??
        widget.placeholder ??
        'Select';

    if (widget.items.length <= 1) {
      return Text(
        label,
        style: TextStyle(
          color: FluentTheme.of(context).typography.body?.color
              ?.withValues(alpha: 0.8),
          fontSize: 14,
        ),
      );
    }

    if (!OverlayGlass.of(context)) {
      return _SelectorFluentPopover(
        width: 260,
        onOpen: () => _setOpen(true),
        onClose: () => _setOpen(false),
        contentBuilder: _buildPanel,
        triggerBuilder: (context, toggle) => MouseRegion(
          key: const ValueKey('movie-detail-audio-selector'),
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: GestureDetector(
            onTap: toggle,
            child: _buildSelectorEntryPill(
              context,
              label: label,
              active: _isHovered || _isOpen,
              isOpen: _isOpen,
            ),
          ),
        ),
      );
    }

    return _SelectorLiquidPopover(
      width: 260,
      onOpen: () => _setOpen(true),
      onClose: () => _setOpen(false),
      contentBuilder: _buildPanel,
      triggerBuilder: (context, toggle) => MouseRegion(
        key: const ValueKey('movie-detail-audio-selector'),
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: toggle,
          child: _buildSelectorEntryPill(
            context,
            label: label,
            active: _isHovered || _isOpen,
            isOpen: _isOpen,
          ),
        ),
      ),
    );
  }
}

/// Detail-page subtitle panel. Mirrors the player's subtitle list behaviour
/// (off row, add menu, delete for external subtitles, predownload for episodes)
/// but renders with macOS liquid glass and theme-aware text.
class _DetailSubtitlePanel extends StatefulWidget {
  const _DetailSubtitlePanel({
    required this.subtitles,
    required this.selectedSubtitleGuid,
    required this.iso6391Map,
    required this.iso6392Map,
    required this.onSubtitleSelected,
    this.onOpenSubtitleSearch,
    this.onOpenAddNasSubtitle,
    this.onOpenAddLocalSubtitle,
    this.onRequestDelete,
    this.onPredownloadSimilar,
    this.isEpisode = false,
  });

  final List<SubtitleStream> subtitles;
  final String? selectedSubtitleGuid;
  final Map<String, String> iso6391Map;
  final Map<String, String> iso6392Map;
  final ValueChanged<String?> onSubtitleSelected;
  final VoidCallback? onOpenSubtitleSearch;
  final VoidCallback? onOpenAddNasSubtitle;
  final VoidCallback? onOpenAddLocalSubtitle;
  final ValueChanged<SubtitleStream>? onRequestDelete;
  final ValueChanged<SubtitleStream>? onPredownloadSimilar;
  final bool isEpisode;

  @override
  State<_DetailSubtitlePanel> createState() => _DetailSubtitlePanelState();
}

class _DetailSubtitlePanelState extends State<_DetailSubtitlePanel> {
  static const Duration _scrollbarAutoHideDelay = Duration(milliseconds: 800);

  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _itemKeys = {};
  bool _addMenuExpanded = false;
  bool _scrollbarVisible = false;
  Timer? _scrollbarHideTimer;

  bool get _hasAddActions =>
      widget.onOpenSubtitleSearch != null ||
      widget.onOpenAddNasSubtitle != null ||
      widget.onOpenAddLocalSubtitle != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelection());
  }

  @override
  void dispose() {
    _scrollbarHideTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToSelection() {
    if (!mounted || !_scrollController.hasClients) return;
    final selectedIndex =
        widget.selectedSubtitleGuid == null ||
            widget.selectedSubtitleGuid!.isEmpty
        ? 0
        : widget.subtitles.indexWhere(
                (subtitle) => subtitle.guid == widget.selectedSubtitleGuid,
              ) +
              1;
    final safeIndex = selectedIndex < 0 ? 0 : selectedIndex;
    final key = _itemKeys.putIfAbsent(safeIndex, () => GlobalKey());
    final target = key.currentContext?.findRenderObject();
    if (target == null || !target.attached) return;
    // Scroll only this panel's own list. `Scrollable.ensureVisible` also walks
    // every ancestor scrollable, which would page-scroll the detail view when
    // this panel is built as the popover's hidden sizing copy inside it.
    unawaited(
      _scrollController.position.ensureVisible(
        target,
        alignment: 0.3,
        duration: const Duration(milliseconds: 200),
      ),
    );
  }

  void _onScrollActivity() {
    _scrollbarHideTimer?.cancel();
    if (!_scrollbarVisible && mounted) {
      setState(() => _scrollbarVisible = true);
    }
    _scrollbarHideTimer = Timer(_scrollbarAutoHideDelay, () {
      if (mounted) setState(() => _scrollbarVisible = false);
    });
  }

  bool _hasPredownloadButton(SubtitleStream subtitle) {
    return widget.isEpisode &&
        subtitle.isExternal == 1 &&
        subtitle.sourceId.isNotEmpty &&
        widget.onPredownloadSimilar != null;
  }

  String _buildTitle(AppLocalizations l10n, SubtitleStream subtitle) {
    final languageName = FnDataConvertor.getLanguageName(
      subtitle.language,
      widget.iso6391Map,
      widget.iso6392Map,
    );
    final buffer = StringBuffer(languageName);
    if (subtitle.isExternal == 1) {
      buffer.write(l10n.playerSubtitleExternalSuffix);
    }
    if (subtitle.isDefault == 1) {
      buffer.write(l10n.playerSubtitleDefaultSuffix);
    }
    return buffer.toString();
  }

  String _buildSubtitle(SubtitleStream subtitle) {
    final parts = <String>[
      subtitle.format.toUpperCase(),
      if (subtitle.title.isNotEmpty) subtitle.title,
    ];
    return parts.join('  ');
  }

  Widget _buildAddMenu(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fill = isDark
        ? Colors.white.withValues(alpha: 0.03)
        : Colors.black.withValues(alpha: 0.03);
    final children = <Widget>[
      if (widget.onOpenSubtitleSearch != null)
        _SubtitleAddMenuItem(
          label: l10n.playerSubtitleSearchMenu,
          iconAsset: 'assets/images/subtitle_search.svg',
          onTap: widget.onOpenSubtitleSearch!,
        ),
      if (widget.onOpenAddNasSubtitle != null)
        _SubtitleAddMenuItem(
          label: l10n.playerSubtitleAddNasFile,
          iconAsset: 'assets/images/subtitle_add_nas.svg',
          onTap: widget.onOpenAddNasSubtitle!,
        ),
      if (widget.onOpenAddLocalSubtitle != null)
        _SubtitleAddMenuItem(
          label: l10n.playerSubtitleAddLocalFile,
          iconAsset: 'assets/images/subtitle_add_local.svg',
          onTap: widget.onOpenAddLocalSubtitle!,
        ),
    ];

    return Container(
      margin: const EdgeInsets.fromLTRB(6, 0, 6, 4),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: g2Decoration(
        color: fill,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final textColor = theme.typography.body?.color ?? Colors.white;

    final listChildren = <Widget>[
      KeyedSubtree(
        key: _itemKeys.putIfAbsent(0, () => GlobalKey()),
        child: _SelectorListTile(
          key: const ValueKey('movie-detail-subtitle-off'),
          title: l10n.playerSubtitleOff,
          isSelected:
              widget.selectedSubtitleGuid == null ||
              widget.selectedSubtitleGuid!.isEmpty,
          onTap: () => widget.onSubtitleSelected(null),
        ),
      ),
      for (int i = 0; i < widget.subtitles.length; i++) ...[
        KeyedSubtree(
          key: _itemKeys.putIfAbsent(i + 1, () => GlobalKey()),
          child: _SelectorListTile(
            key: ValueKey('movie-detail-subtitle-${widget.subtitles[i].guid}'),
            title: _buildTitle(l10n, widget.subtitles[i]),
            subtitle: _buildSubtitle(widget.subtitles[i]),
            isSelected: widget.selectedSubtitleGuid == widget.subtitles[i].guid,
            onDelete:
                widget.subtitles[i].isExternal == 1 &&
                    widget.onRequestDelete != null
                ? () => widget.onRequestDelete!(widget.subtitles[i])
                : null,
            footer: _hasPredownloadButton(widget.subtitles[i])
                ? _PredownloadSimilarPill(
                    onTap: () =>
                        widget.onPredownloadSimilar!(widget.subtitles[i]),
                  )
                : null,
            onTap: () => widget.onSubtitleSelected(widget.subtitles[i].guid),
          ),
        ),
      ],
    ];

    return SizedBox(
      width: 320,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 46,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.playerSubtitlePanelTitle,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                        ),
                      ),
                    ),
                    if (_hasAddActions)
                      _PanelHeaderButton(
                        label: l10n.playerSubtitleAddButton,
                        trailing: Icon(
                          _addMenuExpanded
                              ? FluentIcons.chevron_up_small
                              : FluentIcons.chevron_down_small,
                          size: 12,
                          color: textColor.withValues(alpha: 0.7),
                        ),
                        onPressed: () => setState(
                          () => _addMenuExpanded = !_addMenuExpanded,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_addMenuExpanded && _hasAddActions) _buildAddMenu(context),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                height: 1,
                color: textColor.withValues(alpha: 0.1),
              ),
            ),
            const SizedBox(height: 4),
            Flexible(
              child: widget.subtitles.isEmpty
                  ? const _SubtitleListEmpty()
                  : NotificationListener<ScrollUpdateNotification>(
                      onNotification: (_) {
                        _onScrollActivity();
                        return false;
                      },
                      child: ScrollConfiguration(
                        behavior: ScrollConfiguration.of(context)
                            .copyWith(scrollbars: false),
                        child: Scrollbar(
                          controller: _scrollController,
                          thumbVisibility: _scrollbarVisible,
                          child: SingleChildScrollView(
                            controller: _scrollController,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: listChildren,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

/// Subtitle list empty state, mirroring the player's "no subtitles" graphic.
class _SubtitleListEmpty extends StatelessWidget {
  const _SubtitleListEmpty();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final textColor = theme.typography.body?.color ?? Colors.white;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/images/subtitle_empty.png',
            width: 80,
            height: 80,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.movieDetailSubtitleNone,
            style: TextStyle(
              color: textColor.withValues(alpha: 0.6),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

/// 详情页字幕选择器：使用 macOS liquid glass 面板，并从入口正下方弹出。
class SubtitleStreamSelector extends StatefulWidget {
  final String? selectedLabel;
  final List<SubtitleStream> subtitles;

  /// 为 null 表示当前选中"关闭"。
  final String? selectedSubtitleGuid;
  final Map<String, String> iso6391Map;
  final Map<String, String> iso6392Map;
  final ValueChanged<String?> onChanged;
  final VoidCallback? onAddNasSubtitle;
  final VoidCallback? onSearchSubtitle;
  final VoidCallback? onAddLocalSubtitle;
  final ValueChanged<SubtitleStream>? onRequestDelete;
  final ValueChanged<SubtitleStream>? onPredownloadSimilar;

  /// 当前条目是否为剧集（有同系列其他集可下载字幕）。
  final bool isEpisode;

  const SubtitleStreamSelector({
    super.key,
    this.selectedLabel,
    required this.subtitles,
    required this.selectedSubtitleGuid,
    required this.iso6391Map,
    required this.iso6392Map,
    required this.onChanged,
    this.onAddNasSubtitle,
    this.onSearchSubtitle,
    this.onAddLocalSubtitle,
    this.onRequestDelete,
    this.onPredownloadSimilar,
    this.isEpisode = false,
  });

  @override
  State<SubtitleStreamSelector> createState() => _SubtitleStreamSelectorState();
}

class _SubtitleStreamSelectorState extends State<SubtitleStreamSelector> {
  bool _isHovered = false;
  bool _isOpen = false;

  void _setOpen(bool open) {
    if (!mounted || _isOpen == open) return;
    setState(() => _isOpen = open);
  }

  Widget _buildPanel(BuildContext context, VoidCallback close) {
    return _DetailSubtitlePanel(
      subtitles: widget.subtitles,
      selectedSubtitleGuid: widget.selectedSubtitleGuid,
      iso6391Map: widget.iso6391Map,
      iso6392Map: widget.iso6392Map,
      onSubtitleSelected: (guid) {
        widget.onChanged(guid);
        close();
      },
      onOpenSubtitleSearch: widget.onSearchSubtitle == null
          ? null
          : () {
              close();
              widget.onSearchSubtitle!.call();
            },
      onOpenAddNasSubtitle: widget.onAddNasSubtitle == null
          ? null
          : () {
              close();
              widget.onAddNasSubtitle!.call();
            },
      onOpenAddLocalSubtitle: widget.onAddLocalSubtitle == null
          ? null
          : () {
              close();
              widget.onAddLocalSubtitle!.call();
            },
      onRequestDelete: widget.onRequestDelete,
      onPredownloadSimilar: widget.onPredownloadSimilar,
      isEpisode: widget.isEpisode,
    );
  }

  @override
  Widget build(BuildContext context) {
    final label =
        widget.selectedLabel ??
        AppLocalizations.of(context).movieDetailSubtitleLabel;

    if (!OverlayGlass.of(context)) {
      return _SelectorFluentPopover(
        width: 320,
        onOpen: () => _setOpen(true),
        onClose: () => _setOpen(false),
        contentBuilder: _buildPanel,
        triggerBuilder: (context, toggle) => MouseRegion(
          key: const ValueKey('movie-detail-subtitle-selector'),
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: GestureDetector(
            onTap: toggle,
            child: _buildSelectorEntryPill(
              context,
              label: label,
              active: _isHovered || _isOpen,
              isOpen: _isOpen,
            ),
          ),
        ),
      );
    }

    return _SelectorLiquidPopover(
      width: 320,
      onOpen: () => _setOpen(true),
      onClose: () => _setOpen(false),
      contentBuilder: _buildPanel,
      triggerBuilder: (context, toggle) => MouseRegion(
        key: const ValueKey('movie-detail-subtitle-selector'),
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: toggle,
          child: _buildSelectorEntryPill(
            context,
            label: label,
            active: _isHovered || _isOpen,
            isOpen: _isOpen,
          ),
        ),
      ),
    );
  }
}
