import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'settings_form_section.dart';

import '../../../settings/settings_page.dart';

import '../../../../data/models/fly_narwhal/index.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/danmu_source_config_controller.dart';
import '../../../../providers/providers.dart';
import '../../../shared/dialogs/app_dialog.dart';
import '../../../shared/toast.dart';
import 'settings_glass_controls.dart';

/// Management dialog for the third-party fallback danmu servers stored on the
/// fly-narwhal server: list with per-row enable toggle, add/edit via a
/// sub-dialog, delete behind a danger confirmation. The server is the single
/// source of truth — every mutation goes through [DanmuSourceConfigController]
/// and the list reloads afterwards.
class DanmuFallbackServersDialog extends ConsumerStatefulWidget {
  const DanmuFallbackServersDialog({super.key, this.inline = false});

  final bool inline;

  @override
  ConsumerState<DanmuFallbackServersDialog> createState() =>
      _DanmuFallbackServersDialogState();
}

class _DanmuFallbackServersDialogState
    extends ConsumerState<DanmuFallbackServersDialog> {
  @override
  void initState() {
    super.initState();
    // load() flips the provider state on its first line; doing that
    // synchronously in initState throws Riverpod's "modify a provider while
    // the widget tree is building" because the settings screen is already
    // watching this controller. Defer to after the frame, the same pattern the
    // settings screen uses for its initial load.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // A failed save leaves actionError behind, and the controller only
      // clears it when the next mutation starts — so without this the error
      // from a previous visit reappears on entry.
      ref.read(danmuSourceConfigControllerProvider.notifier).clearActionError();
      ref.read(danmuSourceConfigControllerProvider.notifier).load();
    });
  }

  /// Surfaces a failed mutation as a toast. Errors used to be rendered inline
  /// under the list, which read as a broken row rather than a rejected input.
  void _showActionError() {
    final message = ref
        .read(danmuSourceConfigControllerProvider.notifier)
        .actionError;
    if (message == null || message.isEmpty) return;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          message,
          type: ToastType.failed,
          category: 'danmu-source-config',
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(danmuSourceConfigControllerProvider);
    final servers = state.config.valueOrNull?.fallbackServers ?? const [];

    if (widget.inline) {
      if (state.config.isLoading && servers.isEmpty) {
        return const Center(child: ProgressRing());
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.loadError case final error?)
            InfoBar(title: Text(error), severity: InfoBarSeverity.error),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(
              key: const ValueKey('settings-danmu-fallback-add'),
              onPressed: state.isSaving ? null : () => _openEditor(null),
              child: Text(l10n.danmuSourceFallbackAdd),
            ),
          ),
          const SizedBox(height: 12),
          if (servers.isEmpty)
            SettingsFormSection(
              children: [
                Text(
                  l10n.danmuSourceFallbackEmpty,
                  key: const ValueKey('settings-danmu-fallback-empty'),
                ),
              ],
            ),
          for (final server in servers)
            SettingsFormSection(
              children: [_serverRow(l10n, server, state.isSaving)],
            ),
        ],
      );
    }
    return AppDialog(
      title: l10n.danmuSourceFallbackDialogTitle,
      constraints: const BoxConstraints(
        minWidth: 520,
        maxWidth: 560,
        maxHeight: 520,
      ),
      content: SizedBox(
        width: 520,
        child: state.config is AsyncLoading && servers.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: ProgressRing()),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.loadError != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(state.loadError!),
                    ),
                  if (servers.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          l10n.danmuSourceFallbackEmpty,
                          key: const ValueKey('settings-danmu-fallback-empty'),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ScrollbarTheme.merge(
                        data: const ScrollbarThemeData(
                          crossAxisMargin: -24,
                          hoveringCrossAxisMargin: -24,
                        ),
                        child: ListView.builder(
                          shrinkWrap: true,
                          padding: const EdgeInsets.only(right: 12),
                          itemCount: servers.length,
                          itemBuilder: (context, index) =>
                              _serverRow(l10n, servers[index], state.isSaving),
                        ),
                      ),
                    ),
                ],
              ),
      ),
      primaryButtonText: l10n.settingsAboutClose,
      tertiaryButtonText: l10n.danmuSourceFallbackAdd,
      onTertiaryPressed: () => _openEditor(null),
    );
  }

  Widget _serverRow(
    AppLocalizations l10n,
    DanmuFallbackServer server,
    bool isSaving,
  ) {
    final id = server.id;
    final displayName = (server.name?.isNotEmpty ?? false)
        ? server.name!
        : server.url;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if ((server.name?.isNotEmpty ?? false))
                  Text(
                    server.url,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: Colors.grey[100]),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SettingsGlassSwitch(
            key: ValueKey('settings-danmu-fallback-toggle-${id ?? server.url}'),
            semanticLabel: server.name,
            value: server.enabled,
            onChanged: isSaving || id == null
                ? null
                : (checked) => _toggle(server, checked),
            content: Text(
              server.enabled ? l10n.settingsAboutOpen : l10n.settingsAboutClose,
            ),
          ),
          const SizedBox(width: 4),
          MouseRegion(
            cursor: isSaving
                ? MouseCursor.defer
                : SystemMouseCursors.click,
            child: IconButton(
              key: ValueKey('settings-danmu-fallback-edit-${id ?? server.url}'),
              icon: const Icon(FluentIcons.edit, size: 15),
              onPressed: isSaving ? null : () => _openEditor(server),
            ),
          ),
          MouseRegion(
            cursor: isSaving || id == null
                ? MouseCursor.defer
                : SystemMouseCursors.click,
            child: IconButton(
              key: ValueKey(
                'settings-danmu-fallback-delete-${id ?? server.url}',
              ),
              icon: const Icon(FluentIcons.delete, size: 15),
              onPressed: isSaving || id == null
                  ? null
                  : () => _confirmDelete(server, id),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggle(DanmuFallbackServer server, bool enabled) async {
    final l10n = AppLocalizations.of(context);
    final ok = await ref
        .read(danmuSourceConfigControllerProvider.notifier)
        .toggleFallbackServer(server, enabled);
    if (!ok) {
      if (mounted) _showActionError();
      return;
    }
    if (!mounted) return;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          l10n.danmuSourceSaved,
          type: ToastType.success,
          category: 'danmu-source-config',
        );
  }

  Future<void> _confirmDelete(DanmuFallbackServer server, int id) async {
    final l10n = AppLocalizations.of(context);
    final name = (server.name?.isNotEmpty ?? false) ? server.name! : server.url;
    final confirmed = await showAppDialog<bool>(
      context: context,
      type: AppDialogType.danger,
      title: l10n.danmuSourceFallbackDeleteTitle,
      content: Text(l10n.danmuSourceFallbackDeleteMessage(name)),
      secondaryButtonText: l10n.commonCancel,
      primaryButtonText: l10n.danmuSourceDelete,
      primaryButtonType: AppDialogButtonType.danger,
      primaryResult: true,
      secondaryResult: false,
      autoDismiss: true,
    );
    if (confirmed != true) return;
    final ok = await ref
        .read(danmuSourceConfigControllerProvider.notifier)
        .deleteFallbackServer(id);
    if (!ok) {
      if (mounted) _showActionError();
      return;
    }
    if (!mounted) return;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          l10n.danmuSourceDeleted,
          type: ToastType.success,
          category: 'danmu-source-config',
        );
  }

  /// Add (server == null) or edit sub-dialog with name + url fields.
  Future<void> _openEditor(DanmuFallbackServer? server) async {
    if (widget.inline) {
      await context.push<bool>(
        Uri(
          path: SettingsPage.editServer.path,
          queryParameters: server?.id == null ? null : {'id': '${server!.id}'},
        ).toString(),
      );
      return;
    }
    await showDialog<bool>(
      context: context,
      builder: (_) => _FallbackServerForm(server: server),
    );
  }
}

class DanmuFallbackServerEditor extends ConsumerWidget {
  const DanmuFallbackServerEditor({super.key, this.id});

  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (id == null) return const _FallbackServerForm(inline: true);
    final config = ref.watch(danmuSourceConfigControllerProvider).config;
    if (config.isLoading && !config.hasValue) {
      return const Center(child: ProgressRing());
    }
    for (final server
        in config.valueOrNull?.fallbackServers ?? <DanmuFallbackServer>[]) {
      if ('${server.id}' == id) {
        return _FallbackServerForm(
          key: ValueKey(id),
          server: server,
          inline: true,
        );
      }
    }
    return Text(AppLocalizations.of(context).loadFailedTitle);
  }
}

class _FallbackServerForm extends ConsumerStatefulWidget {
  const _FallbackServerForm({super.key, this.server, this.inline = false});

  final DanmuFallbackServer? server;
  final bool inline;

  @override
  ConsumerState<_FallbackServerForm> createState() =>
      _FallbackServerFormState();
}

class _FallbackServerFormState extends ConsumerState<_FallbackServerForm> {
  late final nameController = TextEditingController(
    text: widget.server?.name ?? '',
  );
  late final urlController = TextEditingController(
    text: widget.server?.url ?? '',
  );
  final urlError = ValueNotifier<String?>(null);

  final _nameFocus = FocusNode();
  final _urlFocus = FocusNode();
  late DanmuFallbackServer? _saved = widget.server;
  Future<void> _pendingSave = Future<void>.value();
  bool _created = false;

  @override
  void initState() {
    super.initState();
    _nameFocus.addListener(() {
      if (!_nameFocus.hasFocus) _enqueueSave(urlField: false);
    });
    _urlFocus.addListener(() {
      if (!_urlFocus.hasFocus) _enqueueSave(urlField: true);
    });
  }

  void _enqueueSave({required bool urlField}) {
    final text = (urlField ? urlController : nameController).text.trim();
    final newName = nameController.text.trim();
    _pendingSave = _pendingSave.then((_) async {
      if (!_created) {
        await _save(urlField: urlField, text: text, newName: newName);
      }
    });
  }

  Future<void> _save({
    required bool urlField,
    required String text,
    required String newName,
  }) async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final server = _saved;
    if (server == null && !urlField) return;
    final name = (urlField && server != null)
        ? server.name
        : urlField
        ? newName
        : text;
    // Mirrors DanmuSourceConfigService.normalizeUrl: the server answers
    // "url must start with…" then "url host is invalid", so catching both
    // here saves a round-trip and keeps the failure next to the field.
    final url = urlField ? text : server!.url;
    if (server?.url == url && (server?.name ?? '') == (name ?? '')) return;
    if (url.isEmpty) {
      urlError.value = l10n.danmuSourceUrlRequired;
      return;
    }
    if (!(url.startsWith('http://') || url.startsWith('https://'))) {
      urlError.value = l10n.danmuSourceUrlInvalid;
      return;
    }
    if ((Uri.tryParse(url)?.host ?? '').isEmpty) {
      urlError.value = l10n.danmuSourceUrlMissingHost;
      return;
    }
    final candidate = DanmuFallbackServer(
      id: server?.id,
      name: name == null || name.isEmpty ? null : name,
      url: url,
      enabled: server?.enabled ?? true,
    );
    final ok = await ref
        .read(danmuSourceConfigControllerProvider.notifier)
        .saveFallbackServer(candidate);
    if (!ok) {
      // The editor stays open so the value can be corrected; the reason
      // goes to a toast rather than the settings list behind the dialog.
      if (mounted) {
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              l10n.loadFailedTitle,
              type: ToastType.failed,
              category: 'danmu-source-config',
            );
      }
      return;
    }
    if (!mounted) return;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          l10n.danmuSourceSaved,
          type: ToastType.success,
          category: 'danmu-source-config',
        );
    if (server == null) {
      _created = true;
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(true);
      }
    } else {
      _saved = candidate;
    }
  }

  @override
  void dispose() {
    _nameFocus.dispose();
    _urlFocus.dispose();
    nameController.dispose();
    urlController.dispose();
    urlError.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final server = widget.server;
    final fields = ValueListenableBuilder<String?>(
      valueListenable: urlError,
      builder: (context, urlErrorMessage, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.inline) Text(l10n.danmuSourceFallbackNameHint),
          SettingsGlassTextBox(
            inputKey: const ValueKey('settings-danmu-fallback-name-input'),
            controller: nameController,
            focusNode: _nameFocus,
            onTapOutside: (_) => _nameFocus.unfocus(),
            placeholder: l10n.danmuSourceFallbackNameHint,
          ),
          const SizedBox(height: 12),
          if (widget.inline) const Text('URL'),
          SettingsGlassTextBox(
            inputKey: const ValueKey('settings-danmu-fallback-url-input'),
            controller: urlController,
            focusNode: _urlFocus,
            onTapOutside: (_) => _urlFocus.unfocus(),
            // No placeholder: a pre-typed URL looks filled-in at a glance
            // and invites saving an accidental default.
            onChanged: (_) {
              if (urlError.value != null) urlError.value = null;
            },
          ),
          if (urlErrorMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(urlErrorMessage),
            ),
        ],
      ),
    );

    if (widget.inline) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsFormSection(children: [fields]),
        ],
      );
    }
    return AppDialog<bool>(
      title: server == null
          ? l10n.danmuSourceFallbackAdd
          : l10n.danmuSourceFallbackEdit,
      content: fields,
      secondaryButtonText: l10n.updateActionClose,
      secondaryResult: false,
    );
  }
}
