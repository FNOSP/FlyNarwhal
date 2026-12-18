import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/network/dio_client.dart';
import 'package:fly_narwhal/data/datasources/remote/media_remote_data_source.dart';

void main() {
  test(
    'version writes send selected IDs and reject business failure',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'));
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: {'code': 123, 'msg': 'denied', 'data': null},
              ),
            );
          },
        ),
      );
      final source = MediaRemoteDataSource(
        DioClient.withCallbacks(
          getToken: () => '',
          getCookie: () => '',
          getBaseUrl: () => 'https://example.com',
          config: const DioClientConfig(
            enableLogging: false,
            enableRetry: false,
          ),
          dio: dio,
        ),
      );
      expect(
        (await source.deleteItem(
          'item',
          deleteFile: false,
          mediaGuids: ['a'],
        )).isFailure,
        isTrue,
      );
      expect(requests.last.data, {
        'delete_file': 0,
        'media_guids': ['a'],
      });
      expect((await source.unmatchVersions('item', ['a'])).isFailure, isTrue);
      expect(requests.last.path, '/v/api/v1/scrap/item');
      expect(requests.last.data, {
        'media_guids': ['a'],
      });
      expect(
        (await source.matchVersions({
          'item_guid': 'item',
          'media_guids': ['a'],
        })).isFailure,
        isTrue,
      );
    },
  );
  test(
    'loads item files from the verified endpoint and preserves stream lists',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'));
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'code': 0,
                  'msg': 'ok',
                  'data': [
                    {
                      'media_guid': 'media',
                      'item_guid': 'item',
                      'filename': 'a.mkv',
                      'file_path': '/a.mkv',
                      'duration': 12.5,
                      'create_time': 1700000000000,
                      'season_number': 1,
                      'episode_number': 2,
                      'media_stream': {
                        'resolutions': ['1080p', '4k'],
                        'audio_type': ['DTS', 'AAC'],
                        'color_range_type': ['HDR', 'SDR'],
                      },
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
      final source = MediaRemoteDataSource(
        DioClient.withCallbacks(
          getToken: () => '',
          getCookie: () => '',
          getBaseUrl: () => 'https://example.com',
          config: const DioClientConfig(
            enableLogging: false,
            enableRetry: false,
          ),
          dio: dio,
        ),
      );
      final result = await source.getItemFiles('item');
      expect(requests.single.method, 'GET');
      expect(requests.single.path, '/v/api/v1/media/itemfile/item');
      final file = result.dataOrNull!.single;
      expect(file.mediaGuid, 'media');
      expect(file.itemGuid, 'item');
      expect(file.filename, 'a.mkv');
      expect(file.filePath, '/a.mkv');
      expect(file.duration, 12.5);
      expect(file.createTime, 1700000000000);
      expect(file.seasonNumber, 1);
      expect(file.episodeNumber, 2);
      expect(file.mediaStream!.resolutions, ['1080p', '4k']);
      expect(file.mediaStream!.audioType, ['DTS', 'AAC']);
      expect(file.mediaStream!.colorRangeType, ['HDR', 'SDR']);
    },
  );
  test(
    'library language preserves null and rejects business failures',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://example.com'));
      var code = 0;
      String? language = 'ja';
      String? path;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            path = options.path;
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'code': code,
                  'msg': 'denied',
                  'data': {'lan': language},
                },
              ),
            );
          },
        ),
      );
      final source = MediaRemoteDataSource(
        DioClient.withCallbacks(
          getToken: () => '',
          getCookie: () => '',
          getBaseUrl: () => 'https://example.com',
          config: const DioClientConfig(
            enableLogging: false,
            enableRetry: false,
          ),
          dio: dio,
        ),
      );
      expect(
        (await source.getLibraryMetadataLanguage('library')).dataOrNull,
        'ja',
      );
      expect(path, '/v/api/v1/mdb/library');
      language = null;
      expect(
        (await source.getLibraryMetadataLanguage('library')).dataOrNull,
        isNull,
      );
      code = 123;
      expect(
        (await source.getLibraryMetadataLanguage('library')).isFailure,
        isTrue,
      );
    },
  );
}
