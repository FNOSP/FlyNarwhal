import 'package:fluent_ui/fluent_ui.dart';
import 'package:go_router/go_router.dart';

import '../shared/common/fn_cached_image.dart';
import '../shared/g2_corner.dart';

/// Geometry of the specific cover that launched a player above the shell.
class PosterOrigin {
  PosterOrigin._(
    this._returnKey,
    this._rect,
    this._radius,
    this._path,
    this._width,
  );

  final GlobalKey _returnKey;
  final Rect _rect;
  final double _radius;
  final String? _path;
  final double? _width;

  /// Captures the launch bounds. [returnKey] can target a reordered cover.
  static PosterOrigin? capture(
    GlobalKey key,
    String? path,
    double radius, {
    double? width,
    GlobalKey? returnKey,
  }) {
    final context = key.currentContext;
    if (context == null || MediaQuery.disableAnimationsOf(context)) return null;
    final rect = _bounds(key);
    return rect == null
        ? null
        : PosterOrigin._(returnKey ?? key, rect, radius, path, width);
  }

  static Rect? _bounds(GlobalKey key) {
    final context = key.currentContext;
    if (context == null) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final overlay = Overlay.of(
      context,
      rootOverlay: true,
    ).context.findRenderObject();
    final rect = MatrixUtils.transformRect(
      box.getTransformTo(overlay),
      Offset.zero & box.size,
    );
    return rect.isFinite && !rect.isEmpty ? rect : null;
  }
}

/// Keeps non-poster launches instant and preserves the player observer name.
Page<void> playerPage({
  required LocalKey key,
  required Widget child,
  PosterOrigin? origin,
}) {
  const name = '/player/:guid';
  if (origin == null) {
    return NoTransitionPage<void>(key: key, name: name, child: child);
  }
  const duration = Duration(milliseconds: 450);
  const expand = Cubic(0.22, 0.7, 0.3, 1);
  const collapse = Cubic(0.25, 0.6, 0.35, 1);
  return CustomTransitionPage<void>(
    key: key,
    name: name,
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, player) {
      final value = MediaQuery.disableAnimationsOf(context)
          ? 1.0
          : animation.value;
      final reversing = animation.status == AnimationStatus.reverse;
      final t = reversing
          ? 1 - collapse.transform(1 - value)
          : expand.transform(value);
      final start = reversing
          ? PosterOrigin._bounds(origin._returnKey) ?? origin._rect
          : origin._rect;
      final path = origin._path;
      return LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final screen = Offset.zero & size;
          final rect = Rect.lerp(start, screen, t)!;
          final opacity =
              1 -
              const Interval(
                0.12,
                0.78,
                curve: Curves.easeInOut,
              ).transform(value);
          return Stack(
            fit: StackFit.expand,
            children: [
              // The native video surface must keep its full layout size throughout.
              Positioned.fromRect(
                rect: rect,
                child: G2ClipRRect(
                  borderRadius: BorderRadius.circular(origin._radius * (1 - t)),
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox.fromSize(size: size, child: player),
                  ),
                ),
              ),
              if (opacity > 0 && path != null && path.isNotEmpty)
                Positioned.fromRect(
                  rect: rect,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: opacity,
                      child: G2ClipRRect(
                        borderRadius: BorderRadius.circular(
                          origin._radius * (1 - t),
                        ),
                        child: FnCachedImage(
                          posterPath: path,
                          width: origin._width,
                          placeholder: const SizedBox.shrink(),
                          errorWidget: const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    },
  );
}
