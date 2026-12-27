import 'dart:convert';

import 'package:file/file.dart';
import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:shared_preferences_windows/safe_preferences_file_store.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';

class _Paths extends PathProviderWindows {
  @override
  Future<String?> getApplicationSupportPath() async => '/support';
}

class _UnavailablePaths extends PathProviderWindows {
  bool available = false;

  @override
  Future<String?> getApplicationSupportPath() async {
    if (!available) throw FileSystemException('denied');
    return '/support';
  }
}

void main() {
  late MemoryFileSystem fs;
  late File file;
  late SafePreferencesFileStore store;
  setUp(() {
    WindowsPreferencesRecovery.clearEvents();
    WindowsPreferencesRecovery.validator = null;
    fs = MemoryFileSystem.test();
    fs.directory('/support').createSync();
    file = fs.file('/support/shared_preferences.json');
    store = SafePreferencesFileStore();
  });

  test('application validator quarantines fields without rewriting original',
      () async {
    file.writeAsStringSync('{"flutter.enabled":"bad","flutter.other":"keep"}');
    WindowsPreferencesRecovery.validator =
        (values) => values..remove('flutter.enabled');
    final prefs = SharedPreferencesWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    expect(await prefs.getAll(), {'flutter.other': 'keep'});
    expect(
        await prefs.setValue('String', 'flutter.other', 'temporary'), isTrue);
    expect(await prefs.getAll(), {'flutter.other': 'temporary'});
    expect(file.readAsStringSync(),
        '{"flutter.enabled":"bad","flutter.other":"keep"}');
    expect(WindowsPreferencesRecovery.events.single.mode,
        PreferencesRecoveryMode.temporary);
  });

  test('invalid field in memory-only backup is also quarantined', () async {
    var denied = false;
    final guarded = MemoryFileSystem.test(opHandle: (path, operation) {
      if (denied && operation == FileSystemOp.copy) {
        throw FileSystemException('Copy denied', path, const OSError('', 5));
      }
    });
    guarded.directory('/support').createSync();
    final original = guarded.file('/support/shared_preferences.json')
      ..writeAsStringSync('broken');
    guarded
        .file('${original.path}.bak')
        .writeAsStringSync('{"flutter.enabled":"invalid","flutter.good":true}');
    WindowsPreferencesRecovery.validator =
        (values) => values..remove('flutter.enabled');
    final prefs = SharedPreferencesWindows()
      ..fs = guarded
      ..pathProvider = _Paths();
    denied = true;
    expect(await prefs.getAll(), {'flutter.good': true});
    expect(await prefs.getAll(), {'flutter.good': true});
    denied = false;
    expect(original.readAsStringSync(), 'broken');
  });

  test('known-folder failure remains memory-only even if access returns',
      () async {
    file.writeAsStringSync('{"flutter.key":"original"}');
    final paths = _UnavailablePaths();
    final prefs = SharedPreferencesWindows()
      ..fs = fs
      ..pathProvider = paths;
    expect(await prefs.getAll(), isEmpty);
    paths.available = true;
    expect(await prefs.setValue('String', 'flutter.key', 'temporary'), isTrue);
    expect(await prefs.getAll(), {'flutter.key': 'temporary'});
    expect(file.readAsStringSync(), '{"flutter.key":"original"}');
    expect(WindowsPreferencesRecovery.events.single.mode,
        PreferencesRecoveryMode.temporary);
  });

  test('missing preferences are empty without recovery warning', () {
    expect(store.read(file), isEmpty);
    expect(WindowsPreferencesRecovery.events, isEmpty);
  });

  for (final invalid in [
    '',
    '{',
    '[]',
    'null',
    '{"key":null}',
    '{"key":{}}',
    '{"key":[1]}'
  ]) {
    test('invalid document $invalid is retained in temporary mode', () {
      file.writeAsStringSync(invalid);
      expect(store.read(file), isEmpty);
      store.write(file, {'new': true});
      expect(store.read(file), {'new': true});
      expect(file.readAsStringSync(), invalid);
      expect(WindowsPreferencesRecovery.events.single.mode,
          PreferencesRecoveryMode.temporary);
    });
  }

  test('invalid UTF8 is corruption, not an access error', () {
    file.writeAsBytesSync([0xff, 0xfe]);
    expect(store.read(file), isEmpty);
    expect(file.readAsBytesSync(), [0xff, 0xfe]);
    expect(WindowsPreferencesRecovery.events.single.mode,
        PreferencesRecoveryMode.temporary);
  });

  test('valid backup restores primary and preserves exact corrupt bytes', () {
    file.writeAsStringSync('{broken');
    fs.file('${file.path}.bak').writeAsStringSync('{"flutter.key":42}');
    fs.file('${file.path}.corrupt.0').writeAsStringSync('older evidence');
    expect(store.read(file), {'flutter.key': 42});
    expect(jsonDecode(file.readAsStringSync()), {'flutter.key': 42});
    final event = WindowsPreferencesRecovery.events.single;
    expect(event.mode, PreferencesRecoveryMode.backup);
    expect(fs.file(event.preservedPath!).readAsStringSync(), '{broken');
    expect(
        fs.file('${file.path}.corrupt.0').readAsStringSync(), 'older evidence');
    expect(store.read(file), {'flutter.key': 42});
    expect(WindowsPreferencesRecovery.events, hasLength(1));
  });

  test('missing primary recovers valid backup', () {
    fs.file('${file.path}.bak').writeAsStringSync('{"key":true}');
    expect(store.read(file), {'key': true});
    expect(file.existsSync(), isTrue);
  });

  test('corrupt primary and backup both remain unchanged', () {
    file.writeAsStringSync('primary');
    final backup = fs.file('${file.path}.bak')..writeAsStringSync('backup');
    expect(store.read(file), isEmpty);
    store.write(file, {'key': 'temporary'});
    expect(file.readAsStringSync(), 'primary');
    expect(backup.readAsStringSync(), 'backup');
  });

  test('successful write retains previous valid snapshot as backup', () {
    file.writeAsStringSync('{"key":1}');
    store.write(file, {'key': 2});
    expect(jsonDecode(file.readAsStringSync()), {'key': 2});
    expect(
        jsonDecode(fs.file('${file.path}.bak').readAsStringSync()), {'key': 1});
  });

  test('read permission error is not interpreted as missing or overwritten',
      () {
    var denied = false;
    final guarded = MemoryFileSystem.test(opHandle: (path, operation) {
      if (denied && operation == FileSystemOp.read) {
        throw FileSystemException('Access denied', path, const OSError('', 5));
      }
    });
    final protected = guarded.file('/preferences.json')
      ..writeAsStringSync('{"key":1}');
    denied = true;
    expect(store.read(protected), isEmpty);
    store.write(protected, {'session': true});
    expect(store.read(protected), {'session': true});
    denied = false;
    expect(protected.readAsStringSync(), '{"key":1}');
    expect(WindowsPreferencesRecovery.events.single.mode,
        PreferencesRecoveryMode.temporary);
  });

  test('write permission error leaves primary unchanged', () {
    var denied = false;
    final guarded = MemoryFileSystem.test(opHandle: (path, operation) {
      if (denied && operation == FileSystemOp.write) {
        throw FileSystemException('Access denied', path, const OSError('', 5));
      }
    });
    final protected = guarded.file('/preferences.json')
      ..writeAsStringSync('{"key":1}');
    denied = true;
    expect(() => store.write(protected, {'key': 2}),
        throwsA(isA<FileSystemException>()));
    denied = false;
    expect(protected.readAsStringSync(), '{"key":1}');
  });

  test('platform setter publishes a write failure and keeps the file',
      () async {
    var denied = false;
    final guarded = MemoryFileSystem.test(opHandle: (path, operation) {
      if (denied && operation == FileSystemOp.write) {
        throw FileSystemException('Access denied', path, const OSError('', 5));
      }
    });
    guarded.directory('/support').createSync();
    final original = guarded.file('/support/shared_preferences.json')
      ..writeAsStringSync('{"flutter.key":1}');
    final prefs = SharedPreferencesWindows()
      ..fs = guarded
      ..pathProvider = _Paths();
    denied = true;
    expect(await prefs.setValue('Int', 'flutter.key', 2), isFalse);
    expect(WindowsPreferencesRecovery.events.single.mode,
        PreferencesRecoveryMode.writeFailure);
    denied = false;
    expect(original.readAsStringSync(), '{"flutter.key":1}');
  });

  test('failed isolation uses backup only in memory and preserves primary', () {
    var denied = false;
    final guarded = MemoryFileSystem.test(opHandle: (path, operation) {
      if (denied && operation == FileSystemOp.copy) {
        throw FileSystemException('Copy denied', path, const OSError('', 5));
      }
    });
    final protected = guarded.file('/preferences.json')
      ..writeAsStringSync('broken');
    guarded.file('/preferences.json.bak').writeAsStringSync('{"key":1}');
    denied = true;
    expect(store.read(protected), {'key': 1});
    store.write(protected, {'key': 2});
    expect(store.read(protected), {'key': 2});
    expect(protected.readAsStringSync(), 'broken');
    expect(WindowsPreferencesRecovery.events.single.mode,
        PreferencesRecoveryMode.temporary);
  });

  test('unknown supported fields survive unrelated writes', () {
    file.writeAsStringSync('{"unknown.future":["x"],"flutter.key":1}');
    final values = store.read(file)..['flutter.key'] = 2;
    store.write(file, values);
    expect(jsonDecode(file.readAsStringSync()), {
      'unknown.future': ['x'],
      'flutter.key': 2
    });
  });

  test('both platform registrations are installed', () {
    SharedPreferencesWindows.registerWith();
    expect(SharedPreferencesStorePlatform.instance,
        isA<SharedPreferencesWindows>());
    expect(SharedPreferencesAsyncPlatform.instance,
        isA<SharedPreferencesAsyncWindows>());
  });

  test('legacy prefix and Async unprefixed API share healthy file', () async {
    final legacy = SharedPreferencesWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    final async = SharedPreferencesAsyncWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    const options = SharedPreferencesWindowsOptions();
    await legacy.setValue('String', 'flutter.old', 'old');
    await async.setString('new', 'new', options);
    expect(await legacy.getAll(), {'flutter.old': 'old'});
    expect(await async.getString('flutter.old', options), 'old');
    await legacy.clear();
    expect(await async.getString('new', options), 'new');
    expect(await async.getString('flutter.old', options), isNull);
  });

  test('concurrent legacy and Async mutations do not lose updates', () async {
    final legacy = SharedPreferencesWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    final async = SharedPreferencesAsyncWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    await Future.wait([
      legacy.setValue('String', 'flutter.old', 'old'),
      async.setString('new', 'new', const SharedPreferencesWindowsOptions()),
    ]);
    expect(jsonDecode(file.readAsStringSync()),
        {'flutter.old': 'old', 'new': 'new'});
  });

  test('temporary recovery is shared by both APIs, not persisted', () async {
    file.writeAsStringSync('broken');
    final legacy = SharedPreferencesWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    final async = SharedPreferencesAsyncWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    expect(await legacy.getAll(), isEmpty);
    await async.setString(
        'flutter.key', 'session', const SharedPreferencesWindowsOptions());
    expect(await legacy.getAll(), {'flutter.key': 'session'});
    expect(file.readAsStringSync(), 'broken');
    expect(WindowsPreferencesRecovery.events, hasLength(1));
  });

  test('Async filename options are isolated and filtering is preserved',
      () async {
    final async = SharedPreferencesAsyncWindows()
      ..fs = fs
      ..pathProvider = _Paths();
    const a = SharedPreferencesWindowsOptions(fileName: 'a');
    const b = SharedPreferencesWindowsOptions(fileName: 'b');
    await async.setString('key', 'A', a);
    await async.setString('key', 'B', b);
    await async.setBool('extra', true, a);
    expect(await async.getString('key', a), 'A');
    expect(await async.getString('key', b), 'B');
    expect(
        await async.getPreferences(
            const GetPreferencesParameters(
                filter: PreferencesFilters(allowList: {'key'})),
            a),
        {'key': 'A'});
  });
}
