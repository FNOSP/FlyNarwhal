import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The runtime effects use the same resolution, source size and phase uniforms.
enum PaintingScene {
  /// https://www.vincentvangogh.org/assets/img/paintings/the-starry-night.jpg
  starry('starry_night', Duration(milliseconds: 4200)),

  /// https://www.claude-monet.com/assets/img/paintings/impression-sunrise.jpg
  sunrise('impression_sunrise', Duration(seconds: 31));

  const PaintingScene(this.filename, this.period);

  /// Shared stem for the painting and its fragment shader.
  final String filename;

  /// One seamless cycle.
  final Duration period;

  /// Public-domain reproduction, also used for reduced motion.
  String get asset => 'assets/images/$filename.jpg';
}

/// Animated overlay for a painting, removed when motion is disabled.
class AnimatedPainting extends StatelessWidget {
  /// Draws [scene] at the same scale as the underlying static image.
  const AnimatedPainting(this.scene, {super.key});

  /// Artwork and shader pair.
  final PaintingScene scene;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context) ||
        !TickerMode.valuesOf(context).enabled ||
        !(ModalRoute.isCurrentOf(context) ?? true)) {
      return const SizedBox.shrink();
    }
    return _Painting(scene, key: ValueKey(scene));
  }
}

class _Painting extends StatefulWidget {
  const _Painting(this.scene, {super.key});
  final PaintingScene scene;
  @override
  State<_Painting> createState() => _PaintingState();
}

class _PaintingState extends State<_Painting>
    with SingleTickerProviderStateMixin {
  late final _phase = AnimationController(
    vsync: this,
    duration: widget.scene.period,
  );
  ui.FragmentShader? _shader;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _updatePlayback);
    _load();
  }

  void _updatePlayback(AppLifecycleState? state) {
    if (_shader == null) return;
    if (state == null || state == AppLifecycleState.resumed) {
      _phase.repeat();
    } else {
      _phase.stop();
    }
  }

  Future<ui.Image> _decode(String asset) async {
    final bytes = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(bytes));
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<void> _load() async {
    final scene = widget.scene;
    ui.Image? painting, flow;
    ui.FragmentShader? shader;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'assets/shaders/${scene.filename}.frag',
      );
      if (!mounted) return;
      painting = await _decode(scene.asset);
      if (!mounted) return;
      if (scene == PaintingScene.starry) {
        flow = await _decode('assets/images/starry_flow.png');
      }
      if (!mounted) return;
      shader = program.fragmentShader();
      shader
        ..setFloat(2, painting.width.toDouble())
        ..setFloat(3, painting.height.toDouble())
        ..setImageSampler(0, painting, filterQuality: FilterQuality.low);
      if (flow != null) {
        shader.setImageSampler(1, flow, filterQuality: FilterQuality.low);
      }
      setState(() => _shader = shader);
      _updatePlayback(WidgetsBinding.instance.lifecycleState);
    } catch (error) {
      debugPrint('${scene.name}: using the static painting ($error)');
    } finally {
      if (_shader == null) shader?.dispose();
      painting?.dispose();
      flow?.dispose();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _phase.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (shader == null) return const SizedBox.shrink();
    return RepaintBoundary(
      child: CustomPaint(
        painter: _PaintingPainter(shader, _phase, widget.scene),
        willChange: true,
      ),
    );
  }
}

class _PaintingPainter extends CustomPainter {
  _PaintingPainter(this.shader, this.phase, this.scene) : super(repaint: phase);
  final PaintingScene scene;
  final ui.FragmentShader shader;
  final Animation<double> phase;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final height = scene == PaintingScene.starry
        ? size.width * 640 / 1200
        : size.height;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, height)
      ..setFloat(4, phase.value);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, height.clamp(0.0, size.height)),
      Paint()..shader = shader,
    );
  }

  @override
  bool shouldRepaint(_PaintingPainter oldDelegate) =>
      oldDelegate.shader != shader || oldDelegate.phase != phase;
}
