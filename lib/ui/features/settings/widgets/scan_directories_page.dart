import 'package:fluent_ui/fluent_ui.dart';

import 'settings_glass_controls.dart';

import 'card_expander_item.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/utils/fn_data_convertor.dart';
import '../../../../providers/file_providers.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/providers.dart';
import '../../../shared/toast.dart';
import '../../../shared/nas/nas_directory_picker_dialog.dart';
import 'scan_folder_icon.dart';

class ScanDirectoriesPage extends ConsumerStatefulWidget {
  const ScanDirectoriesPage({super.key});

  @override
  ConsumerState<ScanDirectoriesPage> createState() =>
      _ScanDirectoriesPageState();
}

class _ScanDirectoriesPageState extends ConsumerState<ScanDirectoriesPage> {
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(thumbnailScanConfigControllerProvider).config.valueOrNull ==
          null) {
        ref.read(thumbnailScanConfigControllerProvider.notifier).load();
      }
    });
  }

  Future<void> _pick(Set<String> selection) async {
    final result = await showDialog<List<String>>(
      context: context,
      builder: (_) => NasDirectoryPickerDialog(initialSelection: selection),
    );
    if (result != null && mounted) await _save(result);
  }

  Future<void> _save(List<String> dirs) async {
    final state = ref.read(thumbnailScanConfigControllerProvider);
    final config = state.config.valueOrNull;
    if (config == null || state.isSaving) return;
    if (dirs.length == config.dirs.length &&
        dirs.toSet().containsAll(config.dirs)) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(thumbnailScanConfigControllerProvider.notifier);
    if (config.enabled && dirs.isEmpty) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            l10n.thumbnailScanDialogDirsRequired,
            type: ToastType.warning,
            category: 'thumbnail-scan-dirs',
          );
      return;
    }
    final ok = dirs.isEmpty
        ? await controller.save(enabled: false, cron: config.cron, dirs: dirs)
        : await controller.saveDirs(dirs: dirs);
    if (!ok && mounted) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            controller.actionError ?? l10n.thumbnailScanDialogSaveFailedGeneric,
            type: ToastType.failed,
            category: 'thumbnail-scan-save',
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(thumbnailScanConfigControllerProvider);
    final config = state.config.valueOrNull;
    final selected = config?.dirs.toSet() ?? <String>{};
    final editable = config != null && !state.isSaving;
    final authDirs = ref.watch(authorizedDirsProvider).valueOrNull;
    String displayPath(String path) =>
        FnDataConvertor.formatFileLocation(path, authDirs: authDirs);
    final visible = selected.where(
      (path) =>
          path.toLowerCase().contains(_query) ||
          displayPath(path).toLowerCase().contains(_query),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final search = SettingsGlassTextBox(
              inputKey: const ValueKey('scan-directories-search'),
              prefix: const Padding(
                padding: EdgeInsetsDirectional.only(start: 10),
                child: Icon(FluentIcons.search, size: 14),
              ),
              placeholder: l10n.settingsScanDirectoriesSearch,
              onChanged: (value) =>
                  setState(() => _query = value.trim().toLowerCase()),
            );
            final add = FilledButton(
              key: const ValueKey('scan-directories-picker'),
              onPressed: editable ? () => _pick(selected) : null,
              child: Text(l10n.thumbnailScanDialogDirsPick),
            );
            return constraints.maxWidth < 380
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [search, const SizedBox(height: 8), add],
                  )
                : Row(
                    children: [
                      Expanded(child: search),
                      const SizedBox(width: 12),
                      add,
                    ],
                  );
          },
        ),
        const SizedBox(height: 12),
        Text(l10n.settingsScanDirectoriesCount(selected.length)),
        const SizedBox(height: 12),
        if (selected.isEmpty) Text(l10n.thumbnailScanDialogDirsEmpty),
        for (final path in visible)
          SettingsCard.form(
            key: ValueKey('scan-directory-$path'),
            margin: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                const ScanFolderIcon(),
                const SizedBox(width: 12),
                Expanded(child: Text(displayPath(path))),
                Tooltip(
                  message: l10n.commonDelete,
                  child: MouseRegion(
                    cursor: editable
                        ? SystemMouseCursors.click
                        : MouseCursor.defer,
                    child: IconButton(
                      key: ValueKey('scan-directory-remove-$path'),
                      icon: const Icon(FluentIcons.delete),
                      onPressed: editable
                          ? () => _save(
                              selected.where((item) => item != path).toList(),
                            )
                          : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
