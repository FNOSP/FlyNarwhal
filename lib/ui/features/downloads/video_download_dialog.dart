import 'dart:io';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/providers.dart';
import '../../../providers/video_downloads.dart';
import '../../shared/app_button.dart';
import '../../shared/dialogs/app_dialog.dart';
import '../../shared/overlay_glass.dart';
import '../../shared/painting_glass.dart';
import '../../shared/toast.dart';
import '../settings/widgets/scan_folder_icon.dart';
import '../settings/widgets/settings_glass_controls.dart';
import '../../shared/g2_corner.dart';

// Consent belongs to this installation, not a particular server or account.
const _consentKey = 'video_download_disclaimer_accepted_v1';

const _directorySetting = 'videoDownload.directory';

Future<String> _systemDownloads() async {
  try {
    final directory = await getDownloadsDirectory();
    if (directory != null) return directory.path;
  } on Exception {
    // Some desktop environments do not expose an XDG Downloads directory.
  } on UnsupportedError {
    // The user can still choose a folder on platforms without path_provider support.
  }
  final home =
      Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  return home == null ? '' : p.join(home, 'Downloads');
}

String _resolveDirectory(String input) {
  final value = input.trim();
  final home = Platform.environment['HOME'];
  if (!Platform.isWindows && home != null && value.startsWith('~/')) {
    return p.join(home, value.substring(2));
  }
  return value;
}

Future<bool> _isDirectory(String path) async =>
    p.isAbsolute(path) && await Directory(path).exists();

/// Prompts once per installation before querying or downloading a video.
Future<void> showVideoDownloadDialog(
  BuildContext context,
  WidgetRef ref, {
  required String itemGuid,
  required String mediaGuid,
  required String title,
  required String fileName,
  ImageProvider? poster,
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
    if (ref.read(currentUserGuidProvider) == null) {
      await ref.read(userInfoProvider.notifier).loadUserInfo();
      if (!context.mounted) return;
    }
    final guid = ref.read(currentUserGuidProvider);
    if (guid == null) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(l10n.videoDownloadError, type: ToastType.failed);
      return;
    }
    final store = ref.read(accountSettingsStoreProvider);
    final manager = ref.read(videoDownloadsProvider);
    final saved = store.readAccount<String>(
      guid: guid,
      setting: _directorySetting,
    );
    final initial = saved ?? await _systemDownloads();
    if (!context.mounted || manager != ref.read(videoDownloadsProvider)) return;
    var directory = initial;
    final quality = await showDialog<String>(
      context: context,
      builder: (_) => _DownloadDialog(
        title: title,
        poster: poster,
        initialDirectory: initial,
        onDirectoryChanged: (value) => directory = _resolveDirectory(value),
        load: () => manager.qualities(itemGuid, mediaGuid),
      ),
    );
    // Remember valid edits even when closing without starting a transfer.
    if (directory != initial &&
        (quality != null || await _isDirectory(directory))) {
      await store.writeAccount(
        guid: guid,
        setting: _directorySetting,
        value: directory,
      );
    }
    if (quality == null ||
        !context.mounted ||
        manager != ref.read(videoDownloadsProvider)) {
      return;
    }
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

class _DownloadDialog extends StatefulWidget {
  const _DownloadDialog({
    required this.title,
    required this.poster,
    required this.initialDirectory,
    required this.onDirectoryChanged,
    required this.load,
  });
  final String title;
  final ImageProvider? poster;
  final String initialDirectory;
  final ValueChanged<String> onDirectoryChanged;
  final Future<List<String>> Function() load;

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  late final _path = TextEditingController(text: widget.initialDirectory);
  late Future<List<String>> _request = widget.load();
  String? _selected;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  void _changed(String value) {
    widget.onDirectoryChanged(value);
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _browse() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final current = _resolveDirectory(_path.text);
      final initial = await _isDirectory(current) ? current : null;
      if (!mounted) return;
      final result = await getDirectoryPath(
        initialDirectory: initial,
        confirmButtonText: l10n.videoDownloadChooseFolder,
      );
      if (result == null || result.isEmpty || !mounted) return;
      _path.value = TextEditingValue(
        text: result,
        selection: TextSelection.collapsed(offset: result.length),
      );
      _changed(result);
    } on Exception {
      if (mounted) _error = l10n.videoDownloadPickerFailed;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit(String quality) async {
    setState(() => _busy = true);
    final valid = await _isDirectory(_resolveDirectory(_path.text));
    if (!mounted) return;
    if (valid) {
      Navigator.of(context).pop(quality);
    } else {
      setState(() {
        _busy = false;
        _error = AppLocalizations.of(context).videoDownloadInvalidDirectory;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final height = MediaQuery.sizeOf(context).height;
    return FutureBuilder<List<String>>(
      future: _request,
      builder: (context, snapshot) {
        final options = snapshot.data ?? const <String>[];
        final selected = _selected ?? options.firstOrNull;
        return AppDialog<String>(
          title: l10n.videoDownloadTitle,
          constraints: BoxConstraints(
            maxWidth: 496,
            maxHeight: math.max(0, height - 32),
          ),
          primaryKey: const ValueKey('video-download-start'),
          primaryButtonText: l10n.videoDownloadAction,
          primaryEnabled: selected != null && !_busy,
          onPrimaryPressed: selected == null ? null : () => _submit(selected),
          secondaryKey: const ValueKey('video-download-dismiss'),
          secondaryButtonText: l10n.commonCancel,
          secondaryEnabled: !_busy,
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: SizedBox(
                    width: (height - 350).clamp(144.0, 252.0) * 16 / 9,
                    child: _VideoPreview(
                      title: widget.title,
                      poster: widget.poster,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.videoDownloadQuality,
                        style: theme.typography.bodyStrong,
                      ),
                    ),
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const SizedBox.square(
                        dimension: 22,
                        child: ProgressRing(),
                      )
                    else if (options.isEmpty)
                      AppHyperlinkButton(
                        onPressed: () =>
                            setState(() => _request = widget.load()),
                        child: Text(l10n.loadFailedRetry),
                      )
                    else
                      SizedBox(
                        width: 148,
                        child: _ResolutionSelector(
                          labels: {
                            for (final quality in options)
                              quality: quality == options.first
                                  ? '$quality  ·  ${l10n.playerQualityOriginal}'
                                  : quality,
                          },
                          selected: selected,
                          onChanged: _busy
                              ? null
                              : (value) => setState(() => _selected = value),
                        ),
                      ),
                  ],
                ),
                if (snapshot.connectionState == ConnectionState.done &&
                    options.isEmpty)
                  Text(
                    l10n.videoDownloadLoadFailed,
                    style: theme.typography.caption,
                  ),
                const SizedBox(height: 16),
                Text(
                  l10n.videoDownloadDirectory,
                  style: theme.typography.bodyStrong,
                ),
                const SizedBox(height: 8),
                SettingsGlassTextBox(
                  inputKey: const ValueKey('video-download-path'),
                  controller: _path,
                  enabled: !_busy,
                  onChanged: _changed,
                  placeholder: l10n.videoDownloadChooseFolder,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 9,
                  ),
                  prefix: _DirectoryFieldIcon(enabled: !_busy),
                  suffix: _DirectoryChooseButton(
                    key: const ValueKey('video-download-browse'),
                    label: l10n.videoDownloadChooseShort,
                    tooltip: l10n.videoDownloadChooseFolder,
                    onPressed: _busy ? null : _browse,
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _error!,
                      style: theme.typography.caption?.copyWith(
                        color: theme.resources.systemFillColorCritical,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Leading folder glyph inside the save-location field, styled like a macOS
/// field accessory rather than a separate button.
class _DirectoryFieldIcon extends StatelessWidget {
  const _DirectoryFieldIcon({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final resources = FluentTheme.of(context).resources;
    return Padding(
      padding: const EdgeInsets.only(left: 12, right: 8),
      child: IconTheme(
        data: IconThemeData(
          size: 16,
          color: enabled
              ? resources.textFillColorSecondary
              : resources.textFillColorDisabled,
        ),
        child: const ScanFolderIcon(),
      ),
    );
  }
}

/// Trailing "Choose…" action embedded in the save-location field, matching
/// the path control of native macOS save dialogs.
class _DirectoryChooseButton extends StatelessWidget {
  const _DirectoryChooseButton({
    super.key,
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final resources = theme.resources;
    final enabled = onPressed != null;
    final accent = theme.accentColor.defaultBrushFor(theme.brightness);
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.only(right: 5),
        child: AppButton(
          onPressed: onPressed,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 10),
            ),
            shape: const WidgetStatePropertyAll(
              RoundedSuperellipseBorder(
                borderRadius: BorderRadius.all(Radius.circular(7)),
              ),
            ),
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (!enabled) return Colors.transparent;
              if (states.contains(WidgetState.pressed)) {
                return resources.subtleFillColorTertiary;
              }
              if (states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused)) {
                return resources.subtleFillColorSecondary;
              }
              return Colors.transparent;
            }),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => enabled ? accent : resources.textFillColorDisabled,
            ),
            textStyle: WidgetStatePropertyAll(
              theme.typography.body?.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
          child: Text(label),
        ),
      ),
    );
  }
}

/// Mirrors the settings Liquid Glass selector and its popup surface.
class _ResolutionSelector extends StatefulWidget {
  const _ResolutionSelector({
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final Map<String, String> labels;
  final String? selected;
  final ValueChanged<String>? onChanged;

  @override
  State<_ResolutionSelector> createState() => _ResolutionSelectorState();
}

class _ResolutionSelectorState extends State<_ResolutionSelector> {
  final _flyout = FlyoutController();
  double _width = 182;

  @override
  void dispose() {
    _flyout.dispose();
    super.dispose();
  }

  void _open(PaintingGlass palette) {
    _flyout.showFlyout(
      placementMode: FlyoutPlacementMode.bottomRight,
      builder: (context) => PaintingCardGlass(
        palette: palette,
        // The glass surface adds a 1 px inset on each side.
        child: SizedBox(
          width: _width - 2,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry in widget.labels.entries)
                  Semantics(
                    selected: entry.key == widget.selected,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Button(
                        key: ValueKey('video-download-quality-${entry.key}'),
                        style: _style,
                        onPressed: () {
                          Navigator.of(context).pop();
                          if (mounted &&
                              widget.labels.containsKey(entry.key) &&
                              entry.key != widget.selected) {
                            widget.onChanged?.call(entry.key);
                          }
                        },
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            entry.value,
                            textAlign: TextAlign.start,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static final _style = ButtonStyle(
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.isHovered || states.isPressed ? null : Colors.transparent,
    ),
    shape: WidgetStatePropertyAll(
      RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(6)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = OverlayGlass.paletteOf(context);
    if (palette == null) {
      return ComboBox<String>(
        key: const ValueKey('video-download-resolution'),
        isExpanded: true,
        value: widget.selected,
        items: [
          for (final entry in widget.labels.entries)
            ComboBoxItem<String>(
              key: ValueKey('video-download-quality-${entry.key}'),
              value: entry.key,
              child: Text(entry.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: widget.onChanged == null
            ? null
            : (value) {
                if (value != null) widget.onChanged?.call(value);
              },
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth.isFinite) _width = constraints.maxWidth;
        final enabled = widget.onChanged != null && widget.labels.isNotEmpty;
        return MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
          child: FlyoutTarget(
            controller: _flyout,
            child: PaintingCardGlass(
              palette: palette,
              child: Button(
                key: const ValueKey('video-download-resolution'),
                style: _style,
                onPressed: enabled ? () => _open(palette) : null,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.labels[widget.selected] ?? '',
                        textAlign: TextAlign.start,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Icon(FluentIcons.chevron_down, size: 12),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VideoPreview extends StatelessWidget {
  const _VideoPreview({required this.title, required this.poster});
  final String title;
  final ImageProvider? poster;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return AspectRatio(
      key: const ValueKey('video-download-poster'),
      aspectRatio: 16 / 9,
      child: G2ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: theme.resources.controlFillColorSecondary,
              child: const Center(child: Icon(FluentIcons.video, size: 36)),
            ),
            if (poster case final image?)
              Image(
                image: image,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, .4, 1],
                  colors: [
                    Colors.transparent,
                    Color(0x08000000),
                    Color(0xE0000000),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 16,
              child: Tooltip(
                message: title,
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typography.subtitle?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
