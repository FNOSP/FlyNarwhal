import 'dart:io';

import '../libmpv/libmpv_common.dart';

/// Verifies that a built Windows bundle contains the exact pinned libmpv-2.dll
/// declared in scripts/libmpv/libmpv.lock.json (not the stripped media_kit DLL
/// and not a floating release).
///
/// Usage:
///   dart run scripts/windows/verify_libmpv_bundle.dart <bundle-dir> <x64|arm64>
Future<void> main(List<String> arguments) async {
  if (arguments.length != 2) {
    failLibmpv('Usage: verify_libmpv_bundle.dart <bundle-dir> <x64|arm64>');
  }
  final bundleDir = arguments[0];
  final arch = arguments[1];
  final lock = loadLibmpvLock();
  final targets = lock['windows']['targets'] as Map<String, dynamic>;
  final target = targets[arch] as Map<String, dynamic>?;
  if (target == null) failLibmpv('Unknown Windows arch $arch');

  final dll = File('$bundleDir${Platform.pathSeparator}libmpv-2.dll');
  if (!dll.existsSync()) {
    failLibmpv('libmpv-2.dll missing in bundle: ${dll.path}');
  }
  final actual = sha256Of(dll.path).toLowerCase();
  final expected = (target['dllSha256'] as String).toLowerCase();
  if (actual != expected) {
    failLibmpv(
      'libmpv-2.dll SHA256 mismatch ($arch): expected $expected, got $actual',
    );
  }
  infoLibmpv('Windows $arch libmpv-2.dll SHA256 verified OK ($actual)');
}
