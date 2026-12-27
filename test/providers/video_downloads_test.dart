import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/video_download_remote_data_source.dart';
import 'package:fly_narwhal/data/storage/video_download_task_store.dart';
import 'package:fly_narwhal/providers/video_downloads.dart';
import 'package:path/path.dart' as p;

class _Remote implements VideoDownloadRemoteDataSource {
  Completer<void> started = Completer<void>();
  Completer<void> finish = Completer<void>();
  int expected = 3;
  bool holdPreparation = false;
  final preparationStarted = Completer<void>();
  final preparationFinished = Completer<void>();
  void Function(DownloadPreparationProgress)? reportPreparation;

  @override
  Future<ApiResult<List<String>>> qualities(
    String itemGuid,
    String mediaGuid,
  ) async => const Success(['4k', '1080p']);

  @override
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
    reportPreparation = onPreparationProgress;
    if (holdPreparation) {
      preparationStarted.complete();
      await Future.any([preparationFinished.future, cancelToken.whenCancel]);
      if (cancelToken.isCancelled) return const Success<void>(null);
    }
    await File(path).writeAsBytes([1, 2, 3]);
    onProgress(3, expected);
    if (!started.isCompleted) started.complete();
    await Future.any([finish.future, cancelToken.whenCancel]);
    return const Success<void>(null);
  }
}

void main() {
  late Directory directory;
  late _Remote remote;
  late VideoDownloads jobs;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('video-test');
    remote = _Remote();
    jobs = VideoDownloads(remote);
    await jobs.qualities('item', 'media');
  });
  tearDown(() async {
    jobs.dispose();
    await directory.delete(recursive: true);
  });

  bool start([String quality = '4k']) => jobs.start(
    itemGuid: 'item',
    mediaGuid: 'media',
    title: 'Example',
    fileName: r'../folder\example.mkv',
    quality: quality,
    directory: directory.path,
  );

  bool startNamed(String fileName, {String quality = '4k'}) => jobs.start(
    itemGuid: 'item',
    mediaGuid: 'media',
    title: 'Example',
    fileName: fileName,
    quality: quality,
    directory: directory.path,
  );

  Future<void> until(bool Function() condition) async {
    final done = Completer<void>();
    void check() {
      if (condition() && !done.isCompleted) done.complete();
    }

    jobs.addListener(check);
    check();
    try {
      await done.future.timeout(const Duration(seconds: 5));
    } finally {
      jobs.removeListener(check);
    }
  }

  test(
    'original stays inside selected directory and never replaces a file',
    () async {
      expect(start(), isTrue);
      final task = jobs.tasks.single;
      expect(p.dirname(task.path), directory.path);
      expect(p.basename(task.path), 'example - 4k.mkv');
      await remote.started.future;
      final existing = await File(task.path).writeAsString('keep');
      remote.finish.complete();
      await until(() => !task.active);
      expect(task.status, VideoStatus.completed);
      expect(await existing.readAsString(), 'keep');
      expect(await File(task.path).readAsBytes(), [1, 2, 3]);
      expect(directory.listSync(), hasLength(2));
      jobs.remove(task);
      expect(jobs.tasks, isEmpty);
      expect(await File(task.path).exists(), isTrue);
    },
  );

  test('separates waiting and transcoding from downloaded bytes', () async {
    remote.holdPreparation = true;
    start('720p');
    final task = jobs.tasks.single;
    await remote.preparationStarted.future;
    var notifications = 0;
    jobs.addListener(() => notifications++);

    remote.reportPreparation!(
      const DownloadPreparationProgress(isReady: false, percent: 0),
    );
    expect(task.status, VideoStatus.waitingForTranscode);
    expect(task.active, isTrue);
    expect(task.transcodePercent, 0);
    expect(start('720p'), isFalse);

    remote.reportPreparation!(
      const DownloadPreparationProgress(isReady: false, percent: 42),
    );
    expect(task.status, VideoStatus.transcoding);
    expect(task.active, isTrue);
    expect(task.transcodePercent, 42);
    expect(task.received, 0);
    expect(task.total, -1);
    expect(task.speed, 0);
    expect(notifications, 2);

    remote.reportPreparation!(
      const DownloadPreparationProgress(isReady: true, percent: 100),
    );
    expect(task.status, VideoStatus.preparing);
    expect(task.transcodePercent, isNull);
    remote.preparationFinished.complete();
    await remote.started.future;
    expect(task.status, VideoStatus.downloading);
    jobs.cancel(task);
    await until(() => !task.active);
  });

  for (final percent in [0.0, 35.0]) {
    test('can pause and cancel during preparation at $percent%', () async {
      remote.holdPreparation = true;
      start('720p');
      final task = jobs.tasks.single;
      await remote.preparationStarted.future;
      remote.reportPreparation!(
        DownloadPreparationProgress(isReady: false, percent: percent),
      );
      await jobs.pause(task);
      expect(task.status, VideoStatus.paused);
      expect(task.received, 0);
      // A late response after cancellation must not reactivate the task.
      remote.reportPreparation!(
        const DownloadPreparationProgress(isReady: false, percent: 50),
      );
      expect(task.status, VideoStatus.paused);
      jobs.cancel(task);
      expect(task.status, VideoStatus.cancelled);
    });
  }

  test('tracks throughput and cancellation cleans up partial file', () async {
    expect(start('1080p'), isTrue);
    expect(start('1080p'), isFalse);
    final task = jobs.tasks.single;
    expect(task.status, VideoStatus.preparing);
    expect(p.extension(task.path), '.mkv');
    await remote.started.future;
    await until(() => task.speed > 0);
    expect(task.status, VideoStatus.downloading);
    jobs.cancel(task);
    await until(() => !task.active);
    expect(task.status, VideoStatus.cancelled);
    expect(task.speed, 0);
    expect(directory.listSync(), isEmpty);
  });

  test('removing a completed task keeps its file unless deleteFiles', () async {
    remote.finish.complete();
    start();
    final task = jobs.tasks.single;
    await until(() => !task.active);
    expect(task.status, VideoStatus.completed);
    final file = File(task.path);
    expect(await file.exists(), isTrue);

    await jobs.removeAll([task], deleteFiles: false);
    expect(jobs.tasks, isEmpty);
    expect(await file.exists(), isTrue);

    remote.finish = Completer<void>();
    remote.started = Completer<void>();
    remote.finish.complete();
    start();
    final published = jobs.tasks.single;
    await until(() => !published.active);
    expect(published.status, VideoStatus.completed);
    final publishedFile = File(published.path);
    expect(await publishedFile.exists(), isTrue);

    await jobs.removeAll([published], deleteFiles: true);
    expect(jobs.tasks, isEmpty);
    expect(await publishedFile.exists(), isFalse);
    expect(await file.exists(), isTrue);
    expect(directory.listSync(), hasLength(1));
  });

  test(
    'transcoded downloads keep the source extension or fall back to mp4',
    () async {
      remote.finish.complete();
      start('1080p');
      final mkv = jobs.tasks.first;
      expect(p.basename(mkv.path), 'example - 1080p.mkv');
      await until(() => !mkv.active);

      startNamed('clip.mov', quality: '720p');
      final mov = jobs.tasks.first;
      expect(p.basename(mov.path), 'clip - 720p.mov');
      await until(() => !mov.active);

      startNamed('no-extension');
      final unknown = jobs.tasks.first;
      expect(p.basename(unknown.path), 'no-extension - 4k.mp4');
      await until(() => !unknown.active);
    },
  );

  test('removing a paused task removes its staging directory without deleting files', () async {
    start();
    await remote.started.future;
    final task = jobs.tasks.single;
    await jobs.pause(task);
    expect(task.status, VideoStatus.paused);
    await jobs.removeAll([task], deleteFiles: false);
    expect(jobs.tasks, isEmpty);
    expect(directory.listSync(), isEmpty);
  });

  test('removing an active task removes its staging directory without deleting files', () async {
    start();
    await remote.started.future;
    final task = jobs.tasks.single;
    await jobs.removeAll([task], deleteFiles: false);
    expect(jobs.tasks, isEmpty);
    await until(() => !task.active);
    expect(task.status, VideoStatus.cancelled);
    expect(directory.listSync(), isEmpty);
  });

  test('remove() deletes active and finished tasks by default', () async {
    start();
    await remote.started.future;
    final active = jobs.tasks.single;
    jobs.remove(active);
    expect(jobs.tasks, isEmpty);
    await until(() => !active.active);
    expect(active.status, VideoStatus.cancelled);
    expect(directory.listSync(), isEmpty);
    await directory.delete(recursive: true);
    directory = await Directory.systemTemp.createTemp('video-test');

    remote.started = Completer<void>();
    remote.finish = Completer<void>();
    remote.finish.complete();
    start();
    await until(() => jobs.tasks.isNotEmpty && !jobs.tasks.single.active);
    final done = jobs.tasks.single;
    expect(done.status, VideoStatus.completed);
    final kept = File(done.path);
    jobs.remove(done);
    expect(jobs.tasks, isEmpty);
    await until(() => kept.existsSync());
    expect(await kept.exists(), isTrue);
  });

  test('failed tasks leave no published file behind', () async {
    remote.expected = 10;
    remote.finish.complete();
    start();
    final task = jobs.tasks.single;
    await until(() => !task.active);
    expect(task.status, VideoStatus.failed);
    expect(await File(task.path).exists(), isFalse);
    await jobs.removeAll([task], deleteFiles: true);
    expect(jobs.tasks, isEmpty);
    expect(directory.listSync(), isEmpty);
  });

  test('short response is not published', () async {
    remote.expected = 10;
    remote.finish.complete();
    start();
    final task = jobs.tasks.single;
    await until(() => !task.active);
    expect(task.status, VideoStatus.failed);
    expect(directory.listSync(), isEmpty);
  });

  test('unknown length resolved from the finished file', () async {
    remote.expected = -1;
    remote.finish.complete();
    start();
    final task = jobs.tasks.single;
    await until(() => !task.active);
    expect(task.status, VideoStatus.completed);
    expect(task.total, 3);
  });
  test('paused tasks keep bytes and are removed with active tasks', () async {
    start();
    await remote.started.future;
    final first = jobs.tasks.single;
    await jobs.pause(first);
    expect(first.status, VideoStatus.paused);
    expect(first.received, 3);
    expect(first.speed, 0);
    expect(first.active, isFalse);
    expect(start(), isFalse);
    expect(directory.listSync(), hasLength(1));
    start('720p');
    await jobs.removeAll(jobs.tasks, deleteFiles: true);
    expect(jobs.tasks, isEmpty);
    expect(directory.listSync(), isEmpty);
  });
  test(
    'pause at last byte resumes without requesting an empty range',
    () async {
      start();
      await remote.started.future;
      final task = jobs.tasks.single;
      await jobs.pause(task);
      jobs.resume(task);
      await until(() => !task.active);
      expect(task.status, VideoStatus.completed);
      await jobs.removeAll([task]);
      expect(await File(task.path).readAsBytes(), [1, 2, 3]);
    },
  );

  test(
    'deleting files removes a movie-named folder with its sidecars',
    () async {
      remote.finish.complete();
      final folder = Directory(p.join(directory.path, 'Example'))..createSync();
      final poster = File(p.join(folder.path, 'poster.jpg'))
        ..writeAsStringSync('poster');
      final danmaku = File(p.join(folder.path, 'danmaku.json'))
        ..writeAsStringSync('[]');
      expect(
        jobs.start(
          itemGuid: 'item',
          mediaGuid: 'media',
          title: 'Example',
          fileName: 'example.mkv',
          quality: '4k',
          directory: folder.path,
          posterFile: poster.path,
          danmakuFile: danmaku.path,
        ),
        isTrue,
      );
      final task = jobs.tasks.single;
      await until(() => !task.active);
      expect(task.status, VideoStatus.completed);
      expect(folder.listSync(), hasLength(3));

      await jobs.removeAll([task], deleteFiles: true);
      expect(folder.existsSync(), isFalse);
      expect(directory.listSync(), isEmpty);
    },
  );

  test(
    'deleting files keeps a user-chosen folder and deletes only its files',
    () async {
      remote.finish.complete();
      final folder = Directory(p.join(directory.path, 'My Movies'))
        ..createSync();
      final poster = File(p.join(folder.path, 'poster.jpg'))
        ..writeAsStringSync('poster');
      final danmaku = File(p.join(folder.path, 'danmaku.json'))
        ..writeAsStringSync('[]');
      expect(
        jobs.start(
          itemGuid: 'item',
          mediaGuid: 'media',
          title: 'Example',
          fileName: 'example.mkv',
          quality: '4k',
          directory: folder.path,
          posterFile: poster.path,
          danmakuFile: danmaku.path,
        ),
        isTrue,
      );
      final task = jobs.tasks.single;
      await until(() => !task.active);
      expect(task.status, VideoStatus.completed);
      expect(folder.listSync(), hasLength(3));

      await jobs.removeAll([task], deleteFiles: true);
      expect(folder.existsSync(), isTrue);
      expect(folder.listSync(), isEmpty);
    },
  );

  test(
    'deleting files keeps a movie-named folder that has unrelated files',
    () async {
      remote.finish.complete();
      final folder = Directory(p.join(directory.path, 'Example'))..createSync();
      final unrelated = File(p.join(folder.path, 'notes.txt'))
        ..writeAsStringSync('keep');
      expect(
        jobs.start(
          itemGuid: 'item',
          mediaGuid: 'media',
          title: 'Example',
          fileName: 'example.mkv',
          quality: '4k',
          directory: folder.path,
        ),
        isTrue,
      );
      final task = jobs.tasks.single;
      await until(() => !task.active);
      expect(folder.listSync(), hasLength(2));

      await jobs.removeAll([task], deleteFiles: true);
      expect(folder.existsSync(), isTrue);
      expect(folder.listSync().single.path, unrelated.path);
    },
  );

  test('shared movie folder stays until its last task is deleted', () async {
    remote.finish.complete();
    final folder = Directory(p.join(directory.path, 'Example'))..createSync();
    final poster = File(p.join(folder.path, 'poster.jpg'))
      ..writeAsStringSync('poster');
    final danmaku = File(p.join(folder.path, 'danmaku.json'))
      ..writeAsStringSync('[]');
    for (final quality in ['4k', '1080p']) {
      expect(
        jobs.start(
          itemGuid: 'item',
          mediaGuid: 'media',
          title: 'Example',
          fileName: 'example.mkv',
          quality: quality,
          directory: folder.path,
          posterFile: poster.path,
          danmakuFile: danmaku.path,
        ),
        isTrue,
      );
    }
    await until(() => jobs.tasks.every((task) => !task.active));
    expect(jobs.tasks, hasLength(2));

    final first = jobs.tasks.first;
    await jobs.removeAll([first], deleteFiles: true);
    expect(folder.existsSync(), isTrue);
    expect(poster.existsSync(), isTrue);
    expect(danmaku.existsSync(), isTrue);
    expect(File(first.path).existsSync(), isFalse);

    final second = jobs.tasks.single;
    await jobs.removeAll([second], deleteFiles: true);
    expect(folder.existsSync(), isFalse);
  });

  group('persistence', () {
    late _MemoryTaskStore store;

    setUp(() {
      store = _MemoryTaskStore();
    });

    VideoDownloads manager(_ResumeRemote remote, {String guid = 'guid'}) =>
        VideoDownloads(remote, store: store, accountGuid: guid);

    bool startWith(VideoDownloads target, String directory) => target.start(
      itemGuid: 'item',
      mediaGuid: 'media',
      title: 'Example',
      fileName: 'example.mkv',
      quality: '4k',
      directory: directory,
    );

    Future<void> untilTask(
      VideoDownloads target,
      bool Function(VideoTask? task) condition,
    ) async {
      final done = Completer<void>();
      void check() {
        final task = target.tasks.isEmpty ? null : target.tasks.first;
        if (condition(task) && !done.isCompleted) done.complete();
      }

      target.addListener(check);
      check();
      try {
        await done.future.timeout(const Duration(seconds: 5));
      } finally {
        target.removeListener(check);
      }
    }

    test('active task resumes from its staging file after restart', () async {
      final first = _ResumeRemote(hold: true);
      final firstManager = manager(first);
      expect(startWith(firstManager, directory.path), isTrue);
      await first.halfWritten.future;
      await untilTask(
        firstManager,
        (task) => task != null && task.received == 4,
      );
      firstManager.dispose();

      final record = store.data['guid']!.single;
      expect(record.status, 'downloading');
      expect(record.received, 4);
      expect(record.total, 8);
      expect(record.taskId, 'server-task');
      expect(record.stagingPath, isNotNull);

      final second = _ResumeRemote();
      final secondManager = manager(second);
      await untilTask(
        secondManager,
        (task) => task != null && task.status == VideoStatus.completed,
      );
      final task = secondManager.tasks.single;
      expect(second.offsets, [4]);
      expect(second.taskIds, ['server-task']);
      expect(await File(task.path).readAsBytes(), _ResumeRemote.payload);
      expect(Directory(directory.path).listSync(), hasLength(1));
      secondManager.dispose();
    });

    test('paused task restores paused and resumes on demand', () async {
      final first = _ResumeRemote(hold: true);
      final firstManager = manager(first);
      expect(startWith(firstManager, directory.path), isTrue);
      await first.halfWritten.future;
      await untilTask(
        firstManager,
        (task) => task != null && task.received == 4,
      );
      await firstManager.pause(firstManager.tasks.single);
      expect(firstManager.tasks.single.status, VideoStatus.paused);
      firstManager.dispose();
      expect(store.data['guid']!.single.status, 'paused');

      final second = _ResumeRemote();
      final secondManager = manager(second);
      await untilTask(secondManager, (task) => task != null);
      final restored = secondManager.tasks.single;
      expect(restored.status, VideoStatus.paused);
      expect(restored.received, 4);
      expect(second.offsets, isEmpty);

      secondManager.resume(restored);
      await untilTask(
        secondManager,
        (task) => task != null && task.status == VideoStatus.completed,
      );
      expect(second.offsets, [4]);
      expect(second.taskIds, ['server-task']);
      expect(await File(restored.path).readAsBytes(), _ResumeRemote.payload);
      secondManager.dispose();
    });

    test(
      'completed and missing files restore as completed or failed',
      () async {
        final remote = _ResumeRemote();
        final firstManager = manager(remote);
        expect(startWith(firstManager, directory.path), isTrue);
        await untilTask(
          firstManager,
          (task) => task != null && task.status == VideoStatus.completed,
        );
        final path = firstManager.tasks.single.path;
        firstManager.dispose();
        expect(store.data['guid']!.single.status, 'completed');
        expect(store.data['guid']!.single.path, path);

        final restoredManager = manager(_ResumeRemote());
        await untilTask(
          restoredManager,
          (task) => task != null && task.status == VideoStatus.completed,
        );
        expect(restoredManager.tasks.single.path, path);
        restoredManager.dispose();

        await File(path).delete();
        final missingManager = manager(_ResumeRemote());
        await untilTask(
          missingManager,
          (task) => task != null && task.status == VideoStatus.failed,
        );
        expect(missingManager.tasks.single.status, VideoStatus.failed);
        missingManager.dispose();
      },
    );

    test('removing tasks persists the removal', () async {
      final firstManager = manager(_ResumeRemote());
      expect(startWith(firstManager, directory.path), isTrue);
      await untilTask(
        firstManager,
        (task) => task != null && task.status == VideoStatus.completed,
      );
      await firstManager.removeAll(firstManager.tasks);
      firstManager.dispose();
      expect(store.data['guid'], anyOf(isNull, isEmpty));

      final restoredManager = manager(_ResumeRemote());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(restoredManager.tasks, isEmpty);
      restoredManager.dispose();
    });

    test('restored task without a checkpoint starts over from zero', () async {
      final staging = Directory(p.join(directory.path, '.video-orphan'))
        ..createSync();
      File(p.join(staging.path, 'download.part'))
          .writeAsBytesSync(_ResumeRemote.payload.sublist(0, 4));
      store.data['guid'] = [
        VideoDownloadTaskRecord(
          itemGuid: 'item',
          mediaGuid: 'media',
          title: 'Example',
          quality: '4k',
          path: p.join(directory.path, 'example - 4k.mkv'),
          status: 'downloading',
          stagingPath: staging.path,
          received: 4,
          total: 8,
        ),
      ];

      final remote = _ResumeRemote();
      final restoredManager = manager(remote);
      await untilTask(
        restoredManager,
        (task) => task != null && task.status == VideoStatus.completed,
      );
      final task = restoredManager.tasks.single;
      expect(remote.offsets, [0]);
      expect(await File(task.path).readAsBytes(), _ResumeRemote.payload);
      expect(Directory(directory.path).listSync(), hasLength(1));
      restoredManager.dispose();
    });

    test(
      'restored task with a missing staging directory starts over',
      () async {
        store.data['guid'] = [
          VideoDownloadTaskRecord(
            itemGuid: 'item',
            mediaGuid: 'media',
            title: 'Example',
            quality: '4k',
            path: p.join(directory.path, 'example - 4k.mkv'),
            status: 'downloading',
            stagingPath: p.join(directory.path, '.video-gone'),
            received: 4,
            total: 8,
            taskId: 'expired-task',
          ),
        ];

        final remote = _ResumeRemote();
        final restoredManager = manager(remote);
        await untilTask(
          restoredManager,
          (task) => task != null && task.status == VideoStatus.completed,
        );
        expect(remote.offsets, [0]);
        expect(remote.taskIds, ['server-task']);
        expect(
          await File(restoredManager.tasks.single.path).readAsBytes(),
          _ResumeRemote.payload,
        );
        restoredManager.dispose();
      },
    );

    test('tasks are restored only for the owning account', () async {
      final firstManager = manager(_ResumeRemote());
      expect(startWith(firstManager, directory.path), isTrue);
      await untilTask(
        firstManager,
        (task) => task != null && task.status == VideoStatus.completed,
      );
      firstManager.dispose();

      final otherManager = manager(_ResumeRemote(), guid: 'other');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(otherManager.tasks, isEmpty);
      otherManager.dispose();
    });

    test(
      'restored completed task deletes its files and movie folder',
      () async {
        final folder = Directory(p.join(directory.path, 'Example'))
          ..createSync();
        final firstManager = manager(_ResumeRemote());
        expect(
          firstManager.start(
            itemGuid: 'item',
            mediaGuid: 'media',
            title: 'Example',
            fileName: 'example.mkv',
            quality: '4k',
            directory: folder.path,
            posterFile: p.join(folder.path, 'poster.jpg'),
            danmakuFile: p.join(folder.path, 'danmaku.json'),
          ),
          isTrue,
        );
        await untilTask(
          firstManager,
          (task) => task != null && task.status == VideoStatus.completed,
        );
        File(p.join(folder.path, 'poster.jpg')).writeAsStringSync('poster');
        File(p.join(folder.path, 'danmaku.json')).writeAsStringSync('[]');
        firstManager.dispose();

        final secondManager = manager(_ResumeRemote());
        await untilTask(
          secondManager,
          (task) => task != null && task.status == VideoStatus.completed,
        );
        await secondManager.removeAll(secondManager.tasks, deleteFiles: true);
        expect(folder.existsSync(), isFalse);
        secondManager.dispose();
      },
    );
  });
}

class _MemoryTaskStore implements VideoDownloadTaskStore {
  final Map<String, List<VideoDownloadTaskRecord>> data = {};

  @override
  List<VideoDownloadTaskRecord> load(String accountGuid) =>
      List.unmodifiable(data[accountGuid] ?? const []);

  @override
  Future<void> save(
    String accountGuid,
    List<VideoDownloadTaskRecord> records,
  ) async {
    if (records.isEmpty) {
      data.remove(accountGuid);
    } else {
      data[accountGuid] = List.of(records);
    }
  }
}

/// Fake transfer that honors the staging file offset and checkpoint, so a
/// restored task resumes exactly where the previous session stopped.
class _ResumeRemote implements VideoDownloadRemoteDataSource {
  _ResumeRemote({this.hold = false});

  static const payload = <int>[1, 2, 3, 4, 5, 6, 7, 8];

  /// Stops halfway through the first write until the token is cancelled.
  final bool hold;
  final offsets = <int>[];
  final taskIds = <String>[];
  final halfWritten = Completer<void>();

  @override
  Future<ApiResult<List<String>>> qualities(
    String itemGuid,
    String mediaGuid,
  ) async => const Success(['4k', '1080p']);

  @override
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
    final file = File(path);
    final offset = await file.exists() ? await file.length() : 0;
    offsets.add(offset);
    if (checkpoint != null) {
      checkpoint.restore(
        taskId: checkpoint.taskId ?? 'server-task',
        validator: checkpoint.validator ?? '"v1"',
        length: payload.length,
      );
      taskIds.add(checkpoint.taskId!);
    }
    final end = hold && offset == 0 ? payload.length ~/ 2 : payload.length;
    final writer = await file.open(
      mode: offset > 0 ? FileMode.append : FileMode.write,
    );
    try {
      await writer.writeFrom(payload.sublist(offset, end));
    } finally {
      await writer.close();
    }
    onProgress(end, payload.length);
    if (end < payload.length) {
      if (!halfWritten.isCompleted) halfWritten.complete();
      await cancelToken.whenCancel;
    }
    return const Success<void>(null);
  }
}
