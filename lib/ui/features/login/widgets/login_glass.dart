import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Fixed dark liquid glass optics shared by the login screen's glass surfaces.
///
/// The login backdrop is a dark wallpaper, so the login UI must look the same
/// in the app's light and dark themes. These presets force the thick-glass
/// look (clear body, lens refraction, chromatic dispersion, Fresnel/rim
/// highlights) instead of inheriting the theme-dependent defaults.

/// Main login card: a thick, clear slab with a pronounced refractive bevel.
const LiquidGlassSettings loginCardGlassSettings = LiquidGlassSettings(
  glassColor: Color(0x5509121F),
  bodyMode: GlassBodyMode.clear,
  thickness: 150,
  blur: 0.6,
  refractiveIndex: 1.45,
  lensModel: GlassLensModel.paraxial,
  saturation: 1.2,
  chromaticAberration: 0.045,
  lightIntensity: 0,
  ambientStrength: 0,
  ambientRim: 0,
  fresnelStrength: 0,
  glowIntensity: 0.75,
  rimLight: 0,
  rimShade: 0.42,
  rimShadeEnds: 0.48,
  edgeAbsorption: 0.28,
  whitenStrength: 0.01,
  backerColor: Color(0x26000000),
);

/// History sidebar: a floating macOS-style glass sheet with a clear, thick
/// refracting bevel and minimal tint so the wallpaper reads through it.
const LiquidGlassSettings loginSidebarGlassSettings = LiquidGlassSettings(
  glassColor: Color(0x0CFFFFFF),
  bodyMode: GlassBodyMode.clear,
  thickness: 128,
  blur: 0,
  refractiveIndex: 1.42,
  lensModel: GlassLensModel.paraxial,
  saturation: 1.35,
  chromaticAberration: 0.05,
  lightIntensity: 0,
  ambientStrength: 0,
  ambientRim: 0,
  fresnelStrength: 0,
  glowIntensity: 0.75,
  rimLight: 0,
  rimShade: 0.2,
  rimShadeEnds: 0.5,
  edgeAbsorption: 0.12,
  whitenStrength: 0,
);

/// Login text fields: a thinner lens so the warp stays subtle behind text.
const LiquidGlassSettings loginFieldGlassSettings = LiquidGlassSettings(
  glassColor: Color(0x1FFFFFFF),
  bodyMode: GlassBodyMode.clear,
  thickness: 20,
  blur: 1.2,
  refractiveIndex: 1.22,
  lensModel: GlassLensModel.paraxial,
  saturation: 1.1,
  chromaticAberration: 0.012,
  lightIntensity: 0.45,
  ambientStrength: 0.06,
  ambientRim: 0.1,
  fresnelStrength: 0.55,
  rimLight: 1.0,
  rimShade: 0.3,
  rimShadeEnds: 0.45,
  whitenStrength: 0.03,
);

/// Login switches: matches the settings page's lifted liquid-lens preset.
final LiquidGlassSettings loginSwitchGlassSettings = LiquidGlassSettings
    .ios26Indicator
    .copyWith(
      refractiveIndex: 1.45,
      lightIntensity: 1.65,
      lightAngle: -0.7854,
      fresnelStrength: 0.85,
      ambientRim: 0.13,
      rimShade: 0.75,
      rimShadeEnds: 0.5,
      rimLight: 1.0,
    );

/// Primary login button: an accent-tinted glass lens.
const LiquidGlassSettings loginButtonGlassSettings = LiquidGlassSettings(
  glassColor: Color(0xA63A7BFF),
  bodyMode: GlassBodyMode.clear,
  thickness: 36,
  blur: 2,
  refractiveIndex: 1.35,
  lensModel: GlassLensModel.paraxial,
  saturation: 1.15,
  chromaticAberration: 0.015,
  lightIntensity: 0.55,
  ambientStrength: 0.12,
  ambientRim: 0.16,
  fresnelStrength: 0.78,
  rimLight: 1.0,
  rimShade: 0.28,
  rimShadeEnds: 0.45,
  edgeAbsorption: 0.18,
  whitenStrength: 0.04,
);

/// Pins every glass surface under the login screen to the dark optics so the
/// UI stays identical regardless of the app or system appearance.
class LoginGlassTheme extends StatelessWidget {
  const LoginGlassTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlassTheme(
      data: GlassThemeData.ios26(brightness: Brightness.dark),
      child: child,
    );
  }
}

/// A crisp specular rim traced along a glass surface's edge.
///
/// Light comes from the top-left: the highlight is strongest at the top-left
/// corner, fades along the top and left edges into a faint cool reflection,
/// and drops to nothing at the bottom-right corner.
class LoginGlassRim extends StatelessWidget {
  const LoginGlassRim({
    super.key,
    required this.radius,
    this.strokeWidth = 1.1,
  });

  final double radius;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(painter: _LoginGlassRimPainter(radius, strokeWidth)),
    );
  }
}

class _LoginGlassRimPainter extends CustomPainter {
  const _LoginGlassRimPainter(this.radius, this.strokeWidth);

  final double radius;
  final double strokeWidth;

  static const _colors = <Color>[
    Color(0xF2FFFFFF),
    Color(0xC8FFFFFF),
    Color(0x78DFF3FF),
    Color(0x30C8EBFF),
    Color(0x12B8E4FF),
    Color(0x06A9DBFF),
    Color(0x00A2D8FF),
    Color(0x00000000),
  ];

  static const _stops = <double>[
    0.0,
    0.08,
    0.20,
    0.34,
    0.48,
    0.64,
    0.82,
    1.0,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RSuperellipse.fromRectAndRadius(
      rect.deflate(strokeWidth / 2),
      Radius.circular(radius),
    );
    // Project each point onto the normalized top-left → bottom-right diagonal
    // so the falloff reads the same on any panel aspect ratio: 0 at the
    // top-left corner, 0.5 at the top-right and bottom-left corners, 1 at the
    // bottom-right corner.
    final w = size.width;
    final h = size.height;
    final lengthSquared = w * w + h * h;
    final end = Offset(
      2 * h * h * w / lengthSquared,
      2 * w * w * h / lengthSquared,
    );
    canvas.drawRSuperellipse(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..shader = ui.Gradient.linear(Offset.zero, end, _colors, _stops),
    );
  }

  @override
  bool shouldRepaint(_LoginGlassRimPainter oldDelegate) =>
      radius != oldDelegate.radius || strokeWidth != oldDelegate.strokeWidth;
}
