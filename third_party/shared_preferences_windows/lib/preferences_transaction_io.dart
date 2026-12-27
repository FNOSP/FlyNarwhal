import 'dart:async';
import 'dart:io' as io;

import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:file/memory.dart';

/// One transaction owns the lock from its first read through its last write.
/// The sidecar is permanent: deleting it could split owners across two inodes.
class PreferencesTransaction {
  static final Object _zoneKey = Object();
  static PreferencesTransaction? get current =>
      Zone.current[_zoneKey] as PreferencesTransaction?;

  /// Injects lock failures in tests; production must leave this unset.
  static Future<void> Function(File)? beforeAcquire;

  static Duration lockTimeout = const Duration(seconds: 5);
  final Map<String, io.RandomAccessFile> _handles = {};

  static Future<T> run<T>(Future<T> Function() action) async {
    if (current != null) return action();
    final transaction = PreferencesTransaction();
    try {
      return await runZoned(action, zoneValues: {_zoneKey: transaction});
    } finally {
      for (final handle in transaction._handles.values) {
        // Closing also releases locks if unlock throws.
        try {
          await handle.unlock(0, 1);
        } finally {
          await handle.close();
        }
      }
    }
  }

  Future<void> acquire(File file) async {
    await beforeAcquire?.call(file);
    // Virtual filesystems have no OS handles. Their tests exercise only the
    // isolate queue, not interprocess locking. Never bypass for a local file.
    if (file.fileSystem is! LocalFileSystem) {
      if (file.fileSystem is! MemoryFileSystem) {
        throw UnsupportedError('OS locks require LocalFileSystem');
      }
      return;
    }
    await file.parent.create(recursive: true);
    final parent = await io.Directory(file.parent.path).resolveSymbolicLinks();
    final lockPath = file.fileSystem.path.join(parent, '${file.basename}.lock');
    if (_handles.containsKey(lockPath)) return;
    final handle = await io.File(lockPath).open(mode: io.FileMode.append);
    final deadline = Stopwatch()..start();
    try {
      while (true) {
        try {
          await handle.lock(io.FileLock.exclusive, 0, 1);
          _handles[lockPath] = handle;
          return;
        } on io.FileSystemException catch (error) {
          // Windows ERROR_LOCK_VIOLATION; POSIX EAGAIN/EACCES. Other failures
          // are not contention and must not be disguised as a timeout.
          if (!(io.Platform.isWindows ? [33] : [11, 13, 35])
              .contains(error.osError?.errorCode)) {
            rethrow;
          }
          if (deadline.elapsed >= lockTimeout) {
            throw TimeoutException('Preferences lock timeout', lockTimeout);
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }
    } catch (_) {
      await handle.close();
      rethrow;
    }
  }
}
