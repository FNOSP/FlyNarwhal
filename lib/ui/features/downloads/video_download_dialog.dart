import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/providers.dart';
import '../../../providers/video_downloads.dart';
import '../../shared/app_button.dart';
import '../../shared/dialogs/app_dialog.dart';
import '../../shared/toast.dart';

// Consent belongs to this installation, not a particular server or account.
const _consentKey = 'video_download_disclaimer_accepted_v1';

/// Prompts once per installation before querying or downloading a video.
Future<void> showVideoDownloadDialog(
  BuildContext context,
  WidgetRef ref, {
  required String itemGuid,
  required String mediaGuid,
  required String title,
  required String fileName,
}) async {
  final l10n = AppLocalizations.of(context);
  final prefs = ref.read(sharedPreferencesProvider);
  try {
    if (prefs.getBool(_consentKey) != true) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (_) => AppDialog<bool>(
          title: l10n.videoDownloadDisclaimer,
          content: SingleChildScrollView(child: Text(l10n.videoDownloadTerms)),
          primaryKey: const ValueKey('video-download-agree'),
          primaryButtonText: l10n.videoDownloadAgree,
          primaryResult: true,
          secondaryKey: const ValueKey('video-download-cancel'),
          secondaryButtonText: l10n.commonCancel,
          secondaryResult: false,
        ),
      );
      if (accepted != true || !context.mounted) return;
      await prefs.setBool(_consentKey, true);
      if (!context.mounted) return;
    }
    final manager = ref.read(videoDownloadsProvider);
    final quality = await showDialog<String>(
      context: context,
      builder: (_) => _QualityPicker(
        title: title,
        load: () => manager.qualities(itemGuid, mediaGuid),
      ),
    );
    if (quality == null || !context.mounted) return;
    final directory = await getDirectoryPath(
      confirmButtonText: l10n.videoDownloadAction,
    );
    if (directory == null || directory.isEmpty || !context.mounted) return;
    if (manager != ref.read(videoDownloadsProvider)) return;
    final started = manager.start(
      itemGuid: itemGuid,
      mediaGuid: mediaGuid,
      title: title,
      fileName: fileName,
      quality: quality,
      directory: directory,
    );
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          started ? l10n.videoDownloadAdded : l10n.videoDownloadDuplicate,
          type: started ? ToastType.success : ToastType.warning,
        );
  } catch (_) {
    if (!context.mounted) return;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(l10n.videoDownloadError, type: ToastType.failed);
  }
}

class _QualityPicker extends StatefulWidget {
  const _QualityPicker({required this.title, required this.load});
  final String title;
  final Future<List<String>> Function() load;

  @override
  State<_QualityPicker> createState() => _QualityPickerState();
}

class _QualityPickerState extends State<_QualityPicker> {
  late Future<List<String>> _request = widget.load();
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FutureBuilder<List<String>>(
      future: _request,
      builder: (context, snapshot) {
        final options = snapshot.data ?? const <String>[];
        final selected = _selected ?? options.firstOrNull;
        return AppDialog<String>(
          title: l10n.videoDownloadQuality,
          primaryKey: const ValueKey('video-download-start'),
          primaryButtonText: l10n.videoDownloadChooseFolder,
          primaryEnabled: selected != null,
          primaryResult: selected,
          secondaryButtonText: l10n.commonCancel,
          content: SingleChildScrollView(
            child: RadioGroup<String>(
              groupValue: selected,
              onChanged: (value) => setState(() => _selected = value),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 16),
                  if (snapshot.connectionState == ConnectionState.waiting)
                    const Center(child: ProgressRing())
                  else if (options.isEmpty) ...[
                    Text(l10n.videoDownloadLoadFailed),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AppHyperlinkButton(
                        onPressed: () =>
                            setState(() => _request = widget.load()),
                        child: Text(l10n.loadFailedRetry),
                      ),
                    ),
                  ] else
                    for (final quality in options)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: RadioButton<String>(
                          key: ValueKey('video-download-quality-$quality'),
                          value: quality,
                          content: Text(
                            quality == options.first
                                ? '$quality  ·  ${l10n.playerQualityOriginal}'
                                : quality,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
