import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../../core/config/appearance_theme.dart';
import '../../../shared/overlay_glass.dart';
import '../../../shared/painting_glass.dart';
import 'card_expander_item.dart';
import '../../../shared/g2_corner.dart';

// Windows keeps the lighter standard glass tier on the settings page;
// every other platform keeps the premium tier unchanged.
bool get _isWindows =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

/// Keeps Liquid Glass controls in sync with the app's Fluent appearance.
class SettingsGlassTheme extends StatelessWidget {
  /// Applies the settings glass theme to [child].
  const SettingsGlassTheme({super.key, required this.child});

  /// The glass control to theme.
  final Widget child;

  @override
  Widget build(BuildContext context) => PaintingGlassTheme(child: child);
}

/// The settings Liquid Glass slider shared by blur, opacity and glass tint.
///
/// Keeps the track visible through the pressed thumb, with a clear lens and
/// directional rim lighting rather than a frosted or uniformly tinted fill.
class SettingsGlassSlider extends StatelessWidget {
  /// Creates a themed slider bound to [value].
  const SettingsGlassSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 100,
    this.semanticLabel,
    this.semanticFormatterCallback,
  });

  /// Resting thumb radius; dragging scales the same base thumb up 1.55×.
  static const double thumbRadius = 11;

  /// Height of the active and inactive track.
  static const double trackHeight = 5;

  /// Glass optics for the lifted thumb while it is being dragged.
  static LiquidGlassSettings get pressedSettings =>
      LiquidGlassSettings.ios26Indicator.copyWith(
        refractiveIndex: 1.07,
        lightIntensity: 0.42,
        rimLight: 1.0,
        rimShade: 0.28,
        rimShadeEnds: 0.45,
      );

  /// Current value within [min]..[max].
  final double value;

  /// Receives the next value, or null to disable the slider.
  final ValueChanged<double>? onChanged;

  /// Lower bound of the range.
  final double min;

  /// Upper bound of the range.
  final double max;

  /// Accessibility name for the setting controlled by the slider.
  final String? semanticLabel;

  /// Formats the announced value, such as a percentage.
  final String Function(double value)? semanticFormatterCallback;

  @override
  Widget build(BuildContext context) {
    final inherited = context
        .dependOnInheritedWidgetOfExactType<InheritedLiquidGlass>();
    return SettingsGlassTheme(
      // Painting cards are GlassContainers, which suppress refraction for
      // nested glass. Restore it for the lifted thumb so the slider keeps the
      // same optical style as on a plain card.
      child: InheritedLiquidGlass(
        settings: inherited?.settings ?? pressedSettings,
        quality: inherited?.quality ??
            (_isWindows ? GlassQuality.standard : GlassQuality.premium),
        avoidsRefraction: false,
        hasExplicitSettings: inherited?.hasExplicitSettings ?? true,
        hasExplicitQuality: inherited?.hasExplicitQuality ?? true,
        isBlurProvidedByAncestor: inherited?.isBlurProvidedByAncestor ?? false,
        child: Semantics(
          label: semanticLabel,
          child: GlassSlider(
            useOwnLayer: true,
            quality: _isWindows ? GlassQuality.standard : GlassQuality.premium,
            settings: pressedSettings,
            activeColor: FluentTheme.of(context).accentColor,
            semanticFormatterCallback: semanticFormatterCallback,
            thumbRadius: thumbRadius,
            trackHeight: trackHeight,
            min: min,
            max: max,
            value: value,
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

/// Places a glass reset action beside the first section's heading.
class SettingsRestoreSection extends StatelessWidget {
  /// A null callback disables the action without moving the heading.
  const SettingsRestoreSection({
    super.key,
    required this.buttonKey,
    required this.label,
    required this.onPressed,
    required this.child,
  });

  /// Half of the Fluent button padding and stroke above the title line.
  static const double restoreInset = 6.5;

  /// Identifies the reset action independently of the section.
  final Key buttonKey;

  /// Localized action label.
  final String label;

  /// Restores defaults for the entire page.
  final VoidCallback? onPressed;

  /// The first section, including its title.
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Padding(
        padding: const EdgeInsets.only(top: restoreInset),
        child: child,
      ),
      PositionedDirectional(
        top: 0,
        end: 0,
        child: SettingsGlassTheme(
          child: GlassButton.custom(
            key: buttonKey,
            enabled: onPressed != null,
            onTap: () => onPressed?.call(),
            useOwnLayer: true,
            quality: GlassQuality.standard,
            shape: const LiquidRoundedSuperellipse(borderRadius: 5),
            child: Padding(
              padding: kDefaultButtonPadding.add(const EdgeInsets.all(1)),
              child: Text(
                label,
                style: FluentTheme.of(context).typography.body,
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

// A 37 × 24 resting thumb moves between two 2 px insets.
const _switchWidth = 52.0;
const _travel = _switchWidth - 37 - 4;

/// Mirrors the 52 × 28 switch's optical footprint without entering its gesture arena.
class _RefractingTrack extends StatefulWidget {
  const _RefractingTrack({required this.value, required this.child});

  final bool value;
  final Widget child;

  @override
  State<_RefractingTrack> createState() => _RefractingTrackState();
}

class _RefractingTrackState extends State<_RefractingTrack>
    with TickerProviderStateMixin {
  late final _position = AnimationController(
    vsync: this,
    value: widget.value ? 1 : 0,
  );
  late final _lift = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
  );
  int? _pointer;
  double _drag = 0;

  @override
  void didUpdateWidget(_RefractingTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _pointer == null) _settle();
  }

  void _settle() {
    _position.animateTo(
      widget.value ? 1 : 0,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  void _release(PointerEvent event) {
    if (_pointer != event.pointer) return;
    _pointer = null;
    _lift.reverse();
    _settle();
  }

  @override
  void dispose() {
    _position.dispose();
    _lift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final primary = theme.resources.textFillColorPrimary;
    final inverse = theme.resources.textFillColorInverse;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Listener(
      onPointerDown: (event) {
        if (_pointer != null || event.buttons != 1) return;
        _pointer = event.pointer;
        _position.stop();
        _drag = _position.value * _travel;
        _lift.forward();
      },
      onPointerMove: (event) {
        if (_pointer != event.pointer) return;
        _drag += event.localDelta.dx * (rtl ? -1 : 1);
        _position.value = (_drag / _travel).clamp(0.0, 1.0);
      },
      onPointerUp: _release,
      onPointerCancel: _release,
      child: CustomPaint(
        painter: _TrackPainter(
          _position,
          _lift,
          rtl,
          theme.accentColor,
          primary.withValues(alpha: dark ? 0.28 : 0.22),
          highlight: dark ? primary : inverse,
          shade: dark ? inverse : primary,
        ),
        child: widget.child,
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(
    this.position,
    this.lift,
    this.rtl,
    this.active,
    this.inactive, {
    required this.highlight,
    required this.shade,
  }) : super(repaint: Listenable.merge([position, lift]));

  final Animation<double> position;
  final Animation<double> lift;
  final bool rtl;
  final Color active;
  final Color inactive;
  final Color highlight;
  final Color shade;

  static final _track = RRect.fromLTRBR(
    -26,
    -14,
    26,
    14,
    const Radius.circular(14),
  );
  static final _outline = () {
    final contour = (Path()..addRRect(_track)).computeMetrics().first;
    return List.generate(
      120,
      (i) => contour.getTangentForOffset(contour.length * i / 120)!.position,
    );
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final t = position.value;
    final paint = Paint()..color = Color.lerp(inactive, active, t)!;
    final center = size.center(Offset.zero);
    if (lift.value == 0) {
      canvas.drawRRect(_track.shift(center), paint);
      return;
    }
    final strength = Curves.easeOut.transform(lift.value);
    final x = ((rtl ? 1 - t : t) - 0.5) * _travel;
    final radius = 12 + 7.15 * strength;
    final halfSpine = 6.5 + 3.35 * strength;
    // Bend the track along the capsule normal, peaking just inside the rim.
    final path = Path();
    for (final point in _outline) {
      final dx = point.dx - x;
      final normal = Offset(dx - dx.clamp(-halfSpine, halfSpine), point.dy);
      final distance = normal.distance;
      final depth = ((radius - distance) / 10).clamp(0.0, 1.0);
      final bend = strength * depth * (1 - depth) / distance;
      final warped =
          center + point + Offset(normal.dx * 14, normal.dy * 8) * bend;
      if (point == _outline.first) {
        path.moveTo(warped.dx, warped.dy);
      } else {
        path.lineTo(warped.dx, warped.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);

    // A narrow caustic follows the curved end of the lens, not the track bounds.
    final lens = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: center + Offset(x, 0),
        width: 2 * (halfSpine + radius),
        height: 2 * radius,
      ),
      Radius.circular(radius),
    );
    canvas.save();
    canvas.clipPath(path);
    canvas.drawDRRect(
      lens.deflate(1),
      lens.deflate(5),
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2)
        ..color = shade.withValues(alpha: 0.19 * strength),
    );
    canvas.drawDRRect(
      lens.deflate(4),
      lens.deflate(5.5),
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8)
        ..color = highlight.withValues(alpha: 0.22 * strength),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TrackPainter oldDelegate) =>
      oldDelegate.highlight != highlight ||
      oldDelegate.shade != shade ||
      oldDelegate.active != active ||
      oldDelegate.inactive != inactive ||
      oldDelegate.rtl != rtl ||
      oldDelegate.position != position ||
      oldDelegate.lift != lift;
}

/// A glass switch with an optional trailing label. Prefer leaving status text
/// off beside switches that already have a settings row heading.
class SettingsGlassSwitch extends StatelessWidget {
  /// Creates a controlled switch. A null [onChanged] disables it.
  const SettingsGlassSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.content,
    this.semanticLabel,
  });

  /// Whether the switch is on.
  final bool value;

  /// Receives the next value, or null when changes are not available.
  final ValueChanged<bool>? onChanged;

  /// Optional visible label or status, displayed after the switch.
  final Widget? content;

  /// Accessibility name for the setting controlled by the switch.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    // The switch forces zero blur, disabling background capture on Skia.
    final paintTrack =
        !ui.ImageFilter.isShaderFilterSupported && onChanged != null;
    final control = GlassSwitch(
      value: value,
      onChanged: onChanged,
      activeColor: paintTrack ? Colors.transparent : theme.accentColor,
      inactiveColor: paintTrack ? Colors.transparent : null,
      semanticLabel: semanticLabel,
      useOwnLayer: true,
      quality: _isWindows ? GlassQuality.standard : GlassQuality.premium,
      settings: LiquidGlassSettings.ios26Indicator.copyWith(
        refractiveIndex: 1.45,
        lightIntensity: 1.65,
        lightAngle: -0.7854,
        fresnelStrength: 0.85,
        ambientRim: 0.13,
        rimShade: 0.75,
        rimShadeEnds: 0.5,
        rimLight: 1.0,
      ),
      enableHaptics: false,
      width: _switchWidth,
    );
    final toggle = paintTrack
        ? _RefractingTrack(value: value, child: control)
        : control;
    final label = content;
    return SettingsGlassTheme(
      child: label == null
          ? toggle
          : MergeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  toggle,
                  const SizedBox(width: 8),
                  MouseRegion(
                    cursor: onChanged == null
                        ? MouseCursor.defer
                        : SystemMouseCursors.click,
                    child: GestureDetector(
                      excludeFromSemantics: true,
                      onTap: onChanged == null
                          ? null
                          : () => onChanged?.call(!value),
                      child: label,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Single-line settings editor with a theme-aware Liquid Glass surface.
///
/// ```dart
/// SettingsGlassTextBox(inputKey: const ValueKey('search'), onChanged: search)
/// ```
class SettingsGlassTextBox extends StatelessWidget {
  /// Keeps [inputKey] on the editor for desktop automation.
  const SettingsGlassTextBox({
    super.key,
    required this.inputKey,
    this.controller,
    this.focusNode,
    this.onTapOutside,
    this.onChanged,
    this.onSubmitted,
    this.placeholder,
    this.prefix,
    this.suffix,
    this.obscureText = false,
    this.enabled = true,
    this.padding = kTextBoxPadding,
    this.inputFormatters,
  });

  /// Stable identity of the underlying Fluent editor.
  final Key inputKey;

  /// Editing value and selection.
  final TextEditingController? controller;

  /// Optional externally managed focus.
  final FocusNode? focusNode;

  /// Handles pointer presses outside the editor.
  final void Function(PointerDownEvent)? onTapOutside;

  /// Receives user edits after formatting.
  final ValueChanged<String>? onChanged;

  /// Receives the submitted value.
  final ValueChanged<String>? onSubmitted;

  /// Hint shown while empty.
  final String? placeholder;

  /// Leading accessory.
  final Widget? prefix;

  /// Trailing accessory, such as a visibility toggle.
  final Widget? suffix;

  /// Masks sensitive text.
  final bool obscureText;

  /// Whether editing is available.
  final bool enabled;

  /// Insets around the editable text.
  final EdgeInsetsGeometry padding;

  /// Restrictions applied to user edits.
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final resources = theme.resources;
    final accent = theme.accentColor.defaultBrushFor(theme.brightness);
    final dark = theme.brightness == Brightness.dark;
    final appearance = context
        .dependOnInheritedWidgetOfExactType<SettingsCardTheme>()
        ?.appearance;
    final painted =
        appearance != null &&
        (appearance == AppearanceTheme.custom
            ? OverlayGlass.of(context)
            : PaintingGlass.forTheme(appearance) != null);
    final shade = dark
        ? resources.textFillColorInverse
        : resources.textFillColorPrimary;
    final light = dark
        ? resources.textFillColorPrimary
        : resources.textFillColorInverse;
    final depth = painted
        ? .12
        : dark
        ? .18
        : .045;
    const radius = BorderRadius.all(Radius.circular(10));
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: SettingsGlassTheme(
              child: GlassContainer(
                shape: const LiquidRoundedSuperellipse(borderRadius: 10),
                settings: const LiquidGlassSettings(
                  glassColor: Colors.transparent,
                  blur: 3,
                  refractiveIndex: 1.08,
                  lightIntensity: .22,
                  ambientRim: .015,
                  fresnelStrength: .08,
                ),
                useOwnLayer: true,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
        G2StateSurface(
          focusNode: focusNode,
          builder: (context, states) {
            final focused = enabled && states.contains(WidgetState.focused);
            final active =
                enabled &&
                (states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused));
            final baseColor = shade.withValues(
              alpha:
                  depth *
                  (!enabled
                      ? .45
                      : active
                      ? .65
                      : 1),
            );
            return DecoratedBox(
              decoration: g2Decoration(
                borderRadius: radius,
                color: baseColor,
              ),
              child: DecoratedBox(
                decoration: g2Decoration(
                  borderRadius: radius,
                  side: BorderSide(
                    color: focused
                        ? accent
                        : resources.textFillColorPrimary.withValues(
                            alpha: !enabled
                                ? .05
                                : states.contains(WidgetState.hovered)
                                ? .18
                                : .105,
                          ),
                    width: focused ? 2 : 1,
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, .14, .91, 1],
                    colors: [
                      shade.withValues(
                        alpha: !enabled
                            ? .03
                            : dark
                            ? .16
                            : .075,
                      ),
                      shade.withValues(alpha: 0),
                      light.withValues(alpha: 0),
                      light.withValues(
                        alpha: !enabled
                            ? .025
                            : dark
                            ? .07
                            : .24,
                      ),
                    ],
                  ),
                ),
                child: TextBox(
                  key: inputKey,
                  controller: controller,
                  focusNode: focusNode,
                  onTapOutside: onTapOutside,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                  prefix: prefix,
                  suffix: suffix,
                  obscureText: obscureText,
                  enabled: enabled,
                  padding: padding,
                  inputFormatters: inputFormatters,
                  placeholder: placeholder,
                  placeholderStyle: TextStyle(
                    color: resources.textFillColorTertiary,
                  ),
                  decoration: _transparentTextBoxDecoration,
                  foregroundDecoration: _noTextBoxForegroundDecoration,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

const _transparentTextBoxDecoration =
    WidgetStatePropertyAll<BoxDecoration>(
      BoxDecoration(
        color: Colors.transparent,
        border: Border.fromBorderSide(
          BorderSide(color: Colors.transparent),
        ),
      ),
    );
const _noTextBoxForegroundDecoration =
    WidgetStatePropertyAll<BoxDecoration>(
      BoxDecoration(border: Border()),
    );
