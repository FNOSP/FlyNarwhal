import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Frosted-glass backdrop fed by the Windows native blur preview texture.
///
/// When native composition owns video output below Flutter's view, Flutter's
/// `BackdropFilter` cannot sample the DComp child HWND underneath. The native
/// host downsamples the rendered video into a shared external texture (at
/// ~30 Hz, and zero passes when disabled). This widget aligns that full-view
/// texture to the glass panel's local coordinates so the panel shows the video
/// behind it, blurred by the low-resolution preview.
///
/// Enablement is reference-counted per `hostId` across mounted panels so one
/// panel closing does not stop the preview for another still-open panel.
class NativeBlurPreviewBackdrop extends StatefulWidget {
  const NativeBlurPreviewBackdrop({
    super.key,
    required this.hostId,
    required this.videoSurfaceKey,
    this.active = true,
  });

  final String hostId;
  final GlobalKey videoSurfaceKey;
  final bool active;

  @override
  State<NativeBlurPreviewBackdrop> createState() =>
      _NativeBlurPreviewBackdropState();
}

class _NativeBlurPreviewBackdropState extends State<NativeBlurPreviewBackdrop> {
  static final Map<String, int> _activeCounts = <String, int>{};

  final GlobalKey _ownKey = GlobalKey();
  int? _textureId;
  Offset _translate = Offset.zero;
  Size _videoSize = Size.zero;
  bool _holdingReference = false;
  int _requestSerial = 0;

  @override
  void initState() {
    super.initState();
    _syncEnablement();
    _scheduleGeometrySync();
  }

  @override
  void didUpdateWidget(covariant NativeBlurPreviewBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hostId != widget.hostId ||
        oldWidget.active != widget.active) {
      _releaseReference(oldWidget.hostId);
      _syncEnablement();
    }
    _scheduleGeometrySync();
  }

  @override
  void dispose() {
    _releaseReference(widget.hostId);
    super.dispose();
  }

  void _syncEnablement() {
    if (!widget.active || widget.hostId.isEmpty) return;
    if (_holdingReference) return;
    _holdingReference = true;
    final int nextCount = (_activeCounts[widget.hostId] ?? 0) + 1;
    _activeCounts[widget.hostId] = nextCount;
    final int serial = ++_requestSerial;
    if (nextCount == 1) {
      unawaited(_enablePreview(serial));
    } else {
      unawaited(_fetchTextureId(serial));
    }
  }

  void _releaseReference(String hostId) {
    if (!_holdingReference || hostId.isEmpty) return;
    _holdingReference = false;
    final int nextCount = ((_activeCounts[hostId] ?? 1) - 1).clamp(0, 1 << 20);
    _activeCounts[hostId] = nextCount;
    if (nextCount == 0) {
      unawaited(
        WindowsOverlayBridge.instance.setBlurPreviewEnabled(
          hostId: hostId,
          enabled: false,
        ),
      );
    }
  }

  Future<void> _enablePreview(int serial) async {
    final int? id = await WindowsOverlayBridge.instance.setBlurPreviewEnabled(
      hostId: widget.hostId,
      enabled: true,
    );
    if (!mounted || serial != _requestSerial) return;
    setState(() {
      _textureId = id;
    });
  }

  Future<void> _fetchTextureId(int serial) async {
    final int? id = await WindowsOverlayBridge.instance.getBlurPreviewTextureId(
      hostId: widget.hostId,
    );
    if (!mounted || serial != _requestSerial) return;
    setState(() {
      _textureId = id ?? _textureId;
    });
  }

  void _scheduleGeometrySync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncGeometry();
    });
  }

  void _syncGeometry() {
    if (!mounted) return;
    final RenderObject? ownRo = _ownKey.currentContext?.findRenderObject();
    final RenderObject? videoRo = widget.videoSurfaceKey.currentContext
        ?.findRenderObject();
    if (ownRo is! RenderBox || !ownRo.attached || !ownRo.hasSize) return;
    if (videoRo is! RenderBox || !videoRo.attached || !videoRo.hasSize) return;
    final Offset ownTopLeft = ownRo.localToGlobal(Offset.zero);
    final Offset videoTopLeft = videoRo.localToGlobal(Offset.zero);
    final Offset translate = videoTopLeft - ownTopLeft;
    final Size videoSize = videoRo.size;
    if ((translate - _translate).distance < 0.25 &&
        (videoSize.width - _videoSize.width).abs() < 0.25 &&
        (videoSize.height - _videoSize.height).abs() < 0.25) {
      return;
    }
    setState(() {
      _translate = translate;
      _videoSize = videoSize;
    });
  }

  @override
  Widget build(BuildContext context) {
    _scheduleGeometrySync();
    final int? textureId = _textureId;
    Widget child = const SizedBox.expand();
    if (textureId != null && _videoSize.width > 0 && _videoSize.height > 0) {
      child = Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: _translate.dx,
            top: _translate.dy,
            width: _videoSize.width,
            height: _videoSize.height,
            child: IgnorePointer(child: Texture(textureId: textureId)),
          ),
        ],
      );
    }
    return ClipRect(
      child: SizedBox.expand(key: _ownKey, child: child),
    );
  }
}
