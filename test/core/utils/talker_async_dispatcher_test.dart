import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/utils/log/talker_async_dispatcher_io.dart';
import 'package:path/path.dart' as path;

void main() {
  group('IoTalkerAsyncDispatcher', () {
    late IoTalkerAsyncDispatcher dispatcher;
    late Directory tempDirectory;

    setUp(() async {
      dispatcher = IoTalkerAsyncDispatcher();
      tempDirectory = await Directory.systemTemp.createTemp(
        'talker_async_dispatcher_test',
      );
    });

    tearDown(() async {
      await dispatcher.dispose();
      if (tempDirectory.existsSync()) {
        await tempDirectory.delete(recursive: true);
      }
    });

    test('writes file lines through the background worker', () async {
      final fileName = 'FlyNarwhal-2026-07-12.log';
      final logFile = File(path.join(tempDirectory.path, fileName));

      await dispatcher.initialize();

      expect(
        dispatcher.enqueueFileLine(
          directoryPath: tempDirectory.path,
          fileName: fileName,
          line: 'first line',
        ),
        isTrue,
      );
      expect(
        dispatcher.enqueueFileLine(
          directoryPath: tempDirectory.path,
          fileName: fileName,
          line: 'second line',
        ),
        isTrue,
      );

      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(logFile.existsSync(), isTrue);
      final content = await logFile.readAsString();
      expect(content, contains('first line'));
      expect(content, contains('second line'));
    });

    test(
      'cleans expired rolling log files through the background worker',
      () async {
        final oldDate = DateTime.now().subtract(const Duration(days: 4));
        final oldFileName =
            'FlyNarwhal-${oldDate.year.toString().padLeft(4, '0')}-'
            '${oldDate.month.toString().padLeft(2, '0')}-'
            '${oldDate.day.toString().padLeft(2, '0')}.log';
        final oldLogFile = File(path.join(tempDirectory.path, oldFileName));
        final keepFile = File(path.join(tempDirectory.path, 'keep.txt'));

        await oldLogFile.create(recursive: true);
        await oldLogFile.writeAsString('expired');
        await keepFile.writeAsString('keep');
        await dispatcher.initialize();

        expect(
          dispatcher.enqueueCleanOldLogs(
            directoryPath: tempDirectory.path,
            retentionDays: 3,
            filePrefix: 'FlyNarwhal-',
          ),
          isTrue,
        );

        await Future<void>.delayed(const Duration(milliseconds: 300));

        expect(oldLogFile.existsSync(), isFalse);
        expect(keepFile.existsSync(), isTrue);
      },
    );

    test(
      'keeps processing later writes after one bad file command fails',
      () async {
        final goodFileName = 'FlyNarwhal-2026-07-12.log';
        final goodLogFile = File(path.join(tempDirectory.path, goodFileName));

        await dispatcher.initialize();

        expect(
          () => dispatcher.enqueueFileLine(
            directoryPath: tempDirectory.path,
            fileName: 'bad\u0000name.log',
            line: 'bad line',
          ),
          returnsNormally,
        );
        expect(
          dispatcher.enqueueFileLine(
            directoryPath: tempDirectory.path,
            fileName: goodFileName,
            line: 'good line',
          ),
          isTrue,
        );

        await Future<void>.delayed(const Duration(milliseconds: 300));

        expect(goodLogFile.existsSync(), isTrue);
        final content = await goodLogFile.readAsString();
        expect(content, contains('good line'));
      },
    );
  });
}
