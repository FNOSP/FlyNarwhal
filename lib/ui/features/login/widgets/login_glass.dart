import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Rendering quality for the login screen's liquid glass surfaces.
///
/// `LiquidGlassWidgets.initialize()` in `GlassWarmUpMode.auto` deliberately
/// skips preloading the multi-pass premium shaders on Windows. Mounting the
/// login screen after logout (when no login page was shown at launch) then
/// lazily loads and compiles `liquid_glass_geometry_blended.frag` /
/// `liquid_glass_render.frag` plus their GPU pipelines, leaving only the
/// `LoginGlassRim` outline on screen while the pipelines build. Standard is a
/// single-pass shader already warmed at boot on Windows; other platforms keep
/// premium.
GlassQuality loginGlassQuality({bool? isWindows}) {
  final windows = isWindows ?? (!kIsWeb && Platform.isWindows);
  return windows ? GlassQuality.standard : GlassQuality.premium;
}

/// Fixed dark liquid glass optics shared by the login screen's glass surfaces.
///
/// The login backdrop is a dark wallpaper, so the login UI must look the same
/// in the app's light and dark themes. These presets force the thick-glass
/// look (clear body, lens refraction, chromatic dispersion, Fresnel/rim
/// highlights) instead of inheriting the theme-dependent defaults.

/// Main login card: a flat center with refraction concentrated at the bevel.
const LiquidGlassSettings loginCardGlassSettings = LiquidGlassSettings(
  glassColor: Color(0x5509121F),
  bodyMode: GlassBodyMode.clear,
  thickness: 36,
  blur: 2.4,
  refractiveIndex: 1.45,
  lensModel: GlassLensModel.spherical,
  saturation: 1.08,
  chromaticAberration: 0.012,
  lightIntensity: 0,
  ambientStrength: 0,
  ambientRim: 0,
  fresnelStrength: 0.12,
  glowIntensity: 0.75,
  rimLight: 0,
  rimShade: 0.16,
  rimShadeEnds: 0.2,
  edgeAbsorption: 0.1,
  whitenStrength: 0.01,
  backerColor: Color(0x26000000),
);

/// History sidebar: a thinner bevel and softer backdrop behind dense text.
const LiquidGlassSettings loginSidebarGlassSettings = LiquidGlassSettings(
  glassColor: Color(0x0CFFFFFF),
  bodyMode: GlassBodyMode.clear,
  thickness: 24,
  blur: 3.2,
  refractiveIndex: 1.42,
  lensModel: GlassLensModel.spherical,
  saturation: 1.08,
  chromaticAberration: 0.01,
  lightIntensity: 0,
  ambientStrength: 0,
  ambientRim: 0,
  fresnelStrength: 0.08,
  glowIntensity: 0.75,
  rimLight: 0,
  rimShade: 0.12,
  rimShadeEnds: 0.16,
  edgeAbsorption: 0.08,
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

/// A directional reflection along the edge of a login glass surface.
class LoginGlassRim extends StatelessWidget {
  /// Creates a sidebar highlight. A zero radius exposes only the right edge.
  const LoginGlassRim({
    super.key,
    required this.radius,
    this.strokeWidth = 0.75,
  }) : _isCard = false;

  /// Creates a finer highlight with a soft inner reflection for the card.
  const LoginGlassRim.card({super.key, required this.radius})
    : strokeWidth = 0.85,
      _isCard = true;

  /// Outer corner radius of the glass surface.
  final double radius;

  /// Width of the specular edge in logical pixels.
  final double strokeWidth;
  final bool _isCard;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        painter: _LoginGlassRimPainter(radius, strokeWidth, _isCard),
      ),
    );
  }
}

class _LoginGlassRimPainter extends CustomPainter {
  const _LoginGlassRimPainter(this.radius, this.strokeWidth, this.isCard);

  final double radius;
  final double strokeWidth;
  final bool isCard;

  static const _cardColors = <Color>[
    Color(0xA8FFFFFF),
    Color(0x82FFFFFF),
    Color(0x48DFF3FF),
    Color(0x20C8EBFF),
    Color(0x08B8E4FF),
    Color(0x04B8E4FF),
    Color(0x18DFF3FF),
    Color(0x55FFFFFF),
  ];

  static const _sidebarColors = <Color>[
    Color(0x70FFFFFF),
    Color(0x56FFFFFF),
    Color(0x36DFF3FF),
    Color(0x1CC8EBFF),
    Color(0x0CB8E4FF),
    Color(0x08B8E4FF),
    Color(0x16DFF3FF),
    Color(0x38FFFFFF),
  ];

  static const _stops = <double>[0.0, 0.08, 0.20, 0.34, 0.48, 0.64, 0.82, 1.0];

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
    final docked = !isCard && radius == 0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = ui.Gradient.linear(
        Offset.zero,
        docked ? rect.bottomLeft : end,
        isCard ? _cardColors : _sidebarColors,
        _stops,
      );
    final reflection = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = isCard ? 2.5 : 1.5
      ..shader = paint.shader
      ..color = isCard ? const Color(0x28FFFFFF) : const Color(0x20FFFFFF)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, isCard ? 1.6 : 1.0);
    if (docked) {
      final edge = rect.right - strokeWidth / 2;
      canvas.drawLine(Offset(edge - 1, 0), Offset(edge - 1, h), reflection);
      canvas.drawLine(Offset(edge, 0), Offset(edge, h), paint);
      return;
    }
    canvas.drawRSuperellipse(shape.deflate(isCard ? 1.5 : 1), reflection);
    canvas.drawRSuperellipse(shape, paint);
  }

  @override
  bool shouldRepaint(_LoginGlassRimPainter oldDelegate) =>
      isCard != oldDelegate.isCard ||
      radius != oldDelegate.radius ||
      strokeWidth != oldDelegate.strokeWidth;
}
