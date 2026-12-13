import 'package:flutter/foundation.dart';

bool get supportsFrostedGlass =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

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
