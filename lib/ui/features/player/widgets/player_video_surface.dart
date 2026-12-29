import 'package:flutter/widgets.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Stable video output surface for the main VOD player.
///
/// It hosts the plugin's [NativePlaybackView], which mounts the native
/// AppKit host while the composition host is initializing or ready, the
/// legacy texture [Video] after a texture fallback, and a placeholder when
/// the host is unavailable. The surface stays mounted for the whole player
/// session; the player covers it with an opaque placeholder until a valid
/// first frame arrives instead of removing it, because removing it would
/// tear down the platform view.
class PlayerVideoSurface extends StatefulWidget {
  /// The plugin composition controller that owns the single video output.
  final NativeCompositionController controller;

  /// Aspect-ratio fill override (width / height), or null to fit the decoded
  /// video ratio (contain) like the legacy path.
  final double? fillRatio;

  /// Whether the surface is in picture-in-picture mode.
  final bool isPipMode;

  /// Called once after the surface is first laid out.
  final VoidCallback? onSurfaceReady;

  /// Controls builder forwarded to the texture-path [Video].
  final VideoControlsBuilder? controls;

  const PlayerVideoSurface({
    super.key,
    required this.controller,
    this.fillRatio,
    this.isPipMode = false,
    this.onSurfaceReady,
    this.controls = NoVideoControls,
  });

  @override
  State<PlayerVideoSurface> createState() => _PlayerVideoSurfaceState();
}

class _PlayerVideoSurfaceState extends State<PlayerVideoSurface> {
  bool _surfaceReadyNotified = false;
  bool _surfaceReadyScheduled = false;

  void _notifySurfaceReadyOnce() {
    if (_surfaceReadyNotified ||
        _surfaceReadyScheduled ||
        widget.onSurfaceReady == null) {
      return;
    }
    _surfaceReadyScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _surfaceReadyNotified = true;
      if (mounted) {
        widget.onSurfaceReady?.call();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isPipMode = widget.isPipMode;
    final ratio = isPipMode ? null : widget.fillRatio;
    final controller = widget.controller;
    final controls = widget.controls;
    return LayoutBuilder(
      builder: (context, constraints) {
        _notifySurfaceReadyOnce();
        double width = constraints.maxWidth;
        double height = constraints.maxHeight;
        double? aspectOverride = ratio;
        if (ratio != null && width > 0 && height > 0) {
          if (width / height > ratio) {
            width = height * ratio;
          } else {
            height = width / ratio;
          }
        } else if (ratio != null) {
          aspectOverride = ratio;
        }
        final viewport =
            constraints.hasBoundedWidth &&
                constraints.hasBoundedHeight &&
                constraints.maxWidth > 0 &&
                constraints.maxHeight > 0
            ? CompositionViewport(
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                fit: resolveNativeCompositionFit(isPipMode: isPipMode),
                aspectOverride: aspectOverride,
              )
            : null;
        final view = NativePlaybackView(
          controller: controller,
          viewport: viewport,
          textureFit: ratio != null
              ? BoxFit.fill
              : (isPipMode ? BoxFit.cover : BoxFit.contain),
          controls: controls,
        );
        if (ratio == null) return view;
        return Center(
          child: SizedBox(width: width, height: height, child: view),
        );
      },
    );
  }
}

/// Fit policy for the native host: PiP crops to fill; everything else keeps
/// the legacy contain behavior unless an explicit fill ratio is set.
NativeCompositionFit resolveNativeCompositionFit({required bool isPipMode}) {
  return isPipMode ? NativeCompositionFit.cover : NativeCompositionFit.contain;
}

/// Computes the target content rectangle for a viewport of [viewportWidth] x
/// [viewportHeight] with a target content aspect ratio [ratio] (width/height).
///
/// Delegates to the plugin geometry solver so the app and native side share
/// one authority for contain/cover/fill.
CompositionGeometry computeNativeCompositionGeometry({
  required double viewportWidth,
  required double viewportHeight,
  required double ratio,
  NativeCompositionFit fit = NativeCompositionFit.contain,
  int revision = 0,
}) {
  return computeCompositionGeometry(
    viewportWidth: viewportWidth,
    viewportHeight: viewportHeight,
    aspectRatio: ratio,
    fit: fit,
    revision: revision,
  );
}

/// Opaque placeholder covering the surface until a valid first frame for the
/// current media generation arrives. Hidden by returning an empty box so the
/// video underneath keeps its platform view attached.
class PlayerVideoPlaceholder extends StatelessWidget {
  /// Whether the placeholder is covering the surface.
  final bool visible;

  /// Optional child (poster/spinner); defaults to solid black.
  final Widget? child;

  const PlayerVideoPlaceholder({
    super.key = const ValueKey('player-video-placeholder'),
    required this.visible,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    return ColoredBox(
      color: const Color(0xFF000000),
      child: child ?? const SizedBox.expand(),
    );
  }
}
