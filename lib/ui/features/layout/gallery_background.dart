import 'package:flutter/widgets.dart';

import 'animated_painting.dart';

/// Full-window artwork with a single continuous scrim behind the shell.
class GalleryBackground extends StatelessWidget {
  /// Places [scene] behind [child] without participating in its layout.
  const GalleryBackground({
    super.key,
    required this.scene,
    required this.child,
  });

  /// The painting and its cover alignment.
  final PaintingScene scene;

  /// Existing title bar, navigation and page content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final light = scene == PaintingScene.almondBlossom;
    final starry = scene == PaintingScene.starry;
    final veil = switch (scene) {
      PaintingScene.almondBlossom => const Color(0xffe3f3ed),
      PaintingScene.waterLilies => const Color(0xff181f3a),
      PaintingScene.starry => const Color(0xff0b1528),
      _ => const Color(0xff031730),
    };
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: veil),
                  Image.asset(
                    scene.asset,
                    fit: BoxFit.cover,
                    alignment: scene.alignment!,
                    excludeFromSemantics: true,
                  ),
                  AnimatedPainting(scene),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: starry
                            ? const [
                                Color(0xc006132e),
                                Color(0x7406132e),
                                Color(0x9007142b),
                                Color(0xc30b1528),
                              ]
                            : [
                                veil.withValues(alpha: .58),
                                veil.withValues(alpha: light ? .15 : .22),
                                veil.withValues(alpha: light ? .44 : .35),
                                veil.withValues(alpha: light ? .92 : .46),
                              ],
                        stops: starry
                            ? const [0.0, .14, .35, 1.0]
                            : const [0.0, .15, .45, 1.0],
                      ),
                    ),
                  ),
                  if (!starry)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(-.86, -.66),
                          radius: .65,
                          colors: [
                            veil.withValues(alpha: .68),
                            veil.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}
