import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'animated_painting.dart';

/// A continuous mist and water backdrop behind the existing window layout.
class ImpressionSunrise extends StatelessWidget {
  /// Paints the harbour without reserving any space above [child].
  const ImpressionSunrise({super.key, required this.child});

  /// Window chrome and page content.
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      const Positioned.fill(
        child: IgnorePointer(child: RepaintBoundary(child: _Harbour())),
      ),
      child,
    ],
  );
}

class _Harbour extends StatelessWidget {
  const _Harbour();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      // The sun is 240 source pixels below the top of the 1000 px canvas.
      final top = math.min(0.0, 98 - width * .24);
      final height = width * .777;
      final extent = math.max(760.0, constraints.maxHeight);
      return Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xffdae5e2)),
          Positioned(
            left: 0,
            right: 0,
            top: top,
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  PaintingScene.sunrise.asset,
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                ),
                const AnimatedPainting(PaintingScene.sunrise),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x00dae5e2), Color(0xffdae5e2)],
                      stops: [.78, 1],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xadeff1df),
                  Color(0x9ceaf3eb),
                  Color(0x00eaf3eb),
                ],
                stops: [0, .17, .4],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: extent,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x96ffeeda),
                    Color(0x00ffeeda),
                    Color(0x00c4dada),
                    Color(0x72c4dada),
                    Color(0xefdbe7e4),
                    Color(0xefdbe7e4),
                  ],
                  stops: [
                    0,
                    88 / extent,
                    118 / extent,
                    240 / extent,
                    760 / extent,
                    1,
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
