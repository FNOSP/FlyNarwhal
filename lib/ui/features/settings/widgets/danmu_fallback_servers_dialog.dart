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
          ToggleSwitch(
            key: ValueKey('settings-danmu-fallback-toggle-${id ?? server.url}'),
            checked: server.enabled,
            onChanged: isSaving || id == null
                ? null
                : (checked) => _toggle(server, checked),
            content: Text(
              server.enabled ? l10n.settingsAboutOpen : l10n.settingsAboutClose,
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            key: ValueKey('settings-danmu-fallback-edit-${id ?? server.url}'),
            icon: const Icon(FluentIcons.edit, size: 15),
            onPressed: isSaving ? null : () => _openEditor(server),
          ),
          IconButton(
            key: ValueKey('settings-danmu-fallback-delete-${id ?? server.url}'),
            icon: const Icon(FluentIcons.delete, size: 15),
            onPressed: isSaving || id == null
                ? null
                : () => _confirmDelete(server, id),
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
    if (config.isLoading) return const Center(child: ProgressRing());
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

  @override
  void dispose() {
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
          TextBox(
            key: const ValueKey('settings-danmu-fallback-name-input'),
            controller: nameController,
            placeholder: l10n.danmuSourceFallbackNameHint,
            // Faded placeholder (matches the settings page's other fields)
            // so an untouched field doesn't read as already filled.
            placeholderStyle: TextStyle(color: Colors.grey[130]),
          ),
          const SizedBox(height: 12),
          if (widget.inline) const Text('URL'),
          TextBox(
            key: const ValueKey('settings-danmu-fallback-url-input'),
            controller: urlController,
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
    Future<void> save() async {
      // Mirrors DanmuSourceConfigService.normalizeUrl: the server answers
      // "url must start with…" then "url host is invalid", so catching both
      // here saves a round-trip and keeps the failure next to the field.
      final url = urlController.text.trim();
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
        name: nameController.text.trim().isEmpty
            ? null
            : nameController.text.trim(),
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
      if (context.mounted) Navigator.of(context).pop(true);
    }

    if (widget.inline) {
      final saving = ref.watch(danmuSourceConfigControllerProvider).isSaving;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsFormSection(children: [fields]),
          SettingsFormActions(
            primary: FilledButton(
              onPressed: saving ? null : save,
              child: Text(saving ? l10n.commonLoading : l10n.danmuSourceSave),
            ),
          ),
        ],
      );
    }
    return AppDialog<bool>(
      title: server == null
          ? l10n.danmuSourceFallbackAdd
          : l10n.danmuSourceFallbackEdit,
      content: fields,
      secondaryButtonText: l10n.commonCancel,
      primaryButtonText: l10n.danmuSourceSave,
      secondaryResult: false,
      onPrimaryPressed: save,
    );
  }
}
