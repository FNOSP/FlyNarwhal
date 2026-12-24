import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/video_download_remote_data_source.dart';
import 'package:fly_narwhal/providers/video_downloads.dart';
import 'package:path/path.dart' as p;

class _Remote implements VideoDownloadRemoteDataSource {
  Completer<void> started = Completer<void>();
  Completer<void> finish = Completer<void>();
  int expected = 3;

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
  }) async {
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
}
