import 'package:fluent_ui/fluent_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/config/appearance_theme.dart';
import 'painting_glass.dart';
import 'g2_corner.dart';

/// Shares the active painting's surface treatment across navigator overlays.
class OverlayGlass extends InheritedWidget {
  /// Keeps the scope mounted when the appearance changes.
  const OverlayGlass({
    super.key,
    required this.palette,
    this.tint = LiquidGlassTint.standard,
    required super.child,
  });

  /// Null keeps the original Fluent surfaces.
  final PaintingGlass? palette;

  /// Global tint strength shared by the painting themes' liquid glass.
  final double tint;

  /// Resolves the active painting without subscribing to unrelated settings.
  static PaintingGlass? paletteOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OverlayGlass>()?.palette;

  /// Resolves the global glass tint without subscribing to the palette.
  static double tintOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OverlayGlass>()?.tint ??
      LiquidGlassTint.standard;

  /// Whether dialogs and notifications use liquid glass.
  static bool of(BuildContext context) => paletteOf(context) != null;

  @override
  bool updateShouldNotify(OverlayGlass oldWidget) =>
      palette != oldWidget.palette || tint != oldWidget.tint;
}

/// Resolves the accent colour used by action controls: the active painting's
/// accent when liquid glass is enabled, otherwise [fallback].
Color overlayAccentColor(BuildContext context, {required Color fallback}) =>
    OverlayGlass.paletteOf(context)?.accent ?? fallback;

/// Black or white content colour with sufficient contrast on [background].
Color foregroundOnAccent(Color background) =>
    background.computeLuminance() > .5 ? Colors.black : Colors.white;

/// A settings surface with the same reflections as the active painting overlays.
class PaintingCardGlass extends StatelessWidget {
  /// Keeps the Fluent card's one-pixel stroke inset inside the glass.
  const PaintingCardGlass({
    super.key,
    required this.palette,
    this.tint,
    required this.child,
  });

  /// Tint and reflections shared by the card and its flyout.
  final PaintingGlass palette;

  /// Overrides the backing color without changing the reflections.
  final Color? tint;

  /// Content inside the card padding.
  final Widget child;

  @override
  Widget build(BuildContext context) => _OverlaySurface(
    palette: palette,
    tint: tint,
    blur: 4,
    dark: true,
    radius: 8,
    child: Padding(padding: const EdgeInsets.all(1), child: child),
  );
}

/// A bounded glass surface for modal content, not its full-screen barrier.
class DialogGlass extends StatelessWidget {
  /// Uses [dark] for media panels whose foreground is always white.
  const DialogGlass({super.key, required this.child, this.dark = false});

  /// The dialog body and actions.
  final Widget child;

  /// Whether to force a dark tint irrespective of app brightness.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return _OverlaySurface(
      dark: dark,
      dialog: true,
      radius: 24,
      child: Listener(behavior: HitTestBehavior.opaque, child: child),
    );
  }
}

/// A floating glass panel for popovers, dropdowns and menus over the painting.
///
/// Falls back to the caller's Fluent surface when no painting theme is active.
class PopoverGlass extends StatelessWidget {
  /// Creates a glass panel using the active painting palette.
  const PopoverGlass({super.key, this.radius = 12, required this.child});

  /// Corner radius of the panel.
  final double radius;

  /// The panel content, clipped to the rounded corners.
  final Widget child;

  @override
  Widget build(BuildContext context) => _OverlaySurface(
    dialog: true,
    dark: FluentTheme.of(context).brightness == Brightness.dark,
    radius: radius,
    child: G2ClipRRect(borderRadius: BorderRadius.circular(radius), child: child),
  );
}

/// A circular glass action surface using the active painting's reflections.
class CircleGlassSurface extends StatelessWidget {
  /// Creates a circular glass surface.
  const CircleGlassSurface({
    super.key,
    this.diameter = 56,
    this.hovered = false,
    this.pressed = false,
    required this.child,
  });

  /// Width and height of the circle.
  final double diameter;

  /// Brightens the reflections while the pointer is over the surface.
  final bool hovered;

  /// Intensifies the glass lighting while the button is held down.
  final bool pressed;

  /// The centred icon.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = OverlayGlass.paletteOf(context) ?? PaintingGlass.rhone;
    final tint = OverlayGlass.tintOf(context);
    final reflection = LiquidGlassTint.reflectionScale(tint);
    final isDark = FluentTheme.of(context).brightness == Brightness.dark;
    return SizedBox.square(
      dimension: diameter,
      child: GlassGlow(
        clipper: ShapeBorderClipper(shape: const LiquidOval()),
        glowColor: palette.highlight.withValues(alpha: .3),
        glowRadius: 1.4,
        glowBlurRadius: 16,
        glowOnTapOnly: true,
        child: GlassContainer(
          useOwnLayer: true,
          quality: GlassQuality.premium,
          shape: const LiquidOval(),
          padding: EdgeInsets.zero,
          settings: LiquidGlassSettings(
            glassColor: LiquidGlassTint.apply(
              isDark
                  ? palette.dialogTint.withValues(
                      alpha: palette.dialogTint.a * (pressed ? .4 : .28),
                    )
                  : Colors.white.withValues(alpha: pressed ? .24 : .16),
              tint: tint,
            ),
            bodyMode: GlassBodyMode.clear,
            // Mirrors the lifted slider thumb: a clear paraxial lens with a
            // directional rim light and shade so the disc reads as a thick
            // lens rather than a flat translucent fill.
            thickness: 36,
            blur: 1.2,
            refractiveIndex: 1.32,
            lensModel: GlassLensModel.paraxial,
            saturation: 1.15,
            chromaticAberration: .02,
            lightIntensity: pressed ? .78 : (hovered ? .62 : .48),
            ambientStrength: pressed ? .2 : .1,
            fresnelStrength: pressed ? .85 : .68,
            rimLight: 1.0,
            rimShade: pressed ? .18 : (hovered ? .28 : .38),
            rimShadeEnds: pressed ? .4 : .5,
            whitenStrength: pressed ? .1 : .03,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  palette.highlight.withValues(
                    alpha:
                        (pressed
                            ? .46
                            : hovered
                            ? .3
                            : .2) *
                        reflection,
                  ),
                  Colors.white.withValues(alpha: pressed ? .05 : .015),
                  palette.accent.withValues(
                    alpha: (pressed ? .1 : .05) * reflection,
                  ),
                ],
              ),
            ),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

/// Glass optics shared by painting-themed popovers and expanded panels.
LiquidGlassSettings paintingPanelSettings(BuildContext context) {
  final palette = OverlayGlass.paletteOf(context) ?? PaintingGlass.rhone;
  final tint = OverlayGlass.tintOf(context);
  final isDark = FluentTheme.of(context).brightness == Brightness.dark;
  return LiquidGlassSettings(
    glassColor: LiquidGlassTint.apply(
      isDark ? palette.dialogTint : Colors.white.withValues(alpha: .42),
      tint: tint,
    ),
    thickness: 28,
    blur: palette.blur,
    refractiveIndex: 1.24,
    lensModel: GlassLensModel.paraxial,
    saturation: 1.15,
    chromaticAberration: .015,
    lightIntensity: .42,
    ambientStrength: .1,
    fresnelStrength: .55,
    rimLight: 1.0,
    rimShade: .28,
    rimShadeEnds: .45,
    whitenStrength: .05,
  );
}

/// A liquid-glass capsule backing the painting themes' toolbar controls.
///
/// Mirrors [CircleGlassSurface]'s clear paraxial lens, rim lighting and
/// touch-following glow so filter, sort and layout pills match the detail
/// page's circular action buttons.
class PaintingGlassCapsule extends StatefulWidget {
  /// Creates a capsule around [child].
  const PaintingGlassCapsule({
    super.key,
    required this.child,
    this.active = false,
    this.height = 36,
  });

  /// The pill content; it keeps its own internal padding.
  final Widget child;

  /// Brightens the glass while hovered or while its menu is open.
  final bool active;

  /// Height of the capsule.
  final double height;

  @override
  State<PaintingGlassCapsule> createState() => _PaintingGlassCapsuleState();
}

class _PaintingGlassCapsuleState extends State<PaintingGlassCapsule> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final palette = OverlayGlass.paletteOf(context) ?? PaintingGlass.rhone;
    final tint = OverlayGlass.tintOf(context);
    final reflection = LiquidGlassTint.reflectionScale(tint);
    final isDark = FluentTheme.of(context).brightness == Brightness.dark;
    final lit = widget.active || _pressed;
    final radius = widget.height / 2;
    final shape = LiquidRoundedSuperellipse(borderRadius: radius);
    return GlassGlow(
      clipper: ShapeBorderClipper(shape: shape),
      glowColor: palette.highlight.withValues(alpha: .28),
      glowRadius: 1.2,
      glowBlurRadius: 16,
      glowOnTapOnly: true,
      child: AnimatedScale(
        scale: _pressed ? 1.04 : 1.0,
        duration: Duration(milliseconds: _pressed ? 110 : 280),
        curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
        child: Listener(
          onPointerDown: (_) => _setPressed(true),
          onPointerUp: (_) => _setPressed(false),
          onPointerCancel: (_) => _setPressed(false),
          child: GlassContainer(
            useOwnLayer: true,
            quality: GlassQuality.premium,
            shape: shape,
            height: widget.height,
            padding: EdgeInsets.zero,
            settings: LiquidGlassSettings(
              glassColor: LiquidGlassTint.apply(
                isDark
                    ? palette.dialogTint.withValues(
                        alpha: palette.dialogTint.a *
                            (_pressed ? .4 : lit ? .33 : .28),
                      )
                    : Colors.white.withValues(
                        alpha: _pressed ? .24 : lit ? .2 : .16,
                      ),
                tint: tint,
              ),
              bodyMode: GlassBodyMode.clear,
              thickness: 32,
              blur: 1.2,
              refractiveIndex: 1.3,
              lensModel: GlassLensModel.paraxial,
              saturation: 1.15,
              chromaticAberration: .015,
              lightIntensity: _pressed ? .78 : lit ? .62 : .48,
              ambientStrength: _pressed ? .2 : .1,
              fresnelStrength: _pressed ? .85 : .68,
              rimLight: 1.0,
              rimShade: _pressed ? .18 : lit ? .28 : .38,
              rimShadeEnds: _pressed ? .4 : .5,
              whitenStrength: _pressed ? .1 : .03,
            ),
            child: DecoratedBox(
              decoration: g2Decoration(
                borderRadius: BorderRadius.circular(radius),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    palette.highlight.withValues(
                      alpha:
                          (_pressed
                                  ? .46
                                  : widget.active
                                  ? .3
                                  : .2) *
                              reflection,
                    ),
                    Colors.white.withValues(alpha: _pressed ? .05 : .015),
                    palette.accent.withValues(
                      alpha: (_pressed ? .1 : .05) * reflection,
                    ),
                  ],
                ),
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A morphing liquid glass menu anchored at its trigger's top-left corner.
///
/// Tapping the trigger morphs the button shape into a dropdown panel that
/// expands down and to the right, matching the active painting's glass.
class PaintingGlassMenu extends StatelessWidget {
  /// Creates a menu whose trigger is built by [triggerBuilder].
  const PaintingGlassMenu({
    super.key,
    required this.triggerBuilder,
    required this.items,
    this.width = 220,
  });

  /// Builds the trigger button; [toggle] opens or closes the menu.
  final Widget Function(BuildContext context, VoidCallback toggle)
      triggerBuilder;

  /// The menu entries, dividers and labels.
  final List<Widget> items;

  /// Width of the expanded menu panel.
  final double width;

  @override
  Widget build(BuildContext context) {
    return PaintingGlassTheme(
      child: GlassMenu(
        triggerBuilder: triggerBuilder,
        menuAlignment: GlassMenuAlignment.topLeft,
        menuWidth: width,
        quality: GlassQuality.premium,
        settings: paintingPanelSettings(context),
        items: items,
      ),
    );
  }
}

/// Keeps Liquid Glass controls and menus in sync with the app's Fluent theme.
class PaintingGlassTheme extends StatelessWidget {
  /// Applies the painting glass theme to [child].
  const PaintingGlassTheme({super.key, required this.child});

  /// The glass control or menu to theme.
  final Widget child;

  static GlassThemeVariant _tintVariant(
    GlassThemeVariant variant,
    bool dark,
    double tint,
  ) {
    final calibrated =
        variant.settings ??
        (dark ? GlassThemeSettings.ios26Dark : GlassThemeSettings.ios26Light);
    final base = calibrated.glassColor;
    if (base == null) return variant;
    return variant.copyWith(
      settings: calibrated.copyWith(
        glassColor: LiquidGlassTint.apply(base, tint: tint),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final brightness = FluentTheme.of(context).brightness;
    var data = GlassThemeData.ios26(brightness: brightness);
    final palette = OverlayGlass.paletteOf(context);
    if (palette != null) {
      final tint = OverlayGlass.tintOf(context);
      data = data.copyWith(
        light: _tintVariant(data.light, false, tint),
        dark: _tintVariant(data.dark, true, tint),
      );
    }
    return GlassTheme(data: data, child: child);
  }
}

/// The label style for `GlassMenuItem`s in painting glass menus.
///
/// The package resolves its default menu text from the ambient Cupertino
/// theme, which is always black in this Fluent app. Passing this style keeps
/// menu labels in step with the active Fluent theme's foreground color.
TextStyle paintingGlassMenuItemTitleStyle(BuildContext context) {
  final theme = FluentTheme.of(context);
  return TextStyle(
    color:
        theme.typography.body?.color ??
        (theme.brightness == Brightness.dark ? Colors.white : Colors.black),
    fontSize: 17,
    fontWeight: FontWeight.w400,
  );
}

/// A compact notification using the active painting’s blur.
class ToastGlass extends StatelessWidget {
  /// Wraps a notification icon and message.
  const ToastGlass({super.key, required this.child});

  /// The notification content.
  final Widget child;

  @override
  Widget build(BuildContext context) => _OverlaySurface(
    dark: false,
    radius: 20,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 18, 10),
      child: child,
    ),
  );
}

class _OverlaySurface extends StatelessWidget {
  const _OverlaySurface({
    this.palette,
    this.tint,
    this.blur,
    this.dialog = false,
    required this.dark,
    required this.radius,
    required this.child,
  });

  final bool dark;
  final PaintingGlass? palette;
  final Color? tint;
  final double? blur;
  final bool dialog;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette =
        this.palette ?? OverlayGlass.paletteOf(context) ?? PaintingGlass.rhone;
    final glassTint = OverlayGlass.tintOf(context);
    final reflectionStrength = LiquidGlassTint.reflectionScale(glassTint);
    final isDark =
        dark || FluentTheme.of(context).brightness == Brightness.dark;
    final backing = tint ?? (dialog ? palette.dialogTint : palette.tint);
    final highlight = dialog ? palette.highlight : Colors.white;
    final reflection = dialog || palette == PaintingGlass.rhone
        ? palette.accent
        : Colors.white;
    return GlassContainer(
      useOwnLayer: true,
      quality: GlassQuality.standard,
      shape: LiquidRoundedSuperellipse(borderRadius: radius),
      padding: EdgeInsets.zero,
      settings: LiquidGlassSettings(
        glassColor: LiquidGlassTint.apply(
          isDark ? backing : Colors.white.withValues(alpha: .42),
          tint: glassTint,
        ),
        thickness: 18,
        blur: blur ?? palette.blur,
        refractiveIndex: 1.35,
        lightIntensity: .28,
        ambientRim: .08,
        fresnelStrength: .32,
        whitenStrength: .06,
      ),
      child: DecoratedBox(
        decoration: g2Decoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              highlight.withValues(alpha: .12 * reflectionStrength),
              Colors.white.withValues(alpha: .025),
              reflection.withValues(alpha: .065 * reflectionStrength),
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Preserves Fluent's dialog layout and uses a single glass layer for all slots.
class _ThemedContentDialog extends StatelessWidget {
  /// Wraps a Fluent [dialog] without changing its non-glass appearance.
  const _ThemedContentDialog({required this.dialog, this.dark = false});

  /// The original dialog, including its sizing and typography.
  final ContentDialog dialog;

  /// Whether this dialog has a fixed light foreground.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    if (!OverlayGlass.of(context)) return dialog;
    final style = ContentDialogTheme.of(context).merge(dialog.style);
    final actions = dialog.actions;
    return Center(
      child: ConstrainedBox(
        constraints: dialog.constraints,
        child: DialogGlass(
          dark: dark,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: Padding(
                  padding: style.padding ?? EdgeInsets.zero,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (dialog.title case final title?)
                        Padding(
                          padding: style.titlePadding ?? EdgeInsets.zero,
                          child: DefaultTextStyle.merge(
                            style: style.titleStyle,
                            child: title,
                          ),
                        ),
                      if (dialog.content case final content?)
                        Flexible(
                          child: Padding(
                            padding: style.bodyPadding ?? EdgeInsets.zero,
                            child: DefaultTextStyle.merge(
                              style: style.bodyStyle,
                              child: content,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (actions != null && actions.isNotEmpty)
                Padding(
                  padding: style.actionsPadding ?? EdgeInsets.zero,
                  child: ButtonTheme.merge(
                    data: style.actionThemeData ?? const ButtonThemeData(),
                    child: actions.length == 1
                        ? Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: actions.single,
                          )
                        : Row(
                            children: [
                              for (final (index, action)
                                  in actions.indexed) ...[
                                if (index > 0)
                                  SizedBox(width: style.actionsSpacing ?? 3),
                                Expanded(child: action),
                              ],
                            ],
                          ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Adapts Fluent content dialogs to the active overlay theme.
extension OverlayDialogStyle on ContentDialog {
  /// Set [dark] for panels that always use white text.
  Widget withOverlayGlass({bool dark = false}) =>
      _ThemedContentDialog(dialog: this, dark: dark);
}
