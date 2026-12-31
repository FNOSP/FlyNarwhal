import 'dart:convert';
import 'dart:io';

/// Repository root derived from scripts/libmpv/libmpv_common.dart.
String repoRootPath() {
  return File.fromUri(Platform.script).absolute.parent.parent.parent.path;
}

String lockFilePath() {
  return '${repoRootPath()}/scripts/libmpv/libmpv.lock.json';
}

Map<String, dynamic> loadLibmpvLock() {
  final text = File(lockFilePath()).readAsStringSync();
  return json.decode(text) as Map<String, dynamic>;
}

String sha256Of(String path) {
  if (Platform.isWindows) {
    final escaped = path.replaceAll("'", "''");
    final result = Process.runSync('powershell', [
      '-NoProfile',
      '-Command',
      "(Get-FileHash -Algorithm SHA256 -LiteralPath '$escaped').Hash.ToLowerInvariant()",
    ]);
    if (result.exitCode != 0) {
      throw StateError('Failed to hash $path: ${result.stderr}');
    }
    return (result.stdout as String).trim();
  }
  final result = Process.runSync('shasum', ['-a', '256', path]);
  if (result.exitCode != 0) {
    throw StateError('Failed to hash $path: ${result.stderr}');
  }
  return (result.stdout as String).trim().split(RegExp(r'\s+')).first;
}

/// Parses "2.7" -> 2 * 65536 + 7 style comparison tuple; returns >=0 if a >= b.
int compareVersionStrings(String a, String b) {
  final pa = a.split('.').map(int.parse).toList();
  final pb = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 2; i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va - vb;
  }
  return 0;
}

Never failLibmpv(String message) {
  stderr.writeln('[libmpv] ERROR: $message');
  exit(1);
}

void infoLibmpv(String message) {
  stdout.writeln('[libmpv] $message');
}

void downloadFile(String url, String destPath) {
  final tmpPath = '$destPath.part';
  final urls = <String>[
    url,
    'https://ghfast.top/$url',
    'https://gh-proxy.com/$url',
  ];
  Object? lastError;
  for (final candidate in urls) {
    final tmpFile = File(tmpPath);
    if (tmpFile.existsSync()) tmpFile.deleteSync();
    infoLibmpv('Downloading $candidate');
    final result = Process.runSync('curl', [
      '--http1.1',
      '-fL',
      '-sS',
      '--connect-timeout',
      '20',
      '--max-time',
      '300',
      '--speed-limit',
      '10240',
      '--speed-time',
      '20',
      '-o',
      tmpPath,
      candidate,
    ]);
    if (result.exitCode == 0 &&
        tmpFile.existsSync() &&
        tmpFile.lengthSync() > 0) {
      tmpFile.renameSync(destPath);
      return;
    }
    lastError = result.stderr.toString().trim();
    infoLibmpv('Mirror/source failed (exit ${result.exitCode}): $lastError');
  }
  failLibmpv('All download sources failed for $url: $lastError');
}
