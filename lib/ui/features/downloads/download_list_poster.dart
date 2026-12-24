import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../domain/entities/media_type.dart';
import '../../navigation/poster_transition.dart';
import '../../shared/common/fn_cached_image.dart';
import '../../shared/common/media_poster_placeholder.dart';
import '../../shared/g2_corner.dart';

/// Small 16:9 banner-style poster used only by the download task list.
///
/// Visually mirrors the shared banner poster (rounded G2 frame, contain-fit
/// cover on a neutral track, hover scrim with a centered play button) but is
/// purpose-built for downloads: it can show a downloaded cover file, shows the
/// resolution badge in the bottom-right unless the hover overlay is shown, and
/// never renders a score. It is independent of the shared [BannerPoster] so
/// that component stays untouched.
class DownloadListPoster extends StatefulWidget {
  const DownloadListPoster({
    super.key,
    required this.quality,
    this.localPosterPath,
    this.remotePosterPath,
    this.onPlayTap,
    this.showHoverOverlay = false,
    this.width = 104,
    this.scaleFactor = 1,
    this.semanticLabel,
  });

  /// Resolution selected for the download, shown in the bottom-right badge.
  final String quality;

  /// Path to the cover file downloaded alongside the video. Takes precedence
  /// over [remotePosterPath] so offline playback still shows a cover.
  final String? localPosterPath;

  /// Remote poster path used until the local cover is available.
  final String? remotePosterPath;

  /// When non-null the poster shows a hover play button and calls this on tap
  /// with the launch geometry of its cover, mirroring the shared posters.
  final ValueChanged<PosterOrigin?>? onPlayTap;

  /// Whether the enclosing download task row is hovered. The host row owns
  /// this state so the overlay covers the whole row instead of only the poster.
  final bool showHoverOverlay;

  /// Layout width; height is derived from the fixed 16:9 aspect ratio.
  final double width;

  /// Scales corner radii, badge and play button with the row's density.
  final double scaleFactor;

  /// Optional accessibility label for the poster.
  final String? semanticLabel;

  @override
  State<DownloadListPoster> createState() => _DownloadListPosterState();
}

class _DownloadListPosterState extends State<DownloadListPoster> {
  final _coverKey = GlobalKey();
  bool _isPlayButtonHovered = false;

  void _handlePlay() {
    widget.onPlayTap?.call(
      PosterOrigin.capture(
        _coverKey,
        widget.remotePosterPath,
        7 * widget.scaleFactor,
        localPath: widget.localPosterPath,
        fit: BoxFit.contain,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final scale = widget.scaleFactor;
    final ratio = MediaQuery.of(context).devicePixelRatio;
    double snap(double v) => (v * ratio).roundToDouble() / ratio;
    final width = snap(widget.width);
    final height = snap(widget.width * 9 / 16);
    final playable = widget.onPlayTap != null;
    final showOverlay = widget.showHoverOverlay && playable;
    final playButtonSize = (_isPlayButtonHovered ? 34.0 : 30.0) * scale;

    return Semantics(
      label: widget.semanticLabel,
      button: playable,
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: g2Decoration(
            borderRadius: BorderRadius.circular(8 * scale),
            side: BorderSide(color: Colors.grey[160].withValues(alpha: 0.6)),
          ),
          child: G2ClipRRect(
            key: _coverKey,
            borderRadius: BorderRadius.circular(7 * scale),
            child: HoverButton(
              cursor: playable ? SystemMouseCursors.click : null,
              onPressed: playable ? _handlePlay : null,
              builder: (context, _) {
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    // Neutral track + cover: keep the source aspect ratio,
                    // mirroring the banner poster's contain fit.
                    Container(
                      color: theme.resources.controlStrokeColorSecondary,
                      child: _buildCover(theme),
                    ),
                    // Hover scrim driven by the enclosing task row.
                    Positioned.fill(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: showOverlay ? 1 : 0,
                        child: ColoredBox(
                          color: const Color(0xFF1C1C1C).withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                    // Play button: grows slightly while hovered, matching the
                    // banner poster's play affordance.
                    if (playable)
                      Align(
                        alignment: Alignment.center,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 200),
                          opacity: showOverlay ? 1 : 0,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            onEnter: (_) =>
                                setState(() => _isPlayButtonHovered = true),
                            onExit: (_) =>
                                setState(() => _isPlayButtonHovered = false),
                            child: GestureDetector(
                              onTap: _handlePlay,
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
                    // Resolution badge: visible except while the hover
                    // overlay is shown.
                    Positioned(
                      right: 4 * scale,
                      bottom: 4 * scale,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: showOverlay ? 0 : 1,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 4 * scale,
                            vertical: 1 * scale,
                          ),
                          decoration: g2Decoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(3 * scale),
                          ),
                          child: Text(
                            widget.quality,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10 * scale,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCover(FluentThemeData theme) {
    final local = widget.localPosterPath?.trim();
    if (local != null && local.isNotEmpty && File(local).existsSync()) {
      return Image.file(
        File(local),
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => _remoteOrPlaceholder(theme),
      );
    }
    return _remoteOrPlaceholder(theme);
  }

  Widget _remoteOrPlaceholder(FluentThemeData theme) {
    final remote = widget.remotePosterPath?.trim();
    if (remote != null && remote.isNotEmpty) {
      return FnCachedImage(
        posterPath: remote,
        fit: BoxFit.contain,
        errorWidget: _placeholder(),
      );
    }
    return Center(child: _placeholder());
  }

  Widget _placeholder() {
    return MediaPosterPlaceholder(type: MediaType.movie);
  }
}
