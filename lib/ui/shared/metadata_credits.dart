import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'dialogs/image_crop_dialog.dart';

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../providers/metadata.dart';
import 'common/fn_cached_image.dart';
import 'metadata_icon.dart';
import 'app_button.dart';
import 'dialogs/app_dialog.dart';

/// Editable cast and crew entries. Changes are drafts; the owner saves them.
/// Local avatar bytes are returned in `_pendingAvatar` and must be uploaded by
/// the owner before saving the metadata.
class MetadataCredits extends StatefulWidget {
  /// Creates the cast and crew editor.
  const MetadataCredits({
    super.key,
    required this.credits,
    required this.jobs,
    required this.disabled,
    required this.onChanged,
  });

  /// Current credit maps.
  final List<Map<String, dynamic>> credits;

  /// Available job identifiers.
  final List<String> jobs;

  /// Disables all editing interactions.
  final bool disabled;

  /// Receives a new list without mutating the input.
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  @override
  State<MetadataCredits> createState() => _MetadataCreditsState();
}

class _MetadataCreditsState extends State<MetadataCredits> {
  final _handles = <int, FocusNode>{};
  Timer? _scrollTimer;
  double _scrollDirection = 0;
  ScrollPosition? _position;
  static const _stride = 76.0;
  final _listKey = GlobalKey();
  Offset? _pointer;
  int? _dragging;
  int? _dragOver;

  List<Map<String, dynamic>> get _sorted {
    final result = widget.credits
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    result.sort(
      (a, b) =>
          ((a['order'] as num?) ?? 0).compareTo((b['order'] as num?) ?? 0),
    );
    return result;
  }

  void _emit(List<Map<String, dynamic>> values) => widget.onChanged([
    for (final (i, item) in values.indexed) {...item, 'order': i},
  ]);

  void _move(int from, int to) {
    final list = _sorted;
    if (widget.disabled ||
        from == to ||
        from < 0 ||
        to < 0 ||
        from >= list.length ||
        to >= list.length) {
      return;
    }
    list.insert(to, list.removeAt(from));
    _emit(list);
  }

  void _stopScroll() {
    _scrollTimer?.cancel();
    _scrollTimer = null;
    _scrollDirection = 0;
  }

  // The slot must stay fixed while neighbouring cards animate past the pointer.
  void _updateSlot() {
    final box = _listKey.currentContext?.findRenderObject();
    final pointer = _pointer;
    if (box is! RenderBox ||
        pointer == null ||
        _dragging == null ||
        widget.credits.isEmpty) {
      return;
    }
    final y = box.globalToLocal(pointer).dy;
    final slot = (y / _stride).floor().clamp(0, widget.credits.length - 1);
    if (slot != _dragOver) setState(() => _dragOver = slot);
  }

  double _top(int index) {
    final from = _dragging;
    final to = _dragOver;
    var slot = index;
    if (from != null && to != null) {
      if (index == from) {
        slot = to;
      } else if (index > from && index <= to) {
        slot--;
      } else if (index < from && index >= to) {
        slot++;
      }
    }
    return slot * _stride + 8;
  }

  void _trackDrag(Offset global) {
    _pointer = global;
    _updateSlot();
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) return;
    final box = scrollable.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final local = box.globalToLocal(global);
    if (local.dy < 0 || local.dy > box.size.height) {
      _stopScroll();
      return;
    }
    final direction = local.dy < 48
        ? -1.0
        : local.dy > box.size.height - 48
        ? 1.0
        : 0.0;
    if (direction == 0) {
      _stopScroll();
      return;
    }
    _position = scrollable.position;
    _scrollDirection = direction;
    _scrollTimer ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      final position = _position;
      if (position == null ||
          !position.hasPixels ||
          !position.hasContentDimensions) {
        return;
      }
      final next = (position.pixels + _scrollDirection * 8).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if (next == position.pixels) {
        _stopScroll();
        return;
      }
      position.jumpTo(next);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateSlot();
      });
    });
  }

  Future<void> _edit([int? index]) async {
    final values = _sorted;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _CreditDialog(
        jobs: widget.jobs,
        initial: index == null ? null : values[index],
      ),
    );
    if (!mounted || result == null || widget.disabled) return;
    final current = _sorted;
    if (index == null) {
      current.insert(0, result);
    } else if (index < current.length) {
      current[index] = result;
    }
    _emit(current);
  }

  @override
  void dispose() {
    _stopScroll();
    for (final node in _handles.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _sorted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: AppButton(
            key: const ValueKey('credit-add'),
            onPressed: widget.disabled ? null : () => _edit(),
            child: Text(_text(context, 'Add', '添加', '新增')),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            return DragTarget<int>(
              onWillAcceptWithDetails: (_) => !widget.disabled,
              onAcceptWithDetails: (details) {
                if (details.data != _dragging) return;
                final target = _dragOver ?? details.data;
                _move(details.data, target);
              },
              builder: (context, candidates, rejected) => SizedBox(
                key: _listKey,
                height: items.length * _stride,
                child: Stack(
                  children: [
                    for (final (index, item) in items.indexed)
                      AnimatedPositioned(
                        key: ValueKey('credit-position-$index'),
                        duration: _dragging == null
                            ? Duration.zero
                            : const Duration(milliseconds: 150),
                        curve: Curves.easeOut,
                        top: _top(index),
                        left: 0,
                        right: 0,
                        height: 68,
                        child: Opacity(
                          opacity: _dragging == index ? 0 : 1,
                          child: _CreditCard(
                            key: ValueKey('credit-row-$index'),
                            index: index,
                            item: item,
                            disabled: widget.disabled,
                            onEdit: () => _edit(index),
                            onDelete: () {
                              final list = _sorted..removeAt(index);
                              _emit(list);
                            },
                            bodyBuilder: (body) => Draggable<int>(
                              data: index,
                              axis: Axis.vertical,
                              hitTestBehavior: HitTestBehavior.opaque,
                              maxSimultaneousDrags: widget.disabled ? 0 : 1,
                              onDragStarted: () => setState(() {
                                _dragging = index;
                                _dragOver = index;
                              }),
                              onDragUpdate: (details) =>
                                  _trackDrag(details.globalPosition),
                              onDragEnd: (_) {
                                _pointer = null;
                                _stopScroll();
                                if (_dragging != null) {
                                  setState(() {
                                    _dragging = null;
                                    _dragOver = null;
                                  });
                                }
                              },
                              feedback: SizedBox(
                                width: constraints.maxWidth,
                                child: _CreditCard(
                                  key: const ValueKey('credit-drag-feedback'),
                                  index: index,
                                  item: item,
                                  disabled: true,
                                  onEdit: () {},
                                  onDelete: () {},
                                  bodyBuilder: (child) => child,
                                ),
                              ),
                              child: SizedBox(height: 68, child: body),
                            ),
                            handle: Focus(
                              focusNode: _handles.putIfAbsent(
                                index,
                                FocusNode.new,
                              ),
                              canRequestFocus: !widget.disabled,
                              onKeyEvent: (node, event) {
                                if (event is! KeyDownEvent) {
                                  return KeyEventResult.ignored;
                                }
                                final delta =
                                    event.logicalKey ==
                                        LogicalKeyboardKey.arrowUp
                                    ? -1
                                    : event.logicalKey ==
                                          LogicalKeyboardKey.arrowDown
                                    ? 1
                                    : 0;
                                if (delta == 0) return KeyEventResult.ignored;
                                final next = index + delta;
                                if (next >= 0 && next < items.length) {
                                  _move(index, next);
                                  final target = _handles[next];
                                  target?.requestFocus();
                                  if (target?.context case final handle?) {
                                    Scrollable.ensureVisible(
                                      handle,
                                      alignment: .5,
                                    );
                                  }
                                }
                                return KeyEventResult.handled;
                              },
                              child: HoverButton(
                                onPressed: widget.disabled
                                    ? null
                                    : () => _handles[index]?.requestFocus(),
                                cursor: widget.disabled
                                    ? MouseCursor.defer
                                    : SystemMouseCursors.move,
                                builder: (context, states) => Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(6),
                                    color: states.isHovered
                                        ? FluentTheme.of(context)
                                              .resources
                                              .subtleFillColorSecondary
                                        : null,
                                  ),
                                  key: ValueKey('credit-drag-$index'),
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  child: Icon(
                                    FluentIcons.global_nav_button,
                                    size: 16,
                                    color: Focus.of(context).hasFocus
                                        ? appDialogPrimaryColor
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

String _text(BuildContext context, String en, String zh, [String? hant]) {
  final locale = Localizations.localeOf(context);
  return locale.languageCode != 'zh'
      ? en
      : locale.scriptCode == 'Hant' ||
            locale.countryCode == 'TW' ||
            locale.countryCode == 'HK'
      ? hant ?? zh
      : zh;
}

String _job(AppLocalizations l, String job) => switch (job) {
  'Actor' => l.castRoleActor,
  'Director' => l.castRoleDirector,
  'Writer' || 'Screenplay' => l.castRoleWriter,
  'Producer' => l.castRoleProducer,
  _ => job,
};
String _identity(AppLocalizations l, Map<String, dynamic> item) {
  final job = '${item['job'] ?? ''}';
  final role = '${item['role'] ?? ''}'.trim();
  return job == 'Actor' && role.isNotEmpty
      ? l.castCharacter(role)
      : _job(l, job);
}

class _CreditCard extends StatelessWidget {
  const _CreditCard({
    super.key,
    required this.index,
    required this.item,
    required this.disabled,
    required this.onEdit,
    required this.onDelete,
    required this.bodyBuilder,
    this.handle,
  });
  final int index;
  final Map<String, dynamic> item;
  final bool disabled;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final Widget Function(Widget) bodyBuilder;
  final Widget? handle;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Container(
      height: 68,
      padding: const EdgeInsets.only(right: 8),
      decoration: BoxDecoration(
        color: FluentTheme.of(context).resources.subtleFillColorSecondary,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: MouseRegion(
              cursor: disabled
                  ? SystemMouseCursors.basic
                  : SystemMouseCursors.move,
              child: bodyBuilder(
                Row(
                  children: [
                    const SizedBox(width: 8),
                    handle ??
                        const SizedBox(
                          width: 28,
                          height: 48,
                          child: Icon(FluentIcons.global_nav_button, size: 16),
                        ),
                    const SizedBox(width: 10),
                    _Avatar(item: item, size: 52),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item['name'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _identity(l, item),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: FluentTheme.of(context).typography.body
                                ?.copyWith(
                                  color: FluentTheme.of(context)
                                      .resources
                                      .textFillColorSecondary,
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
          Semantics(
            label: _text(context, 'Edit', '编辑', '編輯'),
            child: MouseRegion(
              cursor: disabled
                  ? SystemMouseCursors.basic
                  : SystemMouseCursors.click,
              child: IconButton(
                key: ValueKey('credit-edit-$index'),
                icon: const MetadataIcon(FluentIcons.edit, size: 20),
                onPressed: disabled ? null : onEdit,
              ),
            ),
          ),
          Semantics(
            label: _text(context, 'Delete', '删除', '刪除'),
            child: MouseRegion(
              cursor: disabled
                  ? SystemMouseCursors.basic
                  : SystemMouseCursors.click,
              child: IconButton(
                key: ValueKey('credit-delete-$index'),
                icon: const MetadataIcon(FluentIcons.delete, size: 20),
                onPressed: disabled ? null : onDelete,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.item, required this.size});
  final Map<String, dynamic> item;
  final double size;
  @override
  Widget build(BuildContext context) {
    final bytes = item['_pendingAvatar'];
    final path = '${item['profile_path'] ?? ''}'.trim();
    final theme = FluentTheme.of(context);
    final fallback = Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? appDialogDarkSurfaceColor
            : theme.resources.cardBackgroundFillColorDefault,
        border: Border.all(color: theme.resources.controlStrokeColorDefault),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Image.asset(
        'assets/images/person_placeholder.png',
        width: size * .625,
        height: size * .625,
        fit: BoxFit.contain,
        color: theme.resources.textFillColorDisabled,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: size,
        height: size,
        color: FluentTheme.of(context).resources.subtleFillColorTertiary,
        child: bytes is Uint8List
            ? Image.memory(
                bytes,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              )
            : path.isEmpty
            ? fallback
            : FnCachedImage(
                posterPath: path,
                width: size * MediaQuery.devicePixelRatioOf(context),
                errorWidget: fallback,
                placeholder: fallback,
              ),
      ),
    );
  }
}

class _CreditDialog extends ConsumerStatefulWidget {
  const _CreditDialog({required this.jobs, this.initial});
  final List<String> jobs;
  final Map<String, dynamic>? initial;
  @override
  ConsumerState<_CreditDialog> createState() => _CreditDialogState();
}

class _CreditDialogState extends ConsumerState<_CreditDialog> {
  late Map<String, dynamic> person;
  late TextEditingController name;
  late TextEditingController role;
  String query = '';
  Timer? debounce;
  @override
  void initState() {
    super.initState();
    person = {...?widget.initial};
    person.putIfAbsent(
      'job',
      () => widget.jobs.contains('Actor')
          ? 'Actor'
          : widget.jobs.firstOrNull ?? 'Actor',
    );
    name = TextEditingController(text: '${person['name'] ?? ''}');
    role = TextEditingController(text: '${person['role'] ?? ''}');
  }

  @override
  void dispose() {
    debounce?.cancel();
    name.dispose();
    role.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'Images',
            extensions: ['jpg', 'jpeg', 'png', 'webp'],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > 5 * 1024 * 1024) throw const FormatException();
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      late final ui.Image source;
      try {
        source = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      try {
        if (!mounted) return;
        final size = applyBoxFit(
          BoxFit.cover,
          Size(source.width.toDouble(), source.height.toDouble()),
          const Size(2, 3),
        ).source;
        final png = await showDialog<Uint8List>(
          context: context,
          builder: (_) =>
              ImageCropDialog(image: source, outputs: {'2:3': size}),
        );
        if (mounted && png != null) {
          setState(() => person['_pendingAvatar'] = png);
        }
      } finally {
        source.dispose();
      }
    } catch (_) {
      if (mounted) {
        final l = AppLocalizations.of(context);
        await showDialog<void>(
          context: context,
          builder: (context) => AppDialog<void>(
            title: l.metadataCast,
            content: Text(l.libraryCoverInvalidImage),
            primaryButtonText: l.commonConfirm,
            onPrimaryPressed: () => Navigator.pop(context),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final results = query.isEmpty
        ? null
        : ref.watch(metadataPeopleProvider(query));
    final job = '${person['job']}';
    return AppDialog<Map<String, dynamic>>(
      title: widget.initial == null
          ? _text(context, 'Add person', '添加人物', '新增人物')
          : _text(context, 'Edit person', '编辑人物', '編輯人物'),
      content: SizedBox(
        width: 600,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_text(context, 'Name', '姓名')),
                  const SizedBox(height: 6),
                  TextBox(
                    key: const ValueKey('credit-name'),
                    controller: name,
                    placeholder: _text(
                      context,
                      'Search or create a person',
                      '搜索或创建人物',
                      '搜尋或建立人物',
                    ),
                    onChanged: (value) {
                      debounce?.cancel();
                      person['person_guid'] = '';
                      person.remove('_pendingAvatar');
                      person['profile_path'] = '';
                      debounce = Timer(const Duration(milliseconds: 250), () {
                        if (mounted) setState(() => query = value.trim());
                      });
                      setState(() {});
                    },
                  ),
                  if (query.isNotEmpty)
                    SizedBox(
                      height: 110,
                      child: results!.when(
                        loading: () => const Center(child: ProgressRing()),
                        error: (error, _) => Text('$error'),
                        data: (people) => ListView(
                          children: [
                            AppButton(
                              key: const ValueKey('credit-create'),
                              onPressed: () => setState(() {
                                person['person_guid'] = '';
                                person['profile_path'] = '';
                                query = '';
                              }),
                              child: Text(
                                '${_text(context, 'Create', '创建', '建立')} ${name.text.trim()}',
                              ),
                            ),
                            for (final p in people)
                              AppButton(
                                key: ValueKey('credit-person-${p['guid']}'),
                                onPressed: () => setState(() {
                                  name.text = '${p['name'] ?? ''}';
                                  person['person_guid'] = p['guid'] ?? '';
                                  person['profile_path'] = p['profile'] ?? '';
                                  person.remove('_pendingAvatar');
                                  query = '';
                                }),
                                child: Text('${p['name'] ?? ''}'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(_text(context, 'Job', '职务', '職務')),
                  const SizedBox(height: 6),
                  Clickable(
                    child: ComboBox<String>(
                      key: const ValueKey('credit-job'),
                      value: job,
                      items: [
                        for (final j in <String>{...widget.jobs, job})
                          ComboBoxItem(
                            value: j,
                            child: Clickable(child: Text(_job(l, j))),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => person['job'] = value);
                        }
                      },
                    ),
                  ),
                  if (job == 'Actor') ...[
                    const SizedBox(height: 12),
                    Text(_text(context, 'Role', '角色')),
                    const SizedBox(height: 6),
                    TextBox(
                      key: const ValueKey('credit-role'),
                      controller: role,
                      maxLength: 100,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 24),
            Column(
              children: [
                _Avatar(item: person, size: 144),
                if ('${person['person_guid'] ?? ''}'.isEmpty)
                  AppButton(
                    key: const ValueKey('credit-avatar'),
                    onPressed: _pick,
                    child: Text(_text(context, 'Upload image', '上传图片', '上傳圖片')),
                  ),
              ],
            ),
          ],
        ),
      ),
      constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
      secondaryButtonText: _text(context, 'Cancel', '取消'),
      onSecondaryPressed: () => Navigator.pop(context),
      primaryButtonText: _text(context, 'Confirm', '确定', '確定'),
      primaryEnabled: name.text.trim().isNotEmpty,
      onPrimaryPressed: () => Navigator.pop(context, {
        ...person,
        'name': name.text.trim(),
        'person_guid': person['person_guid'] ?? '',
        'profile_path': person['profile_path'] ?? '',
        'role': job == 'Actor' ? role.text.trim() : '',
      }),
    );
  }
}
