import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/core/constants/app_constants.dart';
import 'package:fly_narwhal/core/network/dio_client.dart';
import 'package:fly_narwhal/data/datasources/remote/tag_remote_data_source.dart';

void main() {
  late Dio dio;
  late TagRemoteDataSource dataSource;
  late List<String> requestPaths;
  late List<Map<String, dynamic>> requestQueries;

  setUp(() {
    dio = Dio(BaseOptions(baseUrl: 'https://example.com'));
    requestPaths = <String>[];
    requestQueries = <Map<String, dynamic>>[];

    // Resolve requests locally so tests can verify paths and parsed data.
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requestPaths.add(options.path);
          requestQueries.add(Map<String, dynamic>.from(options.queryParameters));

          final responseData = switch (options.path) {
            ApiEndpoints.tagGenres => <String, dynamic>{
                'code': 0,
                'msg': 'ok',
                'data': [
                  {'id': 1, 'value': 'Action'},
                ],
              },
            '/v/api/v1/tag/iso3166' => <String, dynamic>{
                'code': 0,
                'msg': 'ok',
                'data': [
                  {'key': 'US', 'value': 'United States'},
                ],
              },
            ApiEndpoints.tagList => <String, dynamic>{
                'code': 0,
                'msg': 'ok',
                'data': {
                  'genres': [1],
                  'resolutions': ['1080p'],
                  'color_range': ['DolbyVision'],
                  'audio_type': ['DolbyAtmos'],
                  'locate': ['US'],
                  'decades': ['1990s'],
                  'recognition_status': [2],
                },
              },
            _ => <String, dynamic>{
                'code': 404,
                'msg': 'not found',
                'data': null,
              },
          };

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              data: responseData,
              statusCode: 200,
            ),
          );
        },
      ),
    );

    final client = DioClient.withCallbacks(
      getToken: () => '',
      getCookie: () => '',
      getBaseUrl: () => 'https://example.com',
      config: const DioClientConfig(
        enableLogging: false,
        enableRetry: false,
      ),
      dio: dio,
    );

    dataSource = TagRemoteDataSource(client);
  });

  group('TagRemoteDataSource', () {
    test(
      'Given genres endpoint, When getGenres executes, Then it requests the verified URL and parses data',
      () async {
        final result = await dataSource.getGenres();

        expect(result.isSuccess, isTrue);
        expect(requestPaths, equals([ApiEndpoints.tagGenres]));
        expect(requestQueries.single, equals({'lan': 'zh-CN'}));
        expect(result.dataOrNull?.single.id, 1);
        expect(result.dataOrNull?.single.value, 'Action');
      },
    );

    test(
      'Given cached genres, When getGenres executes without force, Then it reuses the cache',
      () async {
        await dataSource.getGenres();
        final result = await dataSource.getGenres();

        expect(result.isSuccess, isTrue);
        expect(requestPaths, equals([ApiEndpoints.tagGenres]));
      },
    );

    test(
      'Given a forced genres refresh, When getGenres executes with force true, Then it bypasses the cache',
      () async {
        await dataSource.getGenres();
        final result = await dataSource.getGenres(force: true);

        expect(result.isSuccess, isTrue);
        expect(
          requestPaths,
          equals([ApiEndpoints.tagGenres, ApiEndpoints.tagGenres]),
        );
      },
    );

    test(
      'Given tag dictionaries, When getTag executes, Then it uses the verified Kotlin URL and caches the result',
      () async {
        final first = await dataSource.getTag('iso3166');
        final second = await dataSource.getTag('iso3166');

        expect(first.isSuccess, isTrue);
        expect(second.isSuccess, isTrue);
        expect(requestPaths, equals([ApiEndpoints.tagByName('iso3166')]));
        expect(requestQueries.single, equals({'lan': 'zh-CN'}));
        expect(first.dataOrNull, equals({'US': 'United States'}));
        expect(second.dataOrNull, equals({'US': 'United States'}));
      },
    );

    test(
      'Given a forced tag refresh, When getTag executes with force true, Then it bypasses the cache',
      () async {
        await dataSource.getTag('iso3166');
        final result = await dataSource.getTag('iso3166', force: true);

        expect(result.isSuccess, isTrue);
        expect(
          requestPaths,
          equals([
            ApiEndpoints.tagByName('iso3166'),
            ApiEndpoints.tagByName('iso3166'),
          ]),
        );
      },
    );

    test(
      'Given tag filters, When getTagList executes, Then it requests the verified URL and parses data',
      () async {
        final result = await dataSource.getTagList(
          ancestorGuid: 'root',
          isFavorite: 1,
          type: 'Movie',
        );

        expect(result.isSuccess, isTrue);
        expect(requestPaths, equals([ApiEndpoints.tagList]));
        expect(
          requestQueries.single,
          equals({
            'ancestor_guid': 'root',
            'is_favorite': 1,
            'type': 'Movie',
          }),
        );
        expect(result.dataOrNull?.genres, equals([1]));
        expect(result.dataOrNull?.resolutions, equals(['1080p']));
      },
    );
  });
}
