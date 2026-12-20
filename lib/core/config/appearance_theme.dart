import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

bool get supportsFrostedGlass =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

/// Tint strength shared by the four painting themes' liquid glass.
///
/// The palettes in `PaintingGlass` are calibrated for [standard]; lower
/// values drain color and opacity toward clear glass while higher values
/// deepen the glass body toward the dark gray of macOS tinted liquid glass.
abstract final class LiquidGlassTint {
  /// Nearly colourless, airy glass.
  static const double clear = 0;

  /// The palettes' original calibrated glass.
  static const double standard = .5;

  /// Glass body deepened toward dark gray.
  static const double tinted = 1;

  /// Neutral dark gray blended into the glass above [standard].
  static const Color _tintedGray = Color(0xff3a3a3c);

  /// Sanitises stored and user-provided values.
  static double clamp(double value) =>
      value.isFinite ? value.clamp(clear, tinted) : standard;

  /// Resolves a glass body colour [base] calibrated for [standard] at [tint].
  static Color apply(Color base, {required double tint}) {
    final strength = clamp(tint);
    if (strength == standard) return base;
    if (strength < standard) {
      final neutral =
          (base.computeLuminance() > .5
                  ? const Color(0xffffffff)
                  : const Color(0xff000000))
              .withValues(alpha: base.a * .5);
      return Color.lerp(neutral, base, strength / standard)!;
    }
    final progress = (strength - standard) / (tinted - standard);
    final blended = Color.alphaBlend(
      _tintedGray.withValues(alpha: .55 * progress),
      base,
    );
    // Neutralise the palette's remaining hue so tinted glass stays deep gray.
    final gray = blended.r * .299 + blended.g * .587 + blended.b * .114;
    return Color.lerp(
      blended,
      blended.withValues(red: gray, green: gray, blue: gray),
      progress,
    )!;
  }

  /// Attenuates gradient reflections for clear glass; tinted glass keeps the
  /// calibrated reflections instead of amplifying the painting accent.
  static double reflectionScale(double tint) {
    final strength = clamp(tint);
    if (strength <= standard) return .45 + .55 * strength / standard;
    return 1;
  }
}

enum AppearanceTheme {
  custom,
  carbon,
  frostedGlass,
  veryPeri,
  rhone,
  waterLilies,
  almondBlossom,
  starryNight,
  impressionSunrise,
  morandiRose,
  morandiBlue,
  morandiSage,
  morandiMauve,
  morandiCream,
  morandiClay,
  morandiTeal,
  morandiTaupe,
  orientalTianqing,
  orientalRouge,
  orientalBamboo,
  orientalApricot,
  orientalIndigo,
  orientalLotus,
  pantoneRoseSerenity,
  pantonePeach,
  pantonePeri,
  pantoneMocha,
  pantoneAqua,
  candySolidMint,
  candySolidLime,
  candySolidCream,
  candySolidCoral,
  candySolidTaro,
  candyGradMint,
  candyGradLime,
  candyGradCream,
  candyGradCoral,
  candyGradTaro,
  amber,
  ice,
  jade,
  velvet,
  prism,
  film,
  emulsion,
  grit,
  relief,
  foil,
  aurora,
  amethyst,
  damask;

  bool get isMorandi => name.startsWith('morandi');
  bool get isCandy => name.startsWith('candy');
  bool get isPosterInspired => name.startsWith('pantone');
  bool get isOriental => name.startsWith('oriental');
  bool get supportsMode =>
      this == carbon || this == frostedGlass || isMorandi || this == custom;
  bool get isFixedLight =>
      this == almondBlossom ||
      this == impressionSunrise ||
      isCandy ||
      isPosterInspired ||
      isOriental;

  static Iterable<AppearanceTheme> available({required bool macOS}) => values
      .where((theme) => theme != custom && (macOS || theme != frostedGlass));

  static AppearanceTheme resolve(
    String? value, {
    required bool macOS,
    required bool legacyGlass,
  }) {
    if (value == custom.name) return custom;
    if (value == null && macOS && legacyGlass) return frostedGlass;
    return available(macOS: macOS)
        .firstWhere((theme) => theme.name == value, orElse: () => carbon);
  }
}

enum AppearanceMode {
  light,
  dark,
  system;

  bool isDark(Brightness platform) =>
      this == dark || (this == system && platform == Brightness.dark);

  static AppearanceMode fromStored(String? value, AppearanceMode fallback) =>
      values.firstWhere((mode) => mode.name == value, orElse: () => fallback);
}
