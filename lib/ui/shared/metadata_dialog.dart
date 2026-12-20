import 'package:fly_narwhal/data/models/home_models.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../core/network/api_result.dart';
import '../../domain/entities/media_type.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../providers/global_refresh.dart';
import '../../providers/metadata.dart';
import '../../providers/providers.dart';
import 'app_button.dart';
import 'dialogs/app_dialog.dart';
import 'manage_versions_dialog.dart';
import 'metadata_credits.dart';
import 'metadata_icon.dart';
import 'metadata_images.dart';
import 'semi_icons.dart';
import 'toast.dart';

class _MetadataMenuItem extends MenuFlyoutItem {
  _MetadataMenuItem({
    required super.key,
    required super.leading,
    required super.text,
    required super.onPressed,
  });

  @override
  Widget build(BuildContext context) =>
      Clickable(enabled: onPressed != null, child: super.build(context));
}

/// Builds item actions using the page context, not the transient flyout route.
List<MenuFlyoutItem> metadataActions(
  BuildContext page,
  BuildContext menu,
  String guid,
  String? type, {
  VoidCallback? onMatched,
}) {
  return [
    for (final entry in _metadataActionEntries(
      page,
      guid,
      type,
      onMatched: onMatched,
    ))
      _MetadataMenuItem(
        key: entry.key,
        leading: entry.leading,
        text: Text(entry.label),
        onPressed: () {
          Flyout.of(menu).close();
          entry.onPressed();
        },
      ),
  ];
}

/// Builds the same admin metadata actions as [metadataActions] for a
/// liquid glass [GlassMenu], which closes itself after a tap.
List<GlassMenuItem> metadataGlassActions(
  BuildContext page,
  String guid,
  String? type, {
  VoidCallback? onMatched,
}) {
  return [
    for (final entry in _metadataActionEntries(
      page,
      guid,
      type,
      onMatched: onMatched,
    ))
      GlassMenuItem(
        key: entry.key,
        icon: entry.leading,
        title: entry.label,
        onTap: entry.onPressed,
      ),
  ];
}

typedef _MetadataActionEntry = ({
  Key key,
  Widget leading,
  String label,
  VoidCallback onPressed,
});

List<_MetadataActionEntry> _metadataActionEntries(
  BuildContext page,
  String guid,
  String? type, {
  VoidCallback? onMatched,
}) {
  final kind = MediaType.tryParse(type);
  if (guid.isEmpty ||
      kind == null ||
      kind == MediaType.liveChannel ||
      ProviderScope.containerOf(
            page,
            listen: false,
          ).read(userInfoProvider).valueOrNull?.isAdmin !=
          1) {
    return const [];
  }
  final strings = AppLocalizations.of(page);
  final iconColor = FluentTheme.of(page).typography.body?.color;
  return [
    if (kind == MediaType.movie || kind == MediaType.video)
      (
        key: ValueKey('manual-match-$guid'),
        leading: SemiIcons.manualMatch(color: iconColor),
        label: strings.manualMatchMovie,
        onPressed: () => openManualMatch(page, guid, onMatched: onMatched),
      ),
    for (final edit in [false, true])
      (
        key: ValueKey('metadata-${edit ? 'edit' : 'refresh'}-$guid'),
        leading: edit
            ? SemiIcons.editMetadata(color: iconColor)
            : SemiIcons.refreshMetadata(color: iconColor),
        label: edit ? strings.metadataEdit : strings.folderRefreshMetadata,
        onPressed: () => showDialog<void>(
          context: page,
          barrierDismissible: false,
          builder: (_) => MetadataDialog(guid, kind, edit),
        ),
      ),
  ];
}

/// Item editor or refresh confirmation, presented as a modal route.
class MetadataDialog extends ConsumerStatefulWidget {
  /// Opens the editor when [edit] is true, otherwise selects a refresh mode.
  const MetadataDialog(this.guid, this.type, this.edit, {super.key});

  /// Stable media item identifier.
  final String guid;

  /// Determines the editable field set.
  final MediaType type;

  /// Whether this dialog edits item data.
  final bool edit;
  @override
  ConsumerState<MetadataDialog> createState() => _MetadataDialogState();
}

class _MetadataDialogState extends ConsumerState<MetadataDialog> {
  final images = GlobalKey<MetadataImagesState>();
  MetadataDraft? draft;
  final editor = GlobalKey<FormState>();
  bool missing = false;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    if (widget.edit) load();
  }

  Future<void> load() async {
    setState(() => error = null);
    try {
      final data =
          (await ref
                  .read(mediaRemoteDataSourceProvider)
                  .getEditDetail(widget.guid))
              .getOrThrow();
      if (mounted) setState(() => draft = MetadataDraft(widget.type, data));
    } catch (e) {
      if (mounted) {
        setState(() => error = e is FailureInfo ? e.displayMessage : '$e');
      }
    }
  }

  Future<void> submit() async {
    if (busy) return;
    final l = AppLocalizations.of(context);
    final form = draft;
    final source = ref.read(mediaRemoteDataSourceProvider);
    final toast = ref.read(toastManagerProvider.notifier);
    if (form != null) {
      final invalid = editor.currentState?.validateGranularly();
      if (invalid != null && invalid.isNotEmpty) {
        await Scrollable.ensureVisible(invalid.first.context, alignment: .3);
        return;
      }
    }
    if (form != null && (!form.valid || !form.validDates)) {
      toast.showToast(
        !form.valid ? l.metadataInvalid : l.metadataInvalidDate,
        type: ToastType.failed,
      );
      return;
    }
    setState(() => busy = true);
    try {
      if (widget.edit) {
        if (form == null) return;
        await ref.read(prepareMetadataProvider)(form);
        if (!mounted) return;
        await images.currentState?.uploadPending();
        if (!mounted) return;
        (await source.saveEditDetail(widget.guid, form.payload())).getOrThrow();
      } else {
        (await source.refreshItemMetadata(
          widget.guid,
          missingOnly: missing,
        )).getOrThrow();
      }
      if (!mounted) return;
      final manager = ref.read(globalRefreshManagerProvider);
      toast.showToast(
        widget.edit ? l.metadataSaved : l.metadataStarted,
        type: widget.edit ? ToastType.success : ToastType.info,
      );
      Navigator.of(context).pop();
      if (!widget.edit) await Future<void>.delayed(const Duration(seconds: 1));
      await manager.requestRefresh(
        metadata: ItemMetadataUpdate(widget.guid, form?.payload()),
      );
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast.showToast(
          e is FailureInfo ? e.displayMessage : '$e',
          type: ToastType.failed,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final form = draft;
    void close() => Navigator.of(context).pop();
    return PopScope(
      canPop: !busy,
      child: AppDialog<void>(
        constraints: BoxConstraints(
          maxWidth: widget.edit ? 720 : 450,
          maxHeight: 740,
        ),
        title: widget.edit ? l.metadataEdit : l.folderRefreshMetadata,
        onClose: busy ? null : close,
        primaryButtonText: widget.edit ? l.commonConfirm : l.metadataRefresh,
        secondaryButtonText: l.commonCancel,
        primaryEnabled: !busy && (!widget.edit || form != null),
        secondaryEnabled: !busy,
        onPrimaryPressed: submit,
        onSecondaryPressed: close,
        actionLeading: form == null
            ? null
            : Expanded(
                flex: 4,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        l.metadataLock,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Clickable(
                      enabled: !busy,
                      child: ToggleSwitch(
                        key: const ValueKey('metadata-lock-all'),
                        checked: form.locked,
                        onChanged: busy
                            ? null
                            : (v) => setState(() => form.lockAll(v)),
                      ),
                    ),
                  ],
                ),
              ),
        content: !widget.edit
            ? SingleChildScrollView(
                child: RadioGroup<bool>(
                  groupValue: missing,
                  onChanged: (v) => setState(() => missing = v ?? false),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.metadataDescription),
                      const SizedBox(height: 24),
                      Text(
                        l.metadataMethod,
                        style: FluentTheme.of(context).typography.bodyStrong,
                      ),
                      for (final value in [false, true])
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Clickable(
                            enabled: !busy,
                            child: RadioButton<bool>(
                              key: ValueKey('metadata-missing-$value'),
                              value: value,
                              enabled: !busy,
                              content: Text(
                                value ? l.metadataMissing : l.metadataReplace,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              )
            : form == null
            ? Center(
                child: error == null
                    ? const ProgressRing()
                    : AppButton(
                        onPressed: load,
                        child: Text('$error\n${l.homeRetryLoad}'),
                      ),
              )
            : Form(
                key: editor,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(right: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MetadataImages(
                        key: images,
                        values: form.values,
                        fields: form.fields
                            .where(
                              const ['posters', 'backdrops', 'logos'].contains,
                            )
                            .toList(),
                        guid: widget.guid,
                        type: widget.type.value,
                        disabled: busy,
                        onChanged: (key, value) {
                          if (!mounted) return;
                          setState(() {
                            if (busy) {
                              form.values[key] = value;
                            } else {
                              form.change(key, value);
                            }
                          });
                        },
                      ),
                      for (final field in form.fields.where(
                        (f) => !const [
                          'posters',
                          'backdrops',
                          'logos',
                        ].contains(f),
                      ))
                        _Field(
                          key: ValueKey(field),
                          field: field,
                          form: form,
                          disabled: busy,
                          changed: () => setState(() {}),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _Field extends ConsumerWidget {
  const _Field({
    super.key,
    required this.field,
    required this.form,
    required this.disabled,
    required this.changed,
  });
  final String field;
  final MetadataDraft form;
  final bool disabled;
  final VoidCallback changed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final label = {
      'title': l.metadataTitle,
      'overview': l.metadataOverview,
      'rating': l.metadataRating,
      'air_date': l.metadataAir,
      'first_air_date': l.metadataFirst,
      'last_air_date': l.metadataLast,
      'production_countries': l.metadataCountry,
      'genres': l.filterRowGenre,
      'content_rating': l.metadataClassification,
      'credits': l.metadataCast,
    }[field]!;
    final locked = form.values['${field}_locked'] == true;
    final value = form.values[field];
    void update(Object? v) {
      form.change(field, v);
      changed();
    }

    final Widget child;
    if (field == 'credits') {
      child = MetadataCredits(
        credits: List<Map<String, dynamic>>.from(value ?? const []),
        jobs: List<String>.from(form.values['job_types_opts'] ?? const []),
        disabled: disabled,
        onChanged: update,
      );
    } else if (field.endsWith('_date')) {
      final date = DateTime.tryParse('$value');
      final today = DateTime.now();
      child = FormField<String>(
        key: ValueKey('metadata-$field-$value'),
        initialValue: value as String?,
        validator: (v) {
          if (v == null || v.isEmpty) return null;
          if (date == null) return l.metadataInvalidDate;
          if (date.isAfter(today)) return l.metadataFutureDate;
          if (field == 'last_air_date' && !form.validDates) {
            return l.metadataInvalidDate;
          }
          return null;
        },
        builder: (state) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DateField(
              field: field,
              date: date,
              disabled: disabled,
              onChanged: update,
            ),
            if (state.errorText case final message?)
              Text(
                message,
                style: const TextStyle(color: appDialogDangerColor),
              ),
          ],
        ),
      );
    } else if (field == 'genres' ||
        field == 'production_countries' ||
        field == 'content_rating') {
      final single = field == 'content_rating';
      final options = single
          ? <Object, String>{
              for (final name in List<String>.from(
                form.values['content_rating_opts'] ?? const [],
              ))
                name: name,
            }
          : ref.watch(metadataTagsProvider(field)).valueOrNull ??
                <Object, String>{};
      child = _MetadataSelector(
        field: field,
        label: label,
        options: options,
        selected: single
            ? [if (value is String && value.isNotEmpty) value]
            : List<Object>.from(value ?? const []),
        disabled: disabled,
        onChanged: (v) => update(single ? v.firstOrNull ?? '' : v),
      );
    } else {
      child = _MetadataInput(
        field: field,
        initial: value?.toString() ?? '',
        disabled: disabled,
        onChanged: update,
      );
    }
    final lock = Clickable(
      enabled: !disabled,
      child: IconButton(
        key: ValueKey('metadata-lock-$field'),
        icon: MetadataIcon(
          locked ? FluentIcons.lock : FluentIcons.unlock,
          size: 20,
          color: locked ? appDialogPrimaryColor : null,
        ),
        onPressed: disabled
            ? null
            : () {
                form.values['${field}_locked'] = !locked;
                changed();
              },
      ),
    );
    final heading = Text.rich(
      TextSpan(
        text: label,
        children: [
          if (field == 'title')
            const TextSpan(
              text: ' *',
              style: TextStyle(color: appDialogDangerColor),
            ),
        ],
      ),
      style: FluentTheme.of(context).typography.bodyStrong,
    );
    if (field == 'credits') {
      return Padding(
        padding: const EdgeInsets.only(top: 28),
        child: Stack(
          children: [
            child,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [heading, const SizedBox(width: 10), lock],
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          heading,
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: child),
              const SizedBox(width: 10),
              lock,
            ],
          ),
        ],
      ),
    );
  }
}

// TextBox padding surrounds both the scrollbar and its editable viewport.
class _OverviewScrollBehavior extends FluentScrollBehavior {
  const _OverviewScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => super.buildScrollbar(
    context,
    Padding(padding: const EdgeInsets.only(right: 12), child: child),
    details,
  );
}

class _MetadataInput extends StatefulWidget {
  const _MetadataInput({
    required this.field,
    required this.initial,
    required this.disabled,
    required this.onChanged,
  });
  final String field, initial;
  final bool disabled;
  final ValueChanged<String> onChanged;
  @override
  State<_MetadataInput> createState() => _MetadataInputState();
}

class _MetadataInputState extends State<_MetadataInput> {
  late final controller = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    final overview = field == 'overview';
    final rating = field == 'rating';
    final l = AppLocalizations.of(context);
    Widget buildBox(bool showClear) => TextFormBox(
      controller: controller,
      padding: overview
          ? const EdgeInsetsDirectional.fromSTEB(10, 5, 2, 6)
          : kTextBoxPadding,
      key: ValueKey('metadata-$field'),
      enabled: !widget.disabled,
      minLines: overview ? 6 : 1,
      maxLines: overview ? 6 : 1,
      maxLength: overview
          ? 5000
          : rating
          ? 6
          : 2000,
      keyboardType: rating
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      autovalidateMode: AutovalidateMode.onUnfocus,
      validator: (v) {
        final text = v?.trim() ?? '';
        if (field == 'title' && text.isEmpty) return l.metadataRequired;
        if (!rating || text.isEmpty) return null;
        final number = double.tryParse(text);
        if (number == null || !number.isFinite || number < .1 || number > 10) {
          return l.metadataRange;
        }
        if (!RegExp(r'^\d+(\.\d)?$').hasMatch(text)) return l.metadataDecimal;
        return null;
      },
      suffix:
          overview || controller.text.isEmpty || widget.disabled || !showClear
          ? null
          : _ClearField(
              field: field,
              onClear: () {
                controller.clear();
                widget.onChanged('');
              },
            ),
      onChanged: widget.onChanged,
    );
    if (!overview) return _HoverField(builder: buildBox);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ScrollConfiguration(
          behavior: const _OverviewScrollBehavior(),
          child: buildBox(false),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 8, top: 3),
          child: Text(
            '${controller.text.characters.length}/5000',
            style: FluentTheme.of(context).typography.caption,
          ),
        ),
      ],
    );
  }
}

class _MetadataSelector extends StatefulWidget {
  const _MetadataSelector({
    required this.field,
    required this.label,
    required this.options,
    required this.selected,
    required this.disabled,
    required this.onChanged,
  });
  final String field, label;
  final Map<Object, String> options;
  final List<Object> selected;
  final bool disabled;
  final ValueChanged<List<Object>> onChanged;
  @override
  State<_MetadataSelector> createState() => _MetadataSelectorState();
}

class _MetadataSelectorState extends State<_MetadataSelector> {
  final flyout = FlyoutController();
  @override
  void dispose() {
    flyout.dispose();
    super.dispose();
  }

  void open() {
    if (flyout.isOpen) return;
    var query = '';
    final l = AppLocalizations.of(context);
    final current = [...widget.selected];
    final single = widget.field == 'content_rating';
    flyout.showFlyout<void>(
      placementMode: FlyoutPlacementMode.bottomLeft,
      builder: (menu) => StatefulBuilder(
        builder: (context, refresh) {
          final options = <Object, String>{
            for (final id in current) id: widget.options[id] ?? '$id',
            ...widget.options,
          };
          final matches = options.entries
              .where(
                (item) =>
                    item.value.toLowerCase().contains(query.toLowerCase()),
              )
              .toList();
          void choose(Object id) {
            if (!mounted || widget.disabled) return;
            if (single) {
              widget.onChanged([id]);
              Flyout.of(menu).close();
              return;
            }
            refresh(() {
              if (!current.remove(id)) current.add(id);
            });
            widget.onChanged([...current]);
          }

          return FlyoutContent(
            child: SizedBox(
              width: 280,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextBox(
                    autofocus: true,
                    key: ValueKey('metadata-filter-${widget.field}'),
                    placeholder: l.shortcutsSearch,
                    maxLength: widget.field == 'genres' ? 30 : null,
                    onChanged: (v) => refresh(() => query = v.trim()),
                  ),
                  if (widget.field == 'genres' &&
                      query.isNotEmpty &&
                      !options.values.any(
                        (v) => v.toLowerCase() == query.toLowerCase(),
                      ))
                    AppButton(
                      onPressed: () => choose(query),
                      child: Text('${l.metadataCreateGenre}$query'),
                    ),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: matches.length,
                        itemBuilder: (context, index) {
                          final entry = matches[index];
                          return HoverButton(
                            cursor: SystemMouseCursors.click,
                            onPressed: () => choose(entry.key),
                            builder: (context, states) => Container(
                              color: states.isHovered
                                  ? FluentTheme.of(context)
                                        .resources
                                        .subtleFillColorSecondary
                                  : null,
                              padding: const EdgeInsets.all(8),
                              child: Row(
                                children: [
                                  Expanded(child: Text(entry.value)),
                                  if (current.contains(entry.key))
                                    const Icon(
                                      FluentIcons.check_mark,
                                      size: 14,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.selected;
    return FlyoutTarget(
      controller: flyout,
      child: _PickerField(
        field: 'select-${widget.field}',
        clearKey: widget.field,
        disabled: widget.disabled,
        hasValue: current.isNotEmpty,
        text: current.isEmpty
            ? widget.label
            : current.map((id) => widget.options[id] ?? '$id').join(' · '),
        icon: FluentIcons.chevron_down,
        onOpen: open,
        onClear: () => widget.onChanged([]),
      ),
    );
  }
}

class _DateField extends StatefulWidget {
  const _DateField({
    required this.field,
    required this.date,
    required this.disabled,
    required this.onChanged,
  });
  final String field;
  final DateTime? date;
  final bool disabled;
  final ValueChanged<String> onChanged;
  @override
  State<_DateField> createState() => _DateFieldState();
}

class _DateFieldState extends State<_DateField> {
  final controller = FlyoutController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void open() {
    if (controller.isOpen) return;
    final today = DateTime.now();
    controller.showFlyout<void>(
      builder: (context) => FlyoutContent(
        child: CalendarView(
          initialStart: widget.date?.isAfter(today) == true
              ? null
              : widget.date,
          minDate: DateTime(1),
          maxDate: today,
          onSelectionChanged: (selection) {
            if (selection.startDate case final d?) {
              Flyout.of(context).close();
              widget.onChanged(DateFormat('yyyy-MM-dd').format(d));
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FlyoutTarget(
    controller: controller,
    child: _PickerField(
      field: widget.field,
      clearKey: widget.field,
      disabled: widget.disabled,
      hasValue: widget.date != null,
      text: widget.date == null
          ? 'YYYY-MM-DD'
          : DateFormat('yyyy-MM-dd').format(widget.date!),
      icon: FluentIcons.calendar,
      onOpen: open,
      onClear: () => widget.onChanged(''),
    ),
  );
}

class _PickerField extends StatelessWidget {
  const _PickerField({
    required this.field,
    required this.clearKey,
    required this.disabled,
    required this.hasValue,
    required this.text,
    required this.icon,
    required this.onOpen,
    required this.onClear,
  });
  final String field, clearKey, text;
  final bool disabled, hasValue;
  final IconData icon;
  final VoidCallback onOpen, onClear;
  @override
  Widget build(BuildContext context) => _HoverField(
    builder: (active) {
      final clear = active && hasValue && !disabled;
      return Stack(
        alignment: Alignment.centerRight,
        children: [
          AppButton(
            key: ValueKey('metadata-$field'),
            onPressed: disabled ? null : onOpen,
            child: Row(
              children: [
                Expanded(child: Text(text)),
                SizedBox(width: 20, child: clear ? null : Icon(icon, size: 14)),
              ],
            ),
          ),
          if (clear) _ClearField(field: clearKey, onClear: onClear),
        ],
      );
    },
  );
}

class _ClearField extends StatelessWidget {
  const _ClearField({required this.field, required this.onClear});
  final String field;
  final VoidCallback onClear;
  @override
  Widget build(BuildContext context) => Semantics(
    label: AppLocalizations.of(context).metadataClear,
    child: Clickable(
      child: IconButton(
        key: ValueKey('metadata-clear-$field'),
        icon: Icon(
          FluentIcons.error_badge,
          size: 14,
          color: FluentTheme.of(context).resources.textFillColorSecondary,
        ),
        onPressed: onClear,
      ),
    ),
  );
}

class _HoverField extends StatefulWidget {
  const _HoverField({required this.builder});
  final Widget Function(bool active) builder;
  @override
  State<_HoverField> createState() => _HoverFieldState();
}

class _HoverFieldState extends State<_HoverField> {
  bool hovered = false, focused = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => hovered = true),
    onExit: (_) => setState(() => hovered = false),
    child: Focus(
      canRequestFocus: false,
      onFocusChange: (v) => setState(() => focused = v),
      child: widget.builder(hovered || focused),
    ),
  );
}
