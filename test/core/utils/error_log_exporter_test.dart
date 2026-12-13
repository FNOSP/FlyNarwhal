import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/utils/log/error_log_exporter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DesktopErrorLogExporter', () {
    late Directory tempDirectory;
    late File exportedFile;
    final revealedFiles = <String>[];

    setUp(() async {
      tempDirectory = await Directory.systemTemp.createTemp(
        'fly_narwhal_log_exporter_test',
      );
      exportedFile =
          File('${tempDirectory.path}${Platform.pathSeparator}exported.log');
      revealedFiles.clear();
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    });

    tearDown(() async {
      debugDefaultTargetPlatformOverride = null;
      if (await tempDirectory.exists()) {
        await tempDirectory.delete(recursive: true);
      }
    });

    test(
        'Given fixed date, When listing available dates, Then returns last three days in order',
        () {
      final exporter = DesktopErrorLogExporter(
        nowProvider: () => DateTime(2026, 7, 16, 10, 0, 0),
      );

      expect(
        exporter.getAvailableLogDates(),
        equals(<String>['2026-07-16', '2026-07-15', '2026-07-14']),
      );
    });

    test(
        'Given talker log file, When exporting, Then keeps multiline error context',
        () async {
      final sourceFile = File(
        '${tempDirectory.path}${Platform.pathSeparator}FlyNarwhal-2026-07-16.log',
      );
      await sourceFile.writeAsString(_sampleLogFileContent);

      final exporter = DesktopErrorLogExporter(
        logDirectoryResolver: () async => tempDirectory.path,
        saveLocationPicker: ({
          required String suggestedName,
          String? initialDirectory,
        }) async {
          expect(suggestedName, 'FlyNarwhal-Error-2026-07-16.log');
          expect(initialDirectory, tempDirectory.path);
          return FileSaveLocation(exportedFile.path);
        },
        revealExportedFile: (file) async {
          revealedFiles.add(file.path);
        },
      );

      await exporter.exportErrorLogs('2026-07-16');

      expect(await exportedFile.exists(), isTrue);
      final exportedContent = await exportedFile.readAsString();
      expect(exportedContent, contains('[INFO   ] [Bootstrap] ready'));
      expect(exportedContent, contains('[ERROR  ] [Player] playback failed'));
      expect(exportedContent, contains('stack line 1'));
      expect(
          exportedContent, contains('[CRITICAL] [Player] unrecoverable crash'));
      expect(revealedFiles, equals(<String>[exportedFile.path]));
    });

    test('Given missing log file, When exporting, Then throws readable error',
        () async {
      final exporter = DesktopErrorLogExporter(
        logDirectoryResolver: () async => tempDirectory.path,
        saveLocationPicker: ({
          required String suggestedName,
          String? initialDirectory,
        }) async {
          fail('save picker should not be called for a missing source file');
        },
      );

      await expectLater(
        () => exporter.exportErrorLogs('2026-07-16'),
        throwsA(
          isA<LogExportException>().having(
            (error) => error.message,
            'message',
            contains('日志文件不存在'),
          ),
        ),
      );
    });

    test(
        'Given save is canceled, When exporting, Then it does not create a target file',
        () async {
      final sourceFile = File(
        '${tempDirectory.path}${Platform.pathSeparator}FlyNarwhal-2026-07-16.log',
      );
      await sourceFile.writeAsString(_sampleLogFileContent);

      final exporter = DesktopErrorLogExporter(
        logDirectoryResolver: () async => tempDirectory.path,
        saveLocationPicker: ({
          required String suggestedName,
          String? initialDirectory,
        }) async {
          return null;
        },
        revealExportedFile: (file) async {
          fail('reveal should not run when save is canceled');
        },
      );

      await exporter.exportErrorLogs('2026-07-16');

      expect(await exportedFile.exists(), isFalse);
    });
  });
}

const String _sampleLogFileContent = '''
[2026-07-16 10:00:00] [INFO   ] [Bootstrap] ready
[2026-07-16 10:00:01] [WARNING] [Player] buffering
[2026-07-16 10:00:02] [ERROR  ] [Player] playback failed
  stack line 1
  stack line 2
[2026-07-16 10:00:03] [INFO   ] [Player] retrying
[2026-07-16 10:00:04] [CRITICAL] [Player] unrecoverable crash
  critical trace
''';
