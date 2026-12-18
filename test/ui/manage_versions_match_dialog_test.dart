import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/shared/manage_versions_match_dialog.dart';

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
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('match-submit')))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const ValueKey('match-edit')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Button>(find.byKey(const ValueKey('match-search')))
          .onPressed,
      isNull,
    );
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
    await tester.tap(find.byKey(const ValueKey('match-result-tmdb-42')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('match-search-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Result'), findsOneWidget);
    expect(submitted, isNull);
    await tester.tap(find.byKey(const ValueKey('match-submit')));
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
    await tester.tap(find.byKey(const ValueKey('match-search-confirm')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('match-episode')), '0');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('match-submit')))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byKey(const ValueKey('match-episode')), '3');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('match-submit')));
    await tester.pumpAndSettle();
    expect(submitted!['season_number'], 1);
    expect(submitted!['episode_number'], 3);
    expect(submitted!['scrap_tv_type'], 'SingleEpisode');
  });
}

String count(int n) => '$n files';
