import 'package:flutter/widgets.dart';

import 'animated_painting.dart';

/// A single continuous painting behind the window chrome and page content.
class StarryNight extends StatelessWidget {
  /// Keeps [child] in the same layout slot as a static theme.
  const StarryNight({super.key, required this.child});

  /// The existing shell, including its caption and sidebar.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Color(0xff0b1528)),
                  Image.asset(
                    PaintingScene.starry.asset,
                    fit: BoxFit.fitWidth,
                    alignment: Alignment.topCenter,
                    excludeFromSemantics: true,
                  ),
                  const AnimatedPainting(PaintingScene.starry),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xc006132e),
                          Color(0x7406132e),
                          Color(0x9007142b),
                          Color(0xc30b1528),
                        ],
                        stops: [0, .14, .35, 1],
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
