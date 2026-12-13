import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/utils/log/talker_file_history.dart';
import 'package:fly_narwhal/core/utils/log/talker_file_history_backend_base.dart';
import 'package:fly_narwhal/core/utils/log/talker_log_sanitizer.dart';
import 'package:talker/talker.dart';

class _AppendCall {
  const _AppendCall({
    required this.directoryPath,
    required this.fileName,
    required this.line,
  });

  final String directoryPath;
  final String fileName;
  final String line;
}

class _RecordingBackend implements TalkerFileHistoryBackend {
  final List<_AppendCall> appendCalls = [];
  String? cleanedDirectoryPath;
  int? cleanedRetentionDays;
  String? cleanedFilePrefix;

  @override
  void appendLine({
    required String directoryPath,
    required String fileName,
    required String line,
  }) {
    appendCalls.add(
      _AppendCall(
        directoryPath: directoryPath,
        fileName: fileName,
        line: line,
      ),
    );
  }

  @override
  void cleanOldLogs({
    required String directoryPath,
    required int retentionDays,
    required String filePrefix,
  }) {
    cleanedDirectoryPath = directoryPath;
    cleanedRetentionDays = retentionDays;
    cleanedFilePrefix = filePrefix;
  }
}

void main() {
  group('TalkerFileHistory', () {
    test('writes sanitized log lines with rolling file names', () {
      final backend = _RecordingBackend();
      final history = TalkerFileHistory(
        settings: TalkerSettings(
          useHistory: true,
          useConsoleLogs: false,
        ),
        sanitizer: const TalkerLogSanitizer(),
        directoryPath: 'logs',
        backend: backend,
      );
      final log = TalkerLog(
        '[Login] token=abc123',
        time: DateTime(2026, 6, 8, 10, 20, 30),
        logLevel: LogLevel.info,
      );

      history.write(log);

      expect(history.history, hasLength(1));
      expect(backend.cleanedDirectoryPath, 'logs');
      expect(backend.cleanedRetentionDays, 3);
      expect(backend.cleanedFilePrefix, 'FlyNarwhal-');
      expect(backend.appendCalls, hasLength(1));
      expect(backend.appendCalls.single.directoryPath, 'logs');
      expect(backend.appendCalls.single.fileName, 'FlyNarwhal-2026-06-08.log');
      expect(backend.appendCalls.single.line, contains('[Login]'));
      expect(backend.appendCalls.single.line, contains('token=******'));
      expect(backend.appendCalls.single.line, isNot(contains('abc123')));
    });

    test('skips file persistence when directory path is empty', () {
      final backend = _RecordingBackend();
      final history = TalkerFileHistory(
        settings: TalkerSettings(
          useHistory: true,
          useConsoleLogs: false,
        ),
        sanitizer: const TalkerLogSanitizer(),
        directoryPath: '',
        backend: backend,
      );

      history.write(TalkerLog('plain log', logLevel: LogLevel.debug));

      expect(history.history, hasLength(1));
      expect(backend.appendCalls, isEmpty);
      expect(backend.cleanedDirectoryPath, isNull);
    });
  });
}
