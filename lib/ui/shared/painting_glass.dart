import 'package:fluent_ui/fluent_ui.dart';

import '../../core/config/appearance_theme.dart';

/// Optical properties shared by a painting's notifications and modal surfaces.
enum PaintingGlass {
  /// Warm reflections over the Rhône.
  rhone(Color(0x29000000), Color(0xffffffff), Color(0xffffda78), 9),

  /// Violet shadows and cool highlights from the periwinkle fibres.
  veryPeri(Color(0x55221c50), Color(0xffdddfff), Color(0xffccc4ff), 11),

  /// A denser blue-green tint keeps text legible over the pale clouds.
  waterLilies(Color(0x80203540), Color(0xffd3f4f0), Color(0xfff9c5d1), 14),

  /// Indigo glass softens the brush strokes around the yellow stars.
  starryNight(Color(0x59102350), Color(0xffadceff), Color(0xffffda78), 12);

  const PaintingGlass(this.dialogTint, this.highlight, this.accent, this.blur);

  /// Translucent backing for dark dialogs.
  final Color dialogTint;

  /// Cards and notifications retain the same opacity without the hue.
  Color get tint => Colors.black.withValues(alpha: dialogTint.a);

  /// Reflected light at the top edge.
  final Color highlight;

  /// Primary action colour and lower reflection.
  final Color accent;

  /// Backdrop diffusion for the painting's level of detail.
  final double blur;

  /// Other themes retain their original surfaces.
  static PaintingGlass? forTheme(AppearanceTheme theme) => switch (theme) {
    AppearanceTheme.rhone => rhone,
    AppearanceTheme.veryPeri => veryPeri,
    AppearanceTheme.waterLilies => waterLilies,
    AppearanceTheme.starryNight => starryNight,
    _ => null,
  };
}
