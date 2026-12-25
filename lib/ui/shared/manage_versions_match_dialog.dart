import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import 'app_button.dart';
import 'dialogs/app_dialog.dart';
import 'glass_menu_flyout.dart';
import 'semi_icons.dart';
import 'common/media_poster_placeholder.dart';
import 'common/fn_cached_image.dart';
import 'g2_corner.dart';

/// All user-visible text is supplied by the caller for localization.
class ManageVersionsMatchStrings {
  const ManageVersionsMatchStrings({
    required this.title,
    required this.location,
    required this.fileCount,
    required this.viewAll,
    required this.matchInfo,
    required this.type,
    required this.movie,
    required this.tv,
    required this.name,
    required this.search,
    required this.all,
    required this.cancel,
    required this.confirm,
    required this.empty,
    required this.error,
    required this.loading,
    required this.season,
    required this.episode,
    required this.seasonHint,
    required this.episodeHint,
    required this.invalidEpisode,
    this.searchHint = '',
    this.collapse = '',
    this.searchTitle = '',
    this.seasonCount,
  });
  final String searchHint, collapse, searchTitle;
  final String Function(int)? seasonCount;
  final String title,
      location,
      viewAll,
      matchInfo,
      type,
      movie,
      tv,
      name,
      search,
      all,
      cancel,
      confirm,
      empty,
      error,
      loading,
      season,
      episode,
      seasonHint,
      episodeHint,
      invalidEpisode;
  final String Function(int) fileCount;
}

class ManageVersionsMatchFile {
  const ManageVersionsMatchFile({required this.guid, required this.location});
  final String guid, location;
}

/// The source and type values are kept verbatim for the rescrap request.
class ManageVersionsMatchCandidate {
  const ManageVersionsMatchCandidate({
    required this.source,
    required this.sourceId,
    required this.title,
    required this.type,
    this.posterLink,
    this.firstAirDate,
    this.lastAirDate,
    this.numberOfSeasons,
    this.genres = const [],
    this.productionCountries = const [],
  });
  final String source, sourceId, title, type;
  final String? posterLink, firstAirDate, lastAirDate;
  final int? numberOfSeasons;
  final List<String> genres, productionCountries;
}

typedef ManageVersionsMatchSearch =
    Future<List<ManageVersionsMatchCandidate>> Function(
      Map<String, dynamic> body,
    );
typedef ManageVersionsMatchSubmit = Future<void> Function(
  Map<String, dynamic> rescrap,
);

/// Opens the isolated matching flow. No network or persistence is performed here.
Future<bool?> showManageVersionsMatchDialog({
  required BuildContext context,
  required ManageVersionsMatchStrings strings,
  required String itemGuid,
  required String originalTitle,
  required List<ManageVersionsMatchFile> files,
  required ManageVersionsMatchSearch onSearch,
  required ManageVersionsMatchSubmit onSubmit,
  required String language,
  bool searchInitially = false,
  bool allFiles = false,
}) {
  assert(files.isNotEmpty);
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    dismissWithEsc: false,
    builder: (_) => ManageVersionsMatchDialog(
      strings: strings,
      itemGuid: itemGuid,
      originalTitle: originalTitle,
      files: files,
      onSearch: onSearch,
      onSubmit: onSubmit,
      language: language,
      searchInitially: searchInitially,
      allFiles: allFiles,
    ),
  );
}

class ManageVersionsMatchDialog extends StatefulWidget {
  const ManageVersionsMatchDialog({
    super.key,
    required this.strings,
    required this.itemGuid,
    required this.originalTitle,
    required this.files,
    required this.onSearch,
    required this.onSubmit,
    required this.language,
    this.searchInitially = false,
    this.allFiles = false,
  }) : assert(files.length > 0);
  final ManageVersionsMatchStrings strings;
  final String itemGuid, originalTitle;
  final List<ManageVersionsMatchFile> files;
  final ManageVersionsMatchSearch onSearch;
  final ManageVersionsMatchSubmit onSubmit;
  final String language;
  final bool searchInitially, allFiles;
  @override
  State<ManageVersionsMatchDialog> createState() =>
      _ManageVersionsMatchDialogState();
}

class _ManageVersionsMatchDialogState extends State<ManageVersionsMatchDialog> {
  ManageVersionsMatchCandidate? selected;
  final seasonController = TextEditingController();
  final episodeController = TextEditingController();
  bool allFiles = false, submitting = false, failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.searchInitially) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _choose();
      });
    }
  }

  bool get validEpisode =>
      episodeController.text.isEmpty ||
      (int.tryParse(episodeController.text) ?? 0) > 0;

  @override
  void dispose() {
    seasonController.dispose();
    episodeController.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final result = await showDialog<ManageVersionsMatchCandidate>(
      context: context,
      builder: (_) => _SearchDialog(
        strings: widget.strings,
        itemGuid: widget.itemGuid,
        language: widget.language,
        onSearch: widget.onSearch,
        files: widget.files,
      ),
    );
    if (mounted && result != null) {
      setState(() {
        selected = result;
        failed = false;
      });
    }
  }

  Future<void> _submit() async {
    final candidate = selected;
    if (candidate == null ||
        submitting ||
        (candidate.type.toLowerCase() != 'movie' && !validEpisode)) {
      return;
    }
    final episode = int.tryParse(episodeController.text) ?? -1;
    final season =
        int.tryParse(seasonController.text) ?? (episode == -1 ? -1 : 1);
    final tvType = season == -1
        ? 'MultiSeasonMultiEpisode'
        : episode == -1
        ? 'MultiEpisode'
        : 'SingleEpisode';
    setState(() {
      submitting = true;
      failed = false;
    });
    try {
      await widget.onSubmit({
        'item_guid': widget.itemGuid,
        'source_id': candidate.sourceId,
        'source': candidate.source,
        'type': candidate.type,
        if (candidate.type.toLowerCase() != 'movie') ...{
          'season_number': season,
          'episode_number': episode,
          'scrap_tv_type': tvType,
        },
        'media_guids': widget.allFiles
            ? <String>[]
            : widget.files.map((e) => e.guid).toList(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          submitting = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final size = MediaQuery.sizeOf(context);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () {}},
      child: PopScope(
        canPop: !submitting,
        child: AppContentDialog<bool>(
          key: const ValueKey('manual-match-dialog'),
          title: s.title,
          constraints: BoxConstraints.tightFor(
            width: (size.width - 32).clamp(0.0, 920.0),
            height: (size.height - 32).clamp(0.0, 678.0),
          ),
          closeKey: const ValueKey('match-close'),
          closeEnabled: !submitting,
          onClose: () => Navigator.of(context).pop(),
          secondaryKey: const ValueKey('match-cancel'),
          secondaryButtonText: s.cancel,
          secondaryEnabled: !submitting,
          onSecondaryPressed: () => Navigator.of(context).pop(),
          primaryKey: const ValueKey('match-submit'),
          primaryButtonText: s.confirm,
          primaryEnabled:
              selected != null &&
              !submitting &&
              (selected!.type.toLowerCase() == 'movie' || validEpisode),
          onPrimaryPressed: _submit,
          content: LayoutBuilder(
            builder: (context, constraints) => SizedBox(
              height: constraints.maxHeight,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _MatchFiles(files: widget.files, strings: s),
                    const SizedBox(height: 24),
                    Text(
                      s.matchInfo,
                      style: FluentTheme.of(context).typography.bodyStrong,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: g2Decoration(
                            color: FluentTheme.of(context)
                                .resources
                                .subtleFillColorSecondary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            selected == null ||
                                    selected!.type.toLowerCase() == 'movie'
                                ? s.movie
                                : s.tv,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: AppButton(
                            style: _matchButtonStyle(context),
                            key: const ValueKey('match-edit'),
                            onPressed: submitting ? null : _choose,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    selected?.title ?? widget.originalTitle,
                                    textAlign: TextAlign.start,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SemiIcons.manualMatch(size: 16),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (selected != null &&
                        selected!.type.toLowerCase() != 'movie') ...[
                      const SizedBox(height: 20),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.season),
                                const SizedBox(height: 8),
                                G2StateSurface(
                                  builder: (context, states) => DecoratedBox(
                                    decoration: _fieldDecoration(context, states),
                                    child: TextBox(
                                                                      decoration: _transparentTextBoxDecoration,
                                                                      foregroundDecoration: _noTextBoxForegroundDecoration,
                                                                      padding: const EdgeInsets.symmetric(
                                                                        horizontal: 12,
                                                                        vertical: 8,
                                                                      ),
                                                                      style: FluentTheme.of(context).typography.body
                                                                          ?.copyWith(fontSize: 16),
                                                                      key: const ValueKey('match-season'),
                                                                      controller: seasonController,
                                                                      placeholder: s.seasonHint,
                                                                      inputFormatters: [
                                                                        FilteringTextInputFormatter.digitsOnly,
                                                                        LengthLimitingTextInputFormatter(6),
                                                                      ],
                                                                      onChanged: (_) => setState(() {}),
                                                                    )
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.episode),
                                const SizedBox(height: 8),
                                G2StateSurface(
                                  builder: (context, states) => DecoratedBox(
                                    decoration: _fieldDecoration(context, states),
                                    child: TextBox(
                                                                      decoration: _transparentTextBoxDecoration,
                                                                      foregroundDecoration: _noTextBoxForegroundDecoration,
                                                                      padding: const EdgeInsets.symmetric(
                                                                        horizontal: 12,
                                                                        vertical: 8,
                                                                      ),
                                                                      style: FluentTheme.of(context).typography.body
                                                                          ?.copyWith(fontSize: 16),
                                                                      key: const ValueKey('match-episode'),
                                                                      controller: episodeController,
                                                                      placeholder: s.episodeHint,
                                                                      inputFormatters: [
                                                                        FilteringTextInputFormatter.digitsOnly,
                                                                        LengthLimitingTextInputFormatter(6),
                                                                      ],
                                                                      onChanged: (_) => setState(() {}),
                                                                    )
                                  ),
                                ),
                                if (!validEpisode) Text(s.invalidEpisode),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (failed) ...[const SizedBox(height: 12), Text(s.error)],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchDialog extends StatefulWidget {
  const _SearchDialog({
    required this.strings,
    required this.itemGuid,
    required this.language,
    required this.onSearch,
    required this.files,
  });
  final List<ManageVersionsMatchFile> files;
  final ManageVersionsMatchStrings strings;
  final String itemGuid, language;
  final ManageVersionsMatchSearch onSearch;
  @override
  State<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<_SearchDialog> {
  final controller = TextEditingController();
  List<ManageVersionsMatchCandidate> results = [];
  ManageVersionsMatchCandidate? selected;
  String filter = 'all';
  String source = 'title';
  bool loading = false, searched = false, failed = false;
  int generation = 0;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> search() async {
    if (loading || controller.text.trim().isEmpty) return;
    final current = ++generation;
    setState(() {
      loading = true;
      failed = false;
      selected = null;
    });
    try {
      final found = await widget.onSearch({
        'source': source,
        'source_keyword': controller.text.trim(),
        'lan': widget.language,
        'item_guid': widget.itemGuid,
      });
      if (mounted && current == generation) {
        setState(() {
          results = found;
          searched = true;
          loading = false;
        });
      }
    } catch (_) {
      if (mounted && current == generation) {
        setState(() {
          results = [];
          searched = true;
          loading = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final visible = results
        .where(
          (c) =>
              filter == 'all' ||
              (filter == 'movie'
                  ? c.type.toLowerCase() == 'movie'
                  : c.type.toLowerCase() != 'movie'),
        )
        .toList();
    final size = MediaQuery.sizeOf(context);
    return AppContentDialog<ManageVersionsMatchCandidate>(
      title: s.title,
      key: const ValueKey('match-search-dialog'),
      constraints: BoxConstraints.tightFor(
        width: (size.width - 32).clamp(0.0, 830.0),
        height: (size.height - 32).clamp(0.0, 638.0),
      ),
      closeEnabled: !loading,
      onClose: () => Navigator.of(context).pop(),
      primaryKey: const ValueKey('match-search-confirm'),
      primaryButtonText: s.confirm,
      primaryEnabled: !loading && selected != null,
      onPrimaryPressed: () => Navigator.of(context).pop(selected),
      secondaryKey: const ValueKey('match-search-cancel'),
      secondaryButtonText: s.cancel,
      secondaryEnabled: !loading,
      onSecondaryPressed: () => Navigator.of(context).pop(),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _MatchFiles(files: widget.files, strings: s),
          const SizedBox(height: 24),
          if (s.searchTitle.isNotEmpty) ...[
            Text(
              s.searchTitle,
              style: FluentTheme.of(context).typography.bodyStrong,
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: G2StateSurface(
   builder: (context, states) => DecoratedBox(
     decoration: _fieldDecoration(context, states),
     child: TextBox(
                         decoration: _transparentTextBoxDecoration,
                         foregroundDecoration: _noTextBoxForegroundDecoration,
                         padding: const EdgeInsets.symmetric(
                           horizontal: 12,
                           vertical: 8,
                         ),
                         style: FluentTheme.of(context).typography.body
                             ?.copyWith(fontSize: 16),
                         prefix: _MatchSourceMenu(
                           name: s.name,
                           source: source,
                           onChanged: loading
                               ? null
                               : (value) => setState(() => source = value),
                         ),
                         key: const ValueKey('match-search-input'),
                         enabled: !loading,
                         placeholder: source == 'title'
                             ? s.searchHint
                             : source == 'imdb_id'
                             ? 'IMDb ID'
                             : 'TMDB ID',
                         controller: controller,
                         autofocus: true,
                         suffix: controller.text.isEmpty
                             ? null
                             : HoverButton(
                                 key: const ValueKey('match-search-clear'),
                                 cursor: loading
                                     ? SystemMouseCursors.forbidden
                                     : SystemMouseCursors.click,
                                 onPressed: loading
                                     ? null
                                     : () => setState(controller.clear),
                                 builder: (context, states) => SizedBox(
                                   width: 40,
                                   height: 38,
                                   child: Center(
                                     child: Opacity(
                                       opacity: loading
                                           ? .5
                                           : states.isPressed
                                           ? .8
                                           : states.isHovered
                                           ? 1
                                           : .7,
                                       child: SemiIcons.matchClear(
                                         color: FluentTheme.of(context)
                                             .resources
                                             .textFillColorSecondary,
                                       ),
                                     ),
                                   ),
                                 ),
                               ),
                         onChanged: (_) => setState(() {}),
                         onSubmitted: (_) => search(),
                       )
   ),
 ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 80,
                height: 40,
                child: AppButton(
                  style: _matchButtonStyle(context),
                  key: const ValueKey('match-search'),
                  onPressed: controller.text.trim().isEmpty || loading
                      ? null
                      : search,
                  child: Text(
                    s.search,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (searched || loading)
            Row(
              children: [('all', s.all), ('movie', s.movie), ('tv', s.tv)]
                  .map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AppButton(
                        style: _matchButtonStyle(
                          context,
                          tab: true,
                          active: filter == entry.$1,
                        ),
                        onPressed: () => setState(() {
                          filter = entry.$1;
                        }),
                        child: Text(
                          entry.$2,
                          style: TextStyle(
                            fontWeight: filter == entry.$1
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: loading
                ? Center(child: Text(s.loading))
                : failed
                ? Center(child: Text(s.error))
                : visible.isEmpty && searched
                ? Center(child: Text(s.empty))
                : ListView.builder(
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final c = visible[index];
                      final details = [
                        if (c.firstAirDate != null &&
                            c.firstAirDate!.isNotEmpty)
                          c.lastAirDate?.isNotEmpty == true &&
                                  c.lastAirDate!.split('-').first !=
                                      c.firstAirDate!.split('-').first
                              ? '${c.firstAirDate!.split('-').first}-${c.lastAirDate!.split('-').first}'
                              : c.firstAirDate!.split('-').first,
                        if (c.numberOfSeasons case final count? when count > 0)
                          s.seasonCount?.call(count) ?? '$count',
                        if (c.productionCountries.isNotEmpty)
                          c.productionCountries.join(' '),
                        if (c.genres.isNotEmpty) c.genres.join(' '),
                      ].join(' / ');
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: AppButton(
                          style: _matchButtonStyle(context, result: true),
                          key: ValueKey(
                            'match-result-${c.source}-${c.sourceId}',
                          ),
                          onPressed: () => setState(() => selected = c),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 46,
                                height: 70,
                                child:
                                    c.posterLink == null ||
                                        c.posterLink!.isEmpty
                                    ? const MediaPosterPlaceholder(size: 32)
                                    : c.posterLink!.startsWith('/')
                                    ? FnCachedImage(
                                        posterPath: c.posterLink!,
                                        width: 200,
                                        errorWidget:
                                            const MediaPosterPlaceholder(
                                              size: 32,
                                            ),
                                      )
                                    : Image.network(
                                        c.posterLink!,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) =>
                                            const MediaPosterPlaceholder(
                                              size: 32,
                                            ),
                                      ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(c.title),
                                    Text(
                                      c.type.toLowerCase() == 'movie'
                                          ? s.movie
                                          : s.tv,
                                    ),
                                    Text(
                                      details,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: identical(selected, c)
                                      ? appDialogPrimaryColor
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: identical(selected, c)
                                        ? appDialogPrimaryColor
                                        : FluentTheme.of(context)
                                              .resources
                                              .textFillColorSecondary,
                                  ),
                                ),
                                child: identical(selected, c)
                                    ? SemiIcons.matchRadio(color: Colors.white)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Shared, independently scrollable file paths in both matching stages.
class _MatchFiles extends StatefulWidget {
  const _MatchFiles({required this.files, required this.strings});
  final List<ManageVersionsMatchFile> files;
  final ManageVersionsMatchStrings strings;
  @override
  State<_MatchFiles> createState() => _MatchFilesState();
}

class _MatchFilesState extends State<_MatchFiles> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.strings.location, style: theme.typography.bodyStrong),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: g2Decoration(
            color: theme.resources.subtleFillColorSecondary,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 250),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final file
                          in expanded ? widget.files : widget.files.take(1))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: SelectableText(
                            file.location,
                            textAlign: TextAlign.start,
                            maxLines: 2,
                            style: theme.typography.body?.copyWith(
                              color: theme.resources.textFillColorSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (widget.files.length > 1)
                AppHyperlinkButton(
                  key: const ValueKey('match-files-toggle'),
                  onPressed: () => setState(() => expanded = !expanded),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        expanded && widget.strings.collapse.isNotEmpty
                            ? widget.strings.collapse
                            : '${widget.strings.fileCount(widget.files.length)} ${widget.strings.viewAll}',
                      ),
                      const SizedBox(width: 4),
                      RotatedBox(
                        quarterTurns: expanded ? 2 : 0,
                        child: SemiIcons.chevronDown(size: 18),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

ShapeDecoration _fieldDecoration(BuildContext context, Set<WidgetState> states) {
  final resources = FluentTheme.of(context).resources;
  return g2Decoration(
    color: states.contains(WidgetState.hovered)
        ? resources.subtleFillColorTertiary
        : resources.subtleFillColorSecondary,
    borderRadius: BorderRadius.circular(8),
    side: BorderSide(
      color: states.contains(WidgetState.focused)
          ? appDialogPrimaryColor
          : Colors.transparent,
    ),
  );
}

const _transparentTextBoxDecoration =
    WidgetStatePropertyAll<BoxDecoration>(
      BoxDecoration(
        color: Colors.transparent,
        border: Border.fromBorderSide(
          BorderSide(color: Colors.transparent),
        ),
      ),
    );
const _noTextBoxForegroundDecoration =
    WidgetStatePropertyAll<BoxDecoration>(BoxDecoration(border: Border()));

ButtonStyle _matchButtonStyle(
  BuildContext context, {
  bool result = false,
  bool tab = false,
  bool active = false,
}) {
  final resources = FluentTheme.of(context).resources;
  return ButtonStyle(
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      if (states.isPressed) return resources.controlFillColorTertiary;
      if (states.isHovered) return resources.subtleFillColorTertiary;
      return tab || result
          ? Colors.transparent
          : resources.subtleFillColorSecondary;
    }),
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? resources.textFillColorDisabled
          : active
          ? appDialogPrimaryColor
          : resources.textFillColorPrimary,
    ),
    shape: WidgetStatePropertyAll(
      RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(result ? 12 : 8),
      ),
    ),
    padding: WidgetStatePropertyAll(
      result
          ? const EdgeInsets.fromLTRB(12, 4, 16, 4)
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
  );
}

class _MatchSourceMenu extends StatefulWidget {
  const _MatchSourceMenu({
    required this.name,
    required this.source,
    required this.onChanged,
  });
  final String name, source;
  final ValueChanged<String>? onChanged;
  @override
  State<_MatchSourceMenu> createState() => _MatchSourceMenuState();
}

class _MatchSourceMenuState extends State<_MatchSourceMenu> {
  final flyout = FlyoutController();
  @override
  void dispose() {
    flyout.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = {
      'title': widget.name,
      'imdb_id': 'IMDb ID',
      'tmdb_id': 'TMDB ID',
    };
    final theme = FluentTheme.of(context);
    return FlyoutTarget(
      controller: flyout,
      child: HoverButton(
        key: const ValueKey('match-search-source'),
        cursor: widget.onChanged == null
            ? SystemMouseCursors.forbidden
            : SystemMouseCursors.click,
        onPressed: widget.onChanged == null
            ? null
            : () {
                if (flyout.isOpen) return;
                flyout.showFlyout<void>(
                  placementMode: FlyoutPlacementMode.bottomLeft,
                  builder: (menu) => Clickable(
                    child: GlassMenuFlyout(
                      items: [
                        for (final option in options.entries)
                          MenuFlyoutItem(
                            text: Text(option.value),
                            onPressed: () {
                              Flyout.of(menu).close();
                              widget.onChanged?.call(option.key);
                            },
                          ),
                      ],
                    ),
                  ),
                );
              },
        builder: (context, states) => Container(
          height: 38,
          width: Localizations.localeOf(context).languageCode == 'en'
              ? 140
              : 110,
          decoration: g2Decoration(
            color: states.isHovered
                ? theme.resources.subtleFillColorSecondary
                : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        options[widget.source]!,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          color: theme.resources.textFillColorSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SemiIcons.chevronDown(
                      size: 16,
                      color: theme.resources.textFillColorSecondary,
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: 20,
                color: theme.resources.controlStrokeColorDefault,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
