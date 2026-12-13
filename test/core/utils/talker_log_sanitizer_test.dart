import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/utils/log/talker_log_sanitizer.dart';

void main() {
  group('TalkerLogSanitizer', () {
    const sanitizer = TalkerLogSanitizer();

    test('masks common credentials in json and key value logs', () {
      const raw =
          '{"password":"secret","username":"narwhal","token":"abc123"} cookie=session123';

      final sanitized = sanitizer.sanitize(raw);

      expect(sanitized, isNot(contains('secret')));
      expect(sanitized, isNot(contains('narwhal')));
      expect(sanitized, isNot(contains('abc123')));
      expect(sanitized, isNot(contains('session123')));
      expect(sanitized, contains('"password":"******"'));
      expect(sanitized, contains('"username":"******"'));
      expect(sanitized, contains('"token":"******"'));
      expect(sanitized, contains('cookie=******'));
    });

    test('masks host and local user path fragments', () {
      const raw =
          'https://demo.5ddd.com/api path=C:\\Users\\Narwhal\\logs https://internal.example.dev/api';

      final sanitized = sanitizer.sanitize(raw);

      expect(sanitized, contains('https://***.5ddd.com/api'));
      expect(sanitized, contains(r'C:\Users\***\logs'));
      expect(sanitized, contains('https://***/api'));
      expect(sanitized, isNot(contains('Narwhal')));
      expect(sanitized, isNot(contains('internal.example.dev')));
    });
  });
}
