import 'dart:io';

/// Compatibility entrypoint for old Linux build scripts. The deliverable is
/// now the pinned libmpv archive, not a set of Ubuntu .deb files.
Future<void> main(List<String> arguments) async {
  if (arguments.length != 2) {
    stderr.writeln(
      'Usage: dart run scripts/linux/fetch_full_libmpv.dart <cache-dir> <x86_64|aarch64>',
    );
    exitCode = 64;
    return;
  }
  final arch = switch (arguments[1]) {
    'x86_64' => 'x64',
    'aarch64' => 'arm64',
    _ => arguments[1],
  };
  final cache = Directory(arguments[0])..createSync(recursive: true);
  final result = await Process.start(
    Platform.resolvedExecutable,
    <String>['run', 'scripts/libmpv/fetch_libmpv.dart', 'linux', arch],
    environment: <String, String>{
      ...Platform.environment,
      'FLY_NARWHAL_LIBMPV_CACHE': cache.path,
    },
    mode: ProcessStartMode.inheritStdio,
  );
  exitCode = await result.exitCode;
}
