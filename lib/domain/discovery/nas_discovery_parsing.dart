import 'dart:convert';

/// DNS-SD service type used by FN Media / fnOS for LAN discovery.
///
/// Confirmed from PCAP: `_trim_media._tcp.local` PTR -> `Rk5fTWVkaWE=`.
const String kFnMediaServiceType = '_trim_media._tcp';
const String kFnMediaServiceTypeFqdn = '_trim_media._tcp.local';

/// Normalizes a DNS-SD service type to its fully qualified lowercase form.
///
/// Input may be `_trim_media._tcp`, `_trim_media._tcp.`, or
/// `_trim_media._tcp.local`; all normalize to `_trim_media._tcp.local`.
String normalizeServiceType(String raw) {
  var value = raw.trim();
  while (value.startsWith('.')) {
    value = value.substring(1);
  }
  while (value.endsWith('.')) {
    value = value.substring(0, value.length - 1);
  }
  value = value.toLowerCase();
  if (value.isEmpty) return '';
  if (value.endsWith('.local')) return value;
  return '$value.local';
}

/// Extracts the raw instance name from a DNS-SD FQDN.
///
/// `Rk5fTWVkaWE=._trim_media._tcp.local` with type `_trim_media._tcp.local`
/// yields `Rk5fTWVkaWE=`.
String instanceNameFromFqdn(String fqdn, String serviceType) {
  var value = fqdn.trim();
  while (value.endsWith('.')) {
    value = value.substring(0, value.length - 1);
  }
  final suffix = '.${normalizeServiceType(serviceType)}';
  if (suffix.length > 1 && value.toLowerCase().endsWith(suffix)) {
    return value.substring(0, value.length - suffix.length);
  }
  return value;
}

/// Decodes a Base64-encoded DNS-SD instance name for display.
///
/// FN Media advertises `Rk5fTWVkaWE=`, which decodes to `FN_Media`. Invalid
/// Base64 or non-printable payloads are returned unchanged so non-FN services
/// and malformed names remain readable.
String displayNameFromInstance(String instanceName) {
  final trimmed = instanceName.trim();
  if (trimmed.isEmpty) return '';
  try {
    final bytes = base64.decode(base64.normalize(trimmed));
    final decoded = utf8.decode(bytes, allowMalformed: false);
    if (decoded.isNotEmpty && _isPrintable(decoded)) {
      return decoded;
    }
  } catch (_) {
    // Not Base64: fall through to the raw instance name.
  }
  return trimmed;
}

bool _isPrintable(String value) {
  for (final rune in value.runes) {
    if (rune < 0x20 && rune != 0x09) return false;
    if (rune == 0x7F) return false;
  }
  return true;
}

/// Parses the TXT record payload from `multicast_dns`.
///
/// The package concatenates the DNS TXT character-strings line by line, so
/// each non-empty line is one `key=value` entry (or a bare flag). Values may
/// contain `=`; the first `=` splits the entry. Duplicate keys keep the first
/// occurrence and empty values are preserved.
Map<String, String> parseTxtRecords(String raw) {
  final records = <String, String>{};
  for (final line in raw.split(RegExp(r'[\r\n]+'))) {
    final entry = line.trim();
    if (entry.isEmpty) continue;
    final separator = entry.indexOf('=');
    final String key;
    final String value;
    if (separator == -1) {
      key = entry;
      value = '';
    } else {
      key = entry.substring(0, separator).trim();
      value = entry.substring(separator + 1).trim();
    }
    if (key.isEmpty) continue;
    records.putIfAbsent(key, () => value);
  }
  return records;
}

/// Parses a port from a TXT value, returning null unless it falls in
/// `1..65535`.
int? parseValidPort(Object? raw) {
  if (raw == null) return null;
  final text = raw.toString().trim();
  if (text.isEmpty) return null;
  final port = int.tryParse(text);
  if (port == null || port < 1 || port > 65535) return null;
  return port;
}

/// Parses a boolean-ish TXT value (`true`, `1`, `yes`).
bool? parseOptionalBool(String? raw) {
  if (raw == null) return null;
  switch (raw.trim().toLowerCase()) {
    case 'true':
    case '1':
    case 'yes':
      return true;
    case 'false':
    case '0':
    case 'no':
      return false;
    default:
      return null;
  }
}
