import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';

import '../../../core/config/sidebar_width.dart';
import '../../shared/app_button.dart';
import '../../shared/g2_corner.dart';

class ShellGlass extends StatelessWidget {
  const ShellGlass({
    super.key,
    required this.dark,
    required this.frosted,
    required this.child,
  });

  final bool dark;
  final bool frosted;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb && Platform.isMacOS) {
      return ColoredBox(
        color: frosted
            ? Color(dark ? 0x14ffffff : 0x66ffffff)
            : Color(dark ? 0xff202020 : 0xfff3f3f3),
        child: child,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: [0, dark ? .48 : .42, 1],
          colors: dark
              ? const [Color(0xff1b191f), Color(0xff15181d), Color(0xff12191d)]
              : const [Color(0xfff2ecf9), Color(0xffebf0f8), Color(0xffe1f2f1)],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(-.92, -.92),
            radius: .66,
            colors: [Color(dark ? 0x129e7fb2 : 0x2eab8dc6), Colors.transparent],
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(.88, .76),
              radius: .74,
              colors: [
                Color(dark ? 0x0b418b91 : 0x1f4cb0aa),
                Colors.transparent,
              ],
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class ShellSidebar extends StatefulWidget {
  const ShellSidebar({
    super.key,
    required this.collapsed,
    required this.selectedKey,
    required this.primary,
    required this.groups,
    required this.footer,
    this.settingsHeadings = const {},
    this.frosted = true,
    this.useLegacyTint = true,
    this.initialWidth = SidebarWidth.defaultValue,
    this.onWidthChanged,
  });

  final bool collapsed;
  final String? selectedKey;
  final List<PaneItem> primary;
  final List<PaneItemExpander> groups;
  final PaneItem? footer;
  final Map<String, String> settingsHeadings;
  final bool useLegacyTint;
  final bool frosted;
  final double initialWidth;
  final ValueChanged<double>? onWidthChanged;

  @override
  State<ShellSidebar> createState() => _ShellSidebarState();
}

class _ShellSidebarState extends State<ShellSidebar>
    with SingleTickerProviderStateMixin {
  late final _selection = AnimationController(vsync: this, value: 1);
  String? _previousKey;
  bool _towardTop = false;

  @override
  void didUpdateWidget(covariant ShellSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedKey == widget.selectedKey) return;
    final keys = <Key?>[
      for (final item in widget.primary) item.key,
      for (final group in widget.groups)
        for (final item in group.items) item.key,
      widget.footer?.key,
    ];
    int indexOf(String? key) => key == null ? -1 : keys.indexOf(ValueKey(key));
    final from = indexOf(oldWidget.selectedKey);
    final to = indexOf(widget.selectedKey);
    _previousKey = oldWidget.selectedKey;
    _towardTop = from > to;
    if (from < 0 || to < 0 || MediaQuery.disableAnimationsOf(context)) {
      _selection.value = 1;
    } else {
      _selection.duration = FluentTheme.of(context).slowAnimationDuration;
      _selection.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _scrollbarIdleTimer?.cancel();
    _selection.dispose();
    super.dispose();
  }

  Widget _indicator(BuildContext context, PaneItem item, bool selected) {
    final theme = FluentTheme.of(context);
    final previous =
        _previousKey != null && item.key == ValueKey(_previousKey!);
    // Fluent's sticky indicator stretches out of the old item during the
    // first half, then settles into the new item during the second half.
    return AnimatedBuilder(
      animation: _selection,
      builder: (context, child) {
        final t = _selection.value;
        if ((!selected && !previous) || (selected ? t < .5 : t >= .5)) {
          return const SizedBox.shrink();
        }
        final stretch = selected
            ? 1 - theme.animationCurve.transform((t - .5) * 2)
            : theme.animationCurve.transform(t * 2);
        final offset = 10 * stretch * (_towardTop == selected ? 1 : -1);
        return Transform.translate(
          offset: Offset(0, offset / 2),
          child: SizedBox(width: 3, height: 17 + offset.abs(), child: child),
        );
      },
      child: DecoratedBox(
        decoration: g2Decoration(
          color: theme.accentColor,
          shadows: [
            BoxShadow(
              color: theme.accentColor.withValues(alpha: .32),
              blurRadius: 7,
            ),
          ],
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Timer? _scrollbarIdleTimer;
  bool _showScrollbars = false;

  void _showScrollbarOnMove(PointerHoverEvent _) {
    _scrollbarIdleTimer?.cancel();
    if (!_showScrollbars) setState(() => _showScrollbars = true);
    _scrollbarIdleTimer = Timer(
      const Duration(milliseconds: 850),
      _hideScrollbar,
    );
  }

  void _hideScrollbar() {
    _scrollbarIdleTimer?.cancel();
    if (_showScrollbars) setState(() => _showScrollbars = false);
  }

  late double _expandedWidth = SidebarWidth.normalize(widget.initialWidth);
  bool _resizing = false;

  void _finishResize() {
    if (!_resizing) return;
    setState(() => _resizing = false);
    widget.onWidthChanged?.call(_expandedWidth);
  }

  final _anchors = <int, GlobalKey<_CompactGroupState>>{};

  _CompactGroupState? _targetAt(Offset position, int source) {
    for (final entry in _anchors.entries) {
      if (entry.key == source) continue;
      final target = entry.value.currentState;
      final box = target?.context.findRenderObject();
      if (box is RenderBox &&
          box.hasSize &&
          (box.localToGlobal(Offset.zero) & box.size).contains(position)) {
        return target;
      }
    }
    return null;
  }

  bool _selected(PaneItem item) =>
      widget.selectedKey != null && item.key == ValueKey(widget.selectedKey!);

  Widget _item(PaneItem item, {required bool compact, VoidCallback? onTap}) {
    final selected = _selected(item);
    final title = item.title;
    final button = Builder(
      key: item.key,
      builder: (context) {
        final theme = FluentTheme.of(context);
        return Semantics(
          selected: selected,
          child: SizedBox(
            width: compact ? 50 : double.infinity,
            child: AppButton(
              onPressed: item.enabled ? onTap ?? item.onTap : null,
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                shape: WidgetStatePropertyAll(
                  RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (selected) return theme.resources.subtleFillColorTertiary;
                  if (states.contains(WidgetState.hovered)) {
                    return theme.resources.subtleFillColorSecondary;
                  }
                  return Colors.transparent;
                }),
              ),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: compact ? 48 : 42),
                    child: compact
                        ? Center(child: item.icon)
                        : Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              children: [
                                ?item.icon,
                                const SizedBox(width: 10),
                                Expanded(
                                  child: DefaultTextStyle.merge(
                                    textAlign: TextAlign.left,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    child: title ?? const SizedBox.shrink(),
                                  ),
                                ),
                                if (item.trailing != null) item.trailing!,
                              ],
                            ),
                          ),
                  ),
                  if (selected ||
                      (_previousKey != null &&
                          item.key == ValueKey(_previousKey!)))
                    IgnorePointer(child: _indicator(context, item, selected)),
                ],
              ),
            ),
          ),
        );
      },
    );
    return compact && title is Text && title.data != null
        ? Tooltip(message: title.data!, child: button)
        : button;
  }

  @override
  Widget build(BuildContext context) {
    Widget groupContent(PaneItemExpander group, {VoidCallback? dismiss}) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: DefaultTextStyle.merge(
                style: FluentTheme.of(context).typography.caption,
                textAlign: TextAlign.left,
                child: group.title ?? const SizedBox.shrink(),
              ),
            ),
            for (final item in group.items.whereType<PaneItem>())
              _item(
                item,
                compact: false,
                onTap: dismiss == null
                    ? null
                    : () {
                        dismiss();
                        item.onTap?.call();
                      },
              ),
          ],
        );

    final maxWidth = (MediaQuery.sizeOf(context).width - 320).clamp(
      SidebarWidth.min,
      SidebarWidth.max,
    );
    final width = widget.collapsed
        ? 78.0
        : _expandedWidth.clamp(SidebarWidth.min, maxWidth);
    return MouseRegion(
      onHover: _showScrollbarOnMove,
      onExit: (_) => _hideScrollbar(),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: width),
        duration: _resizing || MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 200),
        curve: Curves.ease,
        builder: (context, animatedWidth, child) => SizedBox(
          width: animatedWidth,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRect(
                child: OverflowBox(
                  alignment: Alignment.centerLeft,
                  minWidth: width,
                  maxWidth: width,
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      scrollbars: _showScrollbars && animatedWidth == width,
                    ),
                    child: child!,
                  ),
                ),
              ),
              if (!widget.collapsed && animatedWidth == width)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: 8,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.resizeLeftRight,
                    child: GestureDetector(
                      key: const ValueKey('sidebar-resize-handle'),
                      behavior: HitTestBehavior.opaque,
                      dragStartBehavior: DragStartBehavior.down,
                      onHorizontalDragStart: (_) => setState(() {
                        _resizing = true;
                        _expandedWidth = width;
                      }),
                      onHorizontalDragUpdate: (details) => setState(() {
                        _expandedWidth = (_expandedWidth + details.delta.dx)
                            .clamp(SidebarWidth.min, maxWidth);
                      }),
                      onHorizontalDragEnd: (_) => _finishResize(),
                      onHorizontalDragCancel: _finishResize,
                    ),
                  ),
                ),
            ],
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient:
                widget.useLegacyTint &&
                    (!widget.frosted || widget.settingsHeadings.isNotEmpty) &&
                    !kIsWeb &&
                    Platform.isMacOS &&
                    FluentTheme.of(context).brightness == Brightness.dark
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.42, 1],
                    colors: [Color(0x001c4c46), Color(0x241c4c46)],
                  )
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            child: Column(
              children: [
                if (widget.settingsHeadings.isEmpty)
                  for (final item in widget.primary)
                    _item(item, compact: widget.collapsed),
                if (widget.settingsHeadings.isNotEmpty)
                  Expanded(
                    child: ListView(
                      key: const ValueKey('settings-sidebar-menu'),
                      padding: EdgeInsets.zero,
                      children: [
                        for (final item in widget.primary) ...[
                          if (!widget.collapsed)
                            if (item.key case ValueKey<String>(
                              value: final key,
                            ))
                              if (widget.settingsHeadings[key]
                                  case final heading?)
                                Padding(
                                  key: ValueKey('$key-group-heading'),
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    12,
                                    12,
                                    4,
                                  ),
                                  child: Text(
                                    heading,
                                    style: FluentTheme.of(context)
                                        .typography
                                        .caption,
                                  ),
                                ),
                          _item(item, compact: widget.collapsed),
                        ],
                      ],
                    ),
                  ),
                if (widget.settingsHeadings.isEmpty)
                  Expanded(
                    child: ListView(
                      primary: false,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      children: [
                        for (final (index, group) in widget.groups.indexed) ...[
                          if (index != 0 && !widget.collapsed) const Divider(),
                          if (widget.collapsed)
                            Center(
                              child: _CompactGroup(
                                key: _anchors.putIfAbsent(
                                  index,
                                  GlobalKey<_CompactGroupState>.new,
                                ),
                                alternateAt: (position) =>
                                    _targetAt(position, index),
                                trigger: (onTap) => KeyedSubtree(
                                  key: ValueKey('sidebar-group-$index'),
                                  child: _item(
                                    group,
                                    compact: true,
                                    onTap: onTap,
                                  ),
                                ),
                                content: (dismiss) =>
                                    groupContent(group, dismiss: dismiss),
                              ),
                            )
                          else
                            groupContent(group),
                        ],
                      ],
                    ),
                  ),
                if (widget.footer != null)
                  _item(widget.footer!, compact: widget.collapsed),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactGroup extends StatefulWidget {
  const _CompactGroup({
    super.key,
    required this.trigger,
    required this.content,
    required this.alternateAt,
  });

  final _CompactGroupState? Function(Offset) alternateAt;

  final Widget Function(VoidCallback) trigger;
  final Widget Function(VoidCallback) content;

  @override
  State<_CompactGroup> createState() => _CompactGroupState();
}

class _CompactGroupState extends State<_CompactGroup> {
  final _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (!mounted || !_controller.isAttached || _controller.isOpen) return;
    _CompactGroupState? next;
    final barrier = TapGestureRecognizer()
      ..onTapUp = (details) {
        next = widget.alternateAt(details.globalPosition);
        if (_controller.isOpen) _controller.close();
      };
    try {
      await _controller.showFlyout<void>(
        barrierRecognizer: barrier,
        placementMode: FlyoutPlacementMode.rightCenter,
        builder: (context) => FlyoutContent(
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(11),
          ),
          padding: const EdgeInsets.all(10),
          child: SizedBox(
            width: 226,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .65,
              ),
              child: SingleChildScrollView(
                child: widget.content(() => Flyout.of(context).close()),
              ),
            ),
          ),
        ),
      );
    } finally {
      barrier.dispose();
    }
    await next?._open();
  }

  @override
  Widget build(BuildContext context) =>
      FlyoutTarget(controller: _controller, child: widget.trigger(_open));
}
