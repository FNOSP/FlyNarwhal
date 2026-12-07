import 'package:fluent_ui/fluent_ui.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../shared/nas/nas_directory_picker_dialog.dart';

class ScanDirectoriesPage extends StatefulWidget {
  const ScanDirectoriesPage({super.key, required this.initialSelection});

  final Set<String> initialSelection;

  @override
  State<ScanDirectoriesPage> createState() => _ScanDirectoriesPageState();
}

class _ScanDirectoriesPageState extends State<ScanDirectoriesPage> {
  late Set<String> _selected = {...widget.initialSelection};
  String _query = '';
  bool _edited = false;

  @override
  void didUpdateWidget(covariant ScanDirectoriesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_edited) _selected = {...widget.initialSelection};
  }

  Future<void> _pick() async {
    final result = await showDialog<List<String>>(
      context: context,
      builder: (_) => NasDirectoryPickerDialog(initialSelection: _selected),
    );
    if (result == null || !mounted) return;
    setState(() {
      _edited = true;
      _selected = result.toSet();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final visible = _selected.where(
      (path) => path.toLowerCase().contains(_query),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextBox(
          key: const ValueKey('scan-directories-search'),
          placeholder: l10n.settingsScanDirectoriesSearch,
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.settingsScanDirectoriesCount(_selected.length)),
            Button(
              key: const ValueKey('scan-directories-picker'),
              onPressed: _pick,
              child: Text(l10n.thumbnailScanDialogDirsPick),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_selected.isEmpty) Text(l10n.thumbnailScanDialogDirsEmpty),
        for (final path in visible)
          Card(
            key: ValueKey('scan-directory-$path'),
            margin: const EdgeInsets.only(bottom: 8),
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            child: Row(
              children: [
                const Icon(FluentIcons.folder),
                const SizedBox(width: 12),
                Expanded(child: Text(path)),
                Tooltip(
                  message: l10n.commonDelete,
                  child: IconButton(
                    icon: const Icon(FluentIcons.remove),
                    onPressed: () => setState(() {
                      _edited = true;
                      _selected.remove(path);
                    }),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            key: const ValueKey('scan-directories-confirm'),
            onPressed: () => Navigator.of(context).pop(_selected.toList()),
            child: Text(l10n.commonConfirm),
          ),
        ),
      ],
    );
  }
}
