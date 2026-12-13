import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../core/config/appearance_theme.dart';
import 'animated_painting.dart';
import 'gallery_background.dart';
import 'starry_night.dart';
import 'impression_sunrise.dart';

/// Shared surface recipe for the main shell and settings swatches.
class AppearanceBackground extends StatelessWidget {
  const AppearanceBackground({
    super.key,
    required this.theme,
    required this.dark,
    this.content = false,
    required this.child,
  });

  final AppearanceTheme theme;
  final bool dark;
  final bool content;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scene = PaintingScene.forTheme(theme);
    if (scene == PaintingScene.veryPeri) {
      if (content) {
        return ColoredBox(color: const Color(0x8024283f), child: child);
      }
      return Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            child: ClipRect(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(
                  sigmaX: 11.52,
                  sigmaY: 11.52,
                  tileMode: TileMode.clamp,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: Color(0xff454877)),
                    Image.asset(
                      PaintingScene.veryPeri.asset,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                    ),
                    const AnimatedPainting(PaintingScene.veryPeri),
                  ],
                ),
              ),
            ),
          ),
          const Positioned.fill(child: ColoredBox(color: Color(0x38111533))),
          child,
        ],
      );
    }
    if (scene != null && scene.alignment != null) {
      return content ? child : GalleryBackground(scene: scene, child: child);
    }
    if (theme == AppearanceTheme.impressionSunrise) {
      return content ? child : ImpressionSunrise(child: child);
    }
    if (theme == AppearanceTheme.starryNight) {
      if (!content) return StarryNight(child: child);
      return DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x000b1528), Color(0x690b1528), Color(0xb00b1528)],
            stops: [0, .28, 1],
          ),
        ),
        child: child,
      );
    }
    final (shell, ground) =
        _palettes[(theme, dark)] ?? _palettes[(theme, !dark)]!;
    return CustomPaint(
      painter: _SurfacePainter(content ? ground : shell),
      child: child,
    );
  }
}

class _SurfacePainter extends CustomPainter {
  const _SurfacePainter(this.layers);
  final List<_Layer> layers;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    for (final layer in layers) {
      layer.paint(canvas, rect);
    }
  }

  @override
  bool shouldRepaint(_SurfacePainter oldDelegate) =>
      layers != oldDelegate.layers;
}

abstract interface class _Layer {
  void paint(Canvas canvas, Rect rect);
}

class _Solid implements _Layer {
  const _Solid(this.color);
  final int color;
  @override
  void paint(Canvas canvas, Rect rect) =>
      canvas.drawRect(rect, Paint()..color = Color(color));
}

Offset _direction(double degrees) {
  final radians = degrees * math.pi / 180;
  return Offset(math.sin(radians), -math.cos(radians));
}

class _Linear implements _Layer {
  const _Linear(this.degrees, this.colors, this.stops);
  final double degrees;
  final List<int> colors;
  final List<double> stops;
  @override
  void paint(Canvas canvas, Rect rect) {
    final d = _direction(degrees);
    final half = (d.dx.abs() * rect.width + d.dy.abs() * rect.height) / 2;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.center - d * half,
          rect.center + d * half,
          colors.map(Color.new).toList(),
          stops,
        ),
    );
  }
}

class _Glow implements _Layer {
  const _Glow(this.x, this.y, this.stop, this.color);
  final double x, y, stop;
  final int color;
  @override
  void paint(Canvas canvas, Rect rect) {
    // CSS-style elliptical falloff to the farthest corner.
    final rx = math.max(x.abs(), (1 - x).abs()) * math.sqrt2 * stop;
    final ry = math.max(y.abs(), (1 - y).abs()) * math.sqrt2 * stop;
    canvas.save();
    canvas.clipRect(rect);
    canvas.translate(rect.width * x, rect.height * y);
    canvas.scale(rect.width * rx, rect.height * ry);
    canvas.drawRect(
      const Rect.fromLTRB(-1, -1, 1, 1),
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, 1, [
          Color(color),
          Color(color & 0x00ffffff),
        ]),
    );
    canvas.restore();
  }
}

class _Stripe implements _Layer {
  const _Stripe(this.degrees, this.color, this.width, this.period);
  final double degrees, width, period;
  final int color;
  @override
  void paint(Canvas canvas, Rect rect) {
    final d = _direction(degrees);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          d * period,
          [
            Color(color),
            Color(color),
            const Color(0x00000000),
            const Color(0x00000000),
          ],
          [0, width / period, width / period, 1],
          TileMode.repeated,
        ),
    );
  }
}

enum _Texture implements _Layer {
  grain,
  contours;

  static final _grainTile = _makeGrainTile();

  static ui.Picture _makeGrainTile() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final noise = math.Random(9);
    for (final color in [const Color(0x14ffffff), const Color(0x20000000)]) {
      canvas.drawPoints(
        ui.PointMode.points,
        List.generate(
          18000,
          (_) => Offset(noise.nextDouble() * 192, noise.nextDouble() * 192),
        ),
        Paint()
          ..color = color
          ..strokeWidth = .8,
      );
    }
    return recorder.endRecording();
  }

  @override
  void paint(Canvas canvas, Rect rect) {
    canvas.save();
    canvas.clipRect(rect);
    if (this == grain) {
      for (var y = 0.0; y < rect.height; y += 192) {
        for (var x = 0.0; x < rect.width; x += 192) {
          canvas.save();
          canvas.translate(x, y);
          canvas.drawPicture(_grainTile);
          canvas.restore();
        }
      }
    } else {
      final scale = math.max(rect.width / 540, rect.height / 264);
      canvas.translate(
        (rect.width - 540 * scale) / 2,
        (rect.height - 264 * scale) / 2,
      );
      canvas.scale(scale);
      final paint = Paint()
        ..color = const Color(0x3dffb38e)
        ..strokeWidth = .85
        ..style = PaintingStyle.stroke;
      for (var y = -24.0; y < 287; y += 11) {
        canvas.drawPath(
          Path()
            ..moveTo(-85, y)
            ..quadraticBezierTo(70, y - 92, 185, y)
            ..quadraticBezierTo(300, y + 92, 455, y)
            ..quadraticBezierTo(610, y - 92, 725, y),
          paint,
        );
      }
    }
    canvas.restore();
  }
}

const _palettes = <(AppearanceTheme, bool), (List<_Layer>, List<_Layer>)>{
  (AppearanceTheme.frostedGlass, true): (
    [
      _Solid(0xff384348),
      _Glow(0.48, 0.8, 0.57, 0xffc5ae64),
      _Glow(0.0, 0.3, 0.59, 0xff579b91),
      _Linear(180, [0xd025292b, 0xca262b2e], [0.0, 1.0]),
    ],
    [_Solid(0xff2d2d2d)],
  ),
  (AppearanceTheme.frostedGlass, false): (
    [
      _Solid(0xffe2e8e7),
      _Glow(0.48, 0.8, 0.57, 0xffded097),
      _Glow(0.0, 0.3, 0.59, 0xff7ec9be),
      _Linear(180, [0xd4eeeeec, 0xd0e7efec], [0.0, 1.0]),
    ],
    [_Solid(0xfff6f6f7)],
  ),
  (AppearanceTheme.carbon, true): (
    [
      _Linear(180.0, [0xff222326, 0xff18191b], [0.0, 1.0]),
    ],
    [_Solid(0xff121315), _Glow(0.52, -0.25, 0.7, 0xff2a2c30)],
  ),
  (AppearanceTheme.carbon, false): (
    [
      _Linear(180.0, [0xffefefed, 0xffe2e2e0], [0.0, 1.0]),
    ],
    [_Solid(0xffeeefef), _Glow(0.52, -0.25, 0.74, 0xffffffff)],
  ),
  (AppearanceTheme.amber, true): (
    [
      _Linear(165.0, [0xff30261f, 0xff211c1b], [0.0, 0.72]),
    ],
    [
      _Solid(0xff1c191a),
      _Glow(0.99, 0.9, 0.6, 0xff342521),
      _Glow(0.19, 0.01, 0.57, 0xff4c3021),
    ],
  ),
  (AppearanceTheme.ice, true): (
    [
      _Linear(155.0, [0xff20333f, 0xff13202a], [0.0, 0.78]),
    ],
    [
      _Solid(0xff111923),
      _Glow(0.05, 1.03, 0.55, 0xff1d373d),
      _Glow(0.93, 0.04, 0.57, 0xff294759),
    ],
  ),
  (AppearanceTheme.jade, true): (
    [
      _Linear(160.0, [0xff222f27, 0xff263a2f], [0.0, 1.0]),
    ],
    [
      _Solid(0xff141d19),
      _Glow(0.9, -0.25, 0.6, 0xff34392c),
      _Glow(0.01, 1.03, 0.68, 0xff2a4636),
    ],
  ),
  (AppearanceTheme.velvet, true): (
    [
      _Solid(0xff310f1c),
      _Stripe(93.0, 0x06ffffff, 2.0, 13.0),
      _Glow(0.08, 0.02, 0.56, 0xff652235),
    ],
    [
      _Linear(145.0, [0xff28131d, 0xff180e16, 0xff331322], [0.0, 0.68, 1.0]),
      _Glow(1.0, 0.02, 0.62, 0xff632337),
    ],
  ),
  (AppearanceTheme.prism, true): (
    [
      _Linear(
        125.0,
        [0xff10314e, 0xff154457, 0xff101c30, 0xff112638],
        [0.04, 0.28, 0.43, 1.0],
      ),
    ],
    [
      _Solid(0xff101d30),
      _Glow(0.98, 0.1, 0.62, 0xff174e67),
      _Linear(
        127.0,
        [0x00000000, 0x2530b9db, 0x0730b9db, 0x00000000],
        [0.25, 0.38, 0.47, 0.55],
      ),
    ],
  ),
  (AppearanceTheme.film, true): (
    [
      _Linear(160.0, [0xff4e291b, 0xff251c1a, 0xff38201b], [0.0, 0.55, 1.0]),
      _Glow(0.02, 0.98, 0.46, 0xff87371a),
    ],
    [
      _Solid(0xff241a19),
      _Glow(1.05, 0.0, 0.47, 0xff79401e),
      _Glow(1.02, 1.01, 0.53, 0xffb2441e),
    ],
  ),
  (AppearanceTheme.emulsion, true): (
    [
      _Solid(0xff19251e),
      _Stripe(0.0, 0x07d8f9b3, 1.0, 6.0),
      _Glow(0.01, 0.94, 0.53, 0xff355225),
    ],
    [
      _Solid(0xff15241d),
      _Glow(0.84, 0.91, 0.62, 0xff394e20),
      _Stripe(0.0, 0x09d8f9b3, 1.0, 6.0),
    ],
  ),
  (AppearanceTheme.grit, true): (
    [_Solid(0xff202226), _Glow(0.1, -0.1, 0.62, 0xff454950), _Texture.grain],
    [
      _Solid(0xff161719),
      _Glow(0.92, 0.03, 0.65, 0xff36383c),
      _Texture.grain,
      _Linear(180, [0x40181b21, 0x4c181b21], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.relief, true): (
    [
      _Solid(0xff382029),
      _Glow(0.13, 0.95, 0.64, 0xff78402f),
      _Linear(135.0, [0x00000000, 0x99382029], [0.05, 0.74]),
      _Texture.contours,
    ],
    [
      _Solid(0xff241a23),
      _Glow(1.0, 0.92, 0.63, 0xff633023),
      _Texture.contours,
      _Linear(180, [0x40181b21, 0x4c181b21], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.foil, true): (
    [
      _Linear(133.0, [0xff504023, 0xff24231e, 0xff463b27], [0.0, 0.42, 1.0]),
      _Stripe(54.0, 0x18000000, 1.0, 9.0),
      _Stripe(126.0, 0x1bffe8ab, 1.0, 5.0),
    ],
    [
      _Solid(0xff22211e),
      _Glow(0.98, -0.08, 0.63, 0xff564528),
      _Stripe(54.0, 0x18000000, 1.0, 9.0),
      _Stripe(126.0, 0x1bffe8ab, 1.0, 5.0),
      _Linear(180, [0x40181b21, 0x4c181b21], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.aurora, true): (
    [
      _Solid(0xff101c28),
      _Glow(0.04, 0.82, 0.41, 0xff123457),
      _Glow(0.05, 0.16, 0.4, 0xff155747),
    ],
    [_Solid(0xff111923), _Glow(1.0, 0.0, 0.53, 0xff1a3243)],
  ),
  (AppearanceTheme.amethyst, true): (
    [
      _Linear(120.0, [0xff16121c, 0xff101015], [0.0, 0.68]),
      _Glow(0.11, 0.96, 0.47, 0xff1b1425),
      _Glow(-0.06, 0.09, 0.49, 0xff21172c),
    ],
    [
      _Linear(155.0, [0xff141119, 0xff101014], [0.0, 0.76]),
      _Glow(1.0, 0.0, 0.62, 0xff1b1424),
    ],
  ),
  (AppearanceTheme.damask, true): (
    [
      _Solid(0xff28191e),
      _Glow(0.0, 0.0, 0.74, 0xff67382f),
      _Stripe(29.0, 0x16ffd4b7, 2.0, 9.0),
      _Stripe(151.0, 0x1fe18678, 2.0, 7.0),
    ],
    [
      _Solid(0xff3b2428),
      _Stripe(29.0, 0x16ffd4b7, 2.0, 9.0),
      _Stripe(151.0, 0x1fe18678, 2.0, 7.0),
      _Linear(90.0, [0xe020161d, 0x8020161d], [0.0, 1.0]),
      _Glow(1.08, 0.95, 0.66, 0x886c372b),
    ],
  ),
  (AppearanceTheme.morandiRose, true): (
    [
      _Linear(155.0, [0xff544448, 0xff332d32], [0.0, 0.77]),
      _Glow(0.07, 0.07, 0.57, 0xff755b60),
    ],
    [
      _Linear(145.0, [0xff282326, 0xff1e1c20], [0.0, 0.8]),
      _Glow(0.98, 0.0, 0.6, 0xff554247),
    ],
  ),
  (AppearanceTheme.morandiBlue, true): (
    [
      _Linear(155.0, [0xff435460, 0xff29343d], [0.0, 0.78]),
      _Glow(0.08, 0.04, 0.58, 0xff617484),
    ],
    [
      _Linear(145.0, [0xff202b33, 0xff1b2229], [0.0, 0.8]),
      _Glow(0.97, 0.01, 0.61, 0xff41515f),
    ],
  ),
  (AppearanceTheme.morandiSage, true): (
    [
      _Linear(155.0, [0xff4b594e, 0xff303a32], [0.0, 0.77]),
      _Glow(0.07, 0.04, 0.56, 0xff717c6c),
    ],
    [
      _Linear(145.0, [0xff252d28, 0xff1c231f], [0.0, 0.8]),
      _Glow(0.98, 0.01, 0.6, 0xff48574b),
    ],
  ),
  (AppearanceTheme.morandiMauve, true): (
    [
      _Linear(155.0, [0xff544c59, 0xff343039], [0.0, 0.78]),
      _Glow(0.08, 0.04, 0.57, 0xff756b7b),
    ],
    [
      _Linear(145.0, [0xff2a252d, 0xff201d23], [0.0, 0.8]),
      _Glow(0.98, 0.0, 0.61, 0xff514858),
    ],
  ),
  (AppearanceTheme.morandiCream, true): (
    [
      _Linear(155.0, [0xff625c49, 0xff39372e], [0.0, 0.8]),
      _Glow(0.04, 0.04, 0.58, 0xff716b50),
    ],
    [
      _Linear(145.0, [0xff292820, 0xff1d1d1a], [0.0, 0.8]),
      _Glow(0.97, 0.0, 0.6, 0xff514c3b),
    ],
  ),
  (AppearanceTheme.morandiClay, true): (
    [
      _Linear(155.0, [0xff685047, 0xff382f2d], [0.0, 0.79]),
      _Glow(0.07, 0.05, 0.57, 0xff9b7564),
    ],
    [
      _Linear(145.0, [0xff2b2523, 0xff201d1d], [0.0, 0.8]),
      _Glow(0.98, 0.01, 0.6, 0xff59463f),
    ],
  ),
  (AppearanceTheme.morandiTeal, true): (
    [
      _Linear(155.0, [0xff435e5c, 0xff293b3c], [0.0, 0.79]),
      _Glow(0.07, 0.05, 0.57, 0xff668782),
    ],
    [
      _Linear(145.0, [0xff202c2d, 0xff1a2224], [0.0, 0.8]),
      _Glow(0.98, 0.01, 0.6, 0xff385451),
    ],
  ),
  (AppearanceTheme.morandiTaupe, true): (
    [
      _Linear(155.0, [0xff61574d, 0xff36322f], [0.0, 0.79]),
      _Glow(0.07, 0.05, 0.57, 0xff897b6e),
    ],
    [
      _Linear(145.0, [0xff292622, 0xff1f1d1b], [0.0, 0.8]),
      _Glow(0.98, 0.01, 0.6, 0xff504740),
    ],
  ),
  (AppearanceTheme.candySolidMint, false): (
    [_Solid(0xff86E3CE)],
    [
      _Linear(135.0, [0xffB6EEE2, 0xffB6EEE2], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.candySolidLime, false): (
    [_Solid(0xffD0E6A5)],
    [
      _Linear(135.0, [0xffE3F0C9, 0xffE3F0C9], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.candySolidCream, false): (
    [_Solid(0xffFFDD94)],
    [
      _Linear(135.0, [0xffFFEBBF, 0xffFFEBBF], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.candySolidCoral, false): (
    [_Solid(0xffFA897B)],
    [
      _Linear(135.0, [0xffFCB8B0, 0xffFCB8B0], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.candySolidTaro, false): (
    [_Solid(0xffCCABD8)],
    [
      _Linear(135.0, [0xffE0CDE8, 0xffE0CDE8], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.candyGradMint, false): (
    [
      _Linear(135.0, [0xff86E3CE, 0xffD0E6A5], [0.0, 1.0]),
    ],
    [
      _Linear(135.0, [0xffB6EEE2, 0xffE3F0C9], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.candyGradLime, false): (
    [
      _Linear(135.0, [0xffFFDD94, 0xffD0E6A5], [0.0, 1.0]),
    ],
    [
      _Linear(135.0, [0xffFFEBBF, 0xffE3F0C9], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.candyGradCream, false): (
    [
      _Linear(135.0, [0xffFA897B, 0xffFFDD94], [0.0, 1.0]),
    ],
    [
      _Linear(135.0, [0xffFCB8B0, 0xffFFEBBF], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.candyGradCoral, false): (
    [
      _Linear(135.0, [0xffCCABD8, 0xffFA897B], [0.0, 1.0]),
    ],
    [
      _Linear(135.0, [0xffE0CDE8, 0xffFCB8B0], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.candyGradTaro, false): (
    [
      _Linear(135.0, [0xffCCABD8, 0xff86E3CE], [0.0, 1.0]),
    ],
    [
      _Linear(135.0, [0xffE0CDE8, 0xffB6EEE2], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.morandiRose, false): (
    [
      _Linear(155.0, [0xffd2afb5, 0xffc39da6], [0.0, 0.85]),
    ],
    [
      _Linear(145.0, [0xfff0dce0, 0xffe6cdd2], [0.0, 0.9]),
    ],
  ),
  (AppearanceTheme.morandiBlue, false): (
    [
      _Linear(155.0, [0xffa8c1d1, 0xff91adbf], [0.0, 0.85]),
    ],
    [
      _Linear(145.0, [0xffdfebf1, 0xffcedfe8], [0.0, 0.9]),
    ],
  ),
  (AppearanceTheme.morandiSage, false): (
    [
      _Linear(155.0, [0xffb5cab0, 0xff9eb79b], [0.0, 0.85]),
    ],
    [
      _Linear(145.0, [0xffe2edde, 0xffd3e3cf], [0.0, 0.9]),
    ],
  ),
  (AppearanceTheme.morandiMauve, false): (
    [
      _Linear(155.0, [0xffc8b6d0, 0xffb9a5c3], [0.0, 0.85]),
    ],
    [
      _Linear(145.0, [0xffece2ef, 0xffe1d5e8], [0.0, 0.9]),
    ],
  ),
  (AppearanceTheme.morandiCream, false): (
    [
      _Linear(155.0, [0xffddc99a, 0xffccb884], [0.0, 0.85]),
    ],
    [
      _Linear(145.0, [0xfff6eccf, 0xffeee0bc], [0.0, 0.9]),
    ],
  ),
  (AppearanceTheme.morandiClay, false): (
    [
      _Linear(155.0, [0xffd9b3a0, 0xffc79e8c], [0.0, 0.85]),
    ],
    [
      _Linear(145.0, [0xfff1ded3, 0xffead2c5], [0.0, 0.9]),
    ],
  ),
  (AppearanceTheme.morandiTeal, false): (
    [
      _Linear(155.0, [0xffa3c8c0, 0xff8cb7ae], [0.0, 0.85]),
    ],
    [
      _Linear(145.0, [0xffdbede9, 0xffcbe3de], [0.0, 0.9]),
    ],
  ),
  (AppearanceTheme.morandiTaupe, false): (
    [
      _Linear(155.0, [0xffcdbbad, 0xffbca99a], [0.0, 0.85]),
    ],
    [
      _Linear(145.0, [0xffeee5dc, 0xffe4d8cc], [0.0, 0.9]),
    ],
  ),
  /* 国风传统色：固定浅色，渐变外壳配同色系浅色内容区。 */
  (AppearanceTheme.orientalTianqing, false): (
    [
      _Linear(135.0, [0xff6FA8A6, 0xffA3C8C6, 0xffD7E9E7], [0.0, 0.48, 1.0]),
    ],
    [
      _Linear(145.0, [0xffE4F0EE, 0xffCCE1DE], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.orientalRouge, false): (
    [
      _Linear(135.0, [0xffB23A48, 0xffD88C96, 0xffF3D6D9], [0.0, 0.48, 1.0]),
    ],
    [
      _Linear(145.0, [0xffF8E7E8, 0xffEDCDD1], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.orientalBamboo, false): (
    [
      _Linear(135.0, [0xff6F8F5B, 0xff9CB886, 0xffDAE7CE], [0.0, 0.48, 1.0]),
    ],
    [
      _Linear(145.0, [0xffE8F0E0, 0xffD3E2C7], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.orientalApricot, false): (
    [
      _Linear(135.0, [0xffE2A23E, 0xffEFC77F, 0xffF9EACA], [0.0, 0.48, 1.0]),
    ],
    [
      _Linear(145.0, [0xffFBF1DE, 0xffF2E1C2], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.orientalIndigo, false): (
    [
      _Linear(135.0, [0xff465A86, 0xff7F92B8, 0xffCAD3E6], [0.0, 0.48, 1.0]),
    ],
    [
      _Linear(145.0, [0xffE0E6F2, 0xffC8D1E6], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.orientalLotus, false): (
    [
      _Linear(135.0, [0xffB98BAA, 0xffD7B3C9, 0xffEFDDE8], [0.0, 0.48, 1.0]),
    ],
    [
      _Linear(145.0, [0xffF6E9F0, 0xffE8D3E0], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.pantonePeach, false): (
    [
      _Linear(135, [0xffEFA17E, 0xffF8C4A8, 0xffFCE4D3], [0.0, 0.48, 1.0]),
    ],
    [
      _Linear(145, [0xffFBE4D7, 0xffF8D3C0], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.pantonePeri, false): (
    [
      _Linear(135, [0xff7986C5, 0xffA4AFE0, 0xffD9DFF5], [0.0, 0.48, 1.0]),
    ],
    [
      _Linear(145, [0xffE0E6F7, 0xffC8D2EF], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.pantoneMocha, false): (
    [
      _Linear(135, [0xffA88271, 0xffC9AA99, 0xffE8D5C5], [0.0, 0.48, 1.0]),
    ],
    [
      _Linear(145, [0xffEFDFD2, 0xffDFC6B7], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.pantoneAqua, false): (
    [
      _Linear(135, [0xff63BAC0, 0xff94D9D9, 0xffD0F1EA], [0.0, 0.48, 1.0]),
    ],
    [
      _Linear(145, [0xffD6F1EE, 0xffB7E4E2], [0.0, 1.0]),
    ],
  ),
  (AppearanceTheme.pantoneRoseSerenity, false): (
    [
      _Solid(0xff92A8D1),
      _Glow(0.85, 0.10, 0.58, 0xffB2C4E3),
      _Glow(0.72, 0.84, 0.52, 0x99E3C3D5),
      _Glow(0.18, 0.30, 0.58, 0xe0EEC9D4),
    ],
    [
      _Solid(0xff9BAFD5),
      _Glow(0.85, 0.08, 0.60, 0xffB8C9E5),
      _Glow(0.70, 0.85, 0.51, 0x8fE3C3D5),
      _Glow(0.16, 0.30, 0.55, 0xd4EEC9D4),
    ],
  ),
};
