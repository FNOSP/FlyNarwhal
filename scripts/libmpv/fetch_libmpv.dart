import 'dart:convert';
import 'dart:io';

import 'libmpv_common.dart';

/// Fetches the pinned, SHA256-verified libmpv artifacts declared in libmpv.lock.json.
///
/// Usage:
///   dart run scripts/libmpv/fetch_libmpv.dart macos
///   dart run scripts/libmpv/fetch_libmpv.dart windows <x64|arm64>
///   dart run scripts/libmpv/fetch_libmpv.dart linux <x64|arm64>
///
/// Zero third-party Dart dependencies so it runs with the Dart SDK alone.
Future<void> main(List<String> arguments) async {
  if (arguments.isEmpty) {
    failLibmpv('Usage: fetch_libmpv.dart <macos|windows|linux> [arch]');
  }
  final lock = loadLibmpvLock();
  switch (arguments[0]) {
    case 'macos':
      await fetchMacos(lock);
      break;
    case 'windows':
      if (arguments.length < 2) {
        failLibmpv('Usage: fetch_libmpv.dart windows <x64|arm64>');
      }
      await fetchWindows(lock, arguments[1]);
      break;
    case 'linux':
      if (arguments.length < 2) {
        failLibmpv('Usage: fetch_libmpv.dart linux <x64|arm64>');
      }
      await fetchLinux(lock, arguments[1]);
      break;
    default:
      failLibmpv('Unsupported platform "${arguments[0]}"');
  }
}

Future<void> fetchMacos(Map<String, dynamic> lock) async {
  if (!Platform.isMacOS) {
    failLibmpv('macos libmpv fetch is only supported on macOS');
  }
  final cfg = lock['macos'] as Map<String, dynamic>;
  final release = lock['release'] as Map<String, dynamic>;
  final repo = release['repo'] as String;
  final tag = release['tag'] as String;
  final asset = cfg['asset'] as String;
  final archiveSha = (cfg['archiveSha256'] as String).toLowerCase();
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(archiveSha)) {
    failLibmpv(
      'libmpv.lock.json macos.archiveSha256 is not a valid pinned SHA256',
    );
  }

  final macosDir = Directory('${repoRootPath()}/${cfg['destinationSubdir']}')
      .absolute;
  final frameworksDir = Directory('${macosDir.path}/Frameworks');
  final stampFile = File('${frameworksDir.path}/.pinned-libmpv-sha256');
  final manifestInFw = File('${frameworksDir.path}/manifest.json');
  final mpvXcf = Directory('${frameworksDir.path}/Mpv.xcframework');

  if (stampFile.existsSync() &&
      stampFile.readAsStringSync().trim() == archiveSha &&
      mpvXcf.existsSync() &&
      manifestInFw.existsSync()) {
    ensureSymlinks(macosDir.path);
    infoLibmpv('macOS libmpv already matches pinned archive ($tag, sha256 ok)');
    return;
  }

  final cacheDir = Directory('${macosDir.path}/.cache/pinned-libmpv');
  cacheDir.createSync(recursive: true);
  final archivePath = '${cacheDir.path}/$asset';
  final archiveFile = File(archivePath);

  var validCached = false;
  if (archiveFile.existsSync()) {
    validCached = sha256Of(archivePath).toLowerCase() == archiveSha;
    if (!validCached) {
      infoLibmpv('Cached archive hash mismatch; removing $archivePath');
      archiveFile.deleteSync();
    }
  }

  if (!validCached) {
    final preseedDir = Platform.environment['FLY_NARWHAL_LIBMPV_CACHE'];
    if (preseedDir != null) {
      final preseedFile = File('$preseedDir/$asset');
      if (preseedFile.existsSync() &&
          sha256Of(preseedFile.path).toLowerCase() == archiveSha) {
        preseedFile.copySync(archivePath);
        validCached = true;
        infoLibmpv('Seeded macOS archive from cache dir $preseedDir');
      }
    }
  }

  if (!validCached) {
    downloadFile(
      'https://github.com/$repo/releases/download/$tag/$asset',
      archivePath,
    );
  }
  final actualSha = sha256Of(archivePath).toLowerCase();
  if (actualSha != archiveSha) {
    archiveFile.deleteSync();
    failLibmpv(
      'macOS archive SHA256 mismatch: expected $archiveSha, got $actualSha',
    );
  }

  // Extract to a clean staging directory.
  final extractDir = Directory('${macosDir.path}/.cache/extract-${pid}');
  if (extractDir.existsSync()) extractDir.deleteSync(recursive: true);
  extractDir.createSync(recursive: true);
  final untar = Process.runSync('tar', [
    '-xzf',
    archivePath,
    '-C',
    extractDir.path,
  ]);
  if (untar.exitCode != 0) {
    failLibmpv('Failed to extract $archivePath: ${untar.stderr}');
  }

  // Locate bundle root containing Mpv.xcframework and manifest.json.
  Directory? bundleRoot;
  if (Directory('${extractDir.path}/Mpv.xcframework').existsSync()) {
    bundleRoot = extractDir;
  } else {
    for (final entry in extractDir.listSync()) {
      if (entry is Directory &&
          !entry.basename.startsWith('.') &&
          Directory('${entry.path}/Mpv.xcframework').existsSync()) {
        bundleRoot = entry;
        break;
      }
    }
  }
  if (bundleRoot == null) {
    failLibmpv(
      'Extracted archive does not contain Mpv.xcframework at top level',
    );
  }

  final manifestFile = File('${bundleRoot.path}/manifest.json');
  if (!manifestFile.existsSync()) {
    failLibmpv('manifest.json missing in extracted archive');
  }
  final manifest =
      json.decode(manifestFile.readAsStringSync()) as Map<String, dynamic>;

  final archs =
      (manifest['architectures'] as List).map((e) => e.toString()).toList()
        ..sort();
  final expectedArchs =
      (cfg['architectures'] as List).map((e) => e.toString()).toList()..sort();
  if (archs.join(',') != expectedArchs.join(',')) {
    failLibmpv('Bundle architectures $archs != expected $expectedArchs');
  }
  final apiVersion = (manifest['clientApiVersion'] ?? '').toString();
  if (compareVersionStrings(apiVersion, cfg['minClientApiVersion'] as String) <
      0) {
    failLibmpv(
      'Bundle clientApiVersion $apiVersion < required ${cfg['minClientApiVersion']}',
    );
  }
  final bundleMinOs = (manifest['minOS'] ?? '').toString();
  if (bundleMinOs.isEmpty ||
      compareVersionStrings(bundleMinOs, cfg['minOS'] as String) > 0) {
    failLibmpv(
      'Bundle minOS $bundleMinOs exceeds required ${cfg['minOS']} '
      '(bundle would not run on macOS ${cfg['minOS']})',
    );
  }
  final features = (manifest['features'] as Map?) ?? const {};
  if (features['gpuNext'] != true || features['openglRenderAPI'] != true) {
    failLibmpv('Bundle features missing gpuNext / openglRenderAPI: $features');
  }

  // Verify every binary checksum recorded by the producer manifest.
  final shaMap = manifest['sha256'] as Map<String, dynamic>;
  for (final entry in shaMap.entries) {
    final f = File('${bundleRoot.path}/${entry.key}');
    if (!f.existsSync()) {
      failLibmpv('Manifest listed binary missing: ${entry.key}');
    }
    if (sha256Of(f.path).toLowerCase() !=
        (entry.value as String).toLowerCase()) {
      failLibmpv('Manifest sha256 mismatch for ${entry.key}');
    }
  }
  infoLibmpv('Verified ${shaMap.length} binaries against manifest.json');

  // Atomically replace Frameworks/ with the verified xcframeworks.
  final staging = Directory('${macosDir.path}/Frameworks.staging-${pid}');
  if (staging.existsSync()) staging.deleteSync(recursive: true);
  staging.createSync();
  for (final entry in Directory(bundleRoot.path).listSync()) {
    if (entry is Directory && entry.basename.endsWith('.xcframework')) {
      final cp = Process.runSync('cp', ['-R', entry.path, '${staging.path}/']);
      if (cp.exitCode != 0)
        failLibmpv('cp failed for ${entry.path}: ${cp.stderr}');
    }
  }
  manifestFile.copySync('${staging.path}/manifest.json');

  if (frameworksDir.existsSync()) frameworksDir.deleteSync(recursive: true);
  staging.renameSync(frameworksDir.path);

  ensureSymlinks(macosDir.path);
  stampFile.writeAsStringSync('$archiveSha\n');
  extractDir.deleteSync(recursive: true);
  infoLibmpv('Staged pinned macOS libmpv ($tag) into ${frameworksDir.path}');
}

void ensureSymlinks(String macosDir) {
  final xcfDir = Directory('$macosDir/Frameworks/Mpv.xcframework');
  if (!xcfDir.existsSync()) {
    failLibmpv('Mpv.xcframework missing under $macosDir/Frameworks');
  }
  final symlinkRoot = Directory('$macosDir/Frameworks/.symlinks');
  if (symlinkRoot.existsSync()) symlinkRoot.deleteSync(recursive: true);
  final mpvLinks = '${symlinkRoot.path}/mpv';
  Directory(mpvLinks).createSync(recursive: true);
  // Strip CR in case the checkout came from a Windows working tree.
  final scriptFile = File('$macosDir/create_framework_symlinks.sh');
  final cleanScript = scriptFile.readAsStringSync().replaceAll('\r\n', '\n');
  final tmpScript = File('${symlinkRoot.path}/create_framework_symlinks.sh');
  tmpScript.writeAsStringSync(cleanScript);
  final res = Process.runSync('sh', [
    tmpScript.path,
    'Frameworks/Mpv.xcframework',
    'Frameworks/.symlinks/mpv',
  ], workingDirectory: macosDir);
  if (res.exitCode != 0) {
    failLibmpv('create_framework_symlinks.sh failed: ${res.stderr}');
  }
  final linkDir = Link('$mpvLinks/macos');
  if (!linkDir.existsSync()) {
    failLibmpv('Expected symlink $mpvLinks/macos was not created');
  }
}

Future<void> fetchWindows(Map<String, dynamic> lock, String arch) async {
  final winCfg = lock['windows'] as Map<String, dynamic>;
  final targets = winCfg['targets'] as Map<String, dynamic>;
  final target = targets[arch] as Map<String, dynamic>?;
  if (target == null) failLibmpv('Unknown Windows arch $arch');

  final release = lock['release'] as Map<String, dynamic>;
  final repo = release['repo'] as String;
  final tag = release['tag'] as String;
  final asset = target['asset'] as String;
  final expectedSha = (target['archiveSha256'] as String).toLowerCase();

  final envCache = Platform.environment['FLY_NARWHAL_LIBMPV_CACHE'];
  final baseCache =
      envCache ??
      (Platform.isWindows
          ? '${Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path}/fly-narwhal-libmpv-cache'
          : '${Platform.environment['HOME']}/.cache/fly-narwhal-libmpv');
  final cacheDir = Directory(baseCache)..createSync(recursive: true);
  final archivePath = '${cacheDir.path}/$asset';

  if (File(archivePath).existsSync() &&
      sha256Of(archivePath).toLowerCase() == expectedSha) {
    infoLibmpv(
      'Windows $arch libmpv archive already cached & verified: $archivePath',
    );
    return;
  }
  downloadFile(
    'https://github.com/$repo/releases/download/$tag/$asset',
    archivePath,
  );
  final actualSha = sha256Of(archivePath).toLowerCase();
  if (actualSha != expectedSha) {
    File(archivePath).deleteSync();
    failLibmpv(
      'Windows archive SHA256 mismatch for $asset: expected $expectedSha, got $actualSha',
    );
  }
  infoLibmpv(
    'Windows $arch libmpv archive verified into $archivePath (CMake FLY_NARWHAL_LIBMPV_CACHE ready)',
  );
}

Future<void> fetchLinux(Map<String, dynamic> lock, String arch) async {
  if (!Platform.isLinux)
    failLibmpv('linux libmpv fetch is only supported on Linux');
  final cfg = lock['linux'] as Map<String, dynamic>;
  final target =
      (cfg['targets'] as Map<String, dynamic>)[arch] as Map<String, dynamic>?;
  if (target == null) failLibmpv('Unknown Linux arch $arch');
  final release = lock['release'] as Map<String, dynamic>;
  final repo = release['repo'] as String;
  final tag = release['tag'] as String;
  final asset = target['asset'] as String;
  final expectedSha = (target['archiveSha256'] as String).toLowerCase();

  final envCache = Platform.environment['FLY_NARWHAL_LIBMPV_CACHE'];
  final baseCache =
      envCache ?? '${Platform.environment['HOME']}/.cache/fly-narwhal-libmpv';
  final cacheDir = Directory(baseCache)..createSync(recursive: true);
  final archivePath = '${cacheDir.path}/$asset';
  String? actualSha;
  if (File(archivePath).existsSync())
    actualSha = sha256Of(archivePath).toLowerCase();
  if (actualSha != expectedSha) {
    downloadFile(
      'https://github.com/$repo/releases/download/$tag/$asset',
      archivePath,
    );
    actualSha = sha256Of(archivePath).toLowerCase();
    if (actualSha != expectedSha) {
      File(archivePath).deleteSync();
      failLibmpv(
        'Linux archive SHA256 mismatch for $asset: expected $expectedSha, got $actualSha',
      );
    }
  }
  final root = Directory(
    '${cacheDir.path}/linux-$arch-${expectedSha.substring(0, 16)}',
  );
  var rootDir = root;
  var manifest = File('${rootDir.path}/manifest.json');
  if (!manifest.existsSync() ||
      !File('${rootDir.path}/lib/libmpv.so.2').existsSync()) {
    if (root.existsSync()) root.deleteSync(recursive: true);
    root.createSync(recursive: true);
    final untar = Process.runSync('tar', [
      '-xzf',
      archivePath,
      '-C',
      root.path,
    ]);
    if (untar.exitCode != 0)
      failLibmpv('Failed to extract $archivePath: ${untar.stderr}');
    if (!manifest.existsSync()) {
      for (final entity in root.listSync()) {
        if (entity is Directory &&
            File('${entity.path}/lib/libmpv.so.2').existsSync() &&
            File('${entity.path}/manifest.json').existsSync()) {
          rootDir = Directory(entity.path);
          manifest = File('${rootDir.path}/manifest.json');
          break;
        }
      }
    }
    if (!manifest.existsSync()) failLibmpv('manifest.json missing in $asset');
  }
  final m = json.decode(manifest.readAsStringSync()) as Map<String, dynamic>;
  if (m['platform'] != 'linux' ||
      m['arch'] != arch ||
      m['mpvVersion'] != target['mpvVersion'] ||
      m['mpvCommit'] != lock['mpvCommit'] ||
      jsonEncode(m['patches']) != jsonEncode(lock['patches'])) {
    failLibmpv('Linux manifest identity mismatch for $asset');
  }
  final shas = m['sha256'] as Map<String, dynamic>;
  for (final entry in shas.entries) {
    final f = File('${rootDir.path}/lib/${entry.key}');
    if (!f.existsSync() ||
        sha256Of(f.path).toLowerCase() !=
            (entry.value as String).toLowerCase()) {
      failLibmpv('Linux manifest sha256 mismatch for ${entry.key}');
    }
  }
  File('${rootDir.path}/.verified').writeAsStringSync('$expectedSha\n');
  File('${cacheDir.path}/current-linux-$arch')
      .writeAsStringSync('${rootDir.path}\n');
  infoLibmpv('Linux $arch libmpv SDK verified at ${root.path}');
}

Future<void> fetchLinuxForCmake(
  Map<String, dynamic> lock,
  String cmakeDir,
  String arch,
) async {
  await fetchLinux(lock, arch);
  final target = lock['linux']['targets'][arch] as Map<String, dynamic>;
  final envCache = Platform.environment['FLY_NARWHAL_LIBMPV_CACHE'];
  final cachePath =
      envCache ?? '${Platform.environment['HOME']}/.cache/fly-narwhal-libmpv';
  final expected = (target['archiveSha256'] as String).toLowerCase();
  final pointer = File('$cachePath/current-linux-$arch');
  if (!pointer.existsSync()) {
    failLibmpv('No verified Linux SDK cache for $arch');
  }
  final source = Directory(pointer.readAsStringSync().trim());
  final verified = File('${source.path}/.verified');
  if (!verified.existsSync() ||
      verified.readAsStringSync().trim() != expected) {
    failLibmpv('No verified Linux SDK cache for $arch');
  }
  final tmp = Directory('$cmakeDir.tmp-$pid');
  if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  Process.runSync('cp', ['-R', source.path, tmp.path]);
  final dest = Directory(cmakeDir);
  if (dest.existsSync()) dest.deleteSync(recursive: true);
  tmp.renameSync(cmakeDir);
}

extension on Directory {
  String get basename =>
      path.split(Platform.pathSeparator).where((s) => s.isNotEmpty).last;
}
