import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/core/window/window_geometry.dart';

DesktopDisplayGeometry display({
  String id = '\\\\.\\DISPLAY1',
  Rect? monitor,
  Rect? workArea,
  bool isPrimary = true,
  double scaleFactor = 1.0,
}) {
  return DesktopDisplayGeometry(
    id: id,
    monitorBounds: monitor ?? const Rect.fromLTWH(0, 0, 1920, 1080),
    workArea: workArea ?? const Rect.fromLTWH(0, 0, 1920, 1040),
    isPrimary: isPrimary,
    scaleFactor: scaleFactor,
  );
}

void main() {
  group('implausible work areas never collapse the window', () {
    // The exact reading that produced the reported bug: a work area reported
    // at 640x360 turned a 1280x720 window into a permanently stuck 640x360
    // one, because the clamp dragged the app minimum down with it.
    final collapsed = [
      display(
        monitor: const Rect.fromLTWH(0, 0, 640, 360),
        workArea: const Rect.fromLTWH(0, 0, 640, 360),
      ),
    ];

    test('startup normalization keeps the requested bounds', () {
      const requested = Rect.fromLTWH(100, 80, 1280, 720);
      final result = WindowGeometry.normalizeMainWindowBounds(
        requested,
        collapsed,
        fallbackSize: const Size(1280, 720),
        minimumSize: const Size(800, 450),
      );
      expect(result.width, 1280);
      expect(result.height, 720);
    });

    test('the app minimum is not dragged down to the work area', () {
      final minimum = WindowGeometry.fitSizeToWorkArea(
        const Size(800, 450),
        collapsed,
      );
      expect(minimum.width, 800);
      expect(minimum.height, 450);
    });

    test('player bounds restore keeps the remembered size', () {
      const saved = Rect.fromLTWH(40, 40, 1280, 720);
      final result = WindowGeometry.normalizePlayerBounds(
        saved,
        displays: collapsed,
        anchorBounds: saved,
        minimumSize: const Size(640, 360),
      );
      expect(result.width, 1280);
      expect(result.height, 720);
    });

    test('a degenerate work area does not throw while clamping position', () {
      final tiny = [
        display(
          monitor: const Rect.fromLTWH(0, 0, 320, 200),
          workArea: const Rect.fromLTWH(0, 0, 320, 200),
        ),
      ];
      expect(
        () => WindowGeometry.normalizeMainWindowBounds(
          const Rect.fromLTWH(10, 10, 1280, 720),
          tiny,
        ),
        returnsNormally,
      );
    });
  });

  group('trustworthy work areas still clamp', () {
    final displays = [
      display(
        monitor: const Rect.fromLTWH(0, 0, 1920, 1080),
        workArea: const Rect.fromLTWH(0, 0, 1920, 1040),
      ),
    ];

    test('an oversized window is shrunk per axis', () {
      final result = WindowGeometry.normalizeMainWindowBounds(
        const Rect.fromLTWH(0, 0, 2560, 1440),
        displays,
        minimumSize: const Size(800, 450),
      );
      expect(result.width, 1920);
      expect(result.height, 1040);
    });

    test('the minimum follows a genuinely small but plausible screen', () {
      final small = [
        display(
          monitor: const Rect.fromLTWH(0, 0, 1024, 768),
          workArea: const Rect.fromLTWH(0, 0, 1024, 728),
        ),
      ];
      final fitted = WindowGeometry.fitSizeToWorkArea(
        const Size(1280, 720),
        small,
      );
      // Only the overflowing axis is shrunk; 720 already fits in 728.
      expect(fitted.width, 1024);
      expect(fitted.height, 720);
    });

    test('a work area exactly at the floor is still distrusted', () {
      expect(
        WindowGeometry.isImplausibleWorkArea(
          const Rect.fromLTWH(0, 0, 640, 360),
        ),
        isTrue,
      );
      expect(
        WindowGeometry.isImplausibleWorkArea(
          const Rect.fromLTWH(0, 0, 800, 360),
        ),
        isTrue,
      );
      expect(
        WindowGeometry.isImplausibleWorkArea(
          const Rect.fromLTWH(0, 0, 853, 440),
        ),
        isFalse,
      );
    });

    test('PiP keeps clamping below the trust floor', () {
      final small = [
        display(
          monitor: const Rect.fromLTWH(0, 0, 640, 360),
          workArea: const Rect.fromLTWH(0, 0, 640, 360),
        ),
      ];
      final result = WindowGeometry.normalizePipBounds(
        const Rect.fromLTWH(0, 0, 1920, 1080),
        small,
      );
      expect(result.width, lessThanOrEqualTo(640));
      expect(result.height, lessThanOrEqualTo(360));
    });
  });

  group('persistence guard', () {
    test('main window rejects anything below its own minimum', () {
      expect(
        WindowGeometry.isPersistableBounds(const Rect.fromLTWH(0, 0, 640, 360)),
        isFalse,
      );
      expect(
        WindowGeometry.isPersistableBounds(const Rect.fromLTWH(0, 0, 799, 720)),
        isFalse,
      );
      expect(
        WindowGeometry.isPersistableBounds(
          const Rect.fromLTWH(0, 0, 1280, 720),
        ),
        isTrue,
      );
    });

    test('player window may go down to the player minimum', () {
      expect(
        WindowGeometry.isPersistableBounds(
          const Rect.fromLTWH(0, 0, 640, 360),
          floor: WindowGeometry.absoluteMinimumSize,
        ),
        isTrue,
      );
      expect(
        WindowGeometry.isPersistableBounds(
          const Rect.fromLTWH(0, 0, 639, 360),
          floor: WindowGeometry.absoluteMinimumSize,
        ),
        isFalse,
      );
    });
  });

  group('physical to window units', () {
    test('divides by the supplied scale factor', () {
      const physical = Rect.fromLTWH(200, 100, 1920, 1080);
      final converted = WindowGeometry.physicalToWindowUnits(
        physical,
        scaleFactor: 1.5,
      );
      expect(converted.left, closeTo(133.33, 0.01));
      expect(converted.top, closeTo(66.67, 0.01));
      expect(converted.width, closeTo(1280, 0.01));
      expect(converted.height, closeTo(720, 0.01));
    });

    test('is a no-op at 1.0', () {
      const physical = Rect.fromLTWH(200, 100, 1920, 1080);
      expect(
        WindowGeometry.physicalToWindowUnits(physical, scaleFactor: 1.0),
        physical,
      );
    });
  });

  group('logging helpers stay readable', () {
    test('describeRect formats left,top WxH', () {
      expect(
        WindowGeometry.describeRect(const Rect.fromLTWH(10, 20, 1280, 720)),
        '10,20 1280x720',
      );
      expect(WindowGeometry.describeRect(null), 'none');
    });
  });
}
