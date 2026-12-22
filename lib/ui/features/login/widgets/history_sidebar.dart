import 'package:fluent_ui/fluent_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../../data/models/login_history.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../shared/g2_corner.dart';
import '../../../shared/window_caption.dart';
import 'login_glass.dart';
import 'login_history_icon.dart';

/// Login history, docked under the macOS window controls or floating.
///
/// The panel is a single thick liquid-glass sheet: a translucent header and a
/// source list of saved accounts with hover highlights and inline delete
/// actions, rather than nested glass cards per row.
class HistorySidebar extends StatefulWidget {
  /// Whether the sheet fills the window height and shares the title bar.
  final bool docked;
  final List<LoginHistory> historyList;
  final VoidCallback onDismiss;
  final ValueChanged<LoginHistory> onDelete;
  final ValueChanged<LoginHistory> onSelect;

  const HistorySidebar({
    super.key,
    this.docked = false,
    required this.historyList,
    required this.onDismiss,
    required this.onDelete,
    required this.onSelect,
  });

  @override
  State<HistorySidebar> createState() => _HistorySidebarState();
}

class _HistorySidebarState extends State<HistorySidebar> {
  static const double _panelWidth = 300;
  double get _panelRadius => widget.docked ? 0 : 22;
  static const Color _textPrimary = Color(0xFFF1F4F8);
  static const Color _textSecondary = Color(0xFF9AA3AF);
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return DecoratedBox(
      decoration: g2Decoration(
        radius: _panelRadius,
        shadows: const [
          BoxShadow(
            color: Color(0x6E000000),
            blurRadius: 34,
            spreadRadius: -4,
            offset: Offset(4, 12),
          ),
          BoxShadow(
            color: Color(0x3D000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: GlassContainer(
        width: _panelWidth,
        shape: LiquidRoundedSuperellipse(borderRadius: _panelRadius),
        padding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        useOwnLayer: true,
        quality: GlassQuality.premium,
        settings: loginSidebarGlassSettings,
        child: Stack(
          children: [
            DecoratedBox(
              decoration: g2Decoration(
                radius: _panelRadius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: const [0, 0.34, 1],
                  colors: [
                    Colors.white.withValues(alpha: 0.08),
                    Colors.white.withValues(alpha: 0.0),
                    Colors.white.withValues(alpha: 0.02),
                  ],
                ),
              ),
              child: Column(
                children: [
                  _buildHeader(l10n),
                  Container(
                    height: 0.5,
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                  Expanded(child: _buildBody(l10n)),
                ],
              ),
            ),
            if (widget.docked)
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                child: IgnorePointer(
                  child: ColoredBox(
                    color: Colors.white.withValues(alpha: 0.14),
                    child: const SizedBox(width: 0.5),
                  ),
                ),
              )
            else
              Positioned.fill(child: LoginGlassRim(radius: _panelRadius)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AppLocalizations l10n) {
    return SizedBox(
      height: widget.docked ? kWindowTitleBarHeight : 50,
      child: Padding(
        padding: EdgeInsets.only(left: widget.docked ? 80 : 16, right: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                l10n.loginHistoryTitle,
                textAlign: widget.docked ? TextAlign.center : TextAlign.start,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            // Balance the 80 px window controls against the 28 px close button.
            if (widget.docked) const SizedBox(width: 42),
            _SidebarIconButton(
              key: const ValueKey('login-history-close'),
              icon: FluentIcons.chrome_close,
              iconSize: 13,
              color: const Color(0xFFB4BCC8),
              onPressed: widget.onDismiss,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    if (widget.historyList.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: g2Decoration(
                radius: 14,
                color: Colors.white.withValues(alpha: 0.06),
                side: BorderSide(
                  color: Colors.white.withValues(alpha: 0.08),
                  width: 0.5,
                ),
              ),
              child: const Icon(
                FluentIcons.history,
                size: 19,
                color: _textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.loginHistoryEmpty,
              style: const TextStyle(color: _textSecondary, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: Scrollbar(
        controller: _scrollController,
        thumbVisibility: false,
        style: ScrollbarThemeData(
          thickness: 6,
          hoveringThickness: 7,
          scrollbarColor: Colors.white.withValues(alpha: 0.24),
          scrollbarPressingColor: Colors.white.withValues(alpha: 0.4),
          radius: const Radius.circular(3),
          hoveringRadius: const Radius.circular(4),
          mainAxisMargin: 6,
          crossAxisMargin: 2,
          minThumbLength: 36,
          expandContractAnimationDuration: const Duration(milliseconds: 160),
        ),
        child: ListView.separated(
          controller: _scrollController,
          primary: false,
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
          itemCount: widget.historyList.length,
          separatorBuilder: (_, _) => const SizedBox(height: 2),
          itemBuilder: (context, index) {
            final history = widget.historyList[index];
            return _HistoryRow(
              history: history,
              onSelect: () => widget.onSelect(history),
              onDelete: () => widget.onDelete(history),
            );
          },
        ),
      ),
    );
  }
}

class _HistoryRow extends StatefulWidget {
  const _HistoryRow({
    required this.history,
    required this.onSelect,
    required this.onDelete,
  });

  final LoginHistory history;
  final VoidCallback onSelect;
  final VoidCallback onDelete;

  @override
  State<_HistoryRow> createState() => _HistoryRowState();
}

class _HistoryRowState extends State<_HistoryRow> {
  static const Color _textPrimary = Color(0xFFF1F4F8);
  static const Color _textSecondary = Color(0xFF9AA3AF);
  static const Color _accent = Color(0xFF5B9BFF);

  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onSelect,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(8, 7, 4, 7),
          decoration: g2Decoration(
            radius: 10,
            color: _hovered
                ? Colors.white.withValues(alpha: 0.085)
                : Colors.transparent,
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: g2Decoration(
                  radius: 8,
                  color: Colors.white.withValues(alpha: _hovered ? 0.11 : 0.06),
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.08),
                    width: 0.5,
                  ),
                ),
                child: LoginHistoryLeadingIcon(
                  history: history,
                  color: _textSecondary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            history.username,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              height: 1.2,
                            ),
                          ),
                        ),
                        if (history.isNasLogin) ...[
                          const SizedBox(width: 6),
                          const _NasBadge(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      history.getEndpoint(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _textSecondary,
                        fontSize: 11.5,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              AnimatedOpacity(
                duration: const Duration(milliseconds: 120),
                opacity: _hovered ? 1.0 : 0.5,
                child: _SidebarIconButton(
                  icon: FluentIcons.delete,
                  iconSize: 13,
                  color: _hovered ? _textPrimary : _textSecondary,
                  onPressed: widget.onDelete,
                  tooltip: AppLocalizations.of(context).commonDelete,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NasBadge extends StatelessWidget {
  const _NasBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 2.75, 5, 0.25),
      decoration: g2Decoration(
        radius: 5,
        color: const Color(0x2E5B9BFF),
        side: BorderSide(
          color: const Color(0xFF5B9BFF).withValues(alpha: 0.28),
          width: 0.5,
        ),
      ),
      child: const Text(
        'NAS',
        style: TextStyle(
          color: _HistoryRowState._accent,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          height: 1.1,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _SidebarIconButton extends StatefulWidget {
  const _SidebarIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.color,
    this.iconSize = 14,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final Color color;
  final double iconSize;
  final String? tooltip;

  @override
  State<_SidebarIconButton> createState() => _SidebarIconButtonState();
}

class _SidebarIconButtonState extends State<_SidebarIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    Widget button = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 28,
          height: 28,
          decoration: g2Decoration(
            radius: 14,
            color: _hovered
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.transparent,
          ),
          child: Center(
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: widget.color,
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip != null) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}
