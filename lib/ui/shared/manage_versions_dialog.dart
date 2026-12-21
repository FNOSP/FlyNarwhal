import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_constants.dart';
import '../../core/network/api_result.dart';
import '../../data/models/media_item_file_models.dart';
import '../../data/models/home_models.dart';
import '../../data/utils/fn_data_convertor.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../providers/global_refresh.dart';
import '../../providers/metadata.dart';
import '../../providers/file_providers.dart';
import '../../providers/providers.dart';
import 'manage_versions_match_dialog.dart';
import 'toast.dart';

import 'package:fly_narwhal/ui/shared/app_button.dart';
import 'package:fly_narwhal/ui/shared/dialogs/app_dialog.dart';
import 'g2_corner.dart';

Future<void> openManageVersions(
  BuildContext context,
  String guid,
  String title,
) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _ManageVersionsLoader(guid: guid, title: title),
);

/// Opens manual matching for every file belonging to an item.
Future<void> openManualMatch(
  BuildContext context,
  String guid, {
  VoidCallback? onMatched,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final refresh = container.read(globalRefreshManagerProvider);
  final changed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    dismissWithEsc: false,
    builder: (_) =>
        _ManageVersionsLoader(guid: guid, title: '', manualMatch: true),
  );
  if (changed == true && onMatched != null) {
    onMatched();
  } else if (changed == true) {
    await refresh.requestRefresh(metadata: ItemMetadataUpdate(guid, null));
  }
}

class _ManageVersionsLoader extends ConsumerStatefulWidget {
  const _ManageVersionsLoader({
    required this.guid,
    required this.title,
    this.manualMatch = false,
  });
  final String guid;
  final String title;
  final bool manualMatch;

  @override
  ConsumerState<_ManageVersionsLoader> createState() =>
      _ManageVersionsLoaderState();
}

class _ManageVersionsLoaderState extends ConsumerState<_ManageVersionsLoader> {
  List<MediaItemFile> files = [];
  bool loading = true;
  String? error;
  String matchingTitle = '';
  String? matchingLanguage;
  bool searchInitially = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await ref
          .read(mediaRemoteDataSourceProvider)
          .getItemFiles(widget.guid);
      final fresh = result.getOrThrow();
      if (!mounted) return;
      if (widget.manualMatch) {
        final item =
            (await ref
                    .read(mediaRemoteDataSourceProvider)
                    .getItemDetail(widget.guid))
                .getOrThrow();
        matchingTitle = item.title;
        searchInitially =
            item.type == 'Video' ||
            item.type == 'Directory' ||
            item.trimId == null ||
            item.trimId!.isEmpty;
        final libraries =
            (await ref.read(mediaRemoteDataSourceProvider).getMediaDbList())
                .getOrThrow();
        final library = libraries
            .where((entry) => entry.title == item.ancestorName)
            .firstOrNull;
        if (library != null) {
          final result = await ref
              .read(mediaRemoteDataSourceProvider)
              .getLibraryMetadataLanguage(library.guid);
          matchingLanguage = result.dataOrNull;
        }
      } else {
        matchingTitle = widget.title;
      }
      if (mounted) {
        setState(() {
          files = fresh;
          loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is FailureInfo ? e.displayMessage : '$e';
          loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final source = ref.read(mediaRemoteDataSourceProvider);
    final authDirs = ref.watch(authorizedDirsProvider).valueOrNull;
    final strings = ManageVersionsStrings(
      title: l.manageVersionsTitle,
      versionCount: l.manageVersionsCount,
      loading: l.manageVersionsLoading,
      empty: l.manageVersionsEmpty,
      failed: l.manageVersionsFailed,
      retry: l.homeRetryLoad,
      close: l.settingsAboutClose,
      delete: l.commonDelete,
      unmatch: l.manageVersionsUnmatch,
      match: l.manageVersionsMatch,
      deleteTitle: l.manageVersionsDeleteTitle,
      deleteDescription: l.manageVersionsDeleteDescription,
      cancel: l.commonCancel,
      removeAndDeleteFile: l.manageVersionsRemoveAndDelete,
      removeOnly: l.manageVersionsRemoveOnly,
      unmatchTitle: l.manageVersionsUnmatchTitle,
      unmatchDescription: l.manageVersionsUnmatchDescription,
      confirmUnmatch: l.manageVersionsConfirmUnmatch,
    );
    Future<void> refreshAffected() async {
      await load();
      await ref
          .read(globalRefreshManagerProvider)
          .requestRefresh(metadata: ItemMetadataUpdate(widget.guid, null));
    }

    ManageVersionsMatchDialog buildMatch(List<MediaItemFile> selected) {
      final locale = Localizations.localeOf(context);
      return ManageVersionsMatchDialog(
        itemGuid: widget.guid,
        originalTitle: matchingTitle,
        language: matchingLanguage?.isNotEmpty == true
            ? matchingLanguage!
            : locale.languageCode == 'zh' && locale.scriptCode != 'Hant'
            ? 'zh-CN'
            : 'en',
        searchInitially: widget.manualMatch && searchInitially,
        allFiles: widget.manualMatch,
        files: [
          for (final file in selected)
            ManageVersionsMatchFile(
              guid: file.mediaGuid,
              location: FnDataConvertor.formatFileLocation(
                file.filePath,
                authDirs: authDirs,
              ),
            ),
        ],
        strings: ManageVersionsMatchStrings(
          title: l.manageVersionsManualMatch,
          location: l.manageVersionsLocation,
          fileCount: l.manageVersionsFileCount,
          viewAll: l.manageVersionsViewAll,
          matchInfo: l.manageVersionsMatchInfo,
          type: l.manageVersionsType,
          movie: l.manageVersionsMovie,
          tv: l.manageVersionsTv,
          name: l.manageVersionsName,
          search: l.shortcutsSearch,
          all: l.filterOptionAll,
          cancel: l.commonCancel,
          confirm: l.commonConfirm,
          empty: l.manageVersionsNoResults,
          error: l.manualMatchFailed,
          loading: l.manageVersionsLoading,
          season: l.manageVersionsSeason,
          episode: l.manageVersionsEpisode,
          seasonHint: l.manualMatchOptional,
          episodeHint: l.manualMatchOptional,
          invalidEpisode: l.manageVersionsInvalidEpisode,
          searchHint: l.manualMatchSearchHint,
          collapse: l.manualMatchCollapse,
          searchTitle: l.manualMatchSearchTitle,
          seasonCount: (count) => l.mediaSeasonCount(count.toString()),
        ),
        onSearch: (body) async {
          final genresFuture = ref.read(metadataTagsProvider('genres').future);
          final countriesFuture = ref.read(
            metadataTagsProvider('production_countries').future,
          );
          final results = (await source.searchScrap(body)).getOrThrow();
          final genreLabels = await genresFuture;
          final countries = await countriesFuture;
          return [
            for (final item in results)
              ManageVersionsMatchCandidate(
                source: item['source']?.toString() ?? '',
                sourceId: item['source_id']?.toString() ?? '',
                title: item['title']?.toString() ?? '',
                type: item['type']?.toString() ?? 'Movie',
                posterLink: switch (item['poster_link']) {
                  final String path
                      when path.startsWith('https://') ||
                          path.startsWith('http://') =>
                    path,
                  final String path when path.isNotEmpty =>
                    ApiEndpoints.scrapPoster(path),
                  _ => null,
                },
                firstAirDate: item['first_air_date']?.toString(),
                lastAirDate: item['last_air_date']?.toString(),
                numberOfSeasons: (item['number_of_seasons'] as num?)?.toInt(),
                genres:
                    (item['genres'] as List?)
                        ?.map(
                          (e) =>
                              genreLabels[e] ??
                              genreLabels[int.tryParse('$e')] ??
                              '$e',
                        )
                        .toList() ??
                    [],
                productionCountries:
                    (item['production_countries'] as List?)
                        ?.map((e) => countries[e] ?? '$e')
                        .toList() ??
                    [],
              ),
          ];
        },
        onSubmit: (body) async {
          (await source.matchVersions({
            ...body,
            if (widget.manualMatch) 'media_guids': <String>[],
          })).getOrThrow();
        },
      );
    }

    Future<bool> match(List<String> ids) async {
      final selected = files
          .where((file) => ids.contains(file.mediaGuid))
          .toList();
      if (selected.isEmpty) return false;
      return await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            dismissWithEsc: false,
            builder: (_) => buildMatch(selected),
          ) ==
          true;
    }

    if (widget.manualMatch) {
      if (!loading && error == null && files.isNotEmpty) {
        return buildMatch(files);
      }
      return AppDialog<void>(
        title: l.manageVersionsManualMatch,
        onClose: () => Navigator.of(context).pop(),
        content: error != null
            ? Text(error!)
            : loading
            ? const Center(child: ProgressRing())
            : Text(l.manageVersionsEmpty),
      );
    }

    return ManageVersionsDialog(
      movieName: widget.title,
      strings: strings,
      loading: loading,
      error: error,
      items: [
        for (final file in files)
          ManageVersionItem(
            guid: file.mediaGuid,
            filename: file.filename,
            path: FnDataConvertor.formatFileLocation(
              file.filePath,
              authDirs: authDirs,
            ),
            duration: FnDataConvertor.formatSecondsToCNDateTime(
              file.duration.toInt(),
              l10n: l,
            ),
            createTime: file.createTime == 0
                ? ''
                : l.manageVersionsAddedAt(
                    DateFormat('yyyy-MM-dd').format(
                      DateTime.fromMillisecondsSinceEpoch(file.createTime),
                    ),
                  ),
            resolutions: file.mediaStream?.resolutions ?? [],
            colorRanges: file.mediaStream?.colorRangeType ?? [],
            audioTypes: file.mediaStream?.audioType ?? [],
          ),
      ],
      onDelete: (ids, deleteFile) async {
        (await source.deleteItem(
          widget.guid,
          deleteFile: deleteFile,
          mediaGuids: ids,
        )).getOrThrow();
      },
      onUnmatch: (ids) async {
        (await source.unmatchVersions(widget.guid, ids)).getOrThrow();
      },
      onMatch: match,
      onRefresh: refreshAffected,
      onUnmatched: () async {
        final refresh = ref.read(globalRefreshManagerProvider);
        Navigator.of(context).pop();
        await refreshAfterVersionUnmatch(() async {
          await refresh.requestRefresh();
        });
      },
      onError: (e, _) => ref
          .read(toastManagerProvider.notifier)
          .showToast(
            e is FailureInfo ? e.displayMessage : '$e',
            type: ToastType.failed,
          ),
    );
  }
}

/// Presentation-ready values; formatting and localization belong to the caller.
class ManageVersionItem {
  const ManageVersionItem({
    required this.guid,
    required this.filename,
    required this.path,
    required this.duration,
    required this.createTime,
    this.resolutions = const [],
    this.colorRanges = const [],
    this.audioTypes = const [],
  });

  /// Unique media GUID, stable across refreshes.
  final String guid;
  final String filename;
  final String path;
  final String duration;
  final String createTime;
  final List<String> resolutions;
  final List<String> colorRanges;
  final List<String> audioTypes;
}

/// Supply translated strings from the host until these have l10n entries.
class ManageVersionsStrings {
  const ManageVersionsStrings({
    required this.title,
    required this.versionCount,
    required this.loading,
    required this.empty,
    required this.failed,
    required this.retry,
    required this.close,
    required this.delete,
    required this.unmatch,
    required this.match,
    required this.deleteTitle,
    required this.deleteDescription,
    required this.cancel,
    required this.removeAndDeleteFile,
    required this.removeOnly,
    required this.unmatchTitle,
    required this.unmatchDescription,
    required this.confirmUnmatch,
  });

  final String title;
  final String Function(int count) versionCount;
  final String loading;
  final String empty;
  final String failed;
  final String retry;
  final String close;
  final String delete;
  final String unmatch;
  final String match;
  final String Function(String movieName, int count) deleteTitle;
  final String deleteDescription;
  final String cancel;
  final String removeAndDeleteFile;
  final String removeOnly;
  final String unmatchTitle;
  final String unmatchDescription;
  final String confirmUnmatch;
}

typedef ManageVersionsAction = Future<void> Function(List<String> ids);
typedef ManageVersionsDelete = Future<void> Function(
  List<String> ids,
  bool deleteFile,
);

/// Data-independent dialog. Actions must complete normally only on success;
/// throw on failure so the selection remains available for retry. The host owns
/// loading/error state and reports action or refresh errors via [onError].
/// After a successful action, selection is cleared and [onRefresh] is called.
class ManageVersionsDialog extends StatefulWidget {
  const ManageVersionsDialog({
    super.key,
    required this.movieName,
    required this.items,
    required this.strings,
    required this.onDelete,
    required this.onUnmatch,
    required this.onMatch,
    required this.onRefresh,
    required this.onError,
    this.onUnmatched,
    this.loading = false,
    this.error,
  });

  final String movieName;
  final List<ManageVersionItem> items;
  final ManageVersionsStrings strings;
  final ManageVersionsDelete onDelete;
  final ManageVersionsAction onUnmatch;
  final Future<bool> Function(List<String> ids) onMatch;
  final Future<void> Function() onRefresh;

  /// Closes the version flow and refreshes the page after successful unmatching.
  final Future<void> Function()? onUnmatched;
  final void Function(Object error, StackTrace stackTrace) onError;
  final bool loading;

  /// Localized error detail, or null if loading succeeded.
  final String? error;

  @override
  State<ManageVersionsDialog> createState() => _ManageVersionsDialogState();
}

class _ManageVersionsDialogState extends State<ManageVersionsDialog> {
  final Set<String> _selected = {};
  bool _busy = false;

  @override
  void didUpdateWidget(covariant ManageVersionsDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep selections during loading; reconcile once fresh data arrives.
    if (!widget.loading && widget.error == null) {
      _selected.retainAll(widget.items.map((item) => item.guid).toSet());
    }
  }

  Future<void> _run(
    Future<bool> Function(List<String>) action, {
    Future<void> Function()? afterSuccess,
  }) async {
    if (_busy || widget.loading || widget.error != null || _selected.isEmpty) {
      return;
    }
    final ids = widget.items
        .where((item) => _selected.contains(item.guid))
        .map((item) => item.guid)
        .toList(growable: false);
    setState(() => _busy = true);
    try {
      final changed = await action(ids);
      if (!mounted || !changed) return;
      setState(_selected.clear);
      await (afterSuccess ?? widget.onRefresh)();
    } catch (error, stackTrace) {
      if (mounted) widget.onError(error, stackTrace);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final s = widget.strings;
    final deleteFile = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog<bool>(
        title: s.deleteTitle(widget.movieName, _selected.length),
        content: Text(s.deleteDescription),
        type: AppDialogType.danger,
        tertiaryButtonText: s.cancel,
        secondaryButtonText: s.removeAndDeleteFile,
        primaryButtonText: s.removeOnly,
        secondaryButtonType: AppDialogButtonType.danger,
        primaryButtonType: AppDialogButtonType.danger,
        tertiaryResult: null,
        secondaryResult: true,
        primaryResult: false,
        autoDismiss: true,
      ),
    );
    if (!mounted || deleteFile == null) return;
    await _run((ids) async {
      await widget.onDelete(ids, deleteFile);
      return true;
    });
  }

  Future<void> _unmatch() async {
    final s = widget.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog<bool>(
        title: s.unmatchTitle,
        content: Text(s.unmatchDescription),
        secondaryButtonText: s.cancel,
        primaryButtonText: s.confirmUnmatch,
        primaryResult: true,
        autoDismiss: true,
      ),
    );
    if (!mounted || confirmed != true) return;
    await _run((ids) async {
      await widget.onUnmatch(ids);
      return true;
    }, afterSuccess: widget.onUnmatched);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final foreground = dark ? const Color(0xFFFFFFFF) : const Color(0xFF1F1F1F);
    final secondary = dark ? const Color(0x99FFFFFF) : const Color(0x99000000);
    final enabled =
        !_busy &&
        !widget.loading &&
        widget.error == null &&
        _selected.isNotEmpty;
    final available = MediaQuery.sizeOf(context);
    final width = (available.width - 32).clamp(0.0, 900.0);
    final height = (available.height - 32).clamp(0.0, 714.0);

    return PopScope(
      canPop: !_busy,
      child: AppContentDialog<void>(
        key: const ValueKey('manage-versions-dialog'),
        title: s.title,
        constraints: BoxConstraints.tightFor(width: width, height: height),
        closeKey: const ValueKey('manage-versions-close'),
        closeEnabled: !_busy,
        onClose: () => Navigator.of(context).pop(),
        tertiaryKey: const ValueKey('manage-versions-delete'),
        secondaryKey: const ValueKey('manage-versions-unmatch'),
        primaryKey: const ValueKey('manage-versions-match'),
        tertiaryButtonText: s.delete,
        secondaryButtonText: s.unmatch,
        primaryButtonText: s.match,
        tertiaryEnabled: enabled,
        secondaryEnabled: enabled,
        primaryEnabled: enabled,
        onTertiaryPressed: _delete,
        onSecondaryPressed: _unmatch,
        onPrimaryPressed: () => _run(widget.onMatch),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.movieName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              s.versionCount(widget.items.length),
              style: TextStyle(color: secondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            Expanded(child: _body(dark, foreground, secondary)),
          ],
        ),
      ),
    );
  }

  Widget _body(bool dark, Color foreground, Color secondary) {
    final s = widget.strings;
    if (widget.loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ProgressRing(),
            const SizedBox(height: 12),
            Text(s.loading),
          ],
        ),
      );
    }
    if (widget.error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.failed),
            const SizedBox(height: 8),
            Text(widget.error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            AppButton(
              key: const ValueKey('manage-versions-retry'),
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      try {
                        await widget.onRefresh();
                      } catch (error, stackTrace) {
                        widget.onError(error, stackTrace);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: Align(widthFactor: 1, child: Text(s.retry)),
            ),
          ],
        ),
      );
    }
    if (widget.items.isEmpty) return Center(child: Text(s.empty));
    return ListView.separated(
      key: const ValueKey('manage-versions-list'),
      itemCount: widget.items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = widget.items[index];
        final selected = _selected.contains(item.guid);
        void toggle(bool value) => setState(() {
          if (value) {
            _selected.add(item.guid);
          } else {
            _selected.remove(item.guid);
          }
        });
        final tags = [
          ...item.resolutions,
          ...item.colorRanges,
          ...item.audioTypes,
        ].where((tag) => tag.isNotEmpty);
        return Clickable(
          key: ValueKey('manage-version-row-${item.guid}'),
          enabled: !_busy,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _busy ? null : () => toggle(!selected),
            child: Container(
              height: 100,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: g2Decoration(
                color: dark ? const Color(0x0DFFFFFF) : const Color(0x08000000),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 30,
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(color: secondary),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          item.filename,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: foreground,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(
                          height: 22,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              if (item.duration.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  child: Text(
                                    item.duration,
                                    style: TextStyle(
                                      color: secondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              if (item.createTime.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  child: Text(
                                    item.createTime,
                                    style: TextStyle(
                                      color: secondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              for (final tag in tags)
                                Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  decoration: g2Decoration(
                                    color: dark
                                        ? const Color(0x1AFFFFFF)
                                        : const Color(0x14000000),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Text(
                                    tag,
                                    style: TextStyle(
                                      color: foreground,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Text(
                          item.path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: secondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  MouseRegion(
                    cursor: _busy
                        ? MouseCursor.defer
                        : SystemMouseCursors.click,
                    child: Checkbox(
                      key: ValueKey('manage-version-checkbox-${item.guid}'),
                      checked: selected,
                      onChanged: _busy
                          ? null
                          : (value) => toggle(value ?? false),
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

/// Matches the version-unmatch success feedback window, not other actions.
Future<void> refreshAfterVersionUnmatch(Future<void> Function() refresh) async {
  await Future<void>.delayed(const Duration(seconds: 3));
  await refresh();
}
