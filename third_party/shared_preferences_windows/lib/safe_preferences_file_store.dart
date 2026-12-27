// Copyright 2013 The Flutter Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:convert';
import 'dart:math';

import 'preferences_replace.dart';

import 'package:file/file.dart';
import 'package:flutter/foundation.dart';

/// Startup-visible result. Paths are local diagnostics, never preference values.
enum PreferencesRecoveryMode { backup, temporary, writeFailure }

class PreferencesRecoveryEvent {
  const PreferencesRecoveryEvent(this.path, this.mode, {this.preservedPath});
  final String path;
  final PreferencesRecoveryMode mode;
  final String? preservedPath;
}

/// Shared by legacy and Async implementations in the current isolate.
/// Events remain available until explicitly cleared by the startup presenter.
class WindowsPreferencesRecovery {
  static final List<PreferencesRecoveryEvent> _events = [];
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Optional application-specific validator. It must only remove invalid
  /// keys and may normalize numeric types; it must never expose values.
  static Map<String, Object> Function(Map<String, Object>)? validator;
  static List<PreferencesRecoveryEvent> get events =>
      List.unmodifiable(_events);
  static void clearEvents() {
    _events.clear();
    revision.value++;
  }

  static void record(PreferencesRecoveryEvent event) {
    if (_events.any((e) => e.path == event.path && e.mode == event.mode)) {
      return;
    }
    _events.add(event);
    revision.value++;
  }
}

class _OversizedPreferences implements Exception {}

class _Session {
  Map<String, Object> values = {};
  bool temporary = false;
}

/// Both APIs use the same file validation, recovery and temporary session.
enum PreferencesWriteStage {
  beforeStage,
  afterStageFlush,
  afterStageValidation,
  beforeReplace,
  afterReplace,
  beforeBackup,
  afterBackup,
  beforePreserve,
  afterPreserve,
}

/// Low-level synchronous engine. Callers must hold the path transaction lock;
/// application callers should use the platform APIs, including mergeValues.
class SafePreferencesFileStore {
  SafePreferencesFileStore({this.onStage});
  final void Function(PreferencesWriteStage stage, String destination)? onStage;
  static final Random _random = Random.secure();
  String _suffix() => List.generate(
        4,
        (_) => _random.nextInt(1 << 30).toRadixString(16),
      ).join();
  final Map<String, _Session> _sessions = {};

  bool isTemporary(File file) => _sessions[file.path]?.temporary ?? false;

  /// Both primary and backup are bounded before allocation/JSON parsing.
  static const int maximumFileBytes = 16 * 1024 * 1024;

  Map<String, Object> _decode(File file) {
    if (file.lengthSync() > maximumFileBytes) {
      throw _OversizedPreferences();
    }
    final Object? decoded = jsonDecode(utf8.decode(file.readAsBytesSync()));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Preferences must be a JSON object');
    }
    final result = <String, Object>{};
    for (final entry in decoded.entries) {
      final value = entry.value;
      if (value is String ||
          value is bool ||
          value is int ||
          (value is double && value.isFinite)) {
        result[entry.key] = value as Object;
      } else if (value is List && value.every((item) => item is String)) {
        result[entry.key] = List<String>.from(value);
      } else {
        throw const FormatException('Unsupported preference value');
      }
    }
    return result;
  }

  Map<String, Object> read(File file) {
    final existing = _sessions[file.path];
    if (existing?.temporary ?? false) return Map.of(existing!.values);
    // existsSync may mask access errors on some platforms. Reading directly
    // distinguishes a genuinely missing file from permission/I/O failures.
    try {
      final values = _decode(file);
      _sessions[file.path] = _Session()..values = values;
      return Map.of(values);
    } on _OversizedPreferences {
      return _temporary(file);
    } on FileSystemException catch (error) {
      if (error.osError?.errorCode != 2 && error.osError?.errorCode != 3) {
        return _temporary(file);
      }
      // A missing primary can still have a last-known-good backup.
      final backup = file.fileSystem.file('${file.path}.bak');
      try {
        final values = _decode(backup);
        return _recover(file, values, preserve: false);
      } on FileSystemException catch (backupError) {
        if (backupError.osError?.errorCode != 2 &&
            backupError.osError?.errorCode != 3) {
          return _temporary(file);
        }
        return <String, Object>{};
      } on _OversizedPreferences {
        return _temporary(file);
      } on FormatException {
        return _temporary(file);
      }
    } on FormatException {
      final backup = file.fileSystem.file('${file.path}.bak');
      try {
        return _recover(file, _decode(backup), preserve: true);
      } on FileSystemException {
        // Never overwrite the unreadable backup or the corrupt primary.
        return _temporary(file);
      } on _OversizedPreferences {
        return _temporary(file);
      } on FormatException {
        return _temporary(file);
      }
    }
  }

  /// Starts a memory-only session without touching [file]. This is also used
  /// when the Windows known-folder lookup itself cannot determine a path.
  Map<String, Object> startTemporary(File file, {Map<String, Object>? values}) {
    final existing = _sessions[file.path];
    if (existing?.temporary ?? false) {
      if (values != null) existing!.values = Map.of(values);
      return Map.of(existing!.values);
    }
    return _temporary(file, values: values);
  }

  Map<String, Object> _temporary(
    File file, {
    Map<String, Object>? values,
    String? preservedPath,
  }) {
    final session = _Session()
      ..temporary = true
      ..values = values ?? {};
    _sessions[file.path] = session;
    WindowsPreferencesRecovery.record(
      PreferencesRecoveryEvent(
        file.path,
        PreferencesRecoveryMode.temporary,
        preservedPath: preservedPath,
      ),
    );
    return Map.of(session.values);
  }

  Map<String, Object> _recover(
    File file,
    Map<String, Object> values, {
    required bool preserve,
  }) {
    String? preservedPath;
    try {
      if (preserve) {
        onStage?.call(PreferencesWriteStage.beforePreserve, file.path);
        preservedPath = '${file.path}.corrupt.${_suffix()}';
        // Copy, rather than rename: failed recovery leaves the original intact.
        file.copySync(preservedPath);
        final evidence = file.fileSystem.file(preservedPath);
        final handle = evidence.openSync(mode: FileMode.append);
        try {
          handle.flushSync();
        } finally {
          handle.closeSync();
        }
        if (!listEquals(file.readAsBytesSync(), evidence.readAsBytesSync())) {
          throw FileSystemException(
            'Corrupt evidence verification failed',
            file.path,
          );
        }
        onStage?.call(PreferencesWriteStage.afterPreserve, file.path);
      }
      _replace(file, values);
    } on FileSystemException {
      return _temporary(file, values: values, preservedPath: preservedPath);
    }
    WindowsPreferencesRecovery.record(
      PreferencesRecoveryEvent(
        file.path,
        PreferencesRecoveryMode.backup,
        preservedPath: preservedPath,
      ),
    );
    return Map.of(values);
  }

  void _replace(File file, Map<String, Object> values) {
    file.parent.createSync(recursive: true);
    onStage?.call(PreferencesWriteStage.beforeStage, file.path);
    final encoded = jsonEncode(values);
    if (utf8.encode(encoded).length > maximumFileBytes) {
      throw FileSystemException('Preferences exceed size limit', file.path);
    }
    final stage = file.fileSystem.file('${file.path}.tmp.${_suffix()}');
    // Never reuse or promote an orphan from a previous failed/crashed writer.
    // Failed stages are retained as diagnostics, not interpreted as committed.
    stage.writeAsStringSync(encoded, flush: true);
    onStage?.call(PreferencesWriteStage.afterStageFlush, file.path);
    _decode(stage);
    if (stage.readAsStringSync() != encoded) {
      throw FileSystemException('Stage verification failed', stage.path);
    }
    onStage?.call(PreferencesWriteStage.afterStageValidation, file.path);
    onStage?.call(PreferencesWriteStage.beforeReplace, file.path);
    replacePreferencesFile(stage, file);
    onStage?.call(PreferencesWriteStage.afterReplace, file.path);
  }

  void write(File file, Map<String, Object> values) {
    final session = _sessions[file.path];
    if (session?.temporary ?? false) {
      session!.values = Map.of(values);
      return;
    }
    // Validate the current primary again before touching either primary or backup.
    // In particular, a permission error must never become an empty overwrite.
    final current = read(file);
    if (_sessions[file.path]?.temporary ?? false) {
      _sessions[file.path]!.values = Map.of(values);
      return;
    }
    final backup = file.fileSystem.file('${file.path}.bak');
    if (file.existsSync()) {
      onStage?.call(PreferencesWriteStage.beforeBackup, backup.path);
      _replace(backup, current);
      _decode(backup);
      onStage?.call(PreferencesWriteStage.afterBackup, backup.path);
    }
    _replace(file, values);
  }
}
