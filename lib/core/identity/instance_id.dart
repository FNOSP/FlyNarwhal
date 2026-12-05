import 'dart:io';
import 'dart:math';

import 'mac_chip_model.dart';

/// Format: `<os>-<platform>-<client>-<16 hex>` — e.g.
/// `macos-m4pro-fn-3f9a2b7c14d8e6a0` on macOS and
/// `windows-x64-fn-3f9a2b7c14d8e6a0` elsewhere. The platform segment is the
/// normalized chip model on macOS (never the CPU architecture) and the CPU
/// architecture on the other systems. The first three segments describe how
/// the instance was born and never change; the random tail is what makes it
/// unique per install.
const String instanceIdClient = 'fn';

/// Client tag of the id the launch-report sends as `deviceId`; it is not an
/// instance id even though it shares the shape.
const String legacyReportClientTag = 'fly';
const int instanceIdRandomHexLength = 16;

/// Platform segments earlier builds wrote into an instance id, which a repair
/// may replace: the Dart SDK version (`3122`) and the CPU architecture names.
final RegExp _repairablePlatformSegment = RegExp(
  r'^(\d+|arm64|x64|arm|ia32|unknown)$',
);

String buildInstanceId({
  required String os,
  required String platformSegment,
  required String randomHex,
  String client = instanceIdClient,
}) {
  return '${normalizeInstanceIdSegment(os)}-'
      '${normalizeInstanceIdSegment(platformSegment)}-'
      '$client-$randomHex';
}

String generateInstanceId({
  required String os,
  required String platformSegment,
  Random? random,
  String client = instanceIdClient,
}) {
  return buildInstanceId(
    os: os,
    platformSegment: platformSegment,
    randomHex: generateInstanceIdRandomHex(random),
    client: client,
  );
}

String generateInstanceIdRandomHex([Random? random]) {
  final source = random ?? Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < instanceIdRandomHexLength; i++) {
    buffer.write(source.nextInt(16).toRadixString(16));
  }
  return buffer.toString();
}

/// Rebuilds an id from any earlier format into `<os>-<platform>-fn-<random>`.
/// The old tag (`flutter_`/`jvm_`) is dropped; a UUID keeps its random part.
String toInstanceIdFormat(
  String legacyId, {
  required String os,
  required String platformSegment,
}) {
  final randomHex = legacyId
      .toLowerCase()
      .replaceFirst(RegExp(r'^(flutter|jvm)_'), '')
      .replaceAll(RegExp('[^a-f0-9]'), '');
  return buildInstanceId(
    os: os,
    platformSegment: platformSegment,
    randomHex: randomHex.isEmpty
        ? generateInstanceIdRandomHex()
        : randomHex.substring(0, randomHex.length.clamp(0, 32)),
  );
}

/// Lowercase alphanumerics only, so segments never carry whatever
/// separators the OS/arch sources use.
String normalizeInstanceIdSegment(String value) {
  final normalized = value.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  return normalized.isEmpty ? 'unknown' : normalized;
}

/// Repairs the platform segment of an id written by earlier builds: the Dart
/// SDK version (`macos-3122-fn-...`) and the CPU architecture on macOS
/// (`macos-arm64-fn-...`) are both replaced with [platformSegment].
///
/// Only a four-segment `fn` id whose platform segment is a known legacy value
/// is rewritten; the random tail is preserved and every other shape is
/// returned unchanged, so ids migrated from KMP or already on the chip model
/// are never touched.
String repairInstanceIdSegment(String id, {required String platformSegment}) {
  final parts = id.split('-');
  if (parts.length != 4 || parts[2] != instanceIdClient) return id;
  if (!_repairablePlatformSegment.hasMatch(parts[1])) return id;
  final expected = normalizeInstanceIdSegment(platformSegment);
  if (parts[1] == expected) return id;
  parts[1] = expected;
  return parts.join('-');
}

/// Derives the os and platform segments from the current process.
///
/// [Platform.operatingSystem] already uses the names we want (`windows`,
/// `macos`, `linux`). On macOS the platform segment is the normalized chip
/// model (`Apple M4 Pro` -> `m4pro`), falling back to the architecture when
/// the chip cannot be read; everywhere else it is the CPU architecture, taken
/// from the trailing `on "<os>_<arch>"` part of [Platform.version] (e.g.
/// `3.14.2 (stable) ... on "macos_arm64"`). Its first token is the Dart SDK
/// version, not the architecture.
({String os, String arch, String platformSegment})
resolveInstanceIdEnvironment({String? os, String? version, String? chipBrand}) {
  final operatingSystem = os ?? Platform.operatingSystem;
  final arch = resolveInstanceIdArch(version ?? Platform.version);
  return (
    os: operatingSystem,
    arch: arch,
    platformSegment: resolveInstanceIdPlatformSegment(
      os: operatingSystem,
      arch: arch,
      chipBrand: chipBrand ?? readMacChipBrandString(),
    ),
  );
}

/// Picks the platform segment: the normalized chip model on macOS, the CPU
/// architecture elsewhere or when the chip cannot be read.
String resolveInstanceIdPlatformSegment({
  required String os,
  required String arch,
  String? chipBrand,
}) {
  if (os != 'macos' || chipBrand == null) return arch;
  final chip = normalizeChipModelSegment(chipBrand);
  return chip == null || chip.isEmpty ? arch : chip;
}

/// Extracts the architecture from a [Platform.version] string:
/// `on "macos_arm64"` -> `arm64`. Returns `unknown` when the string does not
/// carry the expected shape, so the id stays well-formed.
String resolveInstanceIdArch(String version) {
  final platformArch = RegExp(r'on\s+"([a-z0-9_]+)"')
      .firstMatch(version.toLowerCase())
      ?.group(1);
  if (platformArch == null) return 'unknown';
  final separator = platformArch.indexOf('_');
  return separator == -1 ? platformArch : platformArch.substring(separator + 1);
}
