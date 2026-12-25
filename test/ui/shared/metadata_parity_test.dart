import 'package:fly_narwhal/ui/shared/metadata_icon.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

import 'package:fly_narwhal/providers/metadata.dart';
import 'package:fly_narwhal/domain/entities/media_type.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/metadata_image_remote_data_source.dart';
import 'package:fly_narwhal/providers/metadata_image_providers.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'metadata_dialog_test.dart' as fixtures;

class _Images extends fixtures.FakeImages {
  int uploads = 0;
  @override
  Future<ApiResult<MetadataImageResult>> upload({
    required List<int> bytes,
    required String filename,
    required String imageType,
  }) async {
    uploads++;
    expect(imageType, 'poster');
    return const Success(
      MetadataImageResult(filename: 'avatar.png', hashPath: '/avatar'),
    );
  }
}

class _Source extends fixtures.FakeMetadataSource {
  int created = 0;
  @override
  Future<ApiResult<String>> createCredit(
    String name, {
    String? profilePath,
  }) async {
    expect(profilePath, '/avatar');
    created++;
    return const Success('created');
  }
}

void main() {
  test('draft avatars upload before creating a person and never leak bytes on retry', () async {
    final source = _Source();
    final images = _Images();
    final container = ProviderContainer(
      overrides: [
        mediaRemoteDataSourceProvider.overrideWithValue(source),
        metadataImageRemoteDataSourceProvider.overrideWithValue(images),
      ],
    );
    addTearDown(container.dispose);
    final draft = MetadataDraft(MediaType.movie, {
      'title': 'Test',
      'credits': [
        {'name': 'A', 'person_guid': '', '_pendingAvatar': Uint8List(3)},
      ],
    });
    final prepare = container.read(prepareMetadataProvider);
    await prepare(draft);
    await prepare(draft);
    expect(images.uploads, 1);
    expect(source.created, 1);
    expect(draft.payload()['credits'], [
      {'name': 'A', 'person_guid': 'created', 'profile_path': '/avatar'},
    ]);
  });
  test('future release dates and reversed TV dates are rejected', () {
    expect(
      MetadataDraft(MediaType.movie, {'air_date': '2999-01-01'}).validDates,
      isFalse,
    );
    expect(
      MetadataDraft(MediaType.tv, {
        'first_air_date': '2020-01-01',
        'last_air_date': '2019-01-01',
      }).validDates,
      isFalse,
    );
  });
  testWidgets('overview counts, rating validation and clear follow the draft', (
    tester,
  ) async {
    final source = fixtures.FakeMetadataSource();
    await tester.pumpWidget(fixtures.QaApp(source: source));
    await tester.tap(find.byKey(const ValueKey('qa-edit')));
    await tester.pumpAndSettle();
    final overview = find.byKey(const ValueKey('metadata-overview'));
    await tester.ensureVisible(overview);
    await tester.enterText(overview, 'Hello');
    await tester.pumpAndSettle();
    expect(find.text('5/5000'), findsOneWidget);
    final rating = find.byKey(const ValueKey('metadata-rating'));
    await tester.ensureVisible(rating);
    await tester.enterText(rating, '8.55');
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    expect(source.saved, isNull);
    expect(find.text('Use at most one decimal place.'), findsOneWidget);
    await tester.tap(rating);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('metadata-clear-rating')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    expect(source.saved?['rating'], 0);
  });
  testWidgets('dialog lock colors, drag order, date and selector', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final source = fixtures.FakeMetadataSource();
    source.values['job_types_opts'] = ['Actor', 'Director'];
    source.values['content_rating_opts'] = ['G', 'PG'];
    source.values['credits'] = [
      {
        'name': 'Alice',
        'person_guid': 'a',
        'job': 'Actor',
        'role': 'Hero',
        'order': 0,
      },
      {
        'name': 'Bob',
        'person_guid': 'b',
        'job': 'Director',
        'role': '',
        'order': 1,
      },
    ];
    await tester.pumpWidget(fixtures.QaApp(source: source));
    await tester.tap(find.byKey(const ValueKey('qa-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('metadata-lock-all')));
    await tester.pumpAndSettle();
    final fields = [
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
    ];
    final colors = <Color?>[];
    for (final field in fields) {
      final icon = tester.widget<MetadataIcon>(
        find
            .descendant(
              of: find.byKey(ValueKey('metadata-lock-$field')),
              matching: find.byType(MetadataIcon),
            )
            .first,
      );
      expect(icon.icon, FluentIcons.lock, reason: field);
      colors.add(icon.color);
    }
    expect(colors.toSet().length, 1);
    expect(colors.first, const Color(0xFF0066FF));
    await tester.ensureVisible(
      find.byKey(const ValueKey('metadata-lock-title')),
    );
    await tester.tap(find.byKey(const ValueKey('metadata-lock-title')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<MetadataIcon>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('metadata-lock-title')),
                  matching: find.byType(MetadataIcon),
                )
                .first,
          )
          .icon,
      FluentIcons.unlock,
    );
    expect(
      tester
          .widget<ToggleSwitch>(find.byKey(const ValueKey('metadata-lock-all')))
          .checked,
      isFalse,
    );
    final date = find.byKey(const ValueKey('metadata-air_date'));
    await tester.ensureVisible(date);
    await tester.tap(date);
    await tester.pumpAndSettle();
    expect(find.byType(CalendarView), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    final selector = find.byKey(
      const ValueKey('metadata-select-content_rating'),
    );
    await tester.ensureVisible(selector);
    await tester.tap(selector);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('metadata-filter-content_rating')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('metadata-filter-content_rating')),
      'PG',
    );
    await tester.pumpAndSettle();
    expect(find.text('G'), findsNothing);
    await tester.tap(find.text('PG').last);
    await tester.pumpAndSettle();
    final drag = find.byKey(const ValueKey('credit-drag-0'));
    await tester.ensureVisible(drag);
    await tester.drag(drag, const Offset(0, 76));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Bob')).dy,
      lessThan(tester.getTopLeft(find.text('Alice')).dy),
    );
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    final credits = source.saved!['credits'] as List;
    expect(credits.map((e) => e['name']).toList(), ['Bob', 'Alice']);
    expect(credits.map((e) => e['order']).toList(), [0, 1]);
    expect(source.saved!['content_rating'], 'PG');
  });
}
