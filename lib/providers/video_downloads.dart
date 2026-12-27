import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../core/utils/log/app_talker.dart';
import '../data/datasources/remote/video_download_remote_data_source.dart';
import '../data/storage/video_download_task_store.dart';
import 'providers.dart';

/// Persists download tasks so a restart can restore and resume them.
final videoDownloadTaskStoreProvider = Provider<VideoDownloadTaskStore>((ref) {
  return AccountVideoDownloadTaskStore(ref.watch(accountSettingsStoreProvider));
});

/// Downloads survive navigation, restarts, but never a change of account or
/// server: each account owns its persisted task list.
final videoDownloadsProvider = ChangeNotifierProvider<VideoDownloads>((ref) {
  ref.watch(authRefreshProvider);
  return VideoDownloads(
    ref.watch(videoDownloadRemoteDataSourceProvider),
    store: ref.watch(videoDownloadTaskStoreProvider),
    accountGuid: ref.watch(currentUserGuidProvider),
  );
});

/// Lifecycle of a local download, including server-side preparation.
enum VideoStatus {
  preparing,
  waitingForTranscode,
  transcoding,
  downloading,
  paused,
  completed,
  failed,
  cancelled,
}

const _videoFileExtensions = <String>{
  'mp4',
  'mkv',
  'avi',
  'mov',
  'wmv',
  'flv',
  'webm',
  'm4v',
  'mpg',
  'mpeg',
  'ts',
  'm2ts',
  'mts',
  'rmvb',
  'rm',
  '3gp',
  'vob',
  'ogv',
  'f4v',
  'asf',
  'divx',
  'm2v',
  'mxf',
  'wtv',
};

/// Sanitizes [title] into the default download folder name, dropping a known
/// video file extension first (e.g. `BigBuckBunny.mp4` -> `BigBuckBunny`).
String videoDownloadFolderName(String title) {
  var base = title.trim();
  final dot = base.lastIndexOf('.');
  if (dot > 0) {
    final extension = base.substring(dot + 1).toLowerCase();
    if (_videoFileExtensions.contains(extension)) {
      base = base.substring(0, dot);
    }
  }
  final safe = base
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
      .replaceAll(RegExp(r'[. ]+$'), '')
      .trim();
  return safe.isEmpty ? 'video' : String.fromCharCodes(safe.runes.take(80));
}

/// A live task owned by the session's [VideoDownloads].
class VideoTask {
  VideoTask._(
    this.itemGuid,
    this.mediaGuid,
    this.title,
    this.quality,
    this._path,
    this.posterPath,
    this.posterFile,
    this.danmakuFile,
    this.danmakuRequestJson,
  );

  /// GUID of the item being downloaded (movie or episode).
  final String itemGuid;

  /// GUID of the media file being downloaded.
  final String mediaGuid;

  CancelToken _token = CancelToken();
  final _checkpoint = DownloadCheckpoint();
  Directory? _staging;
  bool _pausing = false;
  Future<void>? _runFuture;

  /// Title shown in the task list.
  final String title;

  /// Resolution selected on the detail page.
  final String quality;

  /// Remote NAS poster path, used as the offline-cover fallback until the
  /// cover file itself finishes downloading.
  final String? posterPath;

  /// Local cover file downloaded next to the video.
  final String? posterFile;

  /// Local danmaku JSON file downloaded next to the video, when requested.
  final String? danmakuFile;

  /// Serialized [DanmakuRequest] for a server-side danmaku fallback.
  final String? danmakuRequestJson;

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

  /// Server-side transcoding percentage, separate from file transfer progress.
  ///
  /// Null while creating the task or after the prepared file becomes available.
  double? get transcodePercent => _transcodePercent;
  double? _transcodePercent;

  /// Whether the transfer can still be cancelled.
  bool get active => switch (status) {
    VideoStatus.preparing ||
    VideoStatus.waitingForTranscode ||
    VideoStatus.transcoding ||
    VideoStatus.downloading => true,
    _ => false,
  };

  /// Whether the final file was published into the download directory.
  bool _published = false;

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

/// Coordinates the download task list, its persistence and file publication
/// for one account session.
class VideoDownloads extends ChangeNotifier {
  /// Creates a manager backed by the authenticated download API.
  ///
  /// When [store] and [accountGuid] are both provided, tasks are restored
  /// from the store and unfinished transfers resume automatically. Without
  /// them the manager only keeps tasks in memory for the current session.
  VideoDownloads(
    this._remote, {
    VideoDownloadTaskStore? store,
    String? accountGuid,
  }) : // Named parameters cannot use private initializing formals.
       // ignore: prefer_initializing_formals
       _store = store,
       // ignore: prefer_initializing_formals
       _accountGuid = accountGuid {
    unawaited(_restore());
  }

  final VideoDownloadRemoteDataSource _remote;
  final VideoDownloadTaskStore? _store;
  final String? _accountGuid;
  final _tasks = <VideoTask>[];
  Timer? _timer;
  bool _disposed = false;
  bool _restoring = false;

  /// Newest tasks first, including finished tasks until dismissed.
  List<VideoTask> get tasks => List.unmodifiable(_tasks);

  /// Restores the persisted task list and resumes tasks that were active
  /// when the previous session ended.
  Future<void> _restore() async {
    final store = _store;
    final guid = _accountGuid;
    if (store == null || guid == null) return;
    _restoring = true;
    try {
      for (final record in store.load(guid)) {
        final task = _taskFromRecord(record);
        await _reconcileRestored(task);
        if (_disposed) return;
        _tasks.add(task);
      }
      if (_disposed) return;
      _restoring = false;
      for (final task in _tasks) {
        if (task.active) _launch(task);
      }
      _persist();
      notifyListeners();
    } catch (error) {
      _restoring = false;
      AppTalker.warning('Download', 'restore failed: $error');
    }
  }

  VideoTask _taskFromRecord(VideoDownloadTaskRecord record) {
    final task = VideoTask._(
      record.itemGuid,
      record.mediaGuid,
      record.title,
      record.quality,
      record.path,
      record.posterPath,
      record.posterFile,
      record.danmakuFile,
      record.danmakuRequestJson,
    );
    task._status = VideoStatus.values.firstWhere(
      (status) => status.name == record.status,
      orElse: () => VideoStatus.failed,
    );
    task._received = record.received;
    task._total = record.total;
    task._checkpoint.restore(
      taskId: record.taskId,
      validator: record.validator,
      length: record.length,
    );
    final stagingPath = record.stagingPath;
    if (stagingPath != null) task._staging = Directory(stagingPath);
    return task;
  }

  /// Reconciles a restored task with what actually reached the disk.
  Future<void> _reconcileRestored(VideoTask task) async {
    if (task._status == VideoStatus.completed) {
      if (await File(task.path).exists()) {
        task._published = true;
      } else {
        task._status = VideoStatus.failed;
      }
      return;
    }
    if (task._status == VideoStatus.failed ||
        task._status == VideoStatus.cancelled) {
      task._received = 0;
      return;
    }
    final staging = task._staging;
    File? partial;
    if (staging != null && await staging.exists()) {
      partial = File(p.join(staging.path, 'download.part'));
    } else {
      task._staging = null;
    }
    final length = partial != null && await partial.exists()
        ? await partial.length()
        : 0;
    if (length > 0 && task._checkpoint.taskId != null) {
      task._received = length;
      if (task._status != VideoStatus.paused) {
        task._status = VideoStatus.downloading;
      }
      return;
    }
    // Without a server checkpoint a ranged resume is impossible, so the
    // transfer has to start over from zero.
    if (length > 0) {
      try {
        await partial!.delete();
      } on FileSystemException {
        // A partial that cannot be removed is replaced by a fresh staging dir.
      }
    }
    task._received = 0;
    task._total = -1;
    task._checkpoint.clear();
    if (task._status != VideoStatus.paused) {
      task._status = VideoStatus.preparing;
    }
  }

  VideoDownloadTaskRecord _recordFor(VideoTask task) {
    return VideoDownloadTaskRecord(
      itemGuid: task.itemGuid,
      mediaGuid: task.mediaGuid,
      title: task.title,
      quality: task.quality,
      path: task.path,
      status: task.status.name,
      posterPath: task.posterPath,
      posterFile: task.posterFile,
      danmakuFile: task.danmakuFile,
      danmakuRequestJson: task.danmakuRequestJson,
      stagingPath: task._staging?.path,
      received: task.received,
      total: task.total,
      taskId: task._checkpoint.taskId,
      validator: task._checkpoint.validator,
      length: task._checkpoint.length,
    );
  }

  /// Writes the current task list to the account store.
  void _persist() {
    if (_disposed || _restoring) return;
    final store = _store;
    final guid = _accountGuid;
    if (store == null || guid == null) return;
    final records = [for (final task in _tasks) _recordFor(task)];
    unawaited(_save(store, guid, records));
  }

  Future<void> _save(
    VideoDownloadTaskStore store,
    String guid,
    List<VideoDownloadTaskRecord> records,
  ) async {
    try {
      await store.save(guid, records);
    } catch (error) {
      AppTalker.warning('Download', 'persist failed: $error');
    }
  }

  /// Returns the available resolutions with the original quality first.
  Future<List<String>> qualities(String itemGuid, String mediaGuid) async =>
      (await _remote.qualities(itemGuid, mediaGuid)).getOrThrow();

  /// Starts a transfer unless the same variant is already active.
  bool start({
    required String itemGuid,
    required String mediaGuid,
    required String title,
    required String fileName,
    required String quality,
    required String directory,
    String? posterPath,
    String? posterFile,
    String? danmakuFile,
    String? danmakuRequestJson,
  }) {
    if (_disposed ||
        _tasks.any(
          (task) =>
              (task.active || task.status == VideoStatus.paused) &&
              task.itemGuid == itemGuid &&
              task.mediaGuid == mediaGuid &&
              task.quality == quality,
        )) {
      return false;
    }
    final name = _outputName(fileName, title, quality);
    final task = VideoTask._(
      itemGuid,
      mediaGuid,
      title,
      quality,
      p.join(directory, name),
      posterPath,
      posterFile,
      danmakuFile,
      danmakuRequestJson,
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
      final active = _tasks.where((t) => t.active).toList();
      for (final task in active) {
        task._sample();
      }
      if (active.isNotEmpty) _persist();
      notifyListeners();
    });
    task._runFuture = _run(task);
    _persist();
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
    _persist();
  }

  /// Restarts only a stopped writer, reusing its original NAS task.
  void resume(VideoTask task) {
    if (_disposed ||
        !_tasks.contains(task) ||
        task.status != VideoStatus.paused) {
      return;
    }
    task._token = CancelToken();
    task._transcodePercent = null;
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
      _persist();
      if (!_disposed) notifyListeners();
    }
  }

  /// Removes a task record, optionally deleting its disk files as well.
  void remove(VideoTask task, {bool deleteFiles = false}) {
    unawaited(removeAll([task], deleteFiles: deleteFiles));
  }

  /// Cancels unfinished items and removes their records.
  ///
  /// Staging directories are always deleted because a removed task can no
  /// longer resume. When [deleteFiles] is true, the published video file (if
  /// any) is deleted from disk as well.
  Future<void> removeAll(
    Iterable<VideoTask> selection, {
    bool deleteFiles = false,
  }) async {
    final selected = selection.toSet().intersection(_tasks.toSet());
    if (selected.isEmpty) return;
    _tasks.removeWhere(selected.contains);
    for (final task in selected) {
      task._pausing = false;
      if (task.active) task._token.cancel();
    }
    _persist();
    if (!_disposed) notifyListeners();
    await Future.wait(
      selected.map((task) async {
        await task._runFuture;
        await _cleanup(task);
        if (deleteFiles && task._published) await _deletePublished(task);
      }),
    );
  }

  Future<void> _cleanup(VideoTask task) async {
    final staging = task._staging;
    task._staging = null;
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
    // Delete the task's cover/danmaku sidecars unless another remaining task
    // still references the same file (two resolutions of one movie share them).
    final remaining = _tasks.where((other) => other != task).toList();
    for (final sidecar in [task.posterFile, task.danmakuFile]) {
      if (sidecar == null ||
          remaining.any(
            (other) =>
                other.posterFile == sidecar || other.danmakuFile == sidecar,
          )) {
        continue;
      }
      try {
        final file = File(sidecar);
        if (await file.exists()) await file.delete();
      } on FileSystemException {
        // A missing sidecar must not block the removal.
      }
    }
    await _deleteMovieFolderIfEmpty(task, remaining);
  }

  /// Removes the movie-named folder once it is empty.
  ///
  /// Only the default folder named after the movie is removed: a folder the
  /// user chose with a different name is left alone, and any folder that still
  /// contains files (shared tasks or unrelated files) is kept.
  Future<void> _deleteMovieFolderIfEmpty(
    VideoTask task,
    List<VideoTask> remaining,
  ) async {
    final folder = File(task.path).parent;
    if (p.basename(folder.path) != videoDownloadFolderName(task.title)) {
      return;
    }
    if (remaining.any(
      (other) => p.equals(File(other.path).parent.path, folder.path),
    )) {
      return;
    }
    try {
      if (!await folder.exists()) return;
      if (!await folder.list().isEmpty) return;
      await folder.delete();
    } on FileSystemException {
      // Keep folders that cannot be removed without blocking the removal.
    }
  }

  Future<void> _run(VideoTask task) async {
    var result = VideoStatus.failed;
    try {
      final staging = task._staging ??= await File(task.path).parent
          .createTemp('.video-');
      _persist();
      final partial = File(p.join(staging.path, 'download.part'));
      if (task.received > 0 && await partial.length() != task.received) {
        throw StateError('Partial download was modified');
      }
      if (task._token.isCancelled) return;
      if (task.received == 0 || task.received != task.total) {
        (await _remote.transfer(
          itemGuid: task.itemGuid,
          mediaGuid: task.mediaGuid,
          quality: task.quality,
          path: partial.path,
          checkpoint: task._checkpoint,
          cancelToken: task._token,
          onProgress: task._progress,
          onPreparationProgress: (progress) {
            if (_disposed || task._token.isCancelled || !task.active) return;
            // A resumed byte transfer already has its own progress and must
            // not jump back to a server-side transcoding state.
            if (task.received > 0) return;
            task._transcodePercent = progress.isReady ? null : progress.percent;
            task._status = progress.isReady
                ? VideoStatus.preparing
                : progress.percent > 0
                ? VideoStatus.transcoding
                : VideoStatus.waitingForTranscode;
            notifyListeners();
          },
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
      if (_disposed) {
        // Detached (account/session change or provider teardown): keep the
        // staging directory so the next session can resume from it.
        task._pausing = false;
        task._interval.stop();
        task._speed = 0;
      } else {
        if (result != VideoStatus.completed &&
            task._pausing &&
            task._staging != null) {
          final partial = File(p.join(task._staging!.path, 'download.part'));
          try {
            task._received = await partial.exists()
                ? await partial.length()
                : 0;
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
        _persist();
        notifyListeners();
      }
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

  /// Keeps the source video's extension for every resolution so the output
  /// name matches the original container, falling back to `.mp4` when unknown.
  String _outputName(String source, String title, String quality) {
    final file = p.basename(source.replaceAll('\\', '/'));
    final extension = p.extension(file).toLowerCase();
    final ext =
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
    if (_disposed) return;
    // Persist before detaching: unfinished tasks stay recorded as active (or
    // paused) and the next session resumes them from their staging files.
    _persist();
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    for (final task in _tasks) {
      task._pausing = false;
      if (task.active) task._token.cancel();
    }
    super.dispose();
  }
}
