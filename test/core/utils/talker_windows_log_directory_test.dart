import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/utils/log/talker_windows_log_directory_io.dart';
import 'package:path/path.dart' as path;

void main() {
  group('resolveWindowsLogDirectoryPath', () {
    test('points to %APPDATA%\\com.jankinwu\\FlyNarwhal\\logs on Windows', () {
      // This resolver only applies to the Windows desktop build.
      if (!Platform.isWindows) {
        return;
      }

      final resolved = resolveWindowsLogDirectoryPath();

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
