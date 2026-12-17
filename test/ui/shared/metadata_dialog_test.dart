import 'dart:ui' show PointerDeviceKind;

import 'package:fly_narwhal/data/models/home_models.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/metadata_image_remote_data_source.dart';
import 'package:fly_narwhal/providers/metadata_image_providers.dart';
import 'package:fly_narwhal/data/datasources/remote/media_remote_data_source.dart';
import 'package:fly_narwhal/data/storage/preferences_manager.dart';
import 'package:fly_narwhal/domain/entities/media_type.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/metadata.dart';
import 'package:fly_narwhal/providers/global_refresh.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/shared/metadata_dialog.dart';

class FakePreferences implements PreferencesManager {
  @override
  String? getBaseUrl() => null;
  @override
  String? getToken() => null;
  @override
  String? getCookie() => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeImages implements MetadataImageRemoteDataSource {
  @override
  Future<ApiResult<List<MetadataImageResult>>> search({
    required String guid,
    required String category,
    required String photoType,
  }) async {
    expect(guid, 'fixture');
    expect(category, 'movie');
    return Success([
      MetadataImageResult(filename: '', hashPath: '/new-$photoType'),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeMetadataSource implements MediaRemoteDataSource {
  Map<String, dynamic> values = {
    'posters': '/old-cover',
    'backdrops': '/old-backdrop',
    'logos': '/old-logo',
    'is_official': false,
    'title': 'Original title',
    'overview': 'Original overview',
    'rating': 7.2,
    'air_date': '',
    'production_countries': <Object>[],
    'genres': <Object>[],
    'content_rating': '',
    'content_rating_opts': <String>[],
    'credits': <Map<String, dynamic>>[],
  };
  Map<String, dynamic>? saved;
  final refreshes = <bool>[];
  int refreshEvents = 0;
  @override
  Future<ApiResult<Map<String, dynamic>>> getEditDetail(String guid) async =>
      Success({...values});
  @override
  Future<ApiResult<bool>> saveEditDetail(
    String guid,
    Map<String, dynamic> fields,
  ) async {
    saved = {...fields};
    values = {...fields};
    return const Success(true);
  }

  @override
  Future<ApiResult<bool>> refreshItemMetadata(
    String guid, {
    bool missingOnly = false,
  }) async {
    refreshes.add(missingOnly);
    return const Success(true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeRefreshManager extends GlobalRefreshManager {
  FakeRefreshManager(super.ref, this.source);
  final FakeMetadataSource source;
  @override
  Future<GlobalRefreshRequest> requestRefresh({
    ItemMetadataUpdate? metadata,
  }) async {
    source.refreshEvents++;
    return GlobalRefreshRequest(
      id: source.refreshEvents,
      onBaseMediaLibraryRefresh: () async {},
    );
  }
}

class QaApp extends StatelessWidget {
  const QaApp({super.key, required this.source});
  final FakeMetadataSource source;
  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      mediaRemoteDataSourceProvider.overrideWithValue(source),
      metadataImageRemoteDataSourceProvider.overrideWithValue(FakeImages()),
      preferencesManagerProvider.overrideWithValue(FakePreferences()),
      metadataTagsProvider.overrideWith(
        (ref, field) async => <Object, String>{},
      ),
      globalRefreshManagerProvider.overrideWith(
        (ref) => FakeRefreshManager(ref, source),
      ),
    ],
    child: FluentApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Builder(
        builder: (context) => Column(
          children: [
            for (final edit in [true, false])
              Button(
                key: ValueKey(edit ? 'qa-edit' : 'qa-refresh'),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) =>
                      MetadataDialog('fixture', MediaType.movie, edit),
                ),
                child: Text(edit ? 'Edit' : 'Refresh'),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _imageAction(
  WidgetTester tester,
  String field,
  String action,
) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer();

  await mouse.moveTo(
    tester.getCenter(find.byKey(ValueKey('metadata-image-$field'))),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('metadata-$action-$field')));
  await mouse.removePointer();
}

void main() {
  test(
    'a confirmed edit updates just the matching card and keeps stream data',
    () {
      final before = MediaItem(
        guid: 'fixture',
        title: 'old',
        mediaStream: MediaStream(resolutions: ['4K']),
        isFavorite: 1,
      );
      final other = MediaItem(guid: 'other', title: 'other');
      final update = ItemMetadataUpdate(
        'fixture',
        MetadataDraft(MediaType.movie, {
          'title': 'new',
          'posters': '/poster',
          'rating': 8.2,
          'overview': 'new overview',
        }).payload(),
      );
      final after = update.apply([before, other]);
      expect(after.last, same(other));
      expect(after.first.title, 'new');
      expect(after.first.voteAverage, '8.2');
      expect(after.first.effectivePoster, '/poster');
      expect(after.first.overview, 'new overview');
      expect(after.first.mediaStream?.resolutions, ['4K']);
      expect(after.first.isFavorite, 1);
    },
  );
  testWidgets(
    'cloud selection submits each new hash and preserves the other fields',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final source = FakeMetadataSource();
      source.values['is_official'] = true;
      await tester.pumpWidget(QaApp(source: source));
      await tester.tap(find.byKey(const ValueKey('qa-edit')));
      await tester.pumpAndSettle();
      for (final field in ['posters', 'backdrops', 'logos']) {
        await _imageAction(tester, field, 'search');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('metadata-choice-$field-0')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK').last);
        await tester.pumpAndSettle();
        expect(source.saved, isNull);
      }
      await tester.tap(find.text('OK').last);
      await tester.pumpAndSettle();
      for (final field in ['posters', 'backdrops', 'logos']) {
        expect(source.saved![field], '/new-$field');
        expect(source.saved!['${field}_locked'], true);
      }
      expect(source.saved!['rating'], 7.2);
    },
  );
  test(
    'movie draft matches web field types and drops unrelated response keys',
    () {
      final form = MetadataDraft(MediaType.movie, {
        'title': ' Test ',
        'rating': 9,
        'unknown': true,
        'genres': [1, 2],
        'trim_id': 'id',
        'logos_locked': true,
      });
      expect(form.valid, true);
      form.change('rating', '9.12');
      expect(form.valid, false);
      form.change('rating', '');
      expect(form.payload()['rating'], 0);
      form.change('rating', '7.3');
      final data = form.payload();
      expect(data['rating'], 7.3);
      expect(data['title'], 'Test');
      expect(data.containsKey('unknown'), false);
      expect(data['logos_locked'], true);
      expect(data['rating_locked'], true);
      expect(data['genres'], [1, 2]);
      expect(data['poster_list'], isEmpty);
      expect(data.length, 32);
    },
  );
  testWidgets('edit fields, locks and images persist in fake source', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final source = FakeMetadataSource();
    await tester.pumpWidget(QaApp(source: source));
    await tester.tap(find.byKey(const ValueKey('qa-edit')));
    await tester.pumpAndSettle();
    for (final field in ['posters', 'backdrops', 'logos']) {
      await _imageAction(tester, field, 'delete');
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(source.saved, isNull);
    expect(source.values['posters'], '/old-cover');
    expect(source.values['backdrops'], '/old-backdrop');
    expect(source.values['logos'], '/old-logo');
    await tester.tap(find.byKey(const ValueKey('qa-edit')));
    await tester.pumpAndSettle();
    for (final field in ['posters', 'backdrops', 'logos']) {
      await _imageAction(tester, field, 'delete');
      await tester.pumpAndSettle();
    }
    for (final entry in {
      'title': 'Updated title',
      'overview': 'Updated overview',
      'rating': '8.4',
    }.entries) {
      final field = find.byKey(ValueKey('metadata-${entry.key}'));
      await tester.ensureVisible(field);
      await tester.enterText(field, entry.value);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    expect(source.saved, isNotNull);
    expect(source.refreshEvents, 1);
    for (final field in ['posters', 'backdrops', 'logos']) {
      expect(source.saved![field], '');
      expect(source.saved!['${field}_locked'], true);
    }
    expect(source.saved!['title'], 'Updated title');
    expect(source.saved!['overview'], 'Updated overview');
    expect(source.saved!['rating'], 8.4);
    for (final field in ['title', 'overview', 'rating']) {
      expect(source.saved!['${field}_locked'], true);
    }
    await tester.tap(find.byKey(const ValueKey('qa-edit')));
    await tester.pumpAndSettle();
    for (final entry in {
      'title': 'Updated title',
      'overview': 'Updated overview',
      'rating': '8.4',
    }.entries) {
      final box = tester.widget<TextFormBox>(
        find.byKey(ValueKey('metadata-${entry.key}')),
      );
      expect(box.initialValue, entry.value);
    }
    await tester.tap(find.byKey(const ValueKey('metadata-lock-title')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    expect(source.saved!['title_locked'], false);
    await tester.tap(find.byKey(const ValueKey('qa-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('metadata-lock-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    for (final field in [
      'posters',
      'backdrops',
      'logos',
      'title',
      'overview',
      'rating',
      'air_date',
      'production_countries',
      'genres',
      'content_rating',
      'credits',
    ]) {
      expect(source.saved!['${field}_locked'], true, reason: field);
    }
  });
  testWidgets('both refresh choices reach fake source', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final source = FakeMetadataSource();
    await tester.pumpWidget(QaApp(source: source));
    for (final missing in [false, true]) {
      await tester.tap(find.byKey(const ValueKey('qa-refresh')));
      await tester.pumpAndSettle();
      if (missing) {
        await tester.tap(find.byKey(const ValueKey('metadata-missing-true')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Refresh').last);
      await tester.pumpAndSettle(const Duration(seconds: 2));
    }
    expect(source.refreshes, [false, true]);
    expect(source.refreshEvents, 2);
  });
}
