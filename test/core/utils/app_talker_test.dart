import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/utils/log/app_talker.dart';
import 'package:fly_narwhal/core/utils/log/talker_async_dispatcher.dart';
import 'package:fly_narwhal/core/utils/log/talker_log_types.dart';
import 'package:path/path.dart' as path;
import 'package:talker/talker.dart';

class _FakeTalkerAsyncDispatcher implements TalkerAsyncDispatcher {
  _FakeTalkerAsyncDispatcher({
    this.throwOnInitialize = false,
    this.enqueueResult = true,
  });

  final bool throwOnInitialize;
  final bool enqueueResult;
  int initializeCallCount = 0;
  int disposeCallCount = 0;
  final List<String> desktopConsoleAttempts = <String>[];
  final List<String> desktopConsoleLines = <String>[];

  @override
  Future<void> initialize() async {
    initializeCallCount++;
    if (throwOnInitialize) {
      throw StateError('dispatcher init failed');
    }
  }

  @override
  bool enqueueDesktopConsoleLine(String line) {
    desktopConsoleAttempts.add(line);
    if (!enqueueResult) {
      return false;
    }

    desktopConsoleLines.add(line);
    return true;
  }

  @override
  bool enqueueFileLine({
    required String directoryPath,
    required String fileName,
    required String line,
  }) {
    return enqueueResult;
  }

  @override
  bool enqueueCleanOldLogs({
    required String directoryPath,
    required int retentionDays,
    required String filePrefix,
  }) {
    return enqueueResult;
  }

  @override
  Future<void> dispose() async {
    disposeCallCount++;
  }
}

void main() {
  group('AppTalker', () {
    late _FakeTalkerAsyncDispatcher dispatcher;

    setUp(() async {
      dispatcher = _FakeTalkerAsyncDispatcher();
      await AppTalker.debugResetForTest();
      AppTalker.debugSetDispatcherForTest(dispatcher);
      AppTalker.debugSetLogDirectoryResolverForTest(() async => null);
      debugDefaultTargetPlatformOverride = null;
    });

    tearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      await AppTalker.debugResetForTest();
    });

    test('stores tagged info logs with business tag metadata', () {
      AppTalker.info('Login', 'ready');

      final last = AppTalker.instance.history.last;

      expect(last, isA<AppTaggedTalkerLog>());
      expect((last as AppTaggedTalkerLog).tag, 'Login');
      expect(last.message, 'ready');
      expect(last.logLevel, LogLevel.info);
    });

    test('stores exception details for error logs', () {
      final exception = Exception('boom');
      final stackTrace = StackTrace.current;

      AppTalker.error(
        'Login',
        error: exception,
        stackTrace: stackTrace,
        message: 'request failed',
      );

      final last = AppTalker.instance.history.last as AppTaggedTalkerLog;

      expect(last.tag, 'Login');
      expect(last.message, 'request failed');
      expect(last.logLevel, LogLevel.error);
      expect(last.exception, exception);
      expect(last.stackTrace, stackTrace);
    });

    test('routes Windows logs through async desktop dispatcher', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;

      await AppTalker.initialize();
      AppTalker.info('Login', 'ready');

      expect(dispatcher.initializeCallCount, 1);
      expect(dispatcher.desktopConsoleAttempts, hasLength(1));
      expect(dispatcher.desktopConsoleLines, hasLength(1));
      expect(dispatcher.desktopConsoleLines.single, contains('[Login]'));
      expect(dispatcher.desktopConsoleLines.single, contains('ready'));
    });

    test('routes macOS logs through async desktop dispatcher', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;

      await AppTalker.initialize();
      AppTalker.info('Login', 'ready');

      expect(dispatcher.desktopConsoleAttempts, hasLength(1));
      expect(dispatcher.desktopConsoleLines.single, contains('[Login]'));
      expect(dispatcher.desktopConsoleLines.single, contains('ready'));
    });

    test('routes Linux logs through async desktop dispatcher', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;

      await AppTalker.initialize();
      AppTalker.info('Login', 'ready');

      expect(dispatcher.desktopConsoleAttempts, hasLength(1));
      expect(dispatcher.desktopConsoleLines.single, contains('[Login]'));
      expect(dispatcher.desktopConsoleLines.single, contains('ready'));
    });

    test('skips async desktop output when dispatcher initialization fails',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      dispatcher = _FakeTalkerAsyncDispatcher(throwOnInitialize: true);
      AppTalker.debugSetDispatcherForTest(dispatcher);

      await AppTalker.initialize();
      AppTalker.info('Login', 'ready');

      expect(dispatcher.initializeCallCount, 1);
      expect(dispatcher.desktopConsoleAttempts, isEmpty);
      expect(AppTalker.instance.history.last.message, 'ready');
    });

    test('keeps non-desktop platforms on the original console strategy',
        () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      await AppTalker.initialize();
      AppTalker.info('Login', 'ready');

      expect(dispatcher.desktopConsoleAttempts, isEmpty);
    });

    test('resolves the Windows log directory under %APPDATA%', () async {
      // Directory assertion only applies when the test host is Windows.
      if (!Platform.isWindows) {
        return;
      }

      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      AppTalker.debugSetLogDirectoryResolverForTest(null);

      final resolved = await AppTalker.resolveLogDirectoryPathForExport();

      final expected = path.join(
        Platform.environment['APPDATA']!,
        'com.jankinwu',
        'FlyNarwhal',
        'logs',
      );
      expect(resolved, expected);
    });
  });
}
