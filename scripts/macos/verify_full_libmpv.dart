// Verify that a built macOS Flutter app embeds the pinned universal libmpv
// gpu-next bundle (arm64 + x86_64, API >= 2.7, minOS from lock, PGS decoder).
//
// Usage:
//   dart run scripts/macos/verify_full_libmpv.dart <path-to-app.app> [--allow-single-arch]
//
// Exits non-zero on any failure so the release script can rely on it as a
// build-time gate. `--allow-single-arch` is for local debug builds only.

import 'dart:convert';
import 'dart:io';

import '../libmpv/libmpv_common.dart';

Future<int> main(List<String> arguments) async {
  final positional = arguments.where((a) => !a.startsWith('--')).toList();
  final allowSingleArch = arguments.contains('--allow-single-arch');
  if (positional.length != 1) {
    stderr.writeln(
      'Usage: dart run scripts/macos/verify_full_libmpv.dart <path-to-app.app> [--allow-single-arch]',
    );
    return 64;
  }
  final app = Directory(positional.first);
  if (!app.existsSync()) {
    stderr.writeln('App bundle not found: ${app.path}');
    return 1;
  }

  final lockFile = File('scripts/libmpv/libmpv.lock.json');
  if (!lockFile.existsSync()) {
    stderr.writeln('Missing ${lockFile.path} (run from repository root).');
    return 1;
  }
  final lock = json.decode(lockFile.readAsStringSync()) as Map<String, dynamic>;
  final macLock = lock['macos'] as Map<String, dynamic>;
  final expectedMinOs = macLock['minOS'] as String;
  final minApi = macLock['minClientApiVersion'] as String;

  var failed = false;
  void fail(String message) {
    stderr.writeln('[FAIL] $message');
    failed = true;
  }

  final mpv = File(
    '${app.path}/Contents/Frameworks/Mpv.framework/Versions/A/Mpv',
  );
  final avcodec = File(
    '${app.path}/Contents/Frameworks/Avcodec.framework/Versions/A/Avcodec',
  );

  if (!mpv.existsSync()) {
    fail('Mpv.framework missing (looked at ${mpv.path}).');
  } else {
    final archs = await _architectures(mpv.path);
    stdout.writeln('Mpv architectures: $archs');
    final isUniversal = archs.contains('arm64') && archs.contains('x86_64');
    if (!isUniversal && !allowSingleArch) {
      fail('Mpv must be universal (arm64 + x86_64). Got: $archs');
    }

    final minOs = await _minimumMacosVersion(mpv.path);
    stdout.writeln('Mpv minOS: $minOs (expected $expectedMinOs)');
    if (minOs == null || compareVersionStrings(minOs, expectedMinOs) > 0) {
      fail('Mpv minimum macOS version is $minOs, expected $expectedMinOs');
    }
  }

  if (!avcodec.existsSync()) {
    fail('Avcodec.framework missing (looked at ${avcodec.path}).');
  } else {
    final hasPgssubSymbol = await _stringPresent(avcodec.path, 'pgssub');
    final hasDecoderDescription = await _stringPresent(
      avcodec.path,
      'PGS subtitle decoder',
    );
    stdout.writeln(
      'Avcodec PGS markers: pgssub=$hasPgssubSymbol, description=$hasDecoderDescription',
    );
    if (!hasPgssubSymbol || !hasDecoderDescription) {
      fail('Avcodec is missing PGS subtitle decoder markers.');
    }
    final config = await _ffmpegConfiguration(avcodec.path);
    stdout.writeln('FFmpeg build configuration (truncated to 300 chars):');
    stdout.writeln(config.length > 300 ? config.substring(0, 300) : config);
    if (!config.contains('--enable-libxml2') &&
        !config.contains('--enable-libdav1d')) {
      fail('FFmpeg configure flags not found; unexpected FFmpeg binary.');
    }
  }

  if (!failed) {
    final apiOk = await _probeRuntimeClientApi(mpv.path, minApi);
    if (!apiOk) failed = true;
  }

  if (failed) {
    stderr.writeln('macOS full libmpv verification FAILED for ${app.path}');
    return 1;
  }
  stdout.writeln('macOS full libmpv verification OK for ${app.path}');
  return 0;
}

Future<List<String>> _architectures(String binaryPath) async {
  final result = await Process.run('lipo', ['-archs', binaryPath]);
  if (result.exitCode != 0) return const <String>[];
  return (result.stdout as String)
      .trim()
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .toList();
}

Future<String?> _minimumMacosVersion(String binaryPath) async {
  final res = await Process.run('otool', ['-l', binaryPath]);
  if (res.exitCode != 0) return null;
  final lines = (res.stdout as String).split('\n');
  for (var i = 0; i < lines.length; i++) {
    final t = lines[i].trim();
    if (t == 'cmd LC_BUILD_VERSION' || t == 'cmd LC_VERSION_MIN_MACOSX') {
      for (var j = i + 1; j < lines.length && j < i + 8; j++) {
        final s = lines[j].trim();
        if (s.startsWith('minos ')) return s.substring(6).trim();
        if (s.startsWith('version ')) return s.substring(8).trim();
      }
    }
  }
  return null;
}

Future<bool> _stringPresent(String binaryPath, String needle) async {
  final result = await Process.run('grep', ['-c', needle, binaryPath]);
  if (result.exitCode == 0) {
    return (int.tryParse((result.stdout as String).trim()) ?? 0) > 0;
  }
  final strings = await Process.run('strings', [binaryPath]);
  if (strings.exitCode != 0) return false;
  return (strings.stdout as String).contains(needle);
}

Future<String> _ffmpegConfiguration(String avcodecPath) async {
  final result = await Process.run('strings', [avcodecPath]);
  if (result.exitCode != 0) return '<strings failed: ${result.stderr}>';
  for (final line in (result.stdout as String).split('\n')) {
    if (line.contains('--enable-libxml2') ||
        line.contains('--enable-libdav1d')) {
      return line;
    }
  }
  return '<FFmpeg configuration not found>';
}

Future<bool> _probeRuntimeClientApi(String mpvBinary, String minApi) async {
  // Compile a tiny C program against the embedded framework's own headers and
  // run it with DYLD_FRAMEWORK_PATH pointing at Contents/Frameworks so dyld
  // resolves Mpv.framework and all sibling frameworks from the bundle.
  final frameworksDir = Directory(mpvBinary).parent.parent.parent.parent.path;
  final tmp = await Directory.systemTemp.createTemp('fly_narwhal_mpv_probe');
  try {
    final src = File('${tmp.path}/probe.c');
    await src.writeAsString('''
#include <stdio.h>
extern unsigned long mpv_client_api_version(void);
int main(void) {
  unsigned long v = mpv_client_api_version();
  printf("%lu.%lu\\n", v >> 16, v & 0xFFFF);
  return 0;
}
''');
    final exe = '${tmp.path}/probe';
    final compile = await Process.run('clang', [
      '-mmacosx-version-min=14.0',
      src.path,
      '-F$frameworksDir',
      '-framework',
      'Mpv',
      '-Wl,-rpath,$frameworksDir',
      '-o',
      exe,
    ]);
    if (compile.exitCode != 0) {
      stderr.writeln('Failed to compile libmpv probe: ${compile.stderr}');
      return false;
    }
    final run = await Process.run(
      exe,
      const <String>[],
      environment: {
        'DYLD_FRAMEWORK_PATH': frameworksDir,
        'DYLD_LIBRARY_PATH': frameworksDir,
      },
    );
    if (run.exitCode != 0) {
      stderr.writeln('libmpv probe failed to run: ${run.stderr}');
      return false;
    }
    final version = (run.stdout as String).trim();
    stdout.writeln('Runtime mpv_client_api_version: $version (min $minApi)');
    if (_cmpVersion(version, minApi) < 0) {
      stderr.writeln('Runtime libmpv client API $version < required $minApi');
      return false;
    }
    return true;
  } finally {
    if (tmp.existsSync()) await tmp.delete(recursive: true);
  }
}

int _cmpVersion(String a, String b) {
  final pa = a.split('.').map((s) => int.tryParse(s) ?? 0).toList();
  final pb = b.split('.').map((s) => int.tryParse(s) ?? 0).toList();
  final n = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < n; i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va < vb ? -1 : 1;
  }
  return 0;
}
