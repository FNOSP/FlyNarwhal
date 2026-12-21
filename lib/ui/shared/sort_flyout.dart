import 'package:fluent_ui/fluent_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import 'glass_menu_flyout.dart';
import 'overlay_glass.dart';
import 'semi_icons.dart';
import 'g2_corner.dart';

class SortItem {
  final String label;
  final String value;
  const SortItem(this.label, this.value);
}

class SortFlyout extends StatefulWidget {
  final ValueChanged<String> onSortTypeSelected;
  final ValueChanged<String> onSortOrderSelected;
  final List<SortItem>? sortOptions;
  final String initialSortColumn;
  final String initialSortOrder;

  /// 直播库等排序字段固定的页面隐藏字段下拉，只保留方向切换，与 Web 端一致。
  final bool hideSortMenu;

  const SortFlyout({
    super.key,
    required this.onSortTypeSelected,
    required this.onSortOrderSelected,
    this.sortOptions,
    this.initialSortColumn = 'create_time',
    this.initialSortOrder = 'DESC',
    this.hideSortMenu = false,
  });

  @override
  State<SortFlyout> createState() => _SortFlyoutState();
}

class _SortFlyoutState extends State<SortFlyout> {
  String selectedSortTypeValue = 'create_time';
  String selectedSortOrderValue = 'DESC';
  final FlyoutController _controller = FlyoutController();
  bool _hovered = false;
  bool _isFlyoutOpen = false;

  // Localized sort-field menu options, mirroring the Web sort menu.
  List<SortItem> _buildSortOptions(AppLocalizations l10n) {
    return widget.sortOptions ??
        [
          SortItem(l10n.sortAddedDate, 'create_time'),
          SortItem(l10n.sortReleaseYear, 'release_date'),
          SortItem(l10n.sortTitle, 'sort_title'),
          SortItem(l10n.sortScore, 'vote_average'),
        ];
  }

  List<SortItem> _buildOrderOptions(AppLocalizations l10n) {
    return [
      SortItem(l10n.sortAscending, 'ASC'),
      SortItem(l10n.sortDescending, 'DESC'),
    ];
  }

  @override
  void initState() {
    super.initState();
    selectedSortTypeValue = widget.initialSortColumn;
    selectedSortOrderValue = widget.initialSortOrder;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _isDesc => selectedSortOrderValue == 'DESC';

  // Clicking the label/arrow zone flips the sort direction, like the web client.
  void _toggleSortOrder() {
    final next = _isDesc ? 'ASC' : 'DESC';
    setState(() => selectedSortOrderValue = next);
    widget.onSortOrderSelected(next);
  }

  Future<void> _showSortMenu() async {
    if (_isFlyoutOpen) {
      return;
    }
    setState(() => _isFlyoutOpen = true);
    try {
      await _controller.showFlyout<void>(
        placementMode: FlyoutPlacementMode.bottomLeft,
        builder: (context) {
          final l10n = AppLocalizations.of(context);
          return GlassMenuFlyout(
            items: [
              ..._buildSortOptions(l10n).map(
                (opt) => _menuItem(
                  context,
                  opt,
                  opt.value == selectedSortTypeValue,
                  (picked) {
                    setState(() => selectedSortTypeValue = picked.value);
                    widget.onSortTypeSelected(picked.value);
                  },
                ),
              ),
              const MenuFlyoutSeparator(),
              ..._buildOrderOptions(l10n).map(
                (opt) => _menuItem(
                  context,
                  opt,
                  opt.value == selectedSortOrderValue,
                  (picked) {
                    setState(() => selectedSortOrderValue = picked.value);
                    widget.onSortOrderSelected(picked.value);
                  },
                ),
              ),
            ],
          );
        },
      );
    } finally {
      if (mounted) {
        setState(() => _isFlyoutOpen = false);
      }
    }
  }

  MenuFlyoutItem _menuItem(
    BuildContext context,
    SortItem opt,
    bool isSelected,
    ValueChanged<SortItem> onPick,
  ) {
    return MenuFlyoutItem(
      text: Text(opt.label),
      trailing: isSelected
          ? Icon(
              FluentIcons.check_mark,
              size: 14,
              color: FluentTheme.of(context).typography.body?.color,
            )
          : null,
      onPressed: () {
        Flyout.of(context).close();
        onPick(opt);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final l10n = AppLocalizations.of(context);
    final textColor = theme.typography.body?.color ?? Colors.white;
    final active = _hovered || _isFlyoutOpen;
    final selectedLabel = _buildSortOptions(l10n).firstWhere(
      (opt) => opt.value == selectedSortTypeValue,
      orElse: () => _buildSortOptions(l10n).first,
    ).label;

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 16),
        GestureDetector(
          key: const ValueKey('sort-order-toggle'),
          behavior: HitTestBehavior.opaque,
          onTap: _toggleSortOrder,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                selectedLabel,
                style: theme.typography.body?.copyWith(
                  fontSize: 16,
                  color: textColor,
                ),
              ),
              const SizedBox(width: 6),
              _SortDirectionArrows(isDesc: _isDesc, color: textColor),
            ],
          ),
        ),
        GestureDetector(
          key: const ValueKey('sort-menu-open'),
          behavior: HitTestBehavior.opaque,
          onTap: widget.hideSortMenu ? null : _showSortMenu,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 4),
              if (!widget.hideSortMenu) ...[
                Container(
                  width: 1,
                  height: 34,
                  color: textColor.withValues(alpha: 0.1),
                ),
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: _isFlyoutOpen ? 0.5 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: SemiIcons.chevronDown(size: 16, color: textColor),
                ),
                const SizedBox(width: 12),
              ] else
                const SizedBox(width: 12),
            ],
          ),
        ),
      ],
    );

    if (OverlayGlass.of(context)) {
      return FlyoutTarget(
        controller: _controller,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          cursor: SystemMouseCursors.click,
          child: PaintingGlassCapsule(active: active, child: content),
        ),
      );
    }

    return FlyoutTarget(
      controller: _controller,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 36,
          decoration: g2Decoration(
            color: active ? textColor.withValues(alpha: 0.06) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            side: BorderSide(
              color: textColor.withValues(alpha: active ? 0.2 : 0.1),
            ),
          ),
          child: content,
        ),
      ),
    );
  }
}

class _SortDirectionArrows extends StatelessWidget {
  final bool isDesc;
  final Color color;

  const _SortDirectionArrows({required this.isDesc, required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 12,
      height: 18,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            child: SemiIcons.caretUp(
              size: 12,
              color: color.withValues(alpha: isDesc ? 0.35 : 0.6),
            ),
          ),
          Positioned(
            top: 6,
            left: 0,
            child: SemiIcons.caretDown(
              size: 12,
              color: color.withValues(alpha: isDesc ? 0.6 : 0.35),
            ),
          ),
        ],
      ),
    );
  }
}
