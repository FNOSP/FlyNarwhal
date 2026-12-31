import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/ui/features/player/widgets/native_underlay_background.dart';

void main() {
  group('buildNativeUnderlayBackgroundPath', () {
    test('paints full size and excludes hole under evenOdd fill', () {
      const size = Size(1280, 720);
      final path = buildNativeUnderlayBackgroundPath(
        size: size,
        holeInLocal: const Rect.fromLTWH(100, 50, 960, 540),
      );
      expect(path.fillType, PathFillType.evenOdd);
      // Hole center must be outside the painted path (alpha=0 there).
      expect(path.contains(const Offset(580, 320)), isFalse);
      // Border pixels just inside/outside hole behave as expected.
      expect(path.contains(const Offset(99, 320)), isTrue);
      expect(path.contains(const Offset(101, 320)), isFalse);
      expect(path.contains(const Offset(1279, 719)), isTrue);
      expect(path.contains(const Offset(10, 10)), isTrue);
    });

    test('paints solid full rect when hole is null or degenerate', () {
      const size = Size(800, 600);
      for (final hole in <Rect?>[
        null,
        const Rect.fromLTWH(10, 10, 0, 100),
        const Rect.fromLTWH(10, 10, 100, 0),
      ]) {
        final path = buildNativeUnderlayBackgroundPath(
          size: size,
          holeInLocal: hole,
        );
        expect(path.contains(const Offset(400, 300)), isTrue);
        expect(path.contains(const Offset(1, 1)), isTrue);
      }
    });
  });

  group('resolveNativeUnderlayLocalHole', () {
    test('transforms view-space hole into local coordinates and clamps', () {
      final scale = Matrix4.diagonal3Values(2.0, 2.0, 1.0);
      final local = resolveNativeUnderlayLocalHole(
        size: const Size(1000, 800),
        holeInView: const Rect.fromLTWH(200, 100, 1000, 600),
        viewToLocal: scale,
      );
      expect(local, const Rect.fromLTRB(400, 200, 1000, 800));

      final inv = Matrix4.identity()
        ..scaleByDouble(0.5, 0.5, 1.0, 1.0)
        ..translateByDouble(-100, -50, 0, 1.0);
      final shifted = resolveNativeUnderlayLocalHole(
        size: const Size(500, 500),
        holeInView: const Rect.fromLTWH(100, 50, 200, 100),
        viewToLocal: inv,
      );
      expect(shifted, isNotNull);
    });

    test('returns null when cutout disabled or hole outside bounds', () {
      expect(
        resolveNativeUnderlayLocalHole(
          size: const Size(100, 100),
          holeInView: const Rect.fromLTWH(0, 0, 50, 50),
          cutoutEnabled: false,
        ),
        isNull,
      );
      expect(
        resolveNativeUnderlayLocalHole(
          size: const Size(100, 100),
          holeInView: const Rect.fromLTWH(200, 200, 50, 50),
        ),
        isNull,
      );
    });
  });
}
