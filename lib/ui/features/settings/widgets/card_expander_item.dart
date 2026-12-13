import 'dart:ui' show ImageFilter;

import 'package:fluent_ui/fluent_ui.dart';

import '../../../../core/config/appearance_theme.dart';
import '../../../shared/overlay_glass.dart';
import '../../../shared/painting_glass.dart';

/// Scopes the painting backdrop to settings pages, excluding standalone dialogs.
class SettingsCardTheme extends InheritedWidget {
  /// Provides the page [appearance] to its cards.
  const SettingsCardTheme({
    super.key,
    required this.appearance,
    this.enableBackdrop = true,
    required super.child,
  });

  /// The active page background.
  final AppearanceTheme appearance;

  /// Only the main page and changelog use blurred Fluent cards on other themes.
  final bool enableBackdrop;

  @override
  bool updateShouldNotify(SettingsCardTheme oldWidget) =>
      appearance != oldWidget.appearance ||
      enableBackdrop != oldWidget.enableBackdrop;
}

/// A rounded settings surface with a theme-dependent backdrop.
class SettingsCard extends StatelessWidget {
  /// Creates a card with a clipped background behind its content.
  const SettingsCard({
    super.key,
    required this.child,
    this.margin = EdgeInsets.zero,
    this.padding = EdgeInsets.zero,
  }) : _plain = false;

  /// Keeps native Fluent padding and decoration outside the Rhône theme.
  const SettingsCard.form({
    super.key,
    required this.child,
    this.margin = EdgeInsets.zero,
    this.padding = const EdgeInsetsDirectional.all(12),
  }) : _plain = true;

  final bool _plain;

  /// Space outside the blurred surface.
  final EdgeInsetsGeometry margin;

  /// Space inside the blurred surface.
  final EdgeInsetsGeometry padding;

  /// Content displayed above the backdrop.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(8));
    final theme = context
        .dependOnInheritedWidgetOfExactType<SettingsCardTheme>();
    final content = Padding(padding: padding, child: child);
    if (theme?.appearance == AppearanceTheme.rhone) {
      return Padding(
        padding: margin,
        child: RhoneCardGlass(child: content),
      );
    }
    if (_plain) {
      return Card(
        margin: margin,
        padding: padding,
        borderRadius: radius,
        child: child,
      );
    }
    final glass = theme != null && theme.enableBackdrop
        ? PaintingGlass.forTheme(theme.appearance)
        : null;
    return Card(
      margin: margin,
      padding: EdgeInsets.zero,
      borderRadius: radius,
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          enabled: glass != null,
          filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
          child: glass == null
              ? content
              : DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        glass.highlight.withValues(alpha: .055),
                        glass.tint.withValues(alpha: glass.tint.a * .4),
                      ],
                    ),
                  ),
                  child: content,
                ),
        ),
      ),
    );
  }
}

class CardExpanderItem extends StatelessWidget {
  final Widget heading;
  final bool showsChevron;
  final Key? navigationKey;

  final Widget? icon;

  final Widget? caption;

  final Widget? trailing;

  final Widget? dropdown;

  final Widget? details;

  final VoidCallback? onPressed;

  final bool showNavigationChevron;

  final double minHeaderHeight;

  final EdgeInsetsGeometry margin;

  final EdgeInsetsGeometry padding;

  const CardExpanderItem({
    super.key,
    required this.heading,
    this.showsChevron = false,
    this.navigationKey,
    this.icon,
    this.caption,
    this.trailing,
    this.dropdown,
    this.details,
    this.onPressed,
    this.showNavigationChevron = false,
    this.minHeaderHeight = 32,
    this.margin = const EdgeInsets.only(bottom: 8),
    this.padding = const EdgeInsetsDirectional.only(end: 2, top: 2, bottom: 2),
  });

  static const EdgeInsetsDirectional _cardPadding = EdgeInsetsDirectional.all(
    12,
  );

  @override
  Widget build(BuildContext context) {
    final isClickable = onPressed != null;
    final cardChild = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeaderHeight),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked =
              constraints.maxWidth < 480 &&
              (trailing != null || dropdown != null);
          return _buildBody(context, stacked: stacked);
        },
      ),
    );

    if (_GroupedSettingsRows.of(context)) {
      final row = details == null
          ? cardChild
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [cardChild, details!],
            );
      return Padding(
        padding: isClickable ? EdgeInsets.zero : _cardPadding,
        child: row,
      );
    }

    return SettingsCard(
      padding: isClickable ? EdgeInsets.zero : _cardPadding,
      margin: margin,
      child: details == null
          ? cardChild
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [cardChild, details!],
            ),
    );
  }

  Widget _buildBody(BuildContext context, {required bool stacked}) {
    final resolvedPadding = padding.resolve(Directionality.of(context));
    final effectivePadding = onPressed == null
        ? resolvedPadding
        // Merge the card inset into the tile so hover can cover the full card.
        : resolvedPadding + _cardPadding.resolve(Directionality.of(context));

    final trailingWidgets = <Widget>[
      if (trailing case final ToggleSwitch toggle)
        MouseRegion(
          cursor: toggle.onChanged == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          child: toggle,
        )
      else if (trailing case final DropDownButton button)
        MouseRegion(
          cursor: button.disabled
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          child: button,
        )
      else
        ?trailing,
      if (showsChevron) const Icon(FluentIcons.chevron_right, size: 12),
      if (dropdown != null) ...[
        if (!stacked && trailing != null) const SizedBox(width: 6),
        dropdown!,
      ],
    ];

    final trailingWidget = trailingWidgets.isEmpty
        ? null
        : Row(mainAxisSize: MainAxisSize.min, children: trailingWidgets);

    final tile = ListTile(
      key: navigationKey,
      leading: icon == null
          ? null
          : Transform.translate(
              offset: const Offset(-8, 0),
              // Shift the icon visually without using negative padding.
              child: IconTheme.merge(
                data: const IconThemeData(size: 16),
                child: icon!,
              ),
            ),
      title: heading,
      subtitle: caption,
      trailing: showNavigationChevron
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!stacked && trailingWidget != null) trailingWidget,
                const Icon(FluentIcons.chevron_right, size: 12),
              ],
            )
          : (stacked ? null : trailingWidget),
      contentPadding: effectivePadding,
      margin: EdgeInsets.zero,
      onPressed: onPressed,
      cursor: onPressed == null ? MouseCursor.defer : SystemMouseCursors.click,
    );
    if (!stacked) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile,
        Padding(
          padding: EdgeInsets.only(
            left: effectivePadding.left,
            right: effectivePadding.right,
            bottom: 6,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(spacing: 6, runSpacing: 6, children: trailingWidgets),
          ),
        ),
      ],
    );
  }
}

/// Shared settings surface; standalone rows remain cards elsewhere.
class GroupedSettingsRows extends StatelessWidget {
  const GroupedSettingsRows({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final label?) ...[
          Text(label, style: FluentTheme.of(context).typography.caption),
          const SizedBox(height: 8),
        ],
        SettingsCard(
          child: _GroupedSettingsRows(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, row) in children.indexed) ...[
                  if (index > 0) const Divider(),
                  row,
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _GroupedSettingsRows extends InheritedWidget {
  const _GroupedSettingsRows({required super.child});
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_GroupedSettingsRows>() !=
      null;
  @override
  bool updateShouldNotify(_GroupedSettingsRows oldWidget) => false;
}
