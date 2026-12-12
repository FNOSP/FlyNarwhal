import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Vincent van Gogh, The Starry Night (1889), public domain.
/// https://www.vincentvangogh.org/assets/img/paintings/the-starry-night.jpg
const starryPainting = 'assets/images/starry_night.jpg';

/// A single continuous painting behind the window chrome and page content.
class StarryNight extends StatelessWidget {
  /// Keeps [child] in the same layout slot as a static theme.
  const StarryNight({super.key, required this.child});

  /// The existing shell, including its caption and sidebar.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final animate =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Color(0xff0b1528)),
                  Image.asset(
                    starryPainting,
                    fit: BoxFit.fitWidth,
                    alignment: Alignment.topCenter,
                    excludeFromSemantics: true,
                  ),
                  if (animate) const _Sky(),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xc006132e),
                          Color(0x7406132e),
                          Color(0x9007142b),
                          Color(0xc30b1528),
                        ],
                        stops: [0, .14, .35, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _Sky extends StatefulWidget {
  const _Sky();
  @override
  State<_Sky> createState() => _SkyState();
}

class _SkyState extends State<_Sky> with SingleTickerProviderStateMixin {
  late final _phase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4700),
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
    ui.Image? painting, flow;
    ui.FragmentShader? shader;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'assets/shaders/starry_night.frag',
      );
      if (!mounted) return;
      painting = await _decode(starryPainting);
      flow = await _decode('assets/images/starry_flow.png');
      if (!mounted) return;
      shader = program.fragmentShader();
      shader
        ..setFloat(2, painting.width.toDouble())
        ..setFloat(3, painting.height.toDouble())
        ..setImageSampler(0, painting, filterQuality: FilterQuality.low)
        ..setImageSampler(1, flow, filterQuality: FilterQuality.low);
      setState(() => _shader = shader);
      _updatePlayback(WidgetsBinding.instance.lifecycleState);
    } catch (error) {
      debugPrint('Starry Night: using the static painting ($error)');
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
        painter: _SkyPainter(shader, _phase),
        willChange: true,
      ),
    );
  }
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.shader, this.phase) : super(repaint: phase);
  final ui.FragmentShader shader;
  final Animation<double> phase;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final height = size.width * 640 / 1200;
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
  bool shouldRepaint(_SkyPainter oldDelegate) =>
      oldDelegate.shader != shader || oldDelegate.phase != phase;
}
