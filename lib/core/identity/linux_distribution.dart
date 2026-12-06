import 'dart:io';

/// Reads the Linux distribution id from os-release (`ID=ubuntu`, `ID=arch`,
/// ...), falling back to the first `ID_LIKE` value and then `NAME`.
///
/// Returns null when neither file can be read or none of the keys is present.
String? readLinuxDistributionId() {
  for (final path in const ['/etc/os-release', '/usr/lib/os-release']) {
    try {
      final id = parseOsReleaseId(File(path).readAsStringSync());
      if (id != null) return id;
    } catch (_) {
      // Missing or unreadable file: try the next path.
    }
  }
  return null;
}

/// Picks the distribution id out of os-release content: `ID`, then the first
/// `ID_LIKE` value, then `NAME`. Returns null when none is present.
String? parseOsReleaseId(String content) {
  final values = _parseOsRelease(content);
  final id = values['ID'] ??
      values['ID_LIKE']?.trim().split(RegExp(r'\s+')).first ??
      values['NAME'];
  if (id == null || id.trim().isEmpty) return null;
  return id.trim();
}

/// Parses the `KEY=value` lines of os-release, dropping quotes and comments.
Map<String, String> _parseOsRelease(String content) {
  final values = <String, String>{};
  for (final line in content.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    final separator = trimmed.indexOf('=');
    if (separator <= 0) continue;
    var value = trimmed.substring(separator + 1).trim();
    if (value.length >= 2) {
      final quotedWith = value[0];
      if ((quotedWith == '"' || quotedWith == "'") &&
          value.endsWith(quotedWith)) {
        value = value.substring(1, value.length - 1);
      }
    }
    values[trimmed.substring(0, separator).trim()] = value;
  }
  return values;
}
