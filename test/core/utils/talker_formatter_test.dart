import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/utils/log/talker_formatter.dart';
import 'package:talker/talker.dart';

void main() {
  group('AppTalkerMessageFormatter', () {
    test('formats http request logs with DioRequest tag', () {
      final message = AppTalkerMessageFormatter.formatConsoleMessage(
        '[http-request] [GET] https://example.com/api',
        LogLevel.info,
        enableColors: false,
      );

      expect(message, contains('[INFO'));
      expect(message, contains('[DioRequest]'));
      expect(message, isNot(contains('[Dio]')));
    });

    test('formats http response logs with DioResponse tag', () {
      final message = AppTalkerMessageFormatter.formatConsoleMessage(
        '[http-response] [GET] https://example.com/api\nStatus: 200',
        LogLevel.info,
        enableColors: false,
      );

      expect(message, contains('[DioResponse]'));
      expect(message, contains('Status: 200'));
    });

    test('formats http error logs with DioError tag in file logs', () {
      final data = TalkerLog(
        '[http-error] [GET] https://example.com/api\nStatus: 500',
        logLevel: LogLevel.error,
        time: DateTime(2026, 6, 9, 1, 2, 3),
      );

      final message = AppTalkerMessageFormatter.formatFileMessage(data);

      expect(message, contains('[2026-06-09 01:02:03]'));
      expect(message, contains('[ERROR'));
      expect(message, contains('[DioError]'));
      expect(message, contains('Status: 500'));
    });
  });
}
