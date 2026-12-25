import 'package:fluent_ui/fluent_ui.dart';

import 'glass_menu_flyout.dart';
import 'overlay_glass.dart';

/// A [DropDownButton] that adopts the active painting's liquid glass surface
/// for both its trigger and its menu.
///
/// Falls back to the stock Fluent [DropDownButton] when no painting theme is
/// active, so other appearances keep their original dropdown look.
class GlassDropDownButton extends StatefulWidget {
  /// Creates a glass dropdown button.
  const GlassDropDownButton({
    super.key,
    required this.items,
    this.title,
    this.leading,
    this.placement = FlyoutPlacementMode.bottomCenter,
    this.verticalOffset = 6,
    this.matchTriggerWidth = false,
  }) : assert(items.length > 0, 'You must provide at least one item');

  /// Matches the glass menu to the painted width of the trigger, including
  /// dialog transforms that do not apply to the overlay.
  final bool matchTriggerWidth;

  /// The menu entries shown in the glass flyout.
  final List<MenuFlyoutItemBase> items;

  /// Content shown inside the trigger button, usually a [Text].
  final Widget? title;

  /// Content shown before [title], usually an [Icon].
  final Widget? leading;

  /// Where the glass menu opens relative to the trigger.
  final FlyoutPlacementMode placement;

  /// The gap between the trigger and the menu.
  final double verticalOffset;

  @override
  State<GlassDropDownButton> createState() => _GlassDropDownButtonState();
}

class _GlassDropDownButtonState extends State<GlassDropDownButton> {
  final _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    if (_controller.isOpen) return;
    BoxConstraints? constraints;
    if (widget.matchTriggerWidth) {
      final box = context.findRenderObject()! as RenderBox;
      final overlay = Overlay.of(context).context.findRenderObject();
      final bounds = MatrixUtils.transformRect(
        box.getTransformTo(overlay),
        Offset.zero & box.size,
      );
      constraints = BoxConstraints.tightFor(width: bounds.width);
    }
    _controller.showFlyout<void>(
      barrierColor: Colors.transparent,
      placementMode: widget.placement,
      additionalOffset: widget.verticalOffset,
      builder: (_) =>
          GlassMenuFlyout(items: widget.items, constraints: constraints),
    );
  }

  static final _style = ButtonStyle(
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.isHovered || states.isPressed ? null : Colors.transparent,
    ),
    shape: const WidgetStatePropertyAll(
      RoundedSuperellipseBorder(
        borderRadius: BorderRadius.all(Radius.circular(6)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = OverlayGlass.paletteOf(context);
    if (palette == null) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: DropDownButton(
          items: widget.items,
          title: widget.title,
          leading: widget.leading,
          placement: widget.placement,
          verticalOffset: widget.verticalOffset,
        ),
      );
    }
    return FlyoutTarget(
      controller: _controller,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: PaintingCardGlass(
          palette: palette,
          child: Button(
            style: _style,
            onPressed: _open,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.leading != null) ...[
                  widget.leading!,
                  const SizedBox(width: 8),
                ],
                if (widget.title != null) widget.title!,
                const SizedBox(width: 8),
                const Icon(FluentIcons.chevron_down, size: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
