import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:dio/dio.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/utils/log/app_talker.dart';
import '../../../data/models/fly_narwhal/danmaku.dart';
import '../../../data/models/movie_detail_models.dart';
import '../../../domain/entities/media_type.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/danmaku_controller.dart';
import '../../../providers/fly_narwhal_client_auth.dart';
import '../../../providers/fly_narwhal_server_capabilities.dart';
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

/// Builds the danmaku request for [item], mirroring the player's request so a
/// downloaded work fetches the same danmaku as its online playback.
DanmakuRequest buildDanmakuRequestFromItem(ItemResponse item) {
  final isSeason = MediaType.tryParse(item.type) != MediaType.movie;
  return DanmakuRequest(
    doubanId: item.imdbId ?? '',
    episodeNumber: item.episodeNumber,
    episodeTitle: item.title,
    title: isSeason && item.tvTitle.isNotEmpty ? item.tvTitle : item.title,
    seasonNumber: item.seasonNumber,
    season: isSeason,
    guid: item.guid,
    parentGuid: item.parentGuid,
  );
}

const _videoFileExtensions = <String>{
  'mp4',
  'mkv',
  'avi',
  'mov',
  'wmv',
  'flv',
  'webm',
  'm4v',
  'mpg',
  'mpeg',
  'ts',
  'm2ts',
  'mts',
  'rmvb',
  'rm',
  '3gp',
  'vob',
  'ogv',
  'f4v',
  'asf',
  'divx',
  'm2v',
  'mxf',
  'wtv',
};

/// Sanitizes [title] into a filesystem-safe folder name, dropping a known
/// video file extension first (e.g. `BigBuckBunny.mp4` -> `BigBuckBunny`).
String _safeFolderName(String title) {
  var base = title.trim();
  final dot = base.lastIndexOf('.');
  if (dot > 0) {
    final extension = base.substring(dot + 1).toLowerCase();
    if (_videoFileExtensions.contains(extension)) {
      base = base.substring(0, dot);
    }
  }
  final safe = base
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
      .replaceAll(RegExp(r'[. ]+$'), '')
      .trim();
  return safe.isEmpty ? 'video' : String.fromCharCodes(safe.runes.take(80));
}

/// The base folder to remember when the user accepts [destination]: when the
/// final path ends with the movie folder, persist its parent so reopening the
/// dialog does not append the movie folder a second time.
String _baseDirectoryFor(String destination, String folderName) {
  final normalized = p.normalize(destination);
  if (p.basename(normalized) == folderName) {
    return p.dirname(normalized);
  }
  return normalized;
}

Future<bool> _isValidDownloadDestination(String destination) async {
  final resolved = _resolveDirectory(destination);
  if (!p.isAbsolute(resolved)) return false;
  if (await _isDirectory(resolved)) return true;
  return _isDirectory(p.dirname(resolved));
}

String _posterExtension(String url) {
  final path = (Uri.tryParse(url)?.path ?? url).toLowerCase();
  if (path.endsWith('.png')) return '.png';
  if (path.endsWith('.webp')) return '.webp';
  if (path.endsWith('.gif')) return '.gif';
  return '.jpg';
}

Future<String?> _downloadPoster(
  WidgetRef ref,
  String url,
  String destination,
) async {
  try {
    final dio = ref.read(dioClientProvider).dio;
    final response = await dio.get<List<int>>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = response.data;
    if (bytes == null || bytes.isEmpty) return null;
    final file = File(destination);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return destination;
  } catch (error) {
    AppTalker.warning('Download', 'poster download failed: $error');
    return null;
  }
}

/// Fetches the danmaku for [request] and serializes the selected list to JSON.
/// Returns null when the server has no danmaku or the request fails.
Future<String?> _fetchDanmakuJson(WidgetRef ref, DanmakuRequest request) async {
  try {
    final capabilities = await probeFlyNarwhalServerCapabilities(ref);
    final result = await ref
        .read(flyNarwhalRemoteDataSourceProvider)
        .getDanmaku(request);
    final payload = result.getOrThrow();
    final selected = selectDanmakuList(
      payload,
      request.episodeNumber,
      allowLegacyKeyFallback: !capabilities.supportsModernContract,
    );
    if (selected.isEmpty) return null;
    return jsonEncode(selected.map((d) => d.toJson()).toList());
  } catch (error) {
    AppTalker.warning('Download', 'danmaku download failed: $error');
    return null;
  }
}

/// Prompts once per installation before querying or downloading a video.
Future<void> showVideoDownloadDialog(
  BuildContext context,
  WidgetRef ref, {
  required String itemGuid,
  required String mediaGuid,
  required String title,
  required String fileName,
  ImageProvider? poster,
  String? posterPath,
  String? posterUrl,
  DanmakuRequest? danmakuRequest,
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
    final folderName = _safeFolderName(title);
    final saved = store.readAccount<String>(
      guid: guid,
      setting: _directorySetting,
    );
    final initialBase = saved ?? await _systemDownloads();
    if (!context.mounted || manager != ref.read(videoDownloadsProvider)) return;
    final initialDirectory = p.join(initialBase, folderName);
    var directory = initialDirectory;
    // The danmaku toggle is only offered while the server can actually answer.
    final serverAvailable =
        ref.read(settingsProvider).isFlyNarwhalServerAvailable &&
        !ref.read(legacyAuthRestrictedProvider) &&
        danmakuRequest != null;
    final selection = await showDialog<_DownloadSelection>(
      context: context,
      builder: (_) => _DownloadDialog(
        title: title,
        poster: poster,
        initialDirectory: initialDirectory,
        initialBaseDirectory: initialBase,
        folderName: folderName,
        showDanmakuOption: serverAvailable,
        onDirectoryChanged: (value) => directory = _resolveDirectory(value),
        load: () => manager.qualities(itemGuid, mediaGuid),
      ),
    );
    final storedBase = _baseDirectoryFor(directory, folderName);
    // Remember the base folder even when closing without starting a transfer.
    if (storedBase != initialBase &&
        (selection != null ||
            await _isDirectory(storedBase) ||
            await _isDirectory(directory))) {
      await store.writeAccount(
        guid: guid,
        setting: _directorySetting,
        value: storedBase,
      );
    }
    if (selection == null ||
        !context.mounted ||
        manager != ref.read(videoDownloadsProvider)) {
      return;
    }

    // The input is the exact destination directory; the video, cover and
    // danmaku all live directly inside it.
    final downloadDir = directory;
    await Directory(downloadDir).create(recursive: true);

    // Download the cover first so offline playback always has one.
    final resolvedPosterUrl = posterUrl;
    final posterFile = resolvedPosterUrl == null || resolvedPosterUrl.isEmpty
        ? null
        : await _downloadPoster(
            ref,
            resolvedPosterUrl,
            p.join(downloadDir, 'poster${_posterExtension(resolvedPosterUrl)}'),
          );

    // Optionally fetch and persist danmaku into the same directory.
    final danmakuJson = selection.withDanmaku && danmakuRequest != null
        ? await _fetchDanmakuJson(ref, danmakuRequest)
        : null;
    final danmakuFile = danmakuJson == null
        ? null
        : p.join(downloadDir, 'danmaku.json');

    final started = manager.start(
      itemGuid: itemGuid,
      mediaGuid: mediaGuid,
      title: title,
      fileName: fileName,
      quality: selection.quality,
      directory: downloadDir,
      posterPath: posterPath,
      posterFile: posterFile,
      danmakuFile: danmakuFile,
      danmakuRequestJson: danmakuRequest == null
          ? null
          : jsonEncode(danmakuRequest.toJson()),
    );
    // The danmaku bytes are written once the folder exists (after start).
    if (danmakuJson != null && danmakuFile != null && started) {
      try {
        final file = File(danmakuFile);
        await file.parent.create(recursive: true);
        await file.writeAsString(danmakuJson, flush: true);
      } catch (error) {
        AppTalker.warning('Download', 'danmaku file write failed: $error');
      }
    }
    if (selection.withDanmaku && danmakuFile == null) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(l10n.videoDownloadDanmakuFailed, type: ToastType.warning);
    }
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

/// Result of the download dialog: the chosen resolution plus whether the user
/// also wants the danmaku downloaded alongside.
class _DownloadSelection {
  const _DownloadSelection({required this.quality, required this.withDanmaku});
  final String quality;
  final bool withDanmaku;
}

class _DownloadDialog extends StatefulWidget {
  const _DownloadDialog({
    required this.title,
    required this.poster,
    required this.initialDirectory,
    required this.initialBaseDirectory,
    required this.folderName,
    required this.showDanmakuOption,
    required this.onDirectoryChanged,
    required this.load,
  });
  final String title;
  final ImageProvider? poster;
  final String initialDirectory;
  final String initialBaseDirectory;
  final String folderName;
  final bool showDanmakuOption;
  final ValueChanged<String> onDirectoryChanged;
  final Future<List<String>> Function() load;

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  late final _path = TextEditingController(text: widget.initialDirectory);
  late String _baseDirectory = widget.initialBaseDirectory;
  late Future<List<String>> _request = widget.load();
  String? _selected;
  String? _error;
  bool _busy = false;
  bool _withDanmaku = false;

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  void _changed(String value) {
    final normalized = p.normalize(_resolveDirectory(value));
    _baseDirectory = p.basename(normalized) == widget.folderName
        ? p.dirname(normalized)
        : normalized;
    widget.onDirectoryChanged(value);
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _browse() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final initial = await _isDirectory(_baseDirectory)
          ? _baseDirectory
          : null;
      if (!mounted) return;
      final result = await getDirectoryPath(
        initialDirectory: initial,
        confirmButtonText: l10n.videoDownloadChooseFolder,
      );
      if (result == null || result.isEmpty || !mounted) return;
      final base = p.normalize(result);
      final directory = p.join(base, widget.folderName);
      _baseDirectory = base;
      _path.value = TextEditingValue(
        text: directory,
        selection: TextSelection.collapsed(offset: directory.length),
      );
      _changed(directory);
    } on Exception {
      if (mounted) _error = l10n.videoDownloadPickerFailed;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit(String quality) async {
    setState(() => _busy = true);
    final valid = await _isValidDownloadDestination(_path.text);
    if (!mounted) return;
    if (valid) {
      Navigator.of(context)
          .pop(_DownloadSelection(quality: quality, withDanmaku: _withDanmaku));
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
        return AppDialog<_DownloadSelection>(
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
                if (widget.showDanmakuOption) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.videoDownloadDanmaku,
                          style: theme.typography.bodyStrong,
                        ),
                      ),
                      ToggleSwitch(
                        key: const ValueKey('video-download-danmaku'),
                        checked: _withDanmaku,
                        onChanged: _busy
                            ? null
                            : (value) => setState(() => _withDanmaku = value),
                      ),
                    ],
                  ),
                ],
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
