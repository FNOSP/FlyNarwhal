import 'dart:convert';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Reads the Mac chip model (`machdep.cpu.brand_string`), e.g. `Apple M4 Pro`.
///
/// Returns null when unavailable: not macOS, the sysctl is missing or denied,
/// or the call fails for any other reason.
String? readMacChipBrandString() =>
    _readSysctlString('machdep.cpu.brand_string');

/// Reads the Mac hardware model identifier (`hw.model`), e.g. `Mac16,8`.
///
/// Returns null under the same conditions as [readMacChipBrandString].
String? readMacModelIdentifier() => _readSysctlString('hw.model');

String? _readSysctlString(String key) {
  try {
    final sysctlbyname = DynamicLibrary.process()
        .lookupFunction<
          Int32 Function(
            Pointer<Utf8>,
            Pointer<Void>,
            Pointer<UintPtr>,
            Pointer<Void>,
            Size,
          ),
          int Function(
            Pointer<Utf8>,
            Pointer<Void>,
            Pointer<UintPtr>,
            Pointer<Void>,
            int,
          )
        >('sysctlbyname');
    final name = key.toNativeUtf8();
    final size = calloc<UintPtr>();
    try {
      if (sysctlbyname(name, nullptr, size, nullptr, 0) != 0) return null;
      final buffer = calloc<Uint8>(size.value);
      try {
        if (sysctlbyname(name, buffer.cast<Void>(), size, nullptr, 0) != 0) {
          return null;
        }
        final bytes = buffer.asTypedList(size.value);
        final end = bytes.indexOf(0);
        final text = utf8.decode(
          bytes.sublist(0, end == -1 ? bytes.length : end),
        );
        return text.trim().isEmpty ? null : text.trim();
      } finally {
        calloc.free(buffer);
      }
    } finally {
      calloc.free(name);
      calloc.free(size);
    }
  } catch (_) {
    return null;
  }
}

/// Compresses a chip brand string into an instance-id segment:
/// `Apple M4 Pro` -> `m4pro`, `Intel(R) Core(TM) i9-9880H CPU @ 2.30GHz` ->
/// `i99880h`. Returns null when nothing recognizable can be extracted.
String? normalizeChipModelSegment(String brand) {
  final lower = brand.toLowerCase();

  // Apple silicon: `apple m4 pro` / `apple m2 ultra` / `apple m1`.
  final apple = RegExp(r'apple\s+m(\d{1,2})\s*(pro|max|ultra)?')
      .firstMatch(lower);
  if (apple != null) {
    return 'm${apple.group(1)}${apple.group(2) ?? ''}';
  }

  // Intel Core: `i9-9880h`, `i7 9750h`, `i5-8257u`.
  final core = RegExp(r'\bi([3579])[-\s]?([a-z0-9]{3,6})\b').firstMatch(lower);
  if (core != null) {
    return 'i${core.group(1)}${core.group(2)}';
  }

  for (final family in const ['xeon', 'pentium', 'celeron', 'intel']) {
    if (lower.contains(family)) return family;
  }
  return null;
}
