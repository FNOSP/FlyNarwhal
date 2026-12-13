import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../core/config/appearance_theme.dart';

/// The runtime effects use the same resolution, source size and phase uniforms.
enum PaintingScene {
  /// Wind ripples across the fibers while the spheres drift independently.
  veryPeri('very_peri', Duration(seconds: 30), alignment: Alignment.center),

  /// https://www.vincentvangogh.org/assets/img/paintings/starry-night-over-the-rhone.jpg
  rhone('rhone', Duration(seconds: 30), alignment: Alignment(-.08, -.28)),

  /// Orangerie, Les Nuages (1920–1926), detail of the Google Art Project panorama.
  waterLilies(
    'water_lilies',
    Duration(seconds: 26),
    alignment: Alignment(.38, .16),
  ),

  /// https://www.vincentvangogh.org/assets/img/paintings/almond-blossom.jpg
  almondBlossom(
    'almond_blossom',
    Duration(seconds: 36),
    alignment: Alignment.topCenter,
  ),

  /// https://www.vincentvangogh.org/assets/img/paintings/the-starry-night.jpg
  starry('starry_night', Duration(milliseconds: 4200)),

  /// https://www.claude-monet.com/assets/img/paintings/impression-sunrise.jpg
  sunrise('impression_sunrise', Duration(seconds: 31));

  const PaintingScene(this.filename, this.period, {this.alignment});

  /// A non-null alignment identifies a full-window cover crop.
  final Alignment? alignment;

  /// Returns the painting used both by the shell and its swatch.
  static PaintingScene? forTheme(AppearanceTheme theme) => switch (theme) {
    AppearanceTheme.veryPeri => veryPeri,
    AppearanceTheme.rhone => rhone,
    AppearanceTheme.waterLilies => waterLilies,
    AppearanceTheme.almondBlossom => almondBlossom,
    AppearanceTheme.starryNight => starry,
    AppearanceTheme.impressionSunrise => sunrise,
    _ => null,
  };

  /// Shared stem for the painting and its fragment shader.
  final String filename;

  /// One seamless cycle.
  final Duration period;

  /// Source texture, also used for reduced motion.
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

class _PaintingState extends State<_Painting> {
  // Only the slow background effect needs a frame, not the entire display at
  // its native refresh rate. Elapsed time keeps the cycle independent of jitter.
  static const _frameInterval = Duration(microseconds: 33333);
  final _elapsed = Stopwatch();
  final _phase = ValueNotifier<double>(0);
  Timer? _frames;
  Timer? _loadDelay;
  ui.FragmentShader? _shader;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _updatePlayback);
    // Keep the static artwork during route transitions while the previous
    // route is still releasing its video surfaces.
    _loadDelay = Timer(const Duration(milliseconds: 300), _load);
  }

  void _updatePlayback(AppLifecycleState? state) {
    if (_shader == null) return;
    if (state == null || state == AppLifecycleState.resumed) {
      _elapsed.start();
      _frames ??= Timer.periodic(_frameInterval, (_) {
        final period = widget.scene.period.inMicroseconds;
        _phase.value = (_elapsed.elapsedMicroseconds % period) / period;
      });
    } else {
      _elapsed.stop();
      _frames?.cancel();
      _frames = null;
    }
  }

  // Resolve through the same cache as the static Image.asset underneath.
  Future<ui.Image> _decode(String asset) async {
    final stream = AssetImage(asset)
        .resolve(createLocalImageConfiguration(context));
    final result = Completer<ui.Image>();
    final listener = ImageStreamListener(
      (info, _) {
        if (result.isCompleted) {
          info.dispose();
        } else {
          result.complete(info.image);
        }
      },
      onError: (error, stack) {
        if (!result.isCompleted) result.completeError(error, stack);
      },
    );
    stream.addListener(listener);
    try {
      return await result.future;
    } finally {
      stream.removeListener(listener);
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
    _loadDelay?.cancel();
    _frames?.cancel();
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
  final ValueNotifier<double> phase;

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
    if (scene.alignment case final alignment?) {
      shader
        ..setFloat(5, (alignment.x + 1) / 2)
        ..setFloat(6, (alignment.y + 1) / 2);
    }
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, height.clamp(0.0, size.height)),
      Paint()..shader = shader,
    );
    if (scene == PaintingScene.almondBlossom) {
      _petals(canvas, size, phase.value);
    }
  }

  static final _petal = Path()
    ..moveTo(0, 6)
    ..cubicTo(-7, 0, -4, -7, 0, -4)
    ..cubicTo(5, -8, 6, 1, 0, 6)
    ..close();

  void _petals(Canvas canvas, Size size, double progress) {
    final paint = Paint()..isAntiAlias = true;
    final t = progress * 2 * math.pi;
    for (var i = 0; i < 11; i++) {
      final a = i * 2.39996;
      final life = (progress * (3 + i % 2) + i * .38197) % 1;
      final x =
          size.width * ((.22 + i * .618) % 1) +
          35 * math.sin(life * 7 + a) +
          life * 48;
      final y = life * math.min(420.0, size.height) - 12;
      paint.color = Color.lerp(
        const Color(0xfffffef3),
        const Color(0xffeecaba),
        .5 + .5 * math.cos(t * 4 + a),
      )!.withValues(alpha: .9 * math.sin(life * math.pi));
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(a + life * 5 + math.sin(t * 5 + a))
        ..scale(.4 + .6 * math.cos(t * 4 + a).abs(), .7 + i % 3 * .18)
        ..drawPath(_petal, paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_PaintingPainter oldDelegate) =>
      oldDelegate.shader != shader || oldDelegate.phase != phase;
}
