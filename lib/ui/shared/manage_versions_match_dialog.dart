import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import 'dialogs/app_dialog.dart';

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
  });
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
}) {
  assert(files.isNotEmpty);
  return showDialog<bool>(
    context: context,
    builder: (_) => ManageVersionsMatchDialog(
      strings: strings,
      itemGuid: itemGuid,
      originalTitle: originalTitle,
      files: files,
      onSearch: onSearch,
      onSubmit: onSubmit,
      language: language,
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
  }) : assert(files.length > 0);
  final ManageVersionsMatchStrings strings;
  final String itemGuid, originalTitle;
  final List<ManageVersionsMatchFile> files;
  final ManageVersionsMatchSearch onSearch;
  final ManageVersionsMatchSubmit onSubmit;
  final String language;
  @override
  State<ManageVersionsMatchDialog> createState() =>
      _ManageVersionsMatchDialogState();
}

class _ManageVersionsMatchDialogState extends State<ManageVersionsMatchDialog> {
  ManageVersionsMatchCandidate? selected;
  final seasonController = TextEditingController();
  final episodeController = TextEditingController();
  bool allFiles = false, submitting = false, failed = false;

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
        'media_guids': widget.files.map((e) => e.guid).toList(),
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
    return AppDialog<bool>(
      title: s.title,
      constraints: const BoxConstraints(maxWidth: 920, maxHeight: 678),
      onClose: submitting ? null : () => Navigator.of(context).pop(),
      content: SizedBox(
        width: 872,
        height: 500,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.location),
            const SizedBox(height: 12),
            Text(
              widget.files.first.location,
              maxLines: allFiles ? null : 2,
              overflow: allFiles ? null : TextOverflow.ellipsis,
            ),
            if (widget.files.length > 1) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(s.fileCount(widget.files.length)),
                  const SizedBox(width: 12),
                  HyperlinkButton(
                    onPressed: () => setState(() => allFiles = !allFiles),
                    child: Text(s.viewAll),
                  ),
                ],
              ),
              if (allFiles)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 120),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final file in widget.files.skip(1))
                          Text(file.location),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 32),
            Text(
              s.matchInfo,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                SizedBox(width: 100, child: Text(s.type)),
                Text(
                  selected == null || selected!.type.toLowerCase() == 'movie'
                      ? s.movie
                      : s.tv,
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                SizedBox(width: 100, child: Text(s.name)),
                Expanded(
                  child: HyperlinkButton(
                    key: const ValueKey('match-edit'),
                    onPressed: submitting ? null : _choose,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            selected?.title ?? widget.originalTitle,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(FluentIcons.edit, size: 14),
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
                        TextBox(
                          key: const ValueKey('match-season'),
                          controller: seasonController,
                          placeholder: s.seasonHint,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          onChanged: (_) => setState(() {}),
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
                        TextBox(
                          key: const ValueKey('match-episode'),
                          controller: episodeController,
                          placeholder: s.episodeHint,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          onChanged: (_) => setState(() {}),
                        ),
                        if (!validEpisode) Text(s.invalidEpisode),
                      ],
                    ),
                  ),
                ],
              ),
            ],
            if (failed) ...[const SizedBox(height: 12), Text(s.error)],
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Button(
                  onPressed: submitting
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: Text(s.cancel),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  key: const ValueKey('match-submit'),
                  onPressed:
                      selected == null ||
                          submitting ||
                          (selected!.type.toLowerCase() != 'movie' &&
                              !validEpisode)
                      ? null
                      : _submit,
                  child: Text(s.confirm),
                ),
              ],
            ),
          ],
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
  });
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
        'source': 'title',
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
    return AppDialog<ManageVersionsMatchCandidate>(
      title: s.title,
      constraints: const BoxConstraints(maxWidth: 830, maxHeight: 564),
      onClose: () => Navigator.of(context).pop(),
      content: SizedBox(
        width: 782,
        height: 444,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(s.name),
                const SizedBox(width: 16),
                Expanded(
                  child: TextBox(
                    key: const ValueKey('match-search-input'),
                    controller: controller,
                    onChanged: (_) => setState(() {
                      generation++;
                      loading = false;
                      selected = null;
                      results = [];
                      searched = false;
                    }),
                    onSubmitted: (_) => search(),
                  ),
                ),
                const SizedBox(width: 12),
                Button(
                  key: const ValueKey('match-search'),
                  onPressed: controller.text.trim().isEmpty || loading
                      ? null
                      : search,
                  child: Text(s.search),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [('all', s.all), ('movie', s.movie), ('tv', s.tv)]
                  .map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Button(
                        onPressed: () => setState(() {
                          filter = entry.$1;
                          selected = null;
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
                            c.firstAirDate!.split('-').first,
                          ...c.productionCountries,
                          ...c.genres,
                        ].join(' / ');
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Button(
                            key: ValueKey(
                              'match-result-${c.source}-${c.sourceId}',
                            ),
                            onPressed: () => setState(() => selected = c),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 48,
                                  height: 68,
                                  child:
                                      c.posterLink == null ||
                                          c.posterLink!.isEmpty
                                      ? const Icon(FluentIcons.photo2)
                                      : Image.network(
                                          c.posterLink!,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) =>
                                              const Icon(FluentIcons.photo2),
                                        ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
                                Icon(
                                  identical(selected, c)
                                      ? FluentIcons.radio_btn_on
                                      : FluentIcons.radio_btn_off,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Button(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(s.cancel),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  key: const ValueKey('match-search-confirm'),
                  onPressed: selected == null
                      ? null
                      : () => Navigator.of(context).pop(selected),
                  child: Text(s.confirm),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
