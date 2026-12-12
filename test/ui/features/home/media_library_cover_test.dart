import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/core/constants/app_constants.dart';
import 'package:fly_narwhal/core/network/dio_client.dart';
import 'package:fly_narwhal/data/datasources/remote/media_remote_data_source.dart';
import 'package:fly_narwhal/data/models/home_models.dart';
import 'package:fly_narwhal/ui/features/home/widgets/media_lib_card_row.dart';

void main() {
  test('library list preserves custom cover metadata and older payloads', () {
    final json = <String, dynamic>{
      'guid': 'library',
      'title': 'Sample',
      'category': 'Others',
    };
    expect(MediaDbListResponse.fromJson(json).posterType, 0);
    final library = MediaDbListResponse.fromJson({
      ...json,
      'poster': '/custom.webp',
      'poster_type': 1,
    });
    expect(library.posterType, 1);
    expect(library.toJson()['poster'], '/custom.webp');
  });

  test(
    'uploads poster multipart and switches to default retaining the path',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            handler.resolve(
              Response<dynamic>(
                requestOptions: request,
                data: {
                  'code': 0,
                  'msg': '',
                  if (request.path == ApiEndpoints.imageTempUpload)
                    'data': {'hash_path': '/custom.webp'},
                },
              ),
            );
          },
        ),
      );
      final remote = MediaRemoteDataSource(
        DioClient.withCallbacks(
          getToken: null,
          getCookie: null,
          getBaseUrl: null,
          dio: dio,
        ),
      );
      final path = (await remote.uploadLibraryCover(
        Uint8List.fromList([1, 2, 3]),
      )).getOrThrow();
      final form = requests.single.data as FormData;
      expect(Map.fromEntries(form.fields), {'image_type': 'poster'});
      expect(form.files.single.key, 'file');
      expect(form.files.single.value.contentType.toString(), 'image/png');
      expect(
        (await remote.setLibraryCover(
          guid: 'library',
          isCustom: false,
          poster: path,
        )).getOrThrow(),
        isTrue,
      );
      expect(requests.last.path, ApiEndpoints.mediaDbSetPoster);
      expect(requests.last.data, {
        'guid': 'library',
        'poster_type': 0,
        'poster': '/custom.webp',
      });
    },
  );

  testWidgets('custom cover fills a 16:9 region and mirrors beneath title', (
    tester,
  ) async {
    await tester.pumpWidget(
      FluentApp(
        home: Center(
          child: MediaLibraryCard(
            title: 'Sample',
            posters: const ['/default.webp'],
            category: 'Others',
            customPoster: '/custom.webp',
            baseUrl: 'http://localhost',
            httpHeaders: null,
            scaleFactor: 1,
            isHovered: false,
            cacheManager: DefaultCacheManager(),
          ),
        ),
      ),
    );
    final main = find.byKey(const ValueKey('media-library-custom-cover'));
    expect(main, findsOneWidget);
    final size = tester.getSize(main);
    expect(size.width / size.height, closeTo(16 / 9, .03));
    final images = tester.widgetList<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(images.map((image) => image.imageUrl), [
      'http://localhost/v/api/v1/sys/img/custom.webp?w=400',
      'http://localhost/v/api/v1/sys/img/custom.webp?w=400',
    ]);
    expect(
      tester.getRect(find.text('Sample')).center.dy,
      greaterThan(tester.getRect(main).bottom),
    );
  });
}
