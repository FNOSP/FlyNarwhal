import 'dart:io' show Platform;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../domain/entities/search_result_type.dart';

import '../../../../data/models/home_models.dart';
import '../../../../data/storage/shortcut_settings_store.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/providers.dart';
import '../../../shared/overlay_glass.dart';
import '../search_view_model.dart';
import 'search_result_dropdown.dart';
import '../../../shared/g2_corner.dart';

/// Capsule-shaped search box placed in the title bar center.
/// Replicates Compose CapsuleSearchBox: expands on focus, shows a dropdown
/// of results with category tabs, supports keyboard navigation, and navigates
/// to the matching detail page on selection.
class CapsuleSearchBox extends ConsumerStatefulWidget {
  final double collapsedWidth;
  final double expandedWidth;
  final double height;
  final String? placeholder;
  final FocusNode? focusNode;
  final VoidCallback? onDismissed;

  /// Local destinations keyed by route. Null keeps the media search behavior.
  final Map<String, String>? localDestinations;

  const CapsuleSearchBox({
    super.key,
    this.collapsedWidth = 130,
    this.expandedWidth = 480,
    this.height = 32,
    this.placeholder,
    this.focusNode,
    this.onDismissed,
    this.localDestinations,
  });

  @override
  ConsumerState<CapsuleSearchBox> createState() => _CapsuleSearchBoxState();
}

class _CapsuleSearchBoxState extends ConsumerState<CapsuleSearchBox>
    implements TextSelectionGestureDetectorBuilderDelegate {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _internalFocusNode = FocusNode();
  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode;
  final OverlayPortalController _overlayController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();

  // A bare EditableText only wires caret-placement taps (and an internal
  // long-press); drag-to-select, double-tap word selection and shift-click
  // range extension live in the TextSelectionGestureDetector that TextField
  // builds around its inner EditableText. Replicate that wiring here so the
  // capsule supports mouse text selection like a normal desktop text field.
  @override
  final GlobalKey<EditableTextState> editableTextKey =
      GlobalKey<EditableTextState>();
  late final TextSelectionGestureDetectorBuilder
  _selectionGestureDetectorBuilder = TextSelectionGestureDetectorBuilder(
    delegate: this,
  );

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => true;

  bool _isFocused = false;
  bool _isHovered = false;
  bool _isInteractingWithDropdown = false;

  // Category tabs mirroring Compose tabs. The tab identity is the stable ASCII
  // [_tabAll]/[_tabMovie]/... value; labels are resolved for display only, so
  // filtering and selection never depend on the localized text.
  static const String _tabAll = 'all';
  static const String _tabMovie = 'movie';
  static const String _tabTv = 'tv';
  static const String _tabLive = 'live';
  static const String _tabPerson = 'person';
  static const String _tabOther = 'other';

  static const List<String> _tabIds = [
    _tabAll,
    _tabMovie,
    _tabTv,
    _tabLive,
    _tabPerson,
    _tabOther,
  ];

  static String _tabLabel(AppLocalizations l10n, String tabId) {
    switch (tabId) {
      case _tabMovie:
        return l10n.searchTabMovie;
      case _tabTv:
        return l10n.searchTabTv;
      case _tabLive:
        return l10n.searchTabLiveChannel;
      case _tabPerson:
        return l10n.searchTabPerson;
      case _tabOther:
        return l10n.searchTabOther;
      case _tabAll:
      default:
        return l10n.searchTabAll;
    }
  }

  String _selectedTab = _tabAll;
  int _selectedIndex = -1;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant CapsuleSearchBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode == widget.focusNode) return;
    (oldWidget.focusNode ?? _internalFocusNode).removeListener(_onFocusChange);
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    // Never leave the window stuck non-movable if the capsule unmounts while
    // hovered (e.g. navigating into the player right after hovering).
    _setNativeWindowMovable(true);
    _focusNode.removeListener(_onFocusChange);
    _internalFocusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    final focused = _focusNode.hasFocus;
    if (focused == _isFocused) return;
    if (!focused && _isInteractingWithDropdown) {
      _focusNode.requestFocus();
      return;
    }
    setState(() => _isFocused = focused);
    if (focused) {
      _showDropdownIfNeeded();
    } else {
      // Collapse and clear on blur, like Compose collapseOnBlur
      _controller.clear();
      _clearMediaSearch();
      _selectedTab = _tabAll;
      _selectedIndex = -1;
      _overlayController.hide();
    }
  }

  void _clearMediaSearch() {
    if (widget.localDestinations == null) {
      ref.read(searchProvider.notifier).clearSearch();
    }
  }

  List<MapEntry<String, String>> _localResults() {
    final query = _controller.text.trim().toLowerCase();
    if (query.isEmpty) return const [];
    return widget.localDestinations!.entries
        .where((entry) => entry.value.toLowerCase().contains(query))
        .toList();
  }

  void _openLocalDestination(String path) {
    _dismiss();
    context.go(path);
  }

  void _onTextChanged(String value) {
    if (widget.localDestinations == null) {
      ref.read(searchProvider.notifier).search(value);
    }
    _selectedIndex = value.trim().isEmpty ? -1 : 0;
    _showDropdownIfNeeded();
    setState(() {});
  }

  // macOS keeps the native title bar drag strip (top ~28px) active even with
  // a hidden title bar, and on macOS 26 it drags the window even when the
  // hit view reports mouseDownCanMoveWindow == false. The capsule overlaps
  // that strip, so drag-to-select text turned into moving the window. While
  // the pointer hovers the capsule, mark the window non-movable to suppress
  // the native drag; window dragging from the caption is unaffected because
  // DragToMoveArea is never hit while the capsule is hovered.
  static const MethodChannel _windowChannel = MethodChannel(
    'fly_narwhal/window',
  );

  void _setNativeWindowMovable(bool movable) {
    if (kIsWeb || !Platform.isMacOS) return;
    _windowChannel
        .invokeMethod<void>('setWindowMovable', {'movable': movable})
        .catchError((Object _) {});
  }

  void _showDropdownIfNeeded() {
    final hasQuery = _controller.text.trim().isNotEmpty;
    final hasResults =
        widget.localDestinations == null || _localResults().isNotEmpty;
    if (_isFocused && hasQuery && hasResults) {
      if (!_overlayController.isShowing) {
        _overlayController.show();
      }
    } else {
      if (_overlayController.isShowing) {
        _overlayController.hide();
      }
    }
  }

  List<MediaItem> _filterItems(List<MediaItem> all) {
    if (_selectedTab == _tabAll) return all;
    return all.where((item) {
      final resultType = SearchResultType.tryParse(item.type);
      switch (_selectedTab) {
        case _tabMovie:
          return resultType == SearchResultType.movie;
        case _tabTv:
          return resultType == SearchResultType.tv;
        case _tabLive:
          return resultType == SearchResultType.liveChannel;
        case _tabPerson:
          return resultType == SearchResultType.person;
        case _tabOther:
          return resultType != SearchResultType.movie &&
              resultType != SearchResultType.tv &&
              resultType != SearchResultType.liveChannel &&
              resultType != SearchResultType.person;
        default:
          return true;
      }
    }).toList();
  }

  void _endDropdownPointerInteraction() {
    _isInteractingWithDropdown = false;
  }

  void _beginDropdownPointerInteraction() {
    _isInteractingWithDropdown = true;
  }

  void _dismiss() {
    _isInteractingWithDropdown = false;
    _controller.clear();
    _clearMediaSearch();
    _selectedTab = _tabAll;
    _selectedIndex = -1;
    _overlayController.hide();
    _focusNode.unfocus();
    widget.onDismissed?.call();
  }

  // Navigate to the detail page matching the item type, like Compose navigateToSearchItem.
  void _navigateToSearchItem(MediaItem item) {
    final guid = item.guid.trim();
    if (guid.isEmpty) return;
    final currentPath = GoRouterState.of(context).uri.toString();
    String? target;
    switch (SearchResultType.tryParse(item.type)) {
      case SearchResultType.movie:
      case SearchResultType.video:
        target = '/movie/$guid';
        break;
      case SearchResultType.tv:
        target = '/tv/$guid';
        break;
      case SearchResultType.person:
        target = '/person/$guid';
        break;
      case SearchResultType.liveChannel:
        target = '/live/$guid';
        break;
      default:
        target = null;
    }
    if (target == null) return;
    _dismiss();
    ref.read(navigationStackProvider.notifier).pushPath(currentPath);
    if (SearchResultType.tryParse(item.type) == SearchResultType.liveChannel) {
      ref.read(navigationStackProvider.notifier).playerSourcePath = currentPath;
    }
    // Push (instead of go) so the source page stays mounted under the detail
    // or live player page and keeps its scroll position on return.
    context.push(target);
  }

  /// Whether an IME composition (preedit) is currently active in the field.
  ///
  /// While composing, the arrow keys belong to the input method's candidate
  /// list: the OS keeps them for the IME and Flutter forwards them here anyway,
  /// so consuming them would page the dropdown instead of the candidates.
  bool get _isImeComposing {
    final value = editableTextKey.currentState?.currentTextEditingValue;
    return value != null && !value.composing.isCollapsed;
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    // Leave every key to the IME while a composition is in flight, so its
    // candidate list keeps ↑/↓, Tab and Enter. Typing Latin text with an IME
    // active is unaffected: a direct keystroke ends the composition before the
    // key reaches us, so composing is collapsed by the time the list would move.
    if (_isImeComposing) {
      return KeyEventResult.ignored;
    }
    if (widget.localDestinations != null) {
      final shortcuts = ref.read(shortcutSettingsStoreProvider);
      if (shortcuts.matches(event, ShortcutActionId.searchExit)) {
        _dismiss();
        return KeyEventResult.handled;
      }
      final results = _localResults();
      if (!_isFocused || results.isEmpty) return KeyEventResult.ignored;
      final index = _selectedIndex.clamp(0, results.length - 1);
      if (shortcuts.matches(event, ShortcutActionId.searchNext)) {
        setState(() => _selectedIndex = (index + 1) % results.length);
      } else if (shortcuts.matches(event, ShortcutActionId.searchPrev)) {
        setState(() => _selectedIndex = (index - 1) % results.length);
      } else if (shortcuts.matches(event, ShortcutActionId.searchSelect)) {
        _openLocalDestination(results[index].key);
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    final searchState = ref.read(searchProvider);
    final items = _filterItems(searchState.results);
    final dropdownVisible = _isFocused && _controller.text.trim().isNotEmpty;

    final shortcutStore = ref.read(shortcutSettingsStoreProvider);

    if (shortcutStore.matches(event, ShortcutActionId.searchExit)) {
      _dismiss();
      return KeyEventResult.handled;
    }
    if (shortcutStore.matches(event, ShortcutActionId.searchSwitchTab)) {
      final currentIndex = _tabIds.indexOf(_selectedTab);
      setState(() {
        _selectedTab = _tabIds[(currentIndex + 1) % _tabIds.length];
        final filteredItemsAfterTabSwitch = _filterItems(searchState.results);
        _selectedIndex = filteredItemsAfterTabSwitch.isEmpty ? -1 : 0;
      });
      return KeyEventResult.handled;
    }
    if (!dropdownVisible || items.isEmpty) {
      return KeyEventResult.ignored;
    }
    if (shortcutStore.matches(event, ShortcutActionId.searchNext)) {
      setState(() {
        _selectedIndex = _selectedIndex < 0
            ? 0
            : (_selectedIndex + 1) % items.length;
      });
      return KeyEventResult.handled;
    }
    if (shortcutStore.matches(event, ShortcutActionId.searchPrev)) {
      setState(() {
        _selectedIndex = _selectedIndex < 0
            ? items.length - 1
            : (_selectedIndex - 1 + items.length) % items.length;
      });
      return KeyEventResult.handled;
    }
    if (shortcutStore.matches(event, ShortcutActionId.searchSelect)) {
      final item = items.length > _selectedIndex && _selectedIndex >= 0
          ? items[_selectedIndex]
          : null;
      if (item != null) {
        _navigateToSearchItem(item);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  Widget _buildLocalDropdown() {
    final results = _localResults();
    if (results.isEmpty) return const SizedBox.shrink();
    final list = ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 280),
      child: ListView(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        primary: false,
        children: [
          for (final (index, result) in results.indexed)
            ListTile(
              cursor: SystemMouseCursors.click,
              tileColor:
                  index == _selectedIndex.clamp(0, results.length - 1)
                  ? WidgetStateColor.resolveWith(
                      (_) =>
                          FluentTheme.of(context).resources
                              .subtleFillColorSecondary,
                    )
                  : null,
              title: Text(result.value, textAlign: TextAlign.start),
              onPressed: () => _openLocalDestination(result.key),
            ),
        ],
      ),
    );
    return TapRegion(
      groupId: EditableText,
      child: Listener(
        onPointerDown: (_) => _beginDropdownPointerInteraction(),
        onPointerUp: (_) => _endDropdownPointerInteraction(),
        onPointerCancel: (_) => _endDropdownPointerInteraction(),
        child: OverlayGlass.of(context)
            ? PopoverGlass(
                radius: 8,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: DefaultTextStyle.merge(
                    style: FluentTheme.of(context).typography.body,
                    child: list,
                  ),
                ),
              )
            : FlyoutContent(padding: const EdgeInsets.all(8), child: list),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final l10n = AppLocalizations.of(context);
    final searchState = widget.localDestinations == null
        ? ref.watch(searchProvider)
        : null;

    // The capsule sits in the title bar, above the MediaQuery that carries the
    // font-size setting, so its own text scales by hand via WindowCaption's
    // textScaleFactor. Scale the fixed widths by the same factor to keep the
    // placeholder from being clipped at larger text sizes.
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    // Below 1.0 the width must not shrink with the text: the placeholder sits
    // in fixed trailing chrome (icon + gap + padding) that the scale does not
    // touch, so a shrunken capsule clips the tail of the localized string.
    final widthScale = textScale < 1.0 ? 1.0 : textScale;
    final width =
        (_isFocused ? widget.expandedWidth : widget.collapsedWidth) *
        widthScale;
    final showBackground = _isHovered || _isFocused;
    final backgroundColor = showBackground
        ? theme.resources.controlFillColorDefault
        : Colors.transparent;
    final borderColor = Colors.grey.withValues(alpha: 0.4);

    return OverlayPortal(
      controller: _overlayController,
      overlayChildBuilder: (context) {
        final items = searchState == null
            ? const <MediaItem>[]
            : _filterItems(searchState.results);
        return Positioned(
          width: widget.expandedWidth * textScale,
          child: CompositedTransformFollower(
            link: _layerLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomCenter,
            followerAnchor: Alignment.topCenter,
            offset: const Offset(0, 6),
            child: Align(
              alignment: Alignment.topCenter,
              child: searchState == null
                  ? _buildLocalDropdown()
                  : SearchResultDropdown(
                      width: widget.expandedWidth * textScale,
                      isLoading: searchState.isLoading,
                      hasSearched: searchState.hasSearched,
                      tabs: [for (final id in _tabIds) _tabLabel(l10n, id)],
                      selectedTab: _tabLabel(l10n, _selectedTab),
                      onTabSelected: (label) {
                        // The dropdown only knows display labels; map the tapped label
                        // back to its stable tab identity.
                        final tabId = _tabIds.firstWhere(
                          (id) => _tabLabel(l10n, id) == label,
                          orElse: () => _tabAll,
                        );
                        setState(() {
                          _selectedTab = tabId;
                          final filtered = _filterItems(searchState.results);
                          _selectedIndex = filtered.isEmpty ? -1 : 0;
                        });
                      },
                      items: items,
                      selectedIndex: _selectedIndex,
                      onPointerInteractionStart:
                          _beginDropdownPointerInteraction,
                      onPointerInteractionEnd: _endDropdownPointerInteraction,
                      onItemSelected: _navigateToSearchItem,
                    ),
            ),
          ),
        );
      },
      child: CompositedTransformTarget(
        link: _layerLink,
        child: Focus(
          onKeyEvent: _onKeyEvent,
          child: MouseRegion(
            cursor: SystemMouseCursors.text,
            onEnter: (_) {
              setState(() => _isHovered = true);
              _setNativeWindowMovable(false);
            },
            onExit: (_) {
              setState(() => _isHovered = false);
              _setNativeWindowMovable(true);
            },
            child: TextFieldTapRegion(
              child: GestureDetector(
                onTap: () => editableTextKey.currentState?.requestKeyboard(),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  width: width,
                  height: widget.height,
                  decoration: g2Decoration(
                    color: backgroundColor,
                    borderRadius: BorderRadius.circular(widget.height / 2),
                    side: BorderSide(color: borderColor, width: 1),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      Icon(
                        FluentIcons.search,
                        size: 14,
                        color: theme.resources.textFillColorTertiary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            if (_controller.text.isEmpty)
                              IgnorePointer(
                                child: Text(
                                  widget.placeholder ?? l10n.searchPlaceholder,
                                  maxLines: 1,
                                  overflow: TextOverflow.clip,
                                  style: theme.typography.caption?.copyWith(
                                    color:
                                        theme.resources.textFillColorSecondary,
                                  ),
                                ),
                              ),
                            _selectionGestureDetectorBuilder
                                .buildGestureDetector(
                                  key: const ValueKey('search-capsule-input'),
                                  behavior: HitTestBehavior.translucent,
                                  child: EditableText(
                                    key: editableTextKey,
                                    controller: _controller,
                                    focusNode: _focusNode,
                                    onChanged: _onTextChanged,
                                    maxLines: 1,
                                    style:
                                        theme.typography.caption?.copyWith(
                                          color: theme
                                              .resources
                                              .textFillColorPrimary,
                                        ) ??
                                        TextStyle(
                                          color: theme
                                              .resources
                                              .textFillColorPrimary,
                                          fontSize: 12,
                                        ),
                                    cursorColor:
                                        theme.resources.textFillColorPrimary,
                                    backgroundCursorColor:
                                        theme.resources.textFillColorTertiary,
                                    selectionColor: overlayAccentColor(
                                      context,
                                      fallback: const Color(0xFF2173DF),
                                    ).withValues(alpha: 0.25),
                                  ),
                                ),
                          ],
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
}
