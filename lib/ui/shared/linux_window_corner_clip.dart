import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:window_manager/window_manager.dart';

/// Clips Linux window content to match the native GTK window silhouette.
///
/// Fullscreen and maximized windows must fill their rectangular work area.
/// Keep this radius in sync with `kWindowCornerRadiusPx` in the Linux runner.
class LinuxWindowCornerClip extends StatefulWidget {
  /// Creates the Linux window clip. Only mount this widget on Linux.
  const LinuxWindowCornerClip({super.key, required this.child});

  /// The complete window content, including overlays and the caption.
  final Widget child;

  @override
  State<LinuxWindowCornerClip> createState() => _LinuxWindowCornerClipState();
}

class _LinuxWindowCornerClipState extends State<LinuxWindowCornerClip>
    with WindowListener {
  bool _fullscreen = false;
  bool _maximized = false;
  int _stateRevision = 0;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    unawaited(_readInitialState());
  }

  Future<void> _readInitialState() async {
    final revision = _stateRevision;
    final fullscreen = await windowManager.isFullScreen();
    final maximized = await windowManager.isMaximized();
    // A native event arriving during these queries is more recent.
    if (!mounted || revision != _stateRevision) return;
    setState(() {
      _fullscreen = fullscreen;
      _maximized = maximized;
    });
  }

  @override
  void onWindowEnterFullScreen() => _setFullscreen(true);

  @override
  void onWindowLeaveFullScreen() => _setFullscreen(false);

  @override
  void onWindowMaximize() => _setMaximized(true);

  @override
  void onWindowUnmaximize() => _setMaximized(false);

  void _setFullscreen(bool value) {
    _stateRevision++;
    setState(() => _fullscreen = value);
  }

  void _setMaximized(bool value) {
    _stateRevision++;
    setState(() => _maximized = value);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    // Use circular arcs, matching GTK and the X11 bounding shape rather than
    // the app's G2 (continuous) corners, which leave a mismatched outer edge.
    borderRadius: BorderRadius.circular(_fullscreen || _maximized ? 0 : 8),
    child: widget.child,
  );
}
