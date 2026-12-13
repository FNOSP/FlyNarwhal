import 'dart:ui' show Offset, PlatformDispatcher, Rect, Size;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/log/app_talker.dart';
import 'window_geometry.dart';

class DesktopDisplayService {
  const DesktopDisplayService();

  static const MethodChannel _channel =
      MethodChannel('fly_narwhal/window_display_frame');

  /// How many times an implausible native reading is re-read before the
  /// enumeration is given up on. Display-mode and DPI transitions (a game
  /// closing, a monitor waking, a window crossing screens) can briefly report
  /// rectangles that would collapse the window if they were trusted.
  static const int _maxAttempts = 3;
  static const Duration _retryInterval = Duration(milliseconds: 150);

  Future<List<DesktopDisplayGeometry>> getDisplays() async {
    if (kIsWeb) {
      return const [];
    }
    final supportsNativeEnumeration =
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux;
    if (supportsNativeEnumeration) {
      final parsed = await _readTrustworthyNativeDisplays();
      if (parsed != null && parsed.isNotEmpty) {
        return parsed;
      }
    }

    // Flutter does not expose the global origin of a secondary Mac screen.
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      return const [];
    }

    // Fall back to the display the Flutter view is on so window-size
    // clamping still has a screen ceiling instead of resizing unbounded.
    final fallback = flutterViewDisplay();
    if (fallback != null) {
      AppTalker.warning(
        'Window',
        'Using Flutter view display fallback: '
        '${WindowGeometry.describeDisplays([fallback])}',
      );
    }
    return fallback == null ? const [] : [fallback];
  }

  /// Reads the native display list, retrying while it reports a work area too
  /// small to be real. Returns null when no trustworthy reading is available,
  /// so the caller can fall back to the Flutter view's display rather than
  /// clamping the window against bad data.
  Future<List<DesktopDisplayGeometry>?>
      _readTrustworthyNativeDisplays() async {
    for (var attempt = 1; attempt <= _maxAttempts; attempt++) {
      final List<DesktopDisplayGeometry> current;
      try {
        final result =
            await _channel.invokeMethod<List<Object?>>('getAllDisplays');
        current = result
                ?.whereType<Map<Object?, Object?>>()
                .map(_parseDisplay)
                .whereType<DesktopDisplayGeometry>()
                .toList(growable: false) ??
            const <DesktopDisplayGeometry>[];
      } catch (error) {
        // A stale native binary without getAllDisplays (or a platform that
        // cannot enumerate) must not break startup: fall through to the
        // Flutter-view display below.
        AppTalker.warning('Window', 'Display enumeration failed: $error');
        return null;
      }

      if (current.isEmpty) {
        return null;
      }

      final implausible = current
          .where(
            (display) =>
                WindowGeometry.isImplausibleWorkArea(display.workArea),
          )
          .toList(growable: false);
      if (implausible.isEmpty) {
        AppTalker.info(
          'Window',
          'Displays: ${WindowGeometry.describeDisplays(current)}',
        );
        return current;
      }

      AppTalker.warning(
        'Window',
        'Implausible display reading (attempt $attempt/$_maxAttempts): '
        '${WindowGeometry.describeDisplays(current)}',
      );
      if (attempt < _maxAttempts) {
        await Future<void>.delayed(_retryInterval);
      }
    }

    AppTalker.warning(
      'Window',
      'Discarding native display enumeration after $_maxAttempts '
      'implausible readings',
    );
    return null;
  }

  /// The display the app's Flutter view is currently on, derived from the
  /// engine's [PlatformDispatcher]. Used as the clamping ceiling when native
  /// display enumeration is unavailable or fails.
  static DesktopDisplayGeometry? flutterViewDisplay() {
    final view = PlatformDispatcher.instance.implicitView;
    final display = view?.display;
    if (display == null) {
      return null;
    }
    final physicalSize = display.size;
    // The view's ratio, not the display's: window bounds come from
    // window_manager, which converts with the former.
    final scaleFactor = WindowGeometry.windowScaleFactor;
    if (physicalSize.width <= 0 ||
        physicalSize.height <= 0 ||
        scaleFactor <= 0) {
      return null;
    }
    final logicalSize = Size(
      physicalSize.width / scaleFactor,
      physicalSize.height / scaleFactor,
    );
    return DesktopDisplayGeometry(
      id: 'flutter-display-${display.id}',
      monitorBounds: Offset.zero & logicalSize,
      workArea: Offset.zero & logicalSize,
      isPrimary: true,
      scaleFactor: scaleFactor,
    );
  }

  Future<Rect?> getCurrentMonitorBounds() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.windows &&
            defaultTargetPlatform != TargetPlatform.linux)) {
      return null;
    }

    final result = await _channel.invokeMethod<Map<Object?, Object?>>(
      'getCurrentDisplayFrame',
    );
    return result == null
        ? null
        : WindowGeometry.physicalToWindowUnits(_parseRect(result));
  }

  DesktopDisplayGeometry? _parseDisplay(Map<Object?, Object?> value) {
    final monitorValue = value['monitorBounds'];
    final workAreaValue = value['workArea'];
    if (monitorValue is! Map<Object?, Object?> ||
        workAreaValue is! Map<Object?, Object?>) {
      return null;
    }

    // AppKit and window_manager both use points, even on mixed-DPI desktops.
    final scale = defaultTargetPlatform == TargetPlatform.macOS
        ? 1.0
        : WindowGeometry.windowScaleFactor;
    final monitorBounds = WindowGeometry.physicalToWindowUnits(
      _parseRect(monitorValue),
      scaleFactor: scale,
    );
    final workArea = WindowGeometry.physicalToWindowUnits(
      _parseRect(workAreaValue),
      scaleFactor: scale,
    );
    if (!WindowGeometry.isValidBounds(monitorBounds) ||
        !WindowGeometry.isValidBounds(workArea)) {
      return null;
    }

    return DesktopDisplayGeometry(
      id: value['id']?.toString() ?? '',
      monitorBounds: monitorBounds,
      workArea: workArea,
      isPrimary: value['isPrimary'] == true,
      // Diagnostic only: this monitor's own DPI, which is deliberately NOT
      // the basis the rectangles above were converted with.
      scaleFactor: _readDouble(value, 'scaleFactor', fallback: 1),
    );
  }

  Rect _parseRect(Map<Object?, Object?> value) {
    return Rect.fromLTWH(
      _readDouble(value, 'x'),
      _readDouble(value, 'y'),
      _readDouble(value, 'width'),
      _readDouble(value, 'height'),
    );
  }

  double _readDouble(
    Map<Object?, Object?> value,
    String key, {
    double fallback = 0,
  }) {
    final number = value[key];
    return number is num ? number.toDouble() : fallback;
  }
}
