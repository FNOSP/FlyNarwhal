import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'package:fly_narwhal/data/models/movie_detail_models.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/shared/cast_scroll_row.dart';

void main() {
  test('different server image widths keep distinct cache keys', () {
    const base =
        'https://nas.example/v/api/v1/sys/img/0c/02/profile.webp';
    final castAvatar = CachedNetworkImageProvider('$base?w=128');
    final personProfile = CachedNetworkImageProvider('$base?w=360');
    final personProfileAgain = CachedNetworkImageProvider('$base?w=360');

    expect(castAvatar.url, '$base?w=128');
    expect(personProfile.url, '$base?w=360');
    expect(castAvatar, isNot(equals(personProfile)));
    expect(castAvatar.hashCode, isNot(equals(personProfile.hashCode)));
    expect(personProfile, equals(personProfileAgain));
    expect(personProfile.hashCode, equals(personProfileAgain.hashCode));
  });

  test('ResizeImage keys also include provider URL and target width', () {
    final small = CachedNetworkImageProvider(
      'https://nas.example/v/api/v1/sys/img/98/18/poster.webp?w=260',
    );
    final large = CachedNetworkImageProvider(
      'https://nas.example/v/api/v1/sys/img/98/18/poster.webp?w=400',
    );

    expect(
      ResizeImage.resizeIfNeeded(260, null, small),
      isNot(equals(ResizeImage.resizeIfNeeded(400, null, large))),
    );
    expect(
      ResizeImage.resizeIfNeeded(260, null, small),
      equals(ResizeImage.resizeIfNeeded(260, null, small)),
    );
  });

  testWidgets('cast avatar requests its physical pixel width via URL', (
    tester,
  ) async {
    final person = PersonList(
      itemGuid: 'item',
      personGuid: 'person',
      role: '',
      job: 'Actor',
      order: 1,
      department: '',
      trimId: '',
      imdbId: '',
      tmdbId: 0,
      lan: 'zh-CN',
      name: 'Test Person',
      originalName: '',
      alsoKnowAs: '',
      biography: '',
      knownForDepartment: 'Acting',
      profilePath: '/0c/02/profile.webp',
      gender: 0,
    );
    await tester.pumpWidget(
      ProviderScope(
        child: FluentApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: const MediaQueryData(devicePixelRatio: 2),
            child: CastScrollRow(
              persons: [person],
              baseUrl: 'https://nas.example',
              httpHeaders: null,
              cacheManager: DefaultCacheManager(),
            ),
          ),
        ),
      ),
    );
    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(
      image.imageUrl,
      'https://nas.example/v/api/v1/sys/img/0c/02/profile.webp?w=128',
    );
    expect(image.memCacheWidth, isNull);
    expect(image.imageBuilder, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });
}
