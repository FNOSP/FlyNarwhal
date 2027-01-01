import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/network/dio_client.dart';
import 'package:fly_narwhal/data/datasources/remote/video_download_remote_data_source.dart';

void main() {
  late Directory directory;
  late HttpServer server;
  late VideoDownloadRemoteDataSource remote;
  late File output;
  late List<String> requests;
  late int polls;
  late int state;
  late String mime;
  late bool ignoreRange;
  late String contentRange;
  late List<String?> ranges;
  late DownloadCheckpoint checkpoint;
  late List<Map<String, num>> preparations;
  late List<DownloadPreparationProgress> observedPreparations;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('video-api-test-');
    output = File('${directory.path}/video.part');
    requests = [];
    ignoreRange = false;
    contentRange = 'bytes 2-3/4';
    ranges = [];
    checkpoint = DownloadCheckpoint();
    preparations = [];
    observedPreparations = [];
    state = 1;
    polls = 0;
    mime = 'application/octet-stream';
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final response = request.response;
      requests.add('${request.method} ${request.uri}');
      final path = request.uri.pathSegments.last;
      if (path == 'test-guid') {
        response.headers.contentType = ContentType.parse(mime);
        final range = request.headers.value('range');
        ranges.add(range);
        response.headers.set('etag', '"v1"');
        if (range != null && !ignoreRange) {
          expect(request.headers.value('if-range'), '"v1"');
          response.statusCode = 206;
          response.headers.set('content-range', contentRange);
          response.contentLength = 2;
          response.add([3, 4]);
        } else {
          response.contentLength = 4;
          response.add([1, 2, 3, 4]);
        }
      } else {
        Object data;
        if (path == 'task') {
          final body = jsonDecode(await utf8.decoder.bind(request).join());
          expect(body['resolution'], '720p');
          expect(body['type'], 1);
          data = 'test-guid';
        } else if (path == 'taskProgress') {
          polls++;
          data = preparations.isNotEmpty
              ? preparations.removeAt(0)
              : {
                  'status': polls == 1 ? 0 : state,
                  'percents': polls == 1 ? 0 : 100,
                };
        } else {
          data = ['4k', '1080p', '720p', '480p', '360p'];
        }
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode({'code': 0, 'msg': '', 'data': data}));
      }
      await response.close();
    });
    final client = DioClient.withCallbacks(
      getBaseUrl: () => 'http://127.0.0.1:${server.port}',
      getToken: () => '',
      getCookie: () => '',
      config: const DioClientConfig(enableLogging: false, enableRetry: false),
    );
    remote = VideoDownloadRemoteDataSource(client);
    addTearDown(() => client.dio.close(force: true));
  });
  tearDown(() async {
    await server.close(force: true);
    await directory.delete(recursive: true);
  });

  Future<bool> transfer() async => (await remote.transfer(
    itemGuid: 'item',
    mediaGuid: 'media',
    quality: '720p',
    path: output.path,
    checkpoint: checkpoint,
    cancelToken: CancelToken(),
    onPreparationProgress: observedPreparations.add,
    onProgress: (received, total) {
      expect(total, 4);
      expect(received, lessThanOrEqualTo(total));
    },
  )).isSuccess;
  test('waits for status 1 and percents 100 before opening the file', () async {
    expect((await remote.qualities('item', 'media')).getOrThrow(), [
      '4k',
      '1080p',
      '720p',
      '480p',
      '360p',
    ]);
    expect(await transfer(), isTrue);
    expect(requests, [
      'GET /v/api/v1/download/resolution/item?media_guid=media',
      'PUT /v/api/v1/download/task',
      'GET /v/api/v1/download/taskProgress?guid=test-guid',
      'GET /v/api/v1/download/taskProgress?guid=test-guid',
      'GET /v/api/v1/download/task/test-guid',
    ]);
    expect(await output.readAsBytes(), [1, 2, 3, 4]);
  });
  test(
    'reports NAS transcoding percentages while status remains zero',
    () async {
      preparations = [
        {'status': 0, 'percents': 0},
        {'status': 0, 'percents': 1},
        {'status': 0, 'percents': 42.5},
        {'status': 0, 'percents': 100},
        {'status': 1, 'percents': 100},
      ];
      expect(await transfer(), isTrue);
      expect(observedPreparations.map((p) => p.percent), [
        0,
        1,
        42.5,
        100,
        100,
      ]);
      expect(observedPreparations.map((p) => p.isReady), [
        false,
        false,
        false,
        false,
        true,
      ]);
      expect(polls, 5);
      expect(requests.last, 'GET /v/api/v1/download/task/test-guid');
      expect(await output.readAsBytes(), [1, 2, 3, 4]);
    },
  );

  test('does not open the file on an unknown terminal state', () async {
    polls = 1;
    state = -1;
    expect(await transfer(), isFalse);
    expect(requests.length, 2);
    expect(await output.exists(), isFalse);
  });
  test('does not publish a JSON error as video', () async {
    polls = 1;
    mime = 'application/json';
    expect(await transfer(), isFalse);
    expect(await output.exists(), isFalse);
  });
  for (final mode in ['valid', 'ignored', 'wrong offset', 'changed size']) {
    test('resuming with a $mode range', () async {
      polls = 1;
      expect(await transfer(), isTrue);
      await output.writeAsBytes([1, 2]);
      if (mode == 'ignored') ignoreRange = true;
      if (mode == 'wrong offset') contentRange = 'bytes 1-2/4';
      if (mode == 'changed size') contentRange = 'bytes 2-4/5';
      expect(await transfer(), mode == 'valid');
      expect(ranges, [null, 'bytes=2-']);
      expect(requests.where((s) => s.startsWith('PUT')), hasLength(1));
      expect(
        await output.readAsBytes(),
        mode == 'valid' ? [1, 2, 3, 4] : [1, 2],
      );
    });
  }
}
