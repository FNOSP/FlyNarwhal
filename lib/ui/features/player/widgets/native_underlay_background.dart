import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Builds the background path for the player root background: an opaque
/// outside area with an optional rectangular cutout using even-odd fill.
///
/// Only the background fill is excluded by the cutout; interactive controls,
/// icons and dialogs are separate widgets painted afterwards and are never
/// clipped by this path.
Path buildNativeUnderlayBackgroundPath({
  required Size size,
  Rect? holeInLocal,
}) {
  final path = Path()..fillType = PathFillType.evenOdd;
  path.addRect(Offset.zero & size);
  if (holeInLocal != null &&
      holeInLocal.width > 0.5 &&
      holeInLocal.height > 0.5) {
    path.addRect(holeInLocal.intersect(Offset.zero & size));
  }
  return path;
}

/// Converts a cutout rectangle from root view logical coordinates into the
/// local coordinates of the background box. Returns null when cutout is
/// disabled or the resulting rect is degenerate after intersection.
Rect? resolveNativeUnderlayLocalHole({
  required Size size,
  required Rect? holeInView,
  Matrix4? viewToLocal,
  bool cutoutEnabled = true,
}) {
  if (!cutoutEnabled || holeInView == null) return null;
  Rect local = holeInView;
  if (viewToLocal != null) {
    final transformed = MatrixUtils.transformRect(viewToLocal, holeInView);
    local = transformed;
  }
  final bounds = Offset.zero & size;
  if (!local.isFinite || local.width <= 0.5 || local.height <= 0.5) {
    return null;
  }
  final clipped = local.intersect(bounds);
  if (clipped.width <= 0.5 || clipped.height <= 0.5) return null;
  return clipped;
}

/// Root background for Windows native underlay composition.
///
/// Paints opaque black outside the video cutout (and everywhere on texture
/// fallback), leaving alpha=0 only inside [holeListenable]. Native top-level
/// WS_POPUP underlay sits directly below the host window and is revealed
/// through that genuine alpha=0 hole. Pointer events are ignored here; the
/// video GestureDetector above handles them.
class NativeUnderlayBackground extends StatelessWidget {
  const NativeUnderlayBackground({
    super.key,
    required this.controller,
    this.holeListenable,
  });

  final NativeCompositionController? controller;
  final ValueListenable<Rect?>? holeListenable;

  @override
  Widget build(BuildContext context) {
    final notifier =
        holeListenable ?? WindowsOverlayBridge.instance.overlayFrameInViewDips;
    final compController = controller;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: Listenable.merge([
          notifier,
          if (compController != null) compController.status,
        ]),
        builder: (context, _) {
          final cutoutEnabled = compController != null &&
              !compController.isTextureFallback &&
              compController.status.value.state !=
                  NativeCompositionState.unavailable;
          final holeInView = cutoutEnabled ? notifier.value : null;
          return CustomPaint(
            painter: _NativeUnderlayBackgroundPainter(
              holeInView: holeInView,
              resolveBox: () {
                final box = context.findRenderObject();
                if (box is RenderBox && box.attached && box.hasSize) {
                  return box.getTransformTo(null);
                }
                return null;
              },
            ),
          );
        },
      ),
    );
  }
}

class _NativeUnderlayBackgroundPainter extends CustomPainter {
  _NativeUnderlayBackgroundPainter({
    required this.holeInView,
    required this.resolveBox,
  });

  final Rect? holeInView;
  final Matrix4? Function() resolveBox;

  @override
  void paint(Canvas canvas, Size size) {
    final viewTransform = resolveBox();
    Matrix4? viewToLocal;
    if (viewTransform != null) {
      viewToLocal = Matrix4.tryInvert(viewTransform);
    }
    final localHole = resolveNativeUnderlayLocalHole(
      size: size,
      holeInView: holeInView,
      viewToLocal: viewToLocal,
      cutoutEnabled: holeInView != null,
    );
    final paint = Paint()
      ..color = const Color(0xFF000000)
      ..isAntiAlias = false;
    canvas.drawPath(
      buildNativeUnderlayBackgroundPath(size: size, holeInLocal: localHole),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _NativeUnderlayBackgroundPainter oldDelegate) {
    return oldDelegate.holeInView != holeInView ||
        oldDelegate.resolveBox != resolveBox;
  }
}
