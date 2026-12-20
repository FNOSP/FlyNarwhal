import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;

import 'overlay_glass.dart';

/// A [MenuFlyout] that adopts the active painting's liquid glass surface.
///
/// Mirrors the stock menu layout and item behaviour, and falls back to
/// [MenuFlyout] when no painting theme (or an unsupported sub-menu) is active.
class GlassMenuFlyout extends StatelessWidget {
  /// Creates a glass menu with the same items and spacing as [MenuFlyout].
  const GlassMenuFlyout({
    super.key,
    this.items = const [],
    this.constraints,
    this.itemMargin = kDefaultMenuItemMargin,
  });

  /// The menu entries, separators and custom builders.
  final List<MenuFlyoutItemBase> items;

  /// Additional constraints applied to the panel.
  final BoxConstraints? constraints;

  /// The spacing around each item.
  final EdgeInsetsGeometry itemMargin;

  @override
  Widget build(BuildContext context) {
    final hasSubmenu = items.any((item) => item is MenuFlyoutSubItem);
    if (!OverlayGlass.of(context) || hasSubmenu) {
      return MenuFlyout(
        items: items,
        constraints: constraints,
        itemMargin: itemMargin,
      );
    }
    final theme = FluentTheme.of(context);
    final hasLeading = items.whereType<MenuFlyoutItem>().any(
      (item) => item.leading != null,
    );
    return PopoverGlass(
      radius: 8,
      child: IntrinsicWidth(
        child: ConstrainedBox(
          constraints: constraints ?? kFlyoutMinConstraints,
          child: Padding(
            padding: kDefaultMenuPadding,
            child: ScrollConfiguration(
              behavior: const _GlassMenuScrollBehavior(),
              child: SingleChildScrollView(
                child: DefaultTextStyle.merge(
                  style: theme.typography.body,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final item in items)
                        KeyedSubtree(
                          key: item.key,
                          child: Padding(
                            padding: itemMargin,
                            child: _withCursor(
                              item,
                              _buildItem(context, item, hasLeading),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Shows a hand cursor over enabled menu entries.
  Widget _withCursor(MenuFlyoutItemBase item, Widget child) {
    if (item is MenuFlyoutSeparator) return child;
    final enabled = item is! MenuFlyoutItem || item.onPressed != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      child: child,
    );
  }

  Widget _buildItem(
    BuildContext context,
    MenuFlyoutItemBase item,
    bool hasLeading,
  ) {
    if (hasLeading &&
        item is MenuFlyoutItem &&
        item.runtimeType == MenuFlyoutItem &&
        item.leading == null) {
      return _leadingPlaceholder(item).build(context);
    }
    return item.build(context);
  }

  /// Reserves the leading icon slot so labels align when only some items
  /// carry an icon, matching [MenuFlyout]'s internal placeholder behaviour.
  MenuFlyoutItem _leadingPlaceholder(MenuFlyoutItem item) => MenuFlyoutItem(
    leading: const Icon(null),
    trailing: item.trailing,
    text: item.text,
    selected: item.selected,
    closeAfterClick: item.closeAfterClick,
    focusNode: item.focusNode,
    onPressed: item.onPressed,
    onLongPress: item.onLongPress,
  );
}

/// Keeps menus from showing scrollbars, matching the stock menu behaviour.
class _GlassMenuScrollBehavior extends FluentScrollBehavior {
  const _GlassMenuScrollBehavior();

  @override
  TargetPlatform getPlatform(BuildContext context) => defaultTargetPlatform;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();
}
