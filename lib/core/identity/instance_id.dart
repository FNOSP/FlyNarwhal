import 'dart:io';
import 'dart:math';

import 'linux_distribution.dart';
import 'linux_machine_id.dart';
import 'mac_hardware.dart';

/// Format: `<device>[-<platform>][-<machine>]-<client>-<6 hex>` — e.g.
/// `mac-m4pro-fn-3f9a2b` on macOS, `windows-va6j500-fn-3f9a2b` on Windows and
/// `ubuntu-1a2b3c4d-fn-3f9a2b` on Linux. The device segment is the hardware
/// model on macOS, the distribution id on Linux and the OS name on Windows;
/// the platform segment is the normalized chip model on macOS and the
/// normalized device name on Windows (Linux has none). The machine segment is
/// the short `/etc/machine-id` on Linux and is omitted when unavailable. The
/// descriptive segments describe how the instance was born and never change;
/// the random tail is what makes it unique per install.
const String instanceIdClient = 'fn';

/// Client tag of the id the launch-report sends as `deviceId`; it is not an
/// instance id even though it shares the shape.
const String legacyReportClientTag = 'fly';
const int instanceIdRandomHexLength = 6;

/// Platform segments earlier builds wrote into an instance id, which a repair
/// may replace: the Dart SDK version (`3122`) and the CPU architecture names.
final RegExp _repairablePlatformSegment = RegExp(
  r'^(\d+|arm64|x64|arm|ia32|unknown)$',
);

/// Device segments earlier builds wrote first: the OS name. A repair may
/// replace them with the hardware model (macOS only today).
const Set<String> _legacyDeviceSegments = {
  'macos',
  'windows',
  'linux',
  'unknown',
};

String buildInstanceId({
  required String deviceSegment,
  String? platformSegment,
  String? machineSegment,
  required String randomHex,
  String client = instanceIdClient,
}) {
  final segments = <String>[normalizeInstanceIdSegment(deviceSegment)];
  final platform = platformSegment?.trim();
  if (platform != null && platform.isNotEmpty) {
    segments.add(normalizeInstanceIdSegment(platform));
  }
  final machine = machineSegment?.trim();
  if (machine != null && machine.isNotEmpty) {
    segments.add(normalizeInstanceIdSegment(machine));
  }
  segments.addAll([client, randomHex]);
  return segments.join('-');
}

String generateInstanceId({
  required String deviceSegment,
  String? platformSegment,
  String? machineSegment,
  Random? random,
  String client = instanceIdClient,
}) {
  return buildInstanceId(
    deviceSegment: deviceSegment,
    platformSegment: platformSegment,
    machineSegment: machineSegment,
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
  required String deviceSegment,
  String? platformSegment,
  String? machineSegment,
}) {
  final randomHex = legacyId
      .toLowerCase()
      .replaceFirst(RegExp(r'^(flutter|jvm)_'), '')
      .replaceAll(RegExp('[^a-f0-9]'), '');
  return buildInstanceId(
    deviceSegment: deviceSegment,
    platformSegment: platformSegment,
    machineSegment: machineSegment,
    randomHex: randomHex.isEmpty
        ? generateInstanceIdRandomHex()
        : randomHex.substring(
            0,
            randomHex.length.clamp(0, instanceIdRandomHexLength),
          ),
  );
}

/// Lowercase alphanumerics only, so segments never carry whatever
/// separators the OS/arch sources use.
String normalizeInstanceIdSegment(String value) {
  final normalized = value.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  return normalized.isEmpty ? 'unknown' : normalized;
}

/// Repairs the descriptive segments of an id written by earlier builds: the
/// Dart SDK version (`macos-3122-fn-...`), the CPU architecture on macOS
/// (`macos-arm64-fn-...`), the OS name in place of the hardware model
/// (`macos-m4pro-fn-...`) and a model that still carried its variant digits
/// (`mac16-m4pro-fn-...`) are rewritten to [deviceSegment] /
/// [platformSegment]. A Linux id loses its architecture segment and gains or
/// updates its machine segment from [machineSegment]; a random tail longer than
/// [instanceIdRandomHexLength] is truncated to its first characters.
///
/// Ids of three to five segments ending in `fn-<tail>` are rewritten; the
/// random tail is preserved and every other shape is returned unchanged, so
/// ids migrated from KMP or already in shape are never touched.
String repairInstanceIdSegments(
  String id, {
  required String deviceSegment,
  String? platformSegment,
  String? machineSegment,
}) {
  final parts = id.split('-');
  if (parts.length < 3 || parts.length > 5) return id;
  final clientIndex = parts.length - 2;
  if (parts[clientIndex] != instanceIdClient) return id;

  // Everything between the device segment and the client tag.
  final storedDevice = parts[0];
  final storedMiddle = parts.sublist(1, clientIndex);

  final device = normalizeInstanceIdSegment(deviceSegment);
  // A specific device segment (model, distro, ...) wins over whatever was
  // stored; when the current one could not be resolved, only legacy OS names
  // are replaced so a known value is never downgraded to `linux`/`macos`.
  final deviceIsSpecific = !_legacyDeviceSegments.contains(device);
  final repairableDevice = storedDevice != device &&
      (deviceIsSpecific || _legacyDeviceSegments.contains(storedDevice));

  String? storedMachine;
  if (storedMiddle.length == 2) {
    storedMachine = storedMiddle[1];
  } else if (storedMiddle.length == 1 &&
      !_repairablePlatformSegment.hasMatch(storedMiddle[0])) {
    storedMachine = storedMiddle[0];
  }

  final platform = platformSegment == null || platformSegment.trim().isEmpty
      ? null
      : normalizeInstanceIdSegment(platformSegment);
  // A stored machine segment is kept when the current one cannot be resolved;
  // machines only exist on systems without a platform segment (Linux).
  final machine = platform != null
      ? null
      : (machineSegment == null || machineSegment.trim().isEmpty
          ? storedMachine
          : normalizeInstanceIdSegment(machineSegment));

  final tail = parts.last;
  final rebuilt = <String>[repairableDevice ? device : storedDevice];
  if (platform != null) rebuilt.add(platform);
  if (machine != null) rebuilt.add(machine);
  rebuilt.add(instanceIdClient);
  rebuilt.add(tail.length > instanceIdRandomHexLength
      ? tail.substring(0, instanceIdRandomHexLength)
      : tail);
  final repaired = rebuilt.join('-');
  return repaired == id ? id : repaired;
}

/// Derives the device, platform and machine segments from the current process.
///
/// The device segment is the hardware model family on macOS (`Mac16,8` ->
/// `mac`), the distribution id on Linux (`ubuntu`, `arch`) and
/// [Platform.operatingSystem] on Windows. The platform segment is the
/// normalized chip model on macOS (`Apple M4 Pro` -> `m4pro`), the normalized
/// device name on Windows (`VA6J500` -> `va6j500`), and null on Linux, whose
/// id carries no architecture segment. The machine segment exists only on
/// Linux and carries the short `/etc/machine-id`; it is null when unavailable.
/// The architecture (still used by the launch-report id) comes from the
/// trailing `on "<os>_<arch>"` part of [Platform.version] (e.g.
/// `3.14.2 (stable) ... on "macos_arm64"`), whose first token is the Dart SDK
/// version.
({
  String os,
  String arch,
  String deviceSegment,
  String? platformSegment,
  String? machineSegment,
})
resolveInstanceIdEnvironment({
  String? os,
  String? version,
  String? chipBrand,
  String? localHostname,
  String? modelIdentifier,
  String? distribution,
  String? machineId,
}) {
  final operatingSystem = os ?? Platform.operatingSystem;
  final arch = resolveInstanceIdArch(version ?? Platform.version);
  final isMac = operatingSystem == 'macos';
  final isLinux = operatingSystem == 'linux';
  return (
    os: operatingSystem,
    arch: arch,
    deviceSegment: resolveInstanceIdDeviceSegment(
      os: operatingSystem,
      modelIdentifier: isMac
          ? (modelIdentifier ?? readMacModelIdentifier())
          : modelIdentifier,
      distribution: isLinux
          ? (distribution ?? readLinuxDistributionId())
          : distribution,
    ),
    platformSegment: resolveInstanceIdPlatformSegment(
      os: operatingSystem,
      arch: arch,
      chipBrand: isMac ? (chipBrand ?? readMacChipBrandString()) : chipBrand,
      hostName: localHostname ?? Platform.localHostname,
    ),
    machineSegment: isLinux
        ? shortMachineId(machineId ?? readLinuxMachineId())
        : null,
  );
}

/// Picks the first segment: the hardware model family on macOS, the
/// distribution id on Linux, the OS name elsewhere or when unavailable.
///
/// On macOS only the model family is kept: Apple's comma variant and the model
/// number are dropped (`MacBookPro18,3` -> `macbookpro`, `Mac16,8` -> `mac`).
String resolveInstanceIdDeviceSegment({
  required String os,
  String? modelIdentifier,
  String? distribution,
}) {
  if (os == 'linux') {
    final id = distribution?.trim();
    return id == null || id.isEmpty ? os : normalizeInstanceIdSegment(id);
  }
  if (os != 'macos') return os;
  final model = modelIdentifier?.trim();
  if (model == null || model.isEmpty) return os;
  final base = model
      .split(',')
      .first
      .trim()
      .replaceFirst(RegExp(r'\d+$'), '')
      .trim();
  if (base.isEmpty) return os;
  return normalizeInstanceIdSegment(base);
}

/// Picks the platform segment: the normalized chip model on macOS, the
/// normalized device name on Windows, and the CPU architecture on the other
/// systems or when the preferred value is unavailable. Linux returns null: its
/// id carries the distribution and machine segments instead of an architecture.
String? resolveInstanceIdPlatformSegment({
  required String os,
  required String arch,
  String? chipBrand,
  String? hostName,
}) {
  if (os == 'linux') return null;
  if (os == 'windows') {
    final name = hostName?.trim();
    if (name != null && name.isNotEmpty) {
      return normalizeInstanceIdSegment(name);
    }
  }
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
