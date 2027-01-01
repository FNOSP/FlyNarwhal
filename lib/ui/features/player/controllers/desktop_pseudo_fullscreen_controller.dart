import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../../../../core/utils/log/app_talker.dart';
import '../../../../core/window/desktop_display_service.dart';
import '../../../../core/window/main_window_persistence_guard.dart';
import '../../../../core/window/window_geometry.dart';

class DesktopPseudoFullscreenController {
  static const MethodChannel _displayFrameChannel =
      MethodChannel('fly_narwhal/window_display_frame');
  static const Duration _windowStateTransitionDelay =
      Duration(milliseconds: 16);

  _WindowSnapshot? _snapshot;
  bool _isPseudoFullscreen = false;
  bool _isTransitioning = false;

  /// Whether a pseudo-fullscreen enter/exit transition is in flight. Window
  /// events emitted by the transition itself (e.g. the unmaximize that enters
  /// fullscreen from a maximized window) are not user gestures and must not
  /// trigger window-form persistence or ratio re-application.
  bool get isTransitioning => _isTransitioning;

  bool get _isMacOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
  bool get _isWindowsOrLinux =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  bool get _isLinux => !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  /// Linux uses the window system's own fullscreen instead of the borderless
  /// + setBounds pseudo fullscreen: Wayland lets the *compositor* place and
  /// size top-level windows, so the only way to cover the whole monitor is
  /// gtk_window_fullscreen(). The pseudo path (setBounds -> gtk_window_move +
  /// gtk_window_resize) leaves the window where it was and merely grows it
  /// to the monitor size, which spills off the screen. Linux therefore
  /// behaves like macOS: native fullscreen, no client-side window shaping.
  bool get _usesSystemFullscreen => _isMacOS || _isLinux;

  /// Clears the window's aspect-ratio constraint before Linux goes fullscreen.
  ///
  /// The player locks the window to the video's ratio while it is a floating
  /// window. GTK turns that into a GDK aspect hint, and on Wayland the
  /// compositor applies the hint to the fullscreen size as well, so the
  /// window ends up as wide as the monitor but only `width / ratio` tall
  /// (a 2.39:1 film on a 1800x1125 screen filled just 1800x724, centred).
  /// Dropping the hint first lets the compositor use the whole monitor; the
  /// ratio controller re-applies the lock once fullscreen is left.
  Future<void> _releaseWindowAspectRatioBeforeFullscreen() async {
    try {
      await windowManager.setAspectRatio(0);
      await Future<void>.delayed(_windowStateTransitionDelay);
    } catch (error, stackTrace) {
      // Non-fatal: the worst case is the ratio-clamped fullscreen frame.
      AppTalker.error(
        'Fullscreen',
        error: error,
        stackTrace: stackTrace,
        message: 'release aspect ratio before fullscreen failed',
      );
    }
  }

  Future<bool> toggle() async {
    if (_usesSystemFullscreen) {
      final nextFullscreenState = !await windowManager.isFullScreen();

      // Keep macOS on the system fullscreen path as requested; Linux needs
      // it as well, see [_usesSystemFullscreen].
      if (nextFullscreenState) {
        await _releaseWindowAspectRatioBeforeFullscreen();
      }
      await windowManager.setFullScreen(nextFullscreenState);
      return nextFullscreenState;
    }

    if (_isWindowsOrLinux) {
      if (_isPseudoFullscreen) {
        await exit();
        return false;
      }

      await enter();
      return true;
    }

    return false;
  }

  Future<void> enter() async {
    if (!_isWindowsOrLinux || _isPseudoFullscreen) {
      return;
    }

    _isTransitioning = true;
    try {
      await _enterInternal();
    } finally {
      _isTransitioning = false;
    }
  }

  Future<void> _enterInternal() async {
    // Capture the current window state before switching to pseudo fullscreen.
    final bounds = await windowManager.getBounds();
    final wasMaximized = await windowManager.isMaximized();
    final wasFullScreen = await windowManager.isFullScreen();
    _snapshot = _WindowSnapshot(
      bounds: bounds,
      wasMaximized: wasMaximized,
      wasFullScreen: wasFullScreen,
    );

    MainWindowPersistenceGuard.suspend();
    try {
      if (wasFullScreen) {
        await windowManager.setFullScreen(false);
        await Future<void>.delayed(_windowStateTransitionDelay);
      }

      if (wasMaximized) {
        await windowManager.unmaximize();
        await Future<void>.delayed(_windowStateTransitionDelay);
      }

      await _setWindowBorderless(true);
      final targetFrame = await _getCurrentDisplayFrame();
      await windowManager.setBounds(targetFrame);
      await _setFullscreenDecorations(true);
      _isPseudoFullscreen = true;
    } catch (_) {
      MainWindowPersistenceGuard.resume();
      rethrow;
    }
  }

  Future<void> exit() async {
    if (!_isWindowsOrLinux || !_isPseudoFullscreen) {
      return;
    }

    final snapshot = _snapshot;
    _snapshot = null;
    _isPseudoFullscreen = false;
    if (snapshot == null) {
      return;
    }

    _isTransitioning = true;
    try {
      await _setWindowBorderless(false);
      await _setFullscreenDecorations(false);
      final displays = await _tryGetDisplays();
      final restoredBounds = WindowGeometry.normalizeMainWindowBounds(
        snapshot.bounds,
        displays,
        fallbackSize: const Size(640, 360),
        minimumSize: const Size(640, 360),
      );
      await windowManager.setBounds(restoredBounds);
      if (snapshot.wasMaximized) {
        await Future<void>.delayed(_windowStateTransitionDelay);
        await windowManager.maximize();
      }
    } finally {
      _isTransitioning = false;
      MainWindowPersistenceGuard.resume();
    }
  }

  Future<bool> exitForRouteLeave({bool keepFullscreen = false}) async {
    if (_usesSystemFullscreen) {
      final isFullscreen = await windowManager.isFullScreen();
      if (isFullscreen && !keepFullscreen) {
        await windowManager.setFullScreen(false);
      }
      return false;
    }

    if (_isWindowsOrLinux && _isPseudoFullscreen) {
      await exit();
    }

    return false;
  }

  Future<bool> syncState() async {
    if (_usesSystemFullscreen) {
      return windowManager.isFullScreen();
    }

    if (_isWindowsOrLinux) {
      return _isPseudoFullscreen;
    }

    return false;
  }

  Future<void> _setFullscreenDecorations(bool enabled) async {
    if (defaultTargetPlatform != TargetPlatform.windows) return;
    await _displayFrameChannel.invokeMethod<void>(
      'setPseudoFullscreenDecorations',
      enabled,
    );
  }

  Future<void> _setWindowBorderless(bool borderless) async {
    // Borderless toggling is only meaningful on Windows/Linux pseudo-fullscreen
    // paths; macOS uses the system fullscreen API which already hides borders.
    if (_isMacOS) {
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.windows) {
      try {
        if (borderless) {
          // Keep window_manager's internal frame state in sync so its native
          // non-client-area handler does not reserve a resize border.
          await windowManager.setAsFrameless();
        } else {
          // Restore the custom hidden title bar used by the normal window.
          await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
        }
        // setAsFrameless only changes window_manager's WM_NCCALCSIZE
        // handling; WS_CAPTION/WS_THICKFRAME remain on the HWND. Native HDR
        // composition enables DWM glass, which can expose that frame even
        // when the client area fills the monitor. Remove the actual styles
        // too, and restore them when returning to the hidden-titlebar window.
        await _displayFrameChannel.invokeMethod<void>(
          'setWindowBorderless',
          <String, dynamic>{'borderless': borderless},
        );
      } catch (error, stackTrace) {
        AppTalker.error(
          'Fullscreen',
          error: error,
          stackTrace: stackTrace,
          message: 'setWindowBorderless($borderless) failed on Windows',
        );
        // Non-fatal: pseudo-fullscreen still works, just with visible borders.
      }
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.linux) {
      try {
        if (borderless) {
          await windowManager.setAsFrameless();
        } else {
          await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
        }
      } catch (error, stackTrace) {
        AppTalker.error(
          'Fullscreen',
          error: error,
          stackTrace: stackTrace,
          message: 'Linux borderless toggle failed',
        );
      }
    }
  }

  Future<Rect> _getCurrentDisplayFrame() async {
    final result =
        await _displayFrameChannel.invokeMethod<Map<Object?, Object?>>(
      'getCurrentDisplayFrame',
    );
    if (result == null) {
      throw PlatformException(
        code: 'display_frame_unavailable',
        message: 'Current display frame is unavailable.',
      );
    }

    return WindowGeometry.physicalToWindowUnits(
      Rect.fromLTWH(
        _readDouble(result, 'x'),
        _readDouble(result, 'y'),
        _readDouble(result, 'width'),
        _readDouble(result, 'height'),
      ),
    );
  }

  Future<List<DesktopDisplayGeometry>> _tryGetDisplays() async {
    try {
      return await const DesktopDisplayService().getDisplays();
    } catch (_) {
      return const [];
    }
  }

  double _readDouble(Map<Object?, Object?> result, String key) {
    final value = result[key];
    if (value is num) {
      return value.toDouble();
    }

    throw PlatformException(
      code: 'invalid_display_frame',
      message: 'Missing numeric "$key" in display frame response.',
    );
  }
}

class _WindowSnapshot {
  const _WindowSnapshot({
    required this.bounds,
    required this.wasMaximized,
    required this.wasFullScreen,
  });

  final Rect bounds;
  final bool wasMaximized;
  final bool wasFullScreen;
}
