import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:go_router/go_router.dart';

import '../shared/common/fn_cached_image.dart';
import '../shared/g2_corner.dart';

/// Geometry of the specific source control — a cover or a play button — that
/// launched a player above the shell.
class PosterOrigin {
  PosterOrigin._(
    this._returnKey,
    this._rect,
    this._radius,
    this._path,
    this._width,
    this._localPath,
    this._fit,
  );

  final GlobalKey _returnKey;
  final Rect _rect;
  final double _radius;
  final String? _path;
  final double? _width;
  final String? _localPath;
  final BoxFit _fit;

  /// Captures the launch bounds. [returnKey] can target a reordered cover.
  /// [localPath] takes precedence over [path] when the file exists, so
  /// offline covers can be shown while the player expands. [fit] matches the
  /// source cover's [BoxFit] so the morphing image does not jump.
  static PosterOrigin? capture(
    GlobalKey key,
    String? path,
    double radius, {
    double? width,
    GlobalKey? returnKey,
    String? localPath,
    BoxFit fit = BoxFit.cover,
  }) {
    final context = key.currentContext;
    if (context == null || MediaQuery.disableAnimationsOf(context)) return null;
    final rect = _bounds(key);
    return rect == null
        ? null
        : PosterOrigin._(
            returnKey ?? key,
            rect,
            radius,
            path,
            width,
            localPath,
            fit,
          );
  }

  /// Captures a play button (or any other control) as the morph origin. The
  /// player expands from the control's rounded bounds and collapses back to
  /// them; no cover image is composited during the transition. [radius]
  /// should match the control's corner radius (half its height for a pill).
  static PosterOrigin? captureControl(GlobalKey key, {double radius = 28}) =>
      capture(key, null, radius);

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
/// When [animateExit] is false the player still expands from the cover on
/// entry but is dismissed instantly on exit.
Page<void> playerPage({
  required LocalKey key,
  required Widget child,
  PosterOrigin? origin,
  bool animateExit = true,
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
    reverseTransitionDuration: animateExit ? duration : Duration.zero,
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, player) {
      final reversing = animation.status == AnimationStatus.reverse;
      if (reversing && !animateExit) return player;
      final value = MediaQuery.disableAnimationsOf(context)
          ? 1.0
          : animation.value;
      // Once the expand transition settles, drop every clip and scale mutator
      // without changing the widget types above `player` (which would remount
      // PlayerScreen). Keeping ClipRRect/FittedBox active at rest leaves a
      // non-empty mutatorStack on AppKitView, making Flutter's macOS platform
      // view presenter re-parent the native container on every commit and
      // detach/reattach its GL layer from the window (flicker).
      final settled =
          !reversing && animation.status == AnimationStatus.completed && value >= 1.0;
      final t = settled
          ? 1.0
          : reversing
          ? 1 - collapse.transform(1 - value)
          : expand.transform(value);
      // Track the source control's live bounds in both directions. Opening the
      // player restores its own window geometry, which moves/resizes the
      // source page mid-transition, so a rect captured at tap time would be
      // stale once the window settles. Reading the key each frame keeps the
      // morph anchored to the control; fall back to the launch rect when the
      // source is no longer mounted.
      final start = PosterOrigin._bounds(origin._returnKey) ?? origin._rect;
      final path = origin._path;
      final localPath = origin._localPath?.trim();
      final localFile =
          localPath != null &&
              localPath.isNotEmpty &&
              File(localPath).existsSync()
          ? File(localPath)
          : null;
      final hasLocalPoster = localFile != null;
      final hasRemotePoster = path != null && path.isNotEmpty;
      Widget buildPosterLayer() => localFile != null
          ? Image.file(
              localFile,
              fit: origin._fit,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => hasRemotePoster
                  ? FnCachedImage(
                      posterPath: path,
                      width: origin._width,
                      fit: origin._fit,
                      placeholder: const SizedBox.shrink(),
                      errorWidget: const SizedBox.shrink(),
                    )
                  : const SizedBox.shrink(),
            )
          : FnCachedImage(
              posterPath: path ?? '',
              width: origin._width,
              fit: origin._fit,
              placeholder: const SizedBox.shrink(),
              errorWidget: const SizedBox.shrink(),
            );
      return LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final screen = Offset.zero & size;
          final rect = settled ? screen : Rect.lerp(start, screen, t)!;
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
                  clipBehavior: settled ? Clip.none : Clip.antiAlias,
                  borderRadius: BorderRadius.circular(
                    settled ? 0 : origin._radius * (1 - t),
                  ),
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox.fromSize(size: size, child: player),
                  ),
                ),
              ),
              if (opacity > 0 && (hasLocalPoster || hasRemotePoster))
                Positioned.fromRect(
                  rect: rect,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: opacity,
                      child: G2ClipRRect(
                        borderRadius: BorderRadius.circular(
                          origin._radius * (1 - t),
                        ),
                        child: buildPosterLayer(),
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
