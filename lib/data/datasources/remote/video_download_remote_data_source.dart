import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/dio_client.dart';
import '../../models/base_response.dart';

/// Identifies one server-side representation across multiple range requests.
class DownloadCheckpoint {
  String? _task;
  String? _validator;
  int? _length;

  /// Server task identifier, or null before the transfer created one.
  String? get taskId => _task;

  /// Strong validator used to guard a ranged resume.
  String? get validator => _validator;

  /// Representation length learned from the server.
  int? get length => _length;

  /// Restores a checkpoint persisted by an earlier app session.
  void restore({String? taskId, String? validator, int? length}) {
    _task = taskId;
    _validator = validator;
    _length = length;
  }

  /// Drops the server task so the next transfer starts from the beginning.
  void clear() {
    _task = null;
    _validator = null;
    _length = null;
  }
}

/// Server-side transcoding progress, independent of downloaded file bytes.
class DownloadPreparationProgress {
  /// Creates a snapshot from the download task progress endpoint.
  const DownloadPreparationProgress({
    required this.isReady,
    required this.percent,
  });

  /// Whether the server has finished preparing the downloadable file.
  final bool isReady;

  /// Transcoding percentage in the range 0–100; zero means waiting to transcode.
  final double percent;
}

/// Server-side preparation and streaming for a single media file.
class VideoDownloadRemoteDataSource {
  /// Uses the current authenticated media client.
  VideoDownloadRemoteDataSource(this._client);
  final DioClient _client;

  Object? _unwrap(dynamic raw) {
    final result = FnBaseResponse<Object?>.fromJson(
      raw as Map<String, dynamic>,
      (value) => value,
    );
    if (result.code != ResponseCodes.success) throw Exception(result.msg);
    return result.data;
  }

  /// Returns only offered resolutions, with the original first.
  Future<ApiResult<List<String>>> qualities(
    String itemGuid,
    String mediaGuid,
  ) => _client.get<List<String>>(
    ApiEndpoints.downloadResolutions(Uri.encodeComponent(itemGuid)),
    queryParameters: {'media_guid': mediaGuid},
    converter: (raw) {
      final data = _unwrap(raw);
      final list = data is Map
          ? data['resolutions'] ?? data['resolution'] ?? data['list']
          : data;
      if (list is! List) throw const FormatException('Missing resolutions');
      final values = list
          .map((v) => v is Map ? v['resolution'] : v)
          .whereType<String>()
          .map((v) => v.toLowerCase())
          .toSet();
      const order = ['8k', '4k', '2k', '1080p', '720p', '480p', '360p'];
      final choices = order.where(values.contains).toList();
      if (choices.isEmpty) {
        throw const FormatException('No supported resolution');
      }
      return choices;
    },
  );

  String _taskId(dynamic raw) {
    final data = _unwrap(raw);
    final id = data is Map
        ? data['task_id'] ?? data['task_guid'] ?? data['guid'] ?? data['id']
        : data;
    if (id is! String || !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) {
      throw const FormatException('Missing download task ID');
    }
    return id;
  }

  DownloadPreparationProgress _preparation(dynamic raw) {
    final data = _unwrap(raw);
    // status stays 0 throughout transcoding; percents reports its progress.
    // The file is only available once status is 1 AND percents reaches 100.
    if (data case {'status': num status, 'percents': num percents}) {
      if (status != 0 && status != 1) {
        throw StateError('Download preparation failed ($status)');
      }
      if (!percents.isFinite) {
        throw const FormatException('Invalid preparation percentage');
      }
      return DownloadPreparationProgress(
        isReady: status == 1 && percents >= 100,
        percent: percents.clamp(0, 100).toDouble(),
      );
    }
    throw const FormatException('Unknown preparation state');
  }

  /// Streams into a staging file owned by the caller, never the final filename.
  Future<ApiResult<void>> transfer({
    required String itemGuid,
    required String mediaGuid,
    required String quality,
    required String path,
    DownloadCheckpoint? checkpoint,
    required CancelToken cancelToken,
    required void Function(int, int) onProgress,
    void Function(DownloadPreparationProgress)? onPreparationProgress,
  }) async {
    try {
      if (cancelToken.isCancelled) throw StateError('Cancelled');
      final session = checkpoint ?? DownloadCheckpoint();
      final partial = File(path);
      final offset = await partial.exists() ? await partial.length() : 0;
      if (offset > 0 && session._task == null) {
        throw StateError('Missing download checkpoint');
      }
      final task = session._task ??= (await _client.put<String>(
        ApiEndpoints.downloadTask,
        data: {
          'item_guid': itemGuid,
          'media_guid': mediaGuid,
          'resolution': quality,
          // 1 = serve the original file; omitting it makes the server transcode.
          'type': 1,
        },
        converter: _taskId,
      )).getOrThrow();
      final elapsed = Stopwatch()..start();
      final cancelled = cancelToken.whenCancel.then<void>((_) {});
      while (!cancelToken.isCancelled) {
        if (elapsed.elapsed > const Duration(hours: 6)) {
          throw StateError('Preparation timed out');
        }
        final result = await _client.get<DownloadPreparationProgress>(
          ApiEndpoints.downloadProgress,
          queryParameters: {'guid': task},
          converter: _preparation,
        );
        final preparation = result.getOrThrow();
        if (cancelToken.isCancelled) throw StateError('Cancelled');
        onPreparationProgress?.call(preparation);
        if (preparation.isReady) break;
        await Future.any<void>([
          Future<void>.delayed(const Duration(seconds: 2)),
          cancelled,
        ]);
      }
      if (cancelToken.isCancelled) throw StateError('Cancelled');
      final response = await _client.dio.get<ResponseBody>(
        ApiEndpoints.downloadFile(task),
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: {
            'Accept': '*/*',
            'Accept-Encoding': 'identity',
            if (offset > 0) 'Range': 'bytes=$offset-',
            if (offset > 0 && session._validator != null)
              'If-Range': session._validator,
          },
          receiveTimeout: const Duration(minutes: 1),
          followRedirects: false,
        ),
      );
      final body = response.data!;
      final type = response.headers.value('content-type')?.toLowerCase() ?? '';
      final headers = response.headers;
      final contentLength = int.tryParse(headers.value('content-length') ?? '');
      var length = contentLength ?? -1;
      final etag = headers.value('etag');
      final validator = etag != null && !etag.startsWith('W/')
          ? etag
          : headers.value('last-modified');
      final range = RegExp(r'^bytes (\d+)-(\d+)/(\d+)$')
          .firstMatch(headers.value('content-range') ?? '');
      if (offset > 0 && range != null) length = int.parse(range[3]!);
      // A 200 response to Range is a full representation, never a suffix.
      final valid = offset == 0
          ? response.statusCode == 200
          : response.statusCode == 206 &&
                range != null &&
                int.parse(range[1]!) == offset &&
                int.parse(range[2]!) == length - 1 &&
                length > offset &&
                (contentLength == null || contentLength == length - offset) &&
                (session._length == null || session._length == length) &&
                (session._validator == null ||
                    validator == null ||
                    session._validator == validator);
      if (!valid ||
          type.contains('json') ||
          type.startsWith('text/') ||
          type.contains('xml')) {
        await body.stream.listen(null).cancel();
        throw const FormatException('Expected matching media stream');
      }
      if (length > 0) session._length = length;
      session._validator ??= validator;
      var received = offset;
      final chunks = StreamIterator(body.stream);
      // A paused network stream may not deliver another chunk for minutes.
      // Stop waiting independently of the transport, then close the writer.
      unawaited(
        cancelToken.whenCancel.then<void>((_) async {
          try {
            await chunks.cancel();
          } on Exception {
            // The network adapter may already have aborted the stream.
          }
        }),
      );
      final writer = await partial.open(
        mode: offset > 0 ? FileMode.append : FileMode.write,
      );
      try {
        while (!cancelToken.isCancelled && await chunks.moveNext()) {
          final chunk = chunks.current;
          await writer.writeFrom(chunk);
          received += chunk.length;
          onProgress(received, length);
        }
      } finally {
        await writer.close();
        await chunks.cancel();
      }
      if (cancelToken.isCancelled) throw StateError('Cancelled');
      if (received == 0 || length >= 0 && received != length) {
        throw const FormatException('Incomplete video');
      }
      return const Success<void>(null);
    } on FailureInfo catch (failure) {
      return ResultFailure(failure);
    } catch (error) {
      return ResultFailure(
        FailureInfo.fromMessage('Download failed: ${error.runtimeType}'),
      );
    }
  }
}
