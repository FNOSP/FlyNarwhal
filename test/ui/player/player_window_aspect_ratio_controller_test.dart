import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/player/controllers/player_window_aspect_ratio_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'corrects Linux resize drift without repeating a rejected request',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      const channel = MethodChannel('window_manager');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      });

      const ratio = 3832 / 1600;
      var bounds = const Rect.fromLTWH(10, 20, 1316, 550);
      Size? requestedSize;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'isMaximized':
            return false;
          case 'getBounds':
            return {
              'x': bounds.left,
              'y': bounds.top,
              'width': bounds.width,
              'height': bounds.height,
            };
          case 'setBounds':
            final args = call.arguments as Map;
            requestedSize = Size(
              args['width'] as double,
              args['height'] as double,
            );
        }
        return null;
      });

      final controller = PlayerWindowAspectRatioController();
      Future<void> apply() => controller.apply(
        setting: PlayerWindowAspectRatioController.autoSetting,
        videoAspectRatio: ratio,
      );

      await apply();
      expect(requestedSize, isNull);
      bounds = const Rect.fromLTWH(10, 20, 1316, 520);
      expect(controller.observeSettledBounds(bounds), isTrue);
      await apply();
      final correctedSize = requestedSize!;
      expect(correctedSize.aspectRatio, closeTo(ratio, 0.005));
      // GTK getBounds still reports the old size until the compositor responds.
      expect(controller.observeSettledBounds(bounds), isFalse);
      expect(
        controller.observeSettledBounds(bounds.topLeft & correctedSize),
        isFalse,
      );
      expect(controller.observeSettledBounds(bounds), isTrue);
      await controller.release(restoreNormalMinimumSize: false);
      expect(controller.observeSettledBounds(bounds), isFalse);
    },
  );

  group('minimumSizeForRatio', () {
    test('keeps 16:9 at the player minimum', () {
      final size = PlayerWindowAspectRatioController.minimumSizeForRatio(
        16 / 9,
        null,
      );
      expect(size, const Size(640, 360));
    });

    test('grows width for ratios wider than 16:9', () {
      // The real-world bug case: a 2.39:1 movie against the 640x360 minimum.
      const ratio = 3840 / 1606;
      final size = PlayerWindowAspectRatioController.minimumSizeForRatio(
        ratio,
        null,
      );
      expect(size.width, 861);
      expect(size.height, 360);
      expect(size.width / size.height, closeTo(ratio, 0.005));
    });

    test('grows height for ratios narrower than 16:9', () {
      final size = PlayerWindowAspectRatioController.minimumSizeForRatio(
        4 / 3,
        null,
      );
      expect(size.width, 640);
      expect(size.height, 480);
    });

    test('uniformly downscales to fit a small work area', () {
      const ratio = 3840 / 1606;
      const workArea = Rect.fromLTWH(0, 0, 800, 450);
      final size = PlayerWindowAspectRatioController.minimumSizeForRatio(
        ratio,
        workArea,
      );
      expect(size.width, lessThanOrEqualTo(800));
      expect(size.height, lessThanOrEqualTo(450));
      expect(size.width / size.height, closeTo(ratio, 0.005));
    });

    test('leaves the size untouched when the work area is large enough', () {
      const workArea = Rect.fromLTWH(0, 0, 2560, 1400);
      final size = PlayerWindowAspectRatioController.minimumSizeForRatio(
        21 / 9,
        workArea,
      );
      expect(size, Size(840, 360));
    });
  });
}
