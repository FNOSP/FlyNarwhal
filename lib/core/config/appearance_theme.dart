import 'package:flutter/foundation.dart';

bool get supportsFrostedGlass =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

enum AppearanceTheme {
  carbon,
  frostedGlass,
  morandiRose,
  morandiBlue,
  morandiSage,
  morandiMauve,
  morandiCream,
  morandiClay,
  morandiTeal,
  morandiTaupe,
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
  bool get supportsMode => this == carbon || this == frostedGlass || isMorandi;
  bool get isFixedLight => isCandy || isPosterInspired;

  static Iterable<AppearanceTheme> available({required bool macOS}) =>
      values.where((theme) => macOS || theme != frostedGlass);

  static AppearanceTheme resolve(
    String? value, {
    required bool macOS,
    required bool legacyGlass,
  }) {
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
