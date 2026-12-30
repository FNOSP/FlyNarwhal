// Copyright 2013 The Flutter Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:async';

import 'preferences_transaction.dart';

import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:path/path.dart' as path;
import 'package:path_provider_windows/path_provider_windows.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'safe_preferences_file_store.dart';
export 'safe_preferences_file_store.dart'
    show
        WindowsPreferencesRecovery,
        PreferencesRecoveryEvent,
        PreferencesRecoveryMode;

final _stores = Expando<SafePreferencesFileStore>();
final _unresolvedFileNames = Expando<Set<String>>();
SafePreferencesFileStore _store(FileSystem fs) =>
    _stores[fs] ??= SafePreferencesFileStore();

// An unresolved known-folder lookup must stay memory-only for this session,
// even if a later lookup succeeds; otherwise defaults could overwrite data.
File _unresolvedFile(FileSystem fs, String fileName) => fs.file(
      path.join(fs.currentDirectory.path, '.unresolved-preferences', fileName),
    );

bool _isUnresolved(FileSystem fs, String fileName) =>
    _unresolvedFileNames[fs]?.contains(fileName) ?? false;

void _markUnresolved(FileSystem fs, String fileName) {
  (_unresolvedFileNames[fs] ??= <String>{}).add(fileName);
}

Future<void> _pendingMutation = Future<void>.value();
Future<T> _mutate<T>(Future<T> Function() action) {
  final result = _pendingMutation.then(
    (_) => PreferencesTransaction.run(action),
  );
  _pendingMutation = result.then<void>(
    (_) {},
    onError: (Object _, StackTrace __) {},
  );
  return result;
}

final Object _batchZoneKey = Object();

class _LegacyBatch {
  SharedPreferencesWindows? owner;
  final Map<String, Object> updates = {};
  final List<Completer<bool>> completions = [];
  bool collecting = true;
}

/// Collects synchronous legacy setValue calls, allowing SharedPreferences'
/// own setters to update their cache normally. Do not await inside [action].
/// Only setters on one backend instance are supported; no reads/removes/clears.
/// Setter futures resolve together after one queued merge. On failure cache
/// changes are NOT rolled back (the same semantics as upstream setters).
Future<bool> batchWindowsPreferences(void Function() action) {
  if (Zone.current[_batchZoneKey] != null) {
    throw StateError('Nested preferences batches are unsupported');
  }
  final batch = _LegacyBatch();
  try {
    final dynamic callback = action;
    final Object? result =
        runZoned<Object?>(() => callback(), zoneValues: {_batchZoneKey: batch});
    if (result is Future) {
      throw ArgumentError('Preferences batch callback must be synchronous');
    }
  } catch (error, stack) {
    batch.collecting = false;
    for (final completion in batch.completions) {
      completion.complete(false);
    }
    return Future<bool>.error(error, stack);
  }
  batch.collecting = false;
  final owner = batch.owner;
  final commit = owner == null
      ? Future<bool>.value(true)
      : owner.mergeValues(batch.updates);
  return commit.then((saved) {
    for (final completion in batch.completions) {
      completion.complete(saved);
    }
    return saved;
  }, onError: (Object error, StackTrace stack) {
    for (final completion in batch.completions) {
      completion.complete(false);
    }
    Error.throwWithStackTrace(error, stack);
  });
}

const String _defaultFileName = 'shared_preferences';

const String _defaultPrefix = 'flutter.';

/// The Windows implementation of [SharedPreferencesStorePlatform].
///
/// This class implements the `package:shared_preferences` functionality for Windows.
class SharedPreferencesWindows extends SharedPreferencesStorePlatform {
  /// Deprecated instance of [SharedPreferencesWindows].
  /// Use [SharedPreferencesStorePlatform.instance] instead.
  @Deprecated('Use `SharedPreferencesStorePlatform.instance` instead.')
  static SharedPreferencesWindows instance = SharedPreferencesWindows();

  /// Registers the Windows implementation.
  static void registerWith() {
    SharedPreferencesStorePlatform.instance = SharedPreferencesWindows();
    // A temporary work-around for having two plugins contained in a single package.
    SharedPreferencesAsyncWindows.registerWith();
  }

  /// File system used to store to disk. Exposed for testing only.
  @visibleForTesting
  FileSystem fs = const LocalFileSystem();

  /// The path_provider_windows instance used to find the support directory.
  @visibleForTesting
  PathProviderWindows pathProvider = PathProviderWindows();

  /// Checks for cached preferences and returns them or loads preferences from
  /// file and returns and caches them.
  Future<Map<String, Object>> _readPreferences() async {
    return _readFromFile(_defaultFileName, fs: fs, pathProvider: pathProvider);
  }

  /// Atomically merges raw storage keys (legacy keys include `flutter.`).
  /// Removals happen before updates. No application cache is refreshed here.
  Future<bool> mergeValues(
    Map<String, Object> updates, {
    Set<String> removeKeys = const {},
  }) {
    final snapshot = _copyUpdates(updates);
    final removals = Set<String>.of(removeKeys);
    return _mutate(() async {
      final values = await _readPreferences();
      values.removeWhere((key, _) => removals.contains(key));
      values.addAll(snapshot);
      return _writePreferences(
        values,
        _defaultFileName,
        fs: fs,
        pathProvider: pathProvider,
      );
    });
  }

  @override
  Future<bool> clear() async {
    return clearWithParameters(
      ClearParameters(filter: PreferencesFilter(prefix: _defaultPrefix)),
    );
  }

  @override
  Future<bool> clearWithPrefix(String prefix) async {
    return clearWithParameters(
      ClearParameters(filter: PreferencesFilter(prefix: prefix)),
    );
  }

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) async {
    return _mutate(() async {
      final PreferencesFilter filter = parameters.filter;

      final Map<String, Object> preferences = await _readPreferences();
      preferences.removeWhere(
        (String key, _) =>
            key.startsWith(filter.prefix) &&
            (filter.allowList == null || filter.allowList!.contains(key)),
      );
      return _writePreferences(
        preferences,
        _defaultFileName,
        fs: fs,
        pathProvider: pathProvider,
      );
    });
  }

  @override
  Future<Map<String, Object>> getAll() async {
    return getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: _defaultPrefix)),
    );
  }

  @override
  Future<Map<String, Object>> getAllWithPrefix(String prefix) async {
    return getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: prefix)),
    );
  }

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) async {
    final PreferencesFilter filter = parameters.filter;
    final Map<String, Object> withPrefix = Map<String, Object>.from(
      await _readPreferences(),
    );
    withPrefix.removeWhere(
      (String key, _) => !(key.startsWith(filter.prefix) &&
          (filter.allowList?.contains(key) ?? true)),
    );
    return withPrefix;
  }

  @override
  Future<bool> remove(String key) async {
    return _mutate(() async {
      final Map<String, Object> preferences = await _readPreferences();
      preferences.remove(key);
      return _writePreferences(
        preferences,
        _defaultFileName,
        fs: fs,
        pathProvider: pathProvider,
      );
    });
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) {
    value = _copyUpdates({key: value})[key]!;
    final batch = Zone.current[_batchZoneKey] as _LegacyBatch?;
    if (batch != null) {
      if (!batch.collecting) throw StateError('Asynchronous batch setter');
      if (batch.owner != null && !identical(batch.owner, this)) {
        throw StateError('Batch must use one legacy backend instance');
      }
      batch.owner = this;
      batch.updates[key] = value;
      final completion = Completer<bool>();
      batch.completions.add(completion);
      return completion.future;
    }
    return _mutate(() async {
      final Map<String, Object> preferences = await _readPreferences();
      preferences[key] = value;
      return _writePreferences(
        preferences,
        _defaultFileName,
        fs: fs,
        pathProvider: pathProvider,
      );
    });
  }
}

/// The Windows implementation of [SharedPreferencesAsyncPlatform].
///
/// This class implements the `package:shared_preferences` functionality for Windows.
base class SharedPreferencesAsyncWindows
    extends SharedPreferencesAsyncPlatform {
  /// Registers the Windows implementation.
  static void registerWith() {
    SharedPreferencesAsyncPlatform.instance = SharedPreferencesAsyncWindows();
  }

  /// File system used to store to disk. Exposed for testing only.
  @visibleForTesting
  FileSystem fs = const LocalFileSystem();

  /// The path_provider_windows instance used to find the support directory.
  @visibleForTesting
  PathProviderWindows pathProvider = PathProviderWindows();

  /// One locked read-modify-write for multiple raw keys in the selected file.
  Future<void> mergeValues(
    Map<String, Object> updates, {
    Set<String> removeKeys = const {},
    SharedPreferencesOptions options = const SharedPreferencesWindowsOptions(),
  }) {
    final snapshot = _copyUpdates(updates);
    final removals = Set<String>.of(removeKeys);
    return _mutate(() async {
      final name = SharedPreferencesWindowsOptions.fromSharedPreferencesOptions(
        options,
      ).fileName;
      final values = await _readPreferences(name);
      values.removeWhere((key, _) => removals.contains(key));
      values.addAll(snapshot);
      if (!await _writePreferences(
        values,
        name,
        fs: fs,
        pathProvider: pathProvider,
      )) {
        throw FileSystemException('Unable to save preferences');
      }
    });
  }

  @override
  Future<Set<String>> getKeys(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    return (await getPreferences(parameters, options)).keys.toSet();
  }

  @override
  Future<void> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) {
    return _setValue(key, value, options);
  }

  @override
  Future<void> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) {
    return _setValue(key, value, options);
  }

  @override
  Future<void> setDouble(
    String key,
    double value,
    SharedPreferencesOptions options,
  ) {
    return _setValue(key, value, options);
  }

  @override
  Future<void> setInt(String key, int value, SharedPreferencesOptions options) {
    return _setValue(key, value, options);
  }

  @override
  Future<void> setStringList(
    String key,
    List<String> value,
    SharedPreferencesOptions options,
  ) {
    return _setValue(key, value, options);
  }

  @override
  Future<String?> getString(
    String key,
    SharedPreferencesOptions options,
  ) async {
    final Map<String, Object> data = await _readAll(<String>{key}, options);
    return data[key] as String?;
  }

  @override
  Future<bool?> getBool(String key, SharedPreferencesOptions options) async {
    final Map<String, Object> data = await _readAll(<String>{key}, options);
    return data[key] as bool?;
  }

  @override
  Future<double?> getDouble(
    String key,
    SharedPreferencesOptions options,
  ) async {
    final Map<String, Object> data = await _readAll(<String>{key}, options);
    return data[key] as double?;
  }

  @override
  Future<int?> getInt(String key, SharedPreferencesOptions options) async {
    final Map<String, Object> data = await _readAll(<String>{key}, options);
    return data[key] as int?;
  }

  @override
  Future<List<String>?> getStringList(
    String key,
    SharedPreferencesOptions options,
  ) async {
    final Map<String, Object> data = await _readAll(<String>{key}, options);
    return (data[key] as List<Object?>?)?.cast<String>().toList();
  }

  @override
  Future<void> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    return _mutate(() async {
      final SharedPreferencesWindowsOptions windowsOptions =
          SharedPreferencesWindowsOptions.fromSharedPreferencesOptions(options);
      final PreferencesFilters filter = parameters.filter;
      final Map<String, Object> preferences = await _readPreferences(
        windowsOptions.fileName,
      );
      preferences.removeWhere(
        (String key, _) =>
            filter.allowList == null || filter.allowList!.contains(key),
      );
      final bool saved = await _writePreferences(
        preferences,
        windowsOptions.fileName,
        fs: fs,
        pathProvider: pathProvider,
      );
      if (!saved) throw FileSystemException('Unable to save preferences');
    });
  }

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    return _readAll(parameters.filter.allowList, options);
  }

  /// Reloads preferences from file.
  @visibleForTesting
  Future<void> reload(SharedPreferencesWindowsOptions options) async {
    await _readFromFile(options.fileName, fs: fs, pathProvider: pathProvider);
  }

  Future<Map<String, Object>> _readAll(
    Set<String>? allowList,
    SharedPreferencesOptions options,
  ) async {
    final SharedPreferencesWindowsOptions windowsOptions =
        SharedPreferencesWindowsOptions.fromSharedPreferencesOptions(options);
    final Map<String, Object> prefs = Map<String, Object>.from(
      await _readPreferences(windowsOptions.fileName),
    );
    prefs.removeWhere((String key, _) => !(allowList?.contains(key) ?? true));
    return prefs;
  }

  Future<void> _setValue(
    String key,
    Object value,
    SharedPreferencesOptions options,
  ) async {
    value = _copyUpdates({key: value})[key]!;
    return _mutate(() async {
      final SharedPreferencesWindowsOptions windowsOptions =
          SharedPreferencesWindowsOptions.fromSharedPreferencesOptions(options);
      final Map<String, Object> preferences = await _readPreferences(
        windowsOptions.fileName,
      );
      preferences[key] = value;
      final bool saved = await _writePreferences(
        preferences,
        windowsOptions.fileName,
        fs: fs,
        pathProvider: pathProvider,
      );
      if (!saved) throw FileSystemException('Unable to save preferences');
    });
  }

  /// Checks for cached preferences and returns them or loads preferences from
  /// file and returns and caches them.
  Future<Map<String, Object>> _readPreferences(String fileName) async {
    return _readFromFile(fileName, fs: fs, pathProvider: pathProvider);
  }
}

/// Gets the file where the preferences are stored.
Future<File?> _getLocalDataFile(
  String fileName, {
  FileSystem fs = const LocalFileSystem(),
  PathProviderWindows? pathProvider,
}) async {
  pathProvider = pathProvider ?? PathProviderWindows();
  final String? directory = await pathProvider.getApplicationSupportPath();
  if (directory == null) {
    return null;
  }
  final String fileLocation = fs.path.join(directory, '$fileName.json');
  return fs.file(fileLocation);
}

/// Gets the preferences from the stored file.
Future<Map<String, Object>> _readFromFile(
  String fileName, {
  FileSystem fs = const LocalFileSystem(),
  PathProviderWindows? pathProvider,
}) {
  Future<Map<String, Object>> action() =>
      _readFromFileLocked(fileName, fs: fs, pathProvider: pathProvider);
  return PreferencesTransaction.current == null ? _mutate(action) : action();
}

Future<Map<String, Object>> _readFromFileLocked(
  String fileName, {
  FileSystem fs = const LocalFileSystem(),
  PathProviderWindows? pathProvider,
}) async {
  if (_isUnresolved(fs, fileName)) {
    return _store(fs).startTemporary(_unresolvedFile(fs, fileName));
  }
  File? file;
  try {
    file = await _getLocalDataFile(
      fileName,
      fs: fs,
      pathProvider: pathProvider,
    );
  } catch (_) {
    // Known-folder lookup may itself fail before the file can be opened.
  }
  if (file == null) {
    _markUnresolved(fs, fileName);
    return _store(fs).startTemporary(_unresolvedFile(fs, fileName));
  }
  if (_store(fs).isTemporary(file)) {
    return _store(fs).startTemporary(file);
  }
  try {
    await PreferencesTransaction.current!.acquire(file);
  } catch (_) {
    // Without the transaction lock even recovery is unsafe. Do not read the
    // primary or backup, and latch memory-only mode for this whole session.
    return _store(fs).startTemporary(file);
  }
  final values = _store(fs).read(file);
  final validator = WindowsPreferencesRecovery.validator;
  if (validator != null) {
    final safe = validator(Map<String, Object>.of(values));
    if (safe.length != values.length || !values.keys.every(safe.containsKey)) {
      // Do not write the sanitized values over the only copy of the original.
      return _store(fs).startTemporary(file, values: safe);
    }
    return safe;
  }
  return values;
}

/// Writes the cached preferences to disk. Returns [true] if the operation
/// succeeded.
Future<bool> _writePreferences(
  Map<String, Object> preferences,
  String fileName, {
  FileSystem fs = const LocalFileSystem(),
  PathProviderWindows? pathProvider,
}) async {
  try {
    if (_isUnresolved(fs, fileName)) {
      _store(fs).write(_unresolvedFile(fs, fileName), preferences);
      return true;
    }
    final File? localDataFile = await _getLocalDataFile(
      fileName,
      fs: fs,
      pathProvider: pathProvider,
    );
    if (localDataFile == null) {
      WindowsPreferencesRecovery.record(
        PreferencesRecoveryEvent(
          fileName,
          PreferencesRecoveryMode.writeFailure,
        ),
      );
      debugPrint('Unable to determine where to write preferences.');
      return false;
    }
    if (!_store(fs).isTemporary(localDataFile)) {
      await PreferencesTransaction.current!.acquire(localDataFile);
    }
    _store(fs).write(localDataFile, preferences);
  } catch (e) {
    WindowsPreferencesRecovery.record(
      PreferencesRecoveryEvent(fileName, PreferencesRecoveryMode.writeFailure),
    );
    debugPrint('Error saving preferences to disk: $e');
    return false;
  }
  return true;
}

/// Windows specific SharedPreferences Options.
class SharedPreferencesWindowsOptions extends SharedPreferencesOptions {
  /// Constructor for SharedPreferencesWindowsOptions.
  const SharedPreferencesWindowsOptions({
    this.fileName = 'shared_preferences', // Same as current defaults.
  });

  /// The name of the file to store preferences in.
  final String fileName;

  /// Returns a new instance of [SharedPreferencesWindowsOptions] from an existing
  /// [SharedPreferencesOptions].
  static SharedPreferencesWindowsOptions fromSharedPreferencesOptions(
    SharedPreferencesOptions options,
  ) {
    if (options is SharedPreferencesWindowsOptions) {
      return options;
    }
    return const SharedPreferencesWindowsOptions();
  }
}

Map<String, Object> _copyUpdates(Map<String, Object> updates) {
  return updates.map((key, value) {
    if (value is List<String>) return MapEntry(key, List<String>.of(value));
    if (value is String ||
        value is bool ||
        value is int ||
        (value is double && value.isFinite)) {
      return MapEntry(key, value);
    }
    throw ArgumentError('Unsupported preference value for key');
  });
}
