import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:shared_preferences_windows/preferences_transaction.dart';
import 'package:shared_preferences_windows/safe_preferences_file_store.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';

class _Paths extends PathProviderWindows {
  @override
  Future<String?> getApplicationSupportPath() async => '/support';
}

void main() {
  setUp(() {
    PreferencesTransaction.beforeAcquire = null;
    WindowsPreferencesRecovery.clearEvents();
    WindowsPreferencesRecovery.validator = null;
  });

  for (final destination in ['primary', 'backup']) {
    for (final stage in PreferencesWriteStage.values.where((s) =>
        s != PreferencesWriteStage.beforePreserve &&
        s != PreferencesWriteStage.afterPreserve)) {
      if (destination == 'primary' &&
          (stage == PreferencesWriteStage.beforeBackup ||
              stage == PreferencesWriteStage.afterBackup)) {
        continue;
      }
      test('write interruption $destination $stage retains complete snapshots',
          () {
        final fs = MemoryFileSystem.test();
        final file = fs.file('/prefs.json')..writeAsStringSync('{"old":1}');
        final backup = fs.file('/prefs.json.bak')
          ..writeAsStringSync('{"older":0}');
        var fired = false;
        final store = SafePreferencesFileStore(onStage: (point, path) {
          if (point == stage &&
              path == (destination == 'primary' ? file.path : backup.path)) {
            fired = true;
            throw FileSystemException('injected');
          }
        });
        expect(() => store.write(file, {'new': 2}),
            throwsA(isA<FileSystemException>()));
        expect(fired, isTrue);
        final committed = destination == 'primary' &&
            stage == PreferencesWriteStage.afterReplace;
        expect(jsonDecode(file.readAsStringSync()),
            committed ? {'new': 2} : {'old': 1});
        expect(jsonDecode(backup.readAsStringSync()),
            anyOf({'old': 1}, {'older': 0}));
        // A fresh engine ignores all retained stages.
        expect(SafePreferencesFileStore().read(file),
            committed ? {'new': 2} : {'old': 1});
      });
    }
  }

  for (final stage in PreferencesWriteStage.values.where((s) =>
      s != PreferencesWriteStage.beforeBackup &&
      s != PreferencesWriteStage.afterBackup)) {
    test('recovery interruption $stage never loses corrupt evidence or backup',
        () {
      final fs = MemoryFileSystem.test();
      final file = fs.file('/prefs.json')..writeAsBytesSync([0xff, 0xfe]);
      final backup = fs.file('/prefs.json.bak')..writeAsStringSync('{"old":1}');
      var fired = false;
      final store = SafePreferencesFileStore(onStage: (point, _) {
        if (point == stage) {
          fired = true;
          throw FileSystemException('injected');
        }
      });
      expect(store.read(file), {'old': 1});
      expect(fired, isTrue);
      expect(backup.readAsStringSync(), '{"old":1}');
      if (stage == PreferencesWriteStage.afterReplace) {
        expect(jsonDecode(file.readAsStringSync()), {'old': 1});
      } else {
        expect(file.readAsBytesSync(), [0xff, 0xfe]);
      }
      if (stage != PreferencesWriteStage.beforePreserve) {
        final evidence = fs
            .directory('/')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.contains('.corrupt.'));
        expect(evidence, hasLength(1));
        expect(evidence.single.readAsBytesSync(), [0xff, 0xfe]);
      }
      // Failed recovery is memory-only for this session, even when writes resume.
      store.write(file, {'temporary': true});
      expect(store.read(file), {'temporary': true});
    });
  }

  test('unique stages retained and never promoted', () {
    final fs = MemoryFileSystem.test();
    final file = fs.file('/prefs.json')..writeAsStringSync('{"old":1}');
    final store = SafePreferencesFileStore(onStage: (stage, _) {
      if (stage == PreferencesWriteStage.afterStageFlush) {
        throw FileSystemException('injected');
      }
    });
    for (var i = 0; i < 3; i++) {
      expect(() => store.write(file, {'new': i}),
          throwsA(isA<FileSystemException>()));
    }
    expect(fs.directory('/').listSync().where((f) => f.path.contains('.tmp.')),
        hasLength(3));
    expect(SafePreferencesFileStore().read(file), {'old': 1});
  });

  test('batch merges and legacy/Async setters preserve disjoint keys',
      () async {
    final fs = MemoryFileSystem.test()..directory('/support').createSync();
    final legacy = SharedPreferencesWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    final async = SharedPreferencesAsyncWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    await legacy.mergeValues({'flutter.remove': true, 'foreign': 'keep'});
    final list = ['frozen'];
    final batch = async.mergeValues({'batch.a': 1, 'batch.b': list},
        removeKeys: {'flutter.remove'});
    list.add('late mutation');
    await Future.wait([
      batch,
      ...List.generate(30, (i) => legacy.setValue('Int', 'flutter.$i', i)),
      ...List.generate(
          30,
          (i) => async.setInt(
              'async.$i', i, const SharedPreferencesWindowsOptions())),
    ]);
    final values = jsonDecode(
        fs.file('/support/shared_preferences.json').readAsStringSync()) as Map;
    expect(values.length, 63);
    expect(values['batch.b'], ['frozen']);
    expect(values['foreign'], 'keep');
    expect(values.containsKey('flutter.remove'), isFalse);
    expect(() => async.mergeValues({'bad': double.nan}), throwsArgumentError);
  });

  test(
      'synchronous legacy batch commits once, completes setters and keeps queue order',
      () async {
    var writes = 0;
    final fs = MemoryFileSystem.test(opHandle: (path, operation) {
      if (operation == FileSystemOp.write &&
          path.contains('shared_preferences.json.tmp.')) {
        writes++;
      }
    })
      ..directory('/support').createSync();
    final legacy = SharedPreferencesWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    final futures = <Future<bool>>[];
    final before = legacy.setValue('Int', 'same', -1);
    final commit = batchWindowsPreferences(() {
      for (var i = 0; i < 6; i++) {
        futures.add(legacy.setValue('Double', 'key.$i', i.toDouble()));
      }
      futures.add(legacy.setValue('Int', 'same', 1));
    });
    final after = legacy.setValue('Int', 'same', 2);
    expect(await before, isTrue);
    expect(await commit, isTrue);
    expect(await Future.wait(futures), everyElement(isTrue));
    expect(await after, isTrue);
    expect(writes, 3);
    final values = jsonDecode(
        fs.file('/support/shared_preferences.json').readAsStringSync()) as Map;
    expect(values['same'], 2);
    expect(values.length, 7);
  });

  test(
      'callback failure and nested batch abort without disk writes, queue survives',
      () async {
    final fs = MemoryFileSystem.test()..directory('/support').createSync();
    final legacy = SharedPreferencesWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    late Future<bool> setter;
    await expectLater(batchWindowsPreferences(() {
      setter = legacy.setValue('Int', 'key', 1);
      throw StateError('callback');
    }), throwsStateError);
    expect(await setter, isFalse);
    expect(fs.file('/support/shared_preferences.json').existsSync(), isFalse);
    await expectLater(batchWindowsPreferences(() {
      batchWindowsPreferences(() {});
    }), throwsStateError);
    expect(await legacy.setValue('Int', 'later', 2), isTrue);
  });

  test('batch temporary session never overwrites original', () async {
    final fs = MemoryFileSystem.test()..directory('/support').createSync();
    final file = fs.file('/support/shared_preferences.json')
      ..writeAsStringSync('broken');
    final legacy = SharedPreferencesWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    final futures = <Future<bool>>[];
    expect(
        await batchWindowsPreferences(() {
          futures.add(legacy.setValue('Int', 'flutter.one', 1));
          futures.add(legacy.setValue('Int', 'flutter.two', 2));
        }),
        isTrue);
    expect(await Future.wait(futures), everyElement(isTrue));
    expect(await legacy.getAll(), {'flutter.one': 1, 'flutter.two': 2});
    expect(file.readAsStringSync(), 'broken');
  });

  test('oversized primary and backup stay intact in temporary mode', () {
    final fs = MemoryFileSystem.test();
    final file = fs.file('/prefs.json')
      ..writeAsStringSync(
          'x' * (SafePreferencesFileStore.maximumFileBytes + 1));
    final backup = fs.file('/prefs.json.bak')
      ..writeAsStringSync(
          'x' * (SafePreferencesFileStore.maximumFileBytes + 1));
    final store = SafePreferencesFileStore();
    expect(store.read(file), isEmpty);
    store.write(file, {'temporary': true});
    expect(file.lengthSync(), SafePreferencesFileStore.maximumFileBytes + 1);
    expect(backup.lengthSync(), SafePreferencesFileStore.maximumFileBytes + 1);
  });

  for (final failure in <Object>[
    const FileSystemException('Directory denied', '/support', OSError('', 5)),
    TimeoutException('Lock timeout'),
  ]) {
    test('lock failure $failure latches temporary session without disk access',
        () async {
      var forbidden = false;
      var attempts = 0;
      final fs = MemoryFileSystem.test(opHandle: (path, operation) {
        if (forbidden) {
          throw StateError('Unexpected filesystem access: $operation $path');
        }
      })
        ..directory('/support').createSync();
      final file = fs.file('/support/shared_preferences.json')
        ..writeAsStringSync('{"flutter.original":1}');
      final legacy = SharedPreferencesWindows()
        ..fs = fs
        ..pathProvider = _Paths();
      PreferencesTransaction.beforeAcquire = (_) async {
        attempts++;
        throw failure;
      };
      forbidden = true;
      expect(await legacy.getAll(), isEmpty);
      expect(await legacy.setValue('Int', 'flutter.temporary', 2), isTrue);
      expect(await legacy.getAll(), {'flutter.temporary': 2});
      expect(attempts, 1);
      expect(WindowsPreferencesRecovery.events.single.mode,
          PreferencesRecoveryMode.temporary);
      forbidden = false;
      expect(file.readAsStringSync(), '{"flutter.original":1}');
    });
  }

  test(
      'real SharedPreferences cache updates synchronously during one batch commit',
      () async {
    var writes = 0;
    final fs = MemoryFileSystem.test(opHandle: (path, operation) {
      if (operation == FileSystemOp.write &&
          path.contains('shared_preferences.json.tmp.')) {
        writes++;
      }
    })
      ..directory('/support').createSync();
    final backend = SharedPreferencesWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = backend;
    final prefs = await SharedPreferences.getInstance();
    final futures = <Future<bool>>[];
    final commit = batchWindowsPreferences(() {
      for (var i = 0; i < 6; i++) {
        futures.add(prefs.setDouble('geometry.$i', i.toDouble()));
        expect(prefs.getDouble('geometry.$i'), i.toDouble());
      }
    });
    expect(await commit, isTrue);
    expect(await Future.wait(futures), everyElement(isTrue));
    expect(writes, 1);
    final disk = jsonDecode(
        fs.file('/support/shared_preferences.json').readAsStringSync()) as Map;
    for (var i = 0; i < 6; i++) {
      expect(disk['flutter.geometry.$i'], prefs.getDouble('geometry.$i'));
    }
    SharedPreferences.resetStatic();
  });

  group('actual interprocess locks', () {
    late io.Directory directory;
    late String filePath;
    late String dart;
    late String helper;
    setUp(() async {
      directory = await io.Directory.systemTemp.createTemp('preferences-lock-');
      filePath = p.join(directory.path, 'prefs.json');
      // flutter test runs flutter_tester, not dart.
      var ancestor = p.dirname(io.Platform.resolvedExecutable);
      final executable = io.Platform.isWindows ? 'dart.exe' : 'dart';
      while (true) {
        final candidate = p.join(ancestor, 'dart-sdk', 'bin', executable);
        if (io.File(candidate).existsSync()) {
          dart = candidate;
          break;
        }
        final parent = p.dirname(ancestor);
        if (parent == ancestor) throw StateError('Cannot locate Dart SDK');
        ancestor = parent;
      }
      final localHelper = io.File('test/lock_process.dart');
      helper = localHelper.existsSync()
          ? localHelper.absolute.path
          : p.absolute(
              'third_party/shared_preferences_windows/test/lock_process.dart');
    });
    tearDown(() async {
      PreferencesTransaction.lockTimeout = const Duration(seconds: 5);
      await directory.delete(recursive: true);
    });

    test('contention timeout, process death release and stale sidecar reuse',
        () async {
      final child = await io.Process.start(dart, [helper, 'hold', filePath]);
      final errors = child.stderr.transform(utf8.decoder).join();
      try {
        final line = await child.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .first;
        expect(line, 'locked');
        PreferencesTransaction.lockTimeout = const Duration(milliseconds: 80);
        await expectLater(PreferencesTransaction.run(() async {
          await PreferencesTransaction.current!
              .acquire(const LocalFileSystem().file(filePath));
        }), throwsA(isA<TimeoutException>()));
      } finally {
        child.kill();
        await child.exitCode;
      }
      expect(await errors, isEmpty);
      expect(io.File('$filePath.lock').existsSync(), isTrue);
      await PreferencesTransaction.run(() async {
        await PreferencesTransaction.current!
            .acquire(const LocalFileSystem().file(filePath));
      });
    });

    test('independent processes serialize complete read-modify-write',
        () async {
      final results = await Future.wait(List.generate(
          8, (i) => io.Process.run(dart, [helper, 'merge', filePath, '$i'])));
      for (final result in results) {
        expect(result.exitCode, 0, reason: '${result.stderr}');
      }
      expect(
          (jsonDecode(io.File(filePath).readAsStringSync()) as Map).length, 8);
    });
  });
}
