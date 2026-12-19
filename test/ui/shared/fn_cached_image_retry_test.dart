import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/storage/preferences_manager.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/shared/common/fn_cached_image.dart';
import 'package:fly_narwhal/ui/shared/metadata_images.dart';

class _Preferences implements PreferencesManager {
  @override
  String? getBaseUrl() => 'https://example.test';
  @override
  String? getToken() => null;
  @override
  String? getCookie() => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('metadata preview width only applies to raw persistent paths', () {
    expect(metadataPreviewRequestWidth('/ab/12/image.webp'), 400);
    for (final path in [
      'https://example.test/image.webp',
      '/v/api/v1/image/temp/a.webp',
      '/v/api/v1/sys/img/a.webp?w=200',
      '/ab/image.webp?w=100',
      'blob:local',
      '',
    ]) {
      expect(metadataPreviewRequestWidth(path), isNull, reason: path);
    }
  });

  testWidgets('request width is independent of memory decoding', (
    tester,
  ) async {
    Future<void> show(String path, {int? requestWidth, double? width}) =>
        tester.pumpWidget(
          ProviderScope(
            overrides: [
              preferencesManagerProvider.overrideWithValue(_Preferences()),
            ],
            child: FluentApp(
              home: FnCachedImage(
                posterPath: path,
                requestWidth: requestWidth,
                width: width,
              ),
            ),
          ),
        );
    CachedNetworkImage image() =>
        tester.widget(find.byType(CachedNetworkImage));
    await show('/ab/image.webp', requestWidth: 400);
    expect(image().imageUrl, endsWith('?w=400'));
    expect(image().memCacheWidth, isNull);
    await show('/ab/image.webp?w=200', requestWidth: 400);
    expect(image().imageUrl, endsWith('?w=200'));
    await show('https://example.test/image.webp', requestWidth: 400);
    expect(image().imageUrl, 'https://example.test/image.webp');
    await show('/ab/image.webp');
    expect(Uri.parse(image().imageUrl).hasQuery, isFalse);
    await show('/ab/image.webp', width: 400);
    expect(image().memCacheWidth, 400);
    expect(image().imageUrl, endsWith('?w=400'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('generated still retries are bounded and preserve width', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesManagerProvider.overrideWithValue(_Preferences()),
        ],
        child: const FluentApp(
          home: FnCachedImage(posterPath: '/87/19/poster-new.webp', width: 400),
        ),
      ),
    );
    CachedNetworkImage image() =>
        tester.widget(find.byType(CachedNetworkImage));
    void failImage() => image().errorWidget!(
      tester.element(find.byType(CachedNetworkImage)),
      image().imageUrl,
      Exception('not ready'),
    );
    final initial = image().imageUrl;
    expect(initial, endsWith('?w=400'));
    for (var attempt = 1; attempt <= 4; attempt++) {
      failImage();
      failImage(); // Rebuilds must not schedule duplicate retries.
      await tester.pump(const Duration(seconds: 4));
      expect(Uri.parse(image().imageUrl).queryParameters, {
        'w': '400',
        'poster_retry': '$attempt',
      });
    }
    failImage();
    await tester.pump(const Duration(seconds: 10));
    expect(image().imageUrl, contains('poster_retry=4'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets(
    'ordinary posters do not retry and changing paths cancels retries',
    (tester) async {
      Future<void> show(String path) => tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesManagerProvider.overrideWithValue(_Preferences()),
          ],
          child: FluentApp(home: FnCachedImage(posterPath: path)),
        ),
      );
      CachedNetworkImage image() =>
          tester.widget(find.byType(CachedNetworkImage));
      void failImage() => image().errorWidget!(
        tester.element(find.byType(CachedNetworkImage)),
        image().imageUrl,
        Exception('not ready'),
      );
      await show('/poster-generated.webp');
      failImage();
      await show('/ordinary.webp');
      failImage();
      await tester.pump(const Duration(seconds: 10));
      expect(image().imageUrl, endsWith('/ordinary.webp'));
      expect(image().imageUrl, isNot(contains('poster_retry')));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
    },
  );

  test('retry zero preserves the exact original URL', () {
    const url = 'https://example.test/image.webp?w=400';
    expect(generatedPosterRetryUrl(url, 0), url);
    expect(
      Uri.parse(generatedPosterRetryUrl(url, 1)).queryParameters['w'],
      '400',
    );
  });
}
