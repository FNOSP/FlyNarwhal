import 'package:fluent_ui/fluent_ui.dart';

/// Shared Apple-style G2 (continuous-curvature) corner helpers.
///
/// Flutter's [RoundedSuperellipseBorder] and [ClipRSuperellipse] render both
/// the classic continuous rounded corners (squircles) used by Apple's
/// platforms. Prefer these helpers over [BorderRadius]-based [BoxDecoration]
/// or [ClipRRect] so every rounded surface in the client shares the same G2
/// corner geometry.

/// Creates a G2 continuous-corner border with a uniform [radius].
RoundedSuperellipseBorder g2Border(
  double radius, {
  BorderSide side = BorderSide.none,
}) => RoundedSuperellipseBorder(
  borderRadius: BorderRadius.circular(radius),
  side: side,
);

/// Creates a G2 continuous-corner border from an arbitrary [borderRadius].
RoundedSuperellipseBorder g2BorderRadius(
  BorderRadiusGeometry borderRadius, {
  BorderSide side = BorderSide.none,
}) => RoundedSuperellipseBorder(borderRadius: borderRadius, side: side);

/// Creates a [ShapeDecoration] with G2 continuous corners.
///
/// Mirrors the commonly used [BoxDecoration] fields while drawing the corners
/// as a superellipse. Pass a uniform [side] instead of a [BoxDecoration] border.
ShapeDecoration g2Decoration({
  double radius = 0,
  BorderRadiusGeometry? borderRadius,
  Color? color,
  Gradient? gradient,
  DecorationImage? image,
  List<BoxShadow>? shadows,
  BorderSide side = BorderSide.none,
}) => ShapeDecoration(
  // ShapeDecoration rejects a background color alongside a gradient; match
  // BoxDecoration's precedence where the gradient paints over the color.
  color: gradient == null ? color : null,
  gradient: gradient,
  image: image,
  shadows: shadows,
  shape: g2BorderRadius(
    borderRadius ?? BorderRadius.circular(radius),
    side: side,
  ),
);

/// A [ClipRRect] replacement that clips its child with G2 continuous corners.
class G2ClipRRect extends StatelessWidget {
  /// Creates a continuous-corner clip.
  const G2ClipRRect({
    super.key,
    required this.borderRadius,
    this.clipBehavior = Clip.antiAlias,
    this.child,
  });

  /// The corner radii of the superellipse clip.
  final BorderRadiusGeometry borderRadius;

  /// How to clip the child's edges.
  final Clip clipBehavior;

  /// The widget below this widget in the tree.
  final Widget? child;

  @override
  Widget build(BuildContext context) => ClipRSuperellipse(
    borderRadius: borderRadius,
    clipBehavior: clipBehavior,
    child: child,
  );
}

/// Tracks hover and focus states for widgets that cannot paint a G2 shape
/// directly, such as Fluent's [TextBox] whose decoration slot only accepts a
/// [BoxDecoration].
class G2StateSurface extends StatefulWidget {
  /// Creates a hover/focus aware surface around a builder.
  const G2StateSurface({
    super.key,
    required this.builder,
    this.focusNode,
  });

  /// Builds the surface with the current widget states.
  final Widget Function(BuildContext context, Set<WidgetState> states) builder;

  /// Optional node whose focus state is reported. When omitted, focus inside
  /// the subtree is tracked instead.
  final FocusNode? focusNode;

  @override
  State<G2StateSurface> createState() => _G2StateSurfaceState();
}

class _G2StateSurfaceState extends State<G2StateSurface> {
  bool _hovered = false;
  bool _focused = false;

  void _setHovered(bool value) {
    if (_hovered != value) setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final focusNode = widget.focusNode;
    Widget buildWithStates(bool focused) {
      final states = <WidgetState>{
        if (_hovered) WidgetState.hovered,
        if (focused) WidgetState.focused,
      };
      return MouseRegion(
        onEnter: (_) => _setHovered(true),
        onExit: (_) => _setHovered(false),
        child: widget.builder(context, states),
      );
    }

    if (focusNode != null) {
      return ListenableBuilder(
        listenable: focusNode,
        builder: (context, _) => buildWithStates(focusNode.hasFocus),
      );
    }
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (value) {
        if (_focused != value) setState(() => _focused = value);
      },
      child: buildWithStates(_focused),
    );
  }
}

/// A Fluent-styled card drawn with G2 continuous corners.
///
/// Mirrors Fluent's `Card` visual defaults while replacing its circular
/// [BoxDecoration] corners with a superellipse.
class G2Card extends StatelessWidget {
  /// Creates a G2 continuous-corner card.
  const G2Card({
    super.key,
    required this.child,
    this.padding = const EdgeInsetsDirectional.all(12),
    this.margin,
    this.backgroundColor,
    this.borderColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(4)),
  });

  /// The widget below this card in the tree.
  final Widget child;

  /// Space by which to inset [child].
  final EdgeInsetsGeometry padding;

  /// Empty space surrounding the card.
  final EdgeInsetsGeometry? margin;

  /// The card's background color; defaults to [FluentThemeData.cardColor].
  final Color? backgroundColor;

  /// The card's border color.
  final Color? borderColor;

  /// The corner radii of the superellipse card.
  final BorderRadiusGeometry borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return Container(
      margin: margin,
      padding: padding,
      decoration: g2Decoration(
        borderRadius: borderRadius,
        color: backgroundColor ?? theme.cardColor,
        side: BorderSide(
          color: borderColor ?? theme.resources.cardStrokeColorDefault,
        ),
      ),
      child: child,
    );
  }
}
