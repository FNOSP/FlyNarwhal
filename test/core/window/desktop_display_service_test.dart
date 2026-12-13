import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/core/window/desktop_display_service.dart';
import 'package:fly_narwhal/core/window/window_geometry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('fly_narwhal/window_display_frame');
  const service = DesktopDisplayService();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('macOS preserves AppKit points across mixed scale displays', () async {
    const primary = {'x': 0, 'y': 0, 'width': 1800, 'height': 1125};
    const secondary = {'x': -1920, 'y': 87, 'width': 1920, 'height': 1080};
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getAllDisplays');
      return [
        {
          'id': 'a',
          'monitorBounds': primary,
          'workArea': primary,
          'isPrimary': true,
          'scaleFactor': 2.0,
        },
        {
          'id': 'b',
          'monitorBounds': secondary,
          'workArea': {...secondary, 'y': 112, 'height': 1055},
          'isPrimary': false,
          'scaleFactor': 1.0,
        },
      ];
    });
    final displays = await service.getDisplays();
    expect(displays.first.monitorBounds, const Rect.fromLTWH(0, 0, 1800, 1125));
    expect(displays.last.workArea, const Rect.fromLTWH(-1920, 112, 1920, 1055));
    const bounds = Rect.fromLTWH(-1700, 200, 1280, 720);
    expect(WindowGeometry.normalizeMainWindowBounds(bounds, displays), bounds);
  });

  test(
    'macOS skips repositioning when global screen origins are unknown',
    () async {
      final displays = await service.getDisplays();
      expect(displays, isEmpty);
      const bounds = Rect.fromLTWH(2000, 200, 1280, 720);
      expect(
        WindowGeometry.normalizeMainWindowBounds(bounds, displays),
        bounds,
      );
    },
  );
}
