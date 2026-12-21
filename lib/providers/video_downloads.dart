import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../data/datasources/remote/video_download_remote_data_source.dart';
import 'providers.dart';

/// Downloads survive navigation, but never a change of account or server.
final videoDownloadsProvider = ChangeNotifierProvider<VideoDownloads>((ref) {
  ref.watch(authRefreshProvider);
  ref.watch(currentUserGuidProvider);
  return VideoDownloads(ref.watch(videoDownloadRemoteDataSourceProvider));
});

/// Lifecycle of a local download, including server-side preparation.
enum VideoStatus {
  preparing,
  downloading,
  paused,
  completed,
  failed,
  cancelled,
}

/// A live task owned by the session's [VideoDownloads].
class VideoTask {
  VideoTask._(this._item, this._media, this.title, this.quality, this._path);

  final String _item;
  final String _media;
  CancelToken _token = CancelToken();
  final _checkpoint = DownloadCheckpoint();
  Directory? _staging;
  bool _pausing = false;
  Future<void>? _runFuture;

  /// Title shown in the task list.
  final String title;

  /// Resolution selected on the detail page.
  final String quality;

  /// Destination, adjusted on completion if another file took the name.
  String get path => _path;
  String _path;

  /// Number of bytes received so far.
  int get received => _received;
  int _received = 0;

  /// Expected number of bytes, or -1 for an unknown content length.
  int get total => _total;
  int _total = -1;

  /// Bytes per second over the most recent sample interval.
  int get speed => _speed;
  int _speed = 0;
  int _lastReceived = 0;
  final _interval = Stopwatch();

  /// Current transfer state.
  VideoStatus get status => _status;
  VideoStatus _status = VideoStatus.preparing;

  /// Whether the transfer can still be cancelled.
  bool get active =>
      status == VideoStatus.preparing || status == VideoStatus.downloading;

  /// Whether the final file was published into the download directory.
  bool _published = false;

  /// Set when the record is removed without deleting files, so the runner
  /// leaves its staging directory on disk.
  bool _keepStaging = false;

  void _progress(int count, int length) {
    if (!active || _token.isCancelled) return;
    if (count > 0) _status = VideoStatus.downloading;
    _received = count;
    _total = length;
  }

  void _sample() {
    final elapsed = _interval.elapsedMicroseconds;
    if (elapsed < 500000) return;
    _speed =
        (received - _lastReceived) * Duration.microsecondsPerSecond ~/ elapsed;
    _lastReceived = received;
    _interval.reset();
  }
}

/// Coordinates in-memory download history and file publication for one session.
class VideoDownloads extends ChangeNotifier {
  /// Creates a manager backed by the authenticated download API.
  VideoDownloads(this._remote);

  final VideoDownloadRemoteDataSource _remote;
  final _originals = <(String, String), String>{};
  final _tasks = <VideoTask>[];
  Timer? _timer;
  bool _disposed = false;

  /// Newest tasks first, including finished tasks until dismissed.
  List<VideoTask> get tasks => List.unmodifiable(_tasks);

  /// Returns the available resolutions with the original quality first.
  Future<List<String>> qualities(String itemGuid, String mediaGuid) async {
    final values = (await _remote.qualities(itemGuid, mediaGuid)).getOrThrow();
    if (values.isNotEmpty) _originals[(itemGuid, mediaGuid)] = values.first;
    return values;
  }

  /// Starts a transfer unless the same variant is already active.
  bool start({
    required String itemGuid,
    required String mediaGuid,
    required String title,
    required String fileName,
    required String quality,
    required String directory,
  }) {
    if (_disposed ||
        _tasks.any(
          (task) =>
              (task.active || task.status == VideoStatus.paused) &&
              task._item == itemGuid &&
              task._media == mediaGuid &&
              task.quality == quality,
        )) {
      return false;
    }
    final original = _originals[(itemGuid, mediaGuid)] == quality;
    final name = _outputName(fileName, title, quality, original);
    final task = VideoTask._(
      itemGuid,
      mediaGuid,
      title,
      quality,
      p.join(directory, name),
    );
    _tasks.insert(0, task);
    _launch(task);
    return true;
  }

  void _launch(VideoTask task) {
    task._lastReceived = task.received;
    task._interval
      ..reset()
      ..start();
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      for (final task in _tasks.where((t) => t.active)) {
        task._sample();
      }
      notifyListeners();
    });
    task._runFuture = _run(task);
    notifyListeners();
  }

  /// Waits for the writer to close before exposing the resumable offset.
  Future<void> pause(VideoTask task) async {
    if (!_tasks.contains(task) || !task.active || task._token.isCancelled) {
      return;
    }
    task._pausing = true;
    task._token.cancel();
    await task._runFuture;
  }

  /// Restarts only a stopped writer, reusing its original NAS task.
  void resume(VideoTask task) {
    if (_disposed ||
        !_tasks.contains(task) ||
        task.status != VideoStatus.paused) {
      return;
    }
    task._token = CancelToken();
    task._status = task.received > 0
        ? VideoStatus.downloading
        : VideoStatus.preparing;
    _launch(task);
  }

  /// Requests cancellation. The task stays active until its writer closes.
  void cancel(VideoTask task) {
    if (!_tasks.contains(task)) return;
    task._pausing = false;
    if (task.active) {
      task._token.cancel();
    } else if (task.status == VideoStatus.paused) {
      task._status = VideoStatus.cancelled;
      unawaited(_cleanup(task));
      if (!_disposed) notifyListeners();
    }
  }

  /// Removes a task record, optionally deleting its disk files as well.
  void remove(VideoTask task, {bool deleteFiles = false}) {
    unawaited(removeAll([task], deleteFiles: deleteFiles));
  }

  /// Cancels unfinished items and removes their records.
  ///
  /// When [deleteFiles] is true, the staging directory holding the partial
  /// download and the published video file (if any) are deleted from disk.
  Future<void> removeAll(
    Iterable<VideoTask> selection, {
    bool deleteFiles = false,
  }) async {
    final selected = selection.toSet().intersection(_tasks.toSet());
    if (selected.isEmpty) return;
    _tasks.removeWhere(selected.contains);
    for (final task in selected) {
      task._pausing = false;
      if (!deleteFiles) task._keepStaging = true;
      if (task.active) task._token.cancel();
    }
    if (!_disposed) notifyListeners();
    await Future.wait(
      selected.map((task) async {
        await task._runFuture;
        if (!deleteFiles) return;
        await _cleanup(task);
        if (task._published) await _deletePublished(task);
      }),
    );
  }

  Future<void> _cleanup(VideoTask task) async {
    final staging = task._staging;
    task._staging = null;
    if (task._keepStaging) return;
    try {
      await staging?.delete(recursive: true);
    } on FileSystemException {
      // Losing access to the directory cannot undo a published download.
    }
  }

  Future<void> _deletePublished(VideoTask task) async {
    try {
      final file = File(task.path);
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // A file that is already gone or protected must not block the removal.
    }
  }

  Future<void> _run(VideoTask task) async {
    var result = VideoStatus.failed;
    try {
      final staging = task._staging ??= await File(task.path).parent
          .createTemp('.video-');
      final partial = File(p.join(staging.path, 'download.part'));
      if (task.received > 0 && await partial.length() != task.received) {
        throw StateError('Partial download was modified');
      }
      if (task._token.isCancelled) return;
      if (task.received == 0 || task.received != task.total) {
        (await _remote.transfer(
          itemGuid: task._item,
          mediaGuid: task._media,
          quality: task.quality,
          path: partial.path,
          checkpoint: task._checkpoint,
          cancelToken: task._token,
          onProgress: task._progress,
        )).getOrThrow();
      }
      if (task._token.isCancelled) return;
      final size = await partial.length();
      if (size == 0 || task.total > 0 && size != task.total) return;
      if (task._token.isCancelled) return;
      task._path = await _publish(partial, task);
      task._published = true;
      task._received = task._total = size;
      result = VideoStatus.completed;
    } catch (_) {
      result = VideoStatus.failed;
    } finally {
      if (result != VideoStatus.completed &&
          task._pausing &&
          task._staging != null) {
        final partial = File(p.join(task._staging!.path, 'download.part'));
        try {
          task._received = await partial.exists() ? await partial.length() : 0;
          if (task._pausing) result = VideoStatus.paused;
        } on FileSystemException {
          result = VideoStatus.failed;
        }
      }
      task._pausing = false;
      if (result != VideoStatus.paused) {
        await _cleanup(task);
        if (result != VideoStatus.completed && task._token.isCancelled) {
          result = VideoStatus.cancelled;
        }
      }
      task._interval.stop();
      task._speed = 0;
      task._status = result;
      if (!_tasks.any((t) => t.active)) {
        _timer?.cancel();
        _timer = null;
      }
      if (!_disposed) notifyListeners();
    }
  }

  // Reserve with exclusive creation instead of checking exists then overwriting
  // a file created by another download during the transfer.
  Future<String> _publish(File partial, VideoTask task) async {
    final base = p.withoutExtension(task.path);
    final ext = p.extension(task.path);
    for (var index = 0; ; index++) {
      final file = File(index == 0 ? task.path : '$base ($index)$ext');
      try {
        await file.create(exclusive: true);
      } on PathExistsException {
        if (task._token.isCancelled) rethrow;
        continue;
      }
      try {
        if (task._token.isCancelled) throw StateError('Cancelled');
        return (await partial.rename(file.path)).path;
      } catch (_) {
        await file.delete();
        rethrow;
      }
    }
  }

  String _outputName(
    String source,
    String title,
    String quality,
    bool original,
  ) {
    final file = p.basename(source.replaceAll('\\', '/'));
    final extension = p.extension(file).toLowerCase();
    final ext =
        original &&
            RegExp(
              r'^\.(mp4|mkv|mov|avi|wmv|webm|ts|m2ts|m4v|mpg|mpeg|flv|rmvb|vob|iso|m2v|3gp|asf|mxf|mts|ogv)$',
            ).hasMatch(extension)
        ? extension
        : '.mp4';
    final stem = file.isEmpty ? title : p.basenameWithoutExtension(file);
    final safe = stem
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
        .replaceFirst(RegExp(r'^[. ]+'), '');
    final label = quality.replaceAll(RegExp('[^a-zA-Z0-9]'), '');
    return '${safe.isEmpty ? 'video' : String.fromCharCodes(safe.runes.take(55))} - $label$ext';
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    for (final task in _tasks) {
      cancel(task);
    }
    super.dispose();
  }
}
