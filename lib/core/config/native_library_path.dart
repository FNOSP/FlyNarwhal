import 'dart:io';

import 'package:path/path.dart' as path;

String resolveNativeLibraryPath() {
  final executableDirectory = File(Platform.resolvedExecutable).parent.path;
  final libraryName = switch (Platform.operatingSystem) {
    'windows' => 'fly_narwhal_obfuscator.dll',
    'macos' => 'libfly_narwhal_obfuscator.dylib',
    _ => 'libfly_narwhal_obfuscator.so',
  };
  return path.join(executableDirectory, libraryName);
}
