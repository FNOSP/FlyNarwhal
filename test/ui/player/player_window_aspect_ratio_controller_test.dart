import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/player/controllers/player_window_aspect_ratio_controller.dart';

void main() {
  group('minimumSizeForRatio', () {
    test('keeps 16:9 at the global minimum', () {
      final size =
          PlayerWindowAspectRatioController.minimumSizeForRatio(16 / 9, null);
      expect(size, const Size(1280, 720));
    });

    test('grows width for ratios wider than 16:9', () {
      // The real-world bug case: a 2.39:1 movie against the 1280x720 minimum.
      const ratio = 3840 / 1606;
      final size =
          PlayerWindowAspectRatioController.minimumSizeForRatio(ratio, null);
      expect(size.width, 1722);
      expect(size.height, 720);
      expect(size.width / size.height, closeTo(ratio, 0.005));
    });

    test('grows height for ratios narrower than 16:9', () {
      final size =
          PlayerWindowAspectRatioController.minimumSizeForRatio(4 / 3, null);
      expect(size.width, 1280);
      expect(size.height, 960);
    });

    test('uniformly downscales to fit a small work area', () {
      const ratio = 3840 / 1606;
      const workArea = Rect.fromLTWH(0, 0, 1366, 728);
      final size = PlayerWindowAspectRatioController.minimumSizeForRatio(
        ratio,
        workArea,
      );
      expect(size.width, lessThanOrEqualTo(1366));
      expect(size.height, lessThanOrEqualTo(728));
      expect(size.width / size.height, closeTo(ratio, 0.005));
    });

    test('leaves the size untouched when the work area is large enough', () {
      const workArea = Rect.fromLTWH(0, 0, 2560, 1400);
      final size = PlayerWindowAspectRatioController.minimumSizeForRatio(
        21 / 9,
        workArea,
      );
      expect(size, Size((720 * 21 / 9).ceilToDouble(), 720));
    });
  });
}
