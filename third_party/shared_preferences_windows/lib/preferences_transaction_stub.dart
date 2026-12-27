import 'dart:async';
import 'package:file/file.dart';

/// Unsupported platforms fail closed; notification APIs remain importable.
class PreferencesTransaction {
  static PreferencesTransaction? get current => null;
  static Duration lockTimeout = const Duration(seconds: 5);
  static Future<void> Function(File)? beforeAcquire;
  static Future<T> run<T>(Future<T> Function() action) => Future<T>.error(
      UnsupportedError('Native preferences transactions required'));
  Future<void> acquire(File file) =>
      Future<void>.error(UnsupportedError('Native file locking required'));
}
