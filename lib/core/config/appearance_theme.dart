import 'package:flutter/foundation.dart';

bool get supportsFrostedGlass =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

enum AppearanceTheme {
  carbon,
  frostedGlass,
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

  bool get supportsMode => this == carbon || this == frostedGlass;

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
