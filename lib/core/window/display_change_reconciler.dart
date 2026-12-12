import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import '../utils/log/app_talker.dart';
import 'desktop_display_service.dart';
import 'main_window_persistence_guard.dart';
import 'window_geometry.dart';

/// Re-fits the main window after the display configuration changes.
///
/// The app sizes and positions its window against the display list it read
/// when it needed it. When that configuration changes afterwards — a monitor
/// wakes, a resolution or scale changes, a screen is unplugged, a game
/// restores the mode it had taken over — nothing used to react, so a window
/// that had been clamped against the old (or a transitional) arrangement
/// stayed there for the rest of the session.
///
/// This observer re-runs the same normalization against the new arrangement:
/// the minimum size follows the new work area, an overflowing window is
/// pulled back, and a window that a bad reading had collapsed below the
/// app's own minimum is healed back up to it.
class DisplayChangeReconciler with WidgetsBindingObserver {
  DisplayChangeReconciler({this.minimumSize = const Size(800, 450)});

  /// A mode switch emits several metric changes in a row; only the settled
  /// arrangement should drive a window mutation.
  static const Duration _debounce = Duration(milliseconds: 400);

  /// Smallest size the user may shrink the main (non-player) window to.
  final Size minimumSize;

  final DesktopDisplayService _service = const DesktopDisplayService();

  Timer? _timer;
  bool _disposed = false;

  void start() {
    WidgetsBinding.instance.addObserver(this);
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeMetrics() {
    if (_disposed) {
      return;
    }
    _timer?.cancel();
    _timer = Timer(_debounce, () => unawaited(_reconcile()));
  }

  Future<void> _reconcile() async {
    if (_disposed) {
      return;
    }
    // The player, PiP and pseudo-fullscreen own the window shape while they
    // are active; re-fitting underneath them would fight their own restore.
    if (MainWindowPersistenceGuard.isSuspended) {
      return;
    }

    try {
      if (await windowManager.isFullScreen()) {
        return;
      }
      final displays = await _service.getDisplays();
      if (displays.isEmpty) {
        return;
      }
      final bounds = await windowManager.getBounds();
      if (!WindowGeometry.isValidBounds(bounds)) {
        return;
      }

      await windowManager.setMinimumSize(
        WindowGeometry.fitSizeToWorkArea(
          minimumSize,
          displays,
          anchorBounds: bounds,
        ),
      );

      // A maximized window is positioned by the OS; leave it alone.
      if (await windowManager.isMaximized()) {
        return;
      }

      final restored = WindowGeometry.normalizeMainWindowBounds(
        bounds,
        displays,
        fallbackSize: bounds.size,
        minimumSize: minimumSize,
      );
      if (restored == bounds) {
        return;
      }

      await windowManager.setBounds(restored);
      AppTalker.info(
        'Window',
        'Re-fitted after display change: '
        '${WindowGeometry.describeRect(bounds)} -> '
        '${WindowGeometry.describeRect(restored)}',
      );
    } catch (error, stackTrace) {
      AppTalker.error(
        'Window',
        error: error,
        stackTrace: stackTrace,
        message: 'Display change reconcile failed',
      );
    }
  }
}
