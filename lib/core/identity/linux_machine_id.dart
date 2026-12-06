import 'dart:io';

/// Number of machine-id characters kept in the instance id.
const int instanceIdMachineIdLength = 8;

/// Reads the system machine id (`/etc/machine-id`, then the legacy
/// `/var/lib/dbus/machine-id`).
///
/// Returns null when neither file exists or is readable, which is the case on
/// distributions without systemd/dbus.
String? readLinuxMachineId() {
  for (final path in const [
    '/etc/machine-id',
    '/var/lib/dbus/machine-id',
  ]) {
    try {
      final value = File(path).readAsStringSync().trim();
      if (value.isNotEmpty) return value;
    } catch (_) {
      // Missing or unreadable file: try the next path.
    }
  }
  return null;
}

/// Shortens a machine id to [instanceIdMachineIdLength] lowercase
/// alphanumerics. Returns null when nothing usable is left.
String? shortMachineId(String? machineId) {
  if (machineId == null) return null;
  final normalized = machineId.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  if (normalized.isEmpty) return null;
  return normalized.length <= instanceIdMachineIdLength
      ? normalized
      : normalized.substring(0, instanceIdMachineIdLength);
}
