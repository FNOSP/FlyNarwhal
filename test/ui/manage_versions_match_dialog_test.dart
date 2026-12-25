import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:fly_narwhal/ui/shared/app_button.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/shared/manage_versions_match_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/media_remote_data_source.dart';
import 'package:fly_narwhal/data/models/home_models.dart';
import 'package:fly_narwhal/data/models/media_item_file_models.dart';
import 'package:fly_narwhal/data/models/movie_detail_models.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/file_providers.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/shared/manage_versions_dialog.dart';

void main() {
  const strings = ManageVersionsMatchStrings(
    title: 'Manual',
    location: 'Location',
    fileCount: count,
    viewAll: 'View all',
    matchInfo: 'Match info',
    type: 'Type',
    movie: 'Movie',
    tv: 'TV',
    name: 'Name',
    search: 'Search',
    all: 'All',
    cancel: 'Cancel',
    confirm: 'Confirm',
    empty: 'Empty',
    error: 'Error',
    loading: 'Loading',
    season: 'Season',
    episode: 'Episode',
    seasonHint: 'All seasons',
    episodeHint: 'All episodes',
    invalidEpisode: 'Episode cannot be zero',
  );
  testWidgets('direct match replaces loading on the same route', (
    tester,
  ) async {
    final source = _MatchSource();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaRemoteDataSourceProvider.overrideWithValue(source),
          authorizedDirsProvider.overrideWith((_) async => []),
        ],
        child: FluentApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Button(
              onPressed: () => openManualMatch(context, 'item'),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final dialogs = find.byType(ContentDialog);
    expect(dialogs, findsOneWidget);
    final route = ModalRoute.of(tester.element(dialogs));
    expect(find.byType(ProgressRing), findsOneWidget);
    source.files.complete(Success([_MatchSource.file]));
    await tester.pumpAndSettle();
    expect(dialogs, findsNWidgets(2));
    expect(find.byType(ProgressRing), findsNothing);
    expect(
      ModalRoute.of(
        tester.element(find.byKey(const ValueKey('manual-match-dialog'))),
      ),
      same(route),
    );
    await tester.tap(find.byKey(const ValueKey('match-search-cancel')).first);
    await tester.pumpAndSettle();
    expect(dialogs, findsOneWidget);
    expect(find.byKey(const ValueKey('manual-match-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('match-cancel')).first);
    await tester.pumpAndSettle();
    expect(dialogs, findsNothing);
  });

  testWidgets('selection stays a draft until final confirmation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, dynamic>? searchBody, submitted;
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Button(
            child: const Text('Open'),
            onPressed: () => showManageVersionsMatchDialog(
              context: context,
              strings: strings,
              language: 'en',
              itemGuid: 'item',
              originalTitle: 'Original',
              files: const [
                ManageVersionsMatchFile(guid: 'a', location: '/a'),
                ManageVersionsMatchFile(guid: 'b', location: '/b'),
              ],
              onSearch: (body) async {
                searchBody = body;
                return const [
                  ManageVersionsMatchCandidate(
                    source: 'tmdb',
                    sourceId: '42',
                    title: 'Result',
                    type: 'movie',
                  ),
                ];
              },
              onSubmit: (body) async {
                submitted = body;
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final dialog = find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.constraints?.maxHeight == 678 &&
          widget.constraints?.maxWidth == 920,
    );
    final footer = find.byKey(const ValueKey('match-submit')).first;
    expect(
      tester.getRect(dialog).bottom - tester.getRect(footer).bottom,
      closeTo(24, 1),
    );
    expect(
      tester.widget<Text>(find.text('Original')).textAlign,
      TextAlign.start,
    );
    expect(
      tester
          .widget<SelectableText>(find.widgetWithText(SelectableText, '/a'))
          .textAlign,
      TextAlign.start,
    );
    expect(
      tester
          .widget<AppFilledButton>(
            find.byKey(const ValueKey('match-submit')).first,
          )
          .onPressed,
      isNull,
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    Future<MouseCursor?> hover(String key) async {
      await mouse.moveTo(tester.getCenter(find.byKey(ValueKey(key)).first));
      await tester.pumpAndSettle();
      return tester.binding.mouseTracker.debugDeviceActiveCursor(1);
    }

    expect(await hover('match-edit'), SystemMouseCursors.click);
    await tester.tap(find.byKey(const ValueKey('match-edit')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AppButton>(find.byKey(const ValueKey('match-search')))
          .onPressed,
      isNull,
    );
    expect(await hover('match-search'), isNot(SystemMouseCursors.click));
    await tester.enterText(
      find.byKey(const ValueKey('match-search-input')),
      'query',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('match-search')));
    await tester.pumpAndSettle();
    expect(searchBody, {
      'source': 'title',
      'source_keyword': 'query',
      'lan': 'en',
      'item_guid': 'item',
    });
    expect(await hover('match-result-tmdb-42'), SystemMouseCursors.click);
    await mouse.removePointer();
    await tester.tap(find.byKey(const ValueKey('match-result-tmdb-42')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-search-confirm')).first);
    await tester.pumpAndSettle();
    expect(find.text('Result'), findsOneWidget);
    expect(submitted, isNull);
    await tester.tap(find.byKey(const ValueKey('match-submit')).first);
    await tester.pumpAndSettle();
    expect(submitted, {
      'item_guid': 'item',
      'source_id': '42',
      'source': 'tmdb',
      'type': 'movie',
      'media_guids': ['a', 'b'],
    });
  });
  testWidgets('TV fields validate and serialize selected season and episode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, dynamic>? submitted;
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Button(
            child: const Text('Open'),
            onPressed: () => showManageVersionsMatchDialog(
              context: context,
              strings: strings,
              language: 'en',
              itemGuid: 'item',
              originalTitle: 'Original',
              files: const [ManageVersionsMatchFile(guid: 'a', location: '/a')],
              onSearch: (_) async => const [
                ManageVersionsMatchCandidate(
                  source: 'tmdb',
                  sourceId: '2',
                  title: 'Series',
                  type: 'Tv',
                ),
              ],
              onSubmit: (body) async {
                submitted = body;
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('match-search-input')),
      'series',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('match-search')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-result-tmdb-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-search-confirm')).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('match-episode')), '0');
    await tester.pump();
    expect(
      tester
          .widget<AppFilledButton>(
            find.byKey(const ValueKey('match-submit')).first,
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byKey(const ValueKey('match-episode')), '3');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('match-submit')).first);
    await tester.pumpAndSettle();
    expect(submitted!['season_number'], 1);
    expect(submitted!['episode_number'], 3);
    expect(submitted!['scrap_tv_type'], 'SingleEpisode');
  });

  Future<void> openFlow(
    WidgetTester tester, {
    required ManageVersionsMatchSearch onSearch,
    required ManageVersionsMatchSubmit onSubmit,
    bool allFiles = true,
    Size size = const Size(1100, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      FluentApp(
        home: Builder(
          builder: (context) => Button(
            child: const Text('Open'),
            onPressed: () => showManageVersionsMatchDialog(
              context: context,
              strings: strings,
              language: 'en',
              itemGuid: 'item',
              originalTitle: 'Original',
              searchInitially: true,
              allFiles: allFiles,
              files: const [
                ManageVersionsMatchFile(guid: 'a', location: '/a'),
                ManageVersionsMatchFile(guid: 'b', location: '/b'),
              ],
              onSearch: onSearch,
              onSubmit: onSubmit,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('ID searches preserve keyword and draft until a new search', (
    tester,
  ) async {
    final bodies = <Map<String, dynamic>>[];
    var writes = 0;
    await openFlow(
      tester,
      onSearch: (body) async {
        bodies.add(body);
        return const [
          ManageVersionsMatchCandidate(
            source: 'tmdb',
            sourceId: '42',
            title: 'Result',
            type: 'Movie',
          ),
        ];
      },
      onSubmit: (_) async {
        writes++;
      },
    );
    expect(find.byKey(const ValueKey('match-search-dialog')), findsOneWidget);
    expect(find.text('Location'), findsNWidgets(2));
    await tester.enterText(
      find.byKey(const ValueKey('match-search-input')),
      'tt1677720',
    );
    await tester.tap(find.byKey(const ValueKey('match-search-source')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('IMDb ID').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-search')));
    await tester.pumpAndSettle();
    expect(bodies.last['source'], 'imdb_id');
    expect(bodies.last['source_keyword'], 'tt1677720');
    await tester.tap(find.byKey(const ValueKey('match-result-tmdb-42')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-search-source')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TMDB ID').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AppFilledButton>(
            find.byKey(const ValueKey('match-search-confirm')).first,
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const ValueKey('match-search')));
    await tester.pumpAndSettle();
    expect(bodies.last['source'], 'tmdb_id');
    expect(
      tester
          .widget<AppFilledButton>(
            find.byKey(const ValueKey('match-search-confirm')).first,
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const ValueKey('match-search-cancel')).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('manual-match-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('match-cancel')).first);
    await tester.pumpAndSettle();
    expect(find.byType(ContentDialog), findsNothing);
    expect(writes, 0);
  });

  testWidgets('all-file submit is single flight and failed draft can retry', (
    tester,
  ) async {
    var calls = 0;
    Map<String, dynamic>? submitted;
    final pending = Completer<void>();
    await openFlow(
      tester,
      onSearch: (_) async => const [
        ManageVersionsMatchCandidate(
          source: 'tmdb',
          sourceId: '42',
          title: 'Result',
          type: 'Movie',
        ),
      ],
      onSubmit: (body) async {
        submitted = body;
        calls++;
        if (calls == 1) await pending.future;
      },
    );
    await tester.enterText(
      find.byKey(const ValueKey('match-search-input')),
      'query',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-result-tmdb-42')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-search-confirm')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-submit')).first);
    await tester.pump();
    expect(calls, 1);
    expect(submitted!['media_guids'], isEmpty);
    expect(
      tester
          .widget<AppFilledButton>(
            find.byKey(const ValueKey('match-submit')).first,
          )
          .onPressed,
      isNull,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const ValueKey('manual-match-dialog')), findsOneWidget);
    pending.completeError(Exception('failure'));
    await tester.pumpAndSettle();
    expect(find.text('Error'), findsOneWidget);
    expect(find.text('Result'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('match-submit')).first);
    await tester.pumpAndSettle();
    expect(calls, 2);
  });

  testWidgets('small window file expansion hover focus and empty search', (
    tester,
  ) async {
    await openFlow(
      tester,
      size: const Size(720, 560),
      onSearch: (_) async => [],
      onSubmit: (_) async {},
    );
    final toggle = find.byKey(const ValueKey('match-files-toggle')).last;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(toggle));
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('/b'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.enterText(
      find.byKey(const ValueKey('match-search-input')),
      'missing',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('match-search')));
    await tester.pumpAndSettle();
    expect(find.text('Empty'), findsOneWidget);
    final clear = find.byKey(const ValueKey('match-search-clear'));
    expect(tester.getSize(clear).width, 40);
    final search = find.byKey(const ValueKey('match-search'));
    expect(tester.getSize(search), const Size(80, 40));
    expect(
      tester.getSize(find.byKey(const ValueKey('match-search-input'))).height,
      40,
    );
    for (final target in [
      toggle,
      clear,
      search,
      find.byKey(const ValueKey('match-search-source')),
    ]) {
      await mouse.moveTo(tester.getCenter(target));
      await tester.pumpAndSettle();
      expect(
        tester.binding.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.click,
        reason: target.toString(),
      );
    }
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(clear, findsNothing);
    expect(find.text('Empty'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await mouse.removePointer();
  });
}

String count(int n) => '$n files';

class _MatchSource implements MediaRemoteDataSource {
  static const file = MediaItemFile(
    mediaGuid: 'media',
    itemGuid: 'item',
    filename: 'sample.mkv',
    filePath: '/sample.mkv',
    duration: 1,
    createTime: 0,
  );
  final files = Completer<ApiResult<List<MediaItemFile>>>();
  @override
  Future<ApiResult<List<MediaItemFile>>> getItemFiles(String guid) =>
      files.future;
  @override
  Future<ApiResult<ItemResponse>> getItemDetail(String guid) async => Success(
    ItemResponse.fromJson({
      'guid': guid,
      'title': 'Sample',
      'type': 'Video',
      'tv_title': '',
      'parent_title': '',
      'trim_id': '',
      'vote_average': '',
      'play_error': '',
      'parent_guid': '',
      'ancestor_name': '',
      'play_item_guid': '',
    }),
  );
  @override
  Future<ApiResult<List<MediaDbListResponse>>> getMediaDbList() async =>
      const Success([]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
