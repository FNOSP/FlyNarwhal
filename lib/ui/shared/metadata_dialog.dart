import 'package:fly_narwhal/data/models/home_models.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_result.dart';
import '../../domain/entities/media_type.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../providers/global_refresh.dart';
import '../../providers/metadata.dart';
import '../../providers/providers.dart';
import 'dialogs/app_dialog.dart';
import 'metadata_images.dart';
import 'toast.dart';

/// Builds item actions using the page context, not the transient flyout route.
List<MenuFlyoutItem> metadataActions(
  BuildContext page,
  BuildContext menu,
  String guid,
  String? type,
) {
  final kind = MediaType.tryParse(type);
  if (guid.isEmpty ||
      kind == null ||
      kind == MediaType.liveChannel ||
      ProviderScope.containerOf(
            page,
            listen: false,
          ).read(userInfoProvider).valueOrNull?.isAdmin !=
          1) {
    return [];
  }
  final strings = AppLocalizations.of(page);
  return [
    for (final edit in [false, true])
      MenuFlyoutItem(
        key: ValueKey('metadata-${edit ? 'edit' : 'refresh'}-$guid'),
        leading: Icon(edit ? FluentIcons.edit : FluentIcons.refresh, size: 16),
        text: Text(edit ? strings.metadataEdit : strings.folderRefreshMetadata),
        onPressed: () {
          Flyout.of(menu).close();
          showDialog<void>(
            context: page,
            barrierDismissible: false,
            builder: (_) => MetadataDialog(guid, kind, edit),
          );
        },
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
            : Flexible(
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
                    ToggleSwitch(
                      key: const ValueKey('metadata-lock-all'),
                      checked: form.locked,
                      onChanged: busy
                          ? null
                          : (v) => setState(() => form.lockAll(v)),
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
                          child: RadioButton<bool>(
                            key: ValueKey('metadata-missing-$value'),
                            value: value,
                            enabled: !busy,
                            content: Text(
                              value ? l.metadataMissing : l.metadataReplace,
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
                    : Button(
                        onPressed: load,
                        child: Text('$error\n${l.homeRetryLoad}'),
                      ),
              )
            : SingleChildScrollView(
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
                      (f) =>
                          !const ['posters', 'backdrops', 'logos'].contains(f),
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
      'title': '${l.metadataTitle} *',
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
    if (field == 'genres' || field == 'production_countries') {
      final selected = List<Object>.from(value ?? const []);
      final options =
          ref.watch(metadataTagsProvider(field)).valueOrNull ??
          <Object, String>{};
      child = Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (field == 'genres')
            IconButton(
              icon: const Icon(FluentIcons.add),
              onPressed: disabled
                  ? null
                  : () async {
                      final name = await showDialog<String>(
                        context: context,
                        builder: (_) => const _AddName(person: false),
                      );
                      if (name == null || !context.mounted) return;
                      final id =
                          options.entries
                              .where((e) => e.value == name)
                              .firstOrNull
                              ?.key ??
                          name;
                      if (!selected.contains(id)) update(selected..add(id));
                    },
            ),
          for (final id in selected)
            Button(
              onPressed: disabled ? null : () => update(selected..remove(id)),
              child: Text('${options[id] ?? id}  ×'),
            ),
          if (options.keys.any((id) => !selected.contains(id)))
            ComboBox<Object>(
              placeholder: Text('+ $label'),
              items: [
                for (final entry in options.entries)
                  if (!selected.contains(entry.key))
                    ComboBoxItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: disabled
                  ? null
                  : (v) {
                      if (v != null) update(selected..add(v));
                    },
            ),
        ],
      );
    } else if (field == 'content_rating') {
      child = ComboBox<String>(
        value: value ?? '',
        items: [
          for (final option in <String>{
            '',
            value ?? '',
            ...List<String>.from(
              form.values['content_rating_opts'] ?? const [],
            ),
          })
            ComboBoxItem(
              value: option,
              child: Text(option.isEmpty ? '—' : option),
            ),
        ],
        onChanged: disabled ? null : update,
      );
    } else if (field == 'credits') {
      final credits = List<Map<String, dynamic>>.from(value ?? const []);
      final jobs = List<String>.from(form.values['job_types_opts'] ?? const []);
      void saveCredits() {
        for (final (index, person) in credits.indexed) {
          person['order'] = index;
        }
        update(credits);
      }

      child = Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              icon: const Icon(FluentIcons.add),
              onPressed: disabled || jobs.isEmpty
                  ? null
                  : () async {
                      final person = await showDialog<Map<String, dynamic>>(
                        context: context,
                        builder: (_) => const _AddName(person: true),
                      );
                      if (person == null || !context.mounted) return;
                      credits.add({
                        'name': person['name'],
                        'profile_path': person['profile'] ?? '',
                        'person_guid': person['guid'] ?? '',
                        'job': jobs.contains('Actor') ? 'Actor' : jobs.first,
                        'role': '',
                      });
                      saveCredits();
                    },
            ),
          ),
          for (final (index, person) in credits.indexed)
            Padding(
              key: ObjectKey(person),
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      person['name'] ?? '',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Expanded(
                    child: ComboBox<String>(
                      value: person['job'],
                      items: [
                        for (final job in <String>{
                          ...jobs,
                          if (person['job'] != null) person['job'],
                        })
                          ComboBoxItem(
                            value: job,
                            child: Text(switch (job) {
                              'Actor' => l.castRoleActor,
                              'Director' => l.castRoleDirector,
                              'Writer' || 'Screenplay' => l.castRoleWriter,
                              'Producer' => l.castRoleProducer,
                              _ => job,
                            }),
                          ),
                      ],
                      onChanged: disabled
                          ? null
                          : (job) {
                              if (job != null) {
                                person['job'] = job;
                                update(credits);
                              }
                            },
                    ),
                  ),
                  Expanded(
                    child: TextFormBox(
                      initialValue: person['role'] ?? '',
                      enabled: !disabled && person['job'] == 'Actor',
                      maxLength: 100,
                      onChanged: (role) {
                        person['role'] = role;
                        update(credits);
                      },
                    ),
                  ),
                  for (final delta in [-1, 1])
                    IconButton(
                      icon: Icon(delta < 0 ? FluentIcons.up : FluentIcons.down),
                      onPressed:
                          disabled ||
                              index + delta < 0 ||
                              index + delta >= credits.length
                          ? null
                          : () {
                              credits.insert(
                                index + delta,
                                credits.removeAt(index),
                              );
                              saveCredits();
                            },
                    ),
                  IconButton(
                    icon: const Icon(FluentIcons.delete),
                    onPressed: disabled
                        ? null
                        : () {
                            credits.removeAt(index);
                            saveCredits();
                          },
                  ),
                ],
              ),
            ),
        ],
      );
    } else {
      final overview = field == 'overview';
      final box = TextFormBox(
        padding: overview
            ? const EdgeInsetsDirectional.fromSTEB(10, 5, 2, 6)
            : kTextBoxPadding,
        key: ValueKey('metadata-$field'),
        initialValue: value?.toString() ?? '',
        enabled: !disabled,
        placeholder: field.endsWith('_date') ? 'YYYY-MM-DD' : null,
        minLines: overview ? 6 : 1,
        maxLines: overview ? 6 : 1,
        maxLength: overview
            ? 5000
            : field == 'title'
            ? 2000
            : null,
        onChanged: update,
      );
      child = overview
          ? ScrollConfiguration(
              behavior: const _OverviewScrollBehavior(),
              child: box,
            )
          : box;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: FluentTheme.of(context).typography.bodyStrong),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: child),
              const SizedBox(width: 10),
              IconButton(
                key: ValueKey('metadata-lock-$field'),
                icon: Icon(
                  locked ? FluentIcons.lock : FluentIcons.unlock,
                  size: 18,
                  color: locked ? FluentTheme.of(context).accentColor : null,
                ),
                onPressed: disabled
                    ? null
                    : () {
                        form.values['${field}_locked'] = !locked;
                        changed();
                      },
              ),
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

class _AddName extends ConsumerStatefulWidget {
  const _AddName({required this.person});
  final bool person;
  @override
  ConsumerState<_AddName> createState() => _AddNameState();
}

class _AddNameState extends ConsumerState<_AddName> {
  String name = '';
  String query = '';
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final results = query.isEmpty
        ? null
        : ref.watch(metadataPeopleProvider(query));
    void search() => setState(() => query = name);
    return AppDialog<Object>(
      title: widget.person ? l.metadataCast : l.filterRowGenre,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextBox(
            autofocus: true,
            maxLength: widget.person ? 2000 : 30,
            onChanged: (v) => setState(() {
              name = v.trim();
              query = '';
            }),
            onSubmitted: widget.person ? (_) => search() : null,
            suffix: widget.person
                ? IconButton(
                    icon: const Icon(FluentIcons.search),
                    onPressed: search,
                  )
                : null,
          ),
          if (results != null)
            Flexible(
              child: results.when(
                loading: () => const ProgressRing(),
                error: (e, _) =>
                    Text(e is FailureInfo ? e.displayMessage : '$e'),
                data: (people) => ListView.builder(
                  shrinkWrap: true,
                  itemCount: people.length,
                  itemBuilder: (context, index) => Button(
                    onPressed: () => Navigator.of(context).pop(people[index]),
                    child: Text(people[index]['name'] ?? ''),
                  ),
                ),
              ),
            ),
        ],
      ),
      primaryButtonText: widget.person
          ? '+ ${l.metadataCast}'
          : l.commonConfirm,
      primaryEnabled: name.isNotEmpty,
      secondaryButtonText: l.commonCancel,
      onSecondaryPressed: () => Navigator.pop(context),
      onClose: () => Navigator.pop(context),
      onPrimaryPressed: () =>
          Navigator.of(context).pop(widget.person ? {'name': name} : name),
    );
  }
}
