import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const MethodChannel defaultWindowsHwdecCapabilityChannel = MethodChannel(
  'fly_narwhal/hwdec_capability',
);

const String _probeCapabilitiesMethod = 'probeCapabilities';

/// Display order of Windows hwdec APIs in the decoder picker.
const List<String> _windowsHwdecApiOrder = ['d3d11va', 'nvdec', 'cuda'];

/// Maps a server-reported video codec name (e.g. `h265`, `hevc`, `avc`) to the
/// canonical codec family used by the native D3D11/NVDEC probe. Returns null
/// for empty or unknown codec strings so callers never filter on guesswork.
String? normalizeHwdecVideoCodec(String? rawCodec) {
  final value = rawCodec?.trim().toLowerCase();
  if (value == null || value.isEmpty) return null;
  return switch (value) {
    'h264' || 'avc' || 'avc1' => 'h264',
    'hevc' || 'h265' => 'hevc',
    'vp9' => 'vp9',
    'av1' => 'av1',
    'mpeg2' || 'mpeg2video' => 'mpeg2video',
    'vc1' => 'vc1',
    _ => null,
  };
}

/// Returns true when [codec] is unknown/unsupported-as-filter-key or when
/// [apiCodecs] contains the canonical family for [codec].
bool hwdecCodecsSupportStreamCodec(Iterable<String> apiCodecs, String? codec) {
  final family = normalizeHwdecVideoCodec(codec);
  if (family == null) return true;
  return apiCodecs.contains(family);
}

/// Picks the codec key for menu filtering: the actually decoded mpv video
/// track codec wins over server metadata (accurate for transcodes / STRM /
/// local files); falls back to [metadataCodec] before tracks arrive.
String? resolveHwdecFilterCodec({String? playerCodec, String? metadataCodec}) {
  String? clean(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed == 'no' || trimmed == 'auto') return null;
    return trimmed;
  }

  return clean(playerCodec) ?? clean(metadataCodec);
}

/// Filters [apis] (preserving their order) to those whose entry in
/// [codecsByApi] supports [codec]. Unknown codec families keep all [apis];
/// an [api] missing from [codecsByApi] is treated as unsupported when [codec]
/// is a known codec family.
List<String> filterSupportedHwdecApisByCodec({
  required Iterable<String> apis,
  required Map<String, List<String>> codecsByApi,
  required String? codec,
}) {
  final family = normalizeHwdecVideoCodec(codec);
  if (family == null) return List<String>.unmodifiable(apis);
  return List<String>.unmodifiable([
    for (final api in apis)
      if ((codecsByApi[api] ?? const <String>[]).contains(family)) api,
  ]);
}

/// Whether [mode] selects a specific hardware decoder API (rather than mpv's
/// `auto` / `no` / `auto-copy` / `auto-unsafe` generic modes).
bool isConcreteHwdecApi(String mode) {
  return mode != 'auto' &&
      mode != 'no' &&
      mode != 'auto-copy' &&
      mode != 'auto-unsafe';
}

/// Effective hwdec value to pass to mpv for the current stream: generic modes
/// pass through; a concrete [preferredMode] falls back to `'auto'` when it is
/// not in [codecSupportedApis] for this stream's codec. This never mutates the
/// user's persisted preference, so switching back to a supported codec
/// restores it automatically.
String resolveEffectiveHwdecMode({
  required String preferredMode,
  required Iterable<String> codecSupportedApis,
}) {
  if (!isConcreteHwdecApi(preferredMode)) return preferredMode;
  final supported = codecSupportedApis.toSet();
  return supported.contains(preferredMode) ? preferredMode : 'auto';
}

/// In-memory result of the native hardware decode capability probe.
///
/// Never persisted to disk: every app launch runs one fresh native probe.
class WindowsHwdecCapabilitySnapshot {
  final Map<String, List<String>> codecsByApi;
  final List<String> adapters;
  final bool cudaDriverInitialized;
  final bool nvcuvidAvailable;

  /// True when the native MethodChannel call succeeded (even if it found zero
  /// usable hardware decoders); false when the probe itself failed/unavailable.
  final bool probed;

  WindowsHwdecCapabilitySnapshot({
    required Map<String, List<String>> codecsByApi,
    this.adapters = const [],
    this.cudaDriverInitialized = false,
    this.nvcuvidAvailable = false,
    this.probed = true,
  }) : codecsByApi = Map<String, List<String>>.unmodifiable(() {
         final sortedEntries =
             codecsByApi.entries
                 .where((entry) => entry.value.isNotEmpty)
                 .toList()
               ..sort((a, b) {
                 final aRank = _windowsHwdecApiOrder.indexOf(a.key);
                 final bRank = _windowsHwdecApiOrder.indexOf(b.key);
                 if (aRank >= 0 || bRank >= 0) {
                   if (aRank < 0) return 1;
                   if (bRank < 0) return -1;
                   return aRank.compareTo(bRank);
                 }
                 return a.key.compareTo(b.key);
               });
         return {
           for (final entry in sortedEntries)
             entry.key: List<String>.unmodifiable(entry.value),
         };
       }());

  factory WindowsHwdecCapabilitySnapshot.empty({bool probed = false}) {
    return WindowsHwdecCapabilitySnapshot(
      codecsByApi: const {},
      probed: probed,
    );
  }

  factory WindowsHwdecCapabilitySnapshot.fromChannelResponse(Object? raw) {
    if (raw is! Map) {
      return WindowsHwdecCapabilitySnapshot.empty();
    }
    final rawApis = raw['apis'];
    final codecsByApi = <String, List<String>>{};
    if (rawApis is Map) {
      for (final entry in rawApis.entries) {
        final api = entry.key?.toString() ?? '';
        if (api.isEmpty || entry.value is! Map) continue;
        final rawCodecs = (entry.value as Map)['codecs'];
        if (rawCodecs is! List) continue;
        final codecs = <String>[];
        for (final item in rawCodecs) {
          final family = normalizeHwdecVideoCodec(item?.toString());
          if (family != null && !codecs.contains(family)) {
            codecs.add(family);
          }
        }
        if (codecs.isNotEmpty) {
          codecsByApi[api] = codecs;
        }
      }
    }

    final rawAdapters = raw['adapters'];
    final adapters = <String>[
      if (rawAdapters is List)
        for (final item in rawAdapters)
          if (item != null && item.toString().trim().isNotEmpty)
            item.toString(),
    ];

    return WindowsHwdecCapabilitySnapshot(
      codecsByApi: codecsByApi,
      adapters: List.unmodifiable(adapters),
      cudaDriverInitialized: raw['cudaDriverInitialized'] == true,
      nvcuvidAvailable: raw['nvcuvidAvailable'] == true,
    );
  }

  /// Supported hwdec APIs in stable UI order, optionally narrowed to those
  /// capable of decoding [codec] (a known canonical codec family or alias).
  List<String> supportedApis({String? codec}) {
    final apis = <String>[
      for (final api in _windowsHwdecApiOrder)
        if (codecsByApi.containsKey(api)) api,
      for (final api in codecsByApi.keys.toList()..sort())
        if (!_windowsHwdecApiOrder.contains(api)) api,
    ];
    final family = normalizeHwdecVideoCodec(codec);
    if (family == null) return apis;
    return apis
        .where(
          (api) => hwdecCodecsSupportStreamCodec(codecsByApi[api]!, family),
        )
        .toList();
  }
}

/// Runs the Windows native hardware decoder capability probe at most once per
/// process and caches the result in memory for the lifetime of this app run.
///
/// In-flight calls are shared (single-flight); concurrent or later callers
/// (player screen, live player screen, settings) await the same result instead
/// of re-running D3D11/CUDA enumeration.
class WindowsHwdecCapabilityService {
  WindowsHwdecCapabilityService({MethodChannel? channel})
    : _channel = channel ?? defaultWindowsHwdecCapabilityChannel;

  final MethodChannel _channel;

  WindowsHwdecCapabilitySnapshot? _cachedSnapshot;
  Future<WindowsHwdecCapabilitySnapshot>? _pendingProbe;

  WindowsHwdecCapabilitySnapshot? get cachedSnapshot => _cachedSnapshot;

  Future<WindowsHwdecCapabilitySnapshot> probeOnce() {
    final cached = _cachedSnapshot;
    if (cached != null) return Future.value(cached);

    final pending = _pendingProbe;
    if (pending != null) return pending;

    final completer = Completer<WindowsHwdecCapabilitySnapshot>();
    _pendingProbe = completer.future;
    unawaited(
      _runProbe()
          .then(
            (snapshot) {
              _cachedSnapshot = snapshot;
              completer.complete(snapshot);
            },
            onError: (Object error, StackTrace stackTrace) {
              debugPrint('Windows hwdec capability probe failed: $error');
              final fallback = WindowsHwdecCapabilitySnapshot.empty();
              _cachedSnapshot = fallback;
              completer.complete(fallback);
            },
          )
          .whenComplete(() {
            _pendingProbe = null;
          }),
    );
    return completer.future;
  }

  Future<WindowsHwdecCapabilitySnapshot> _runProbe() async {
    try {
      final raw = await _channel.invokeMethod<Object?>(
        _probeCapabilitiesMethod,
      );
      return WindowsHwdecCapabilitySnapshot.fromChannelResponse(raw);
    } on MissingPluginException {
      debugPrint('Windows hwdec capability channel is not registered');
      return WindowsHwdecCapabilitySnapshot.empty();
    } on PlatformException catch (error) {
      debugPrint('Windows hwdec capability platform error: ${error.message}');
      return WindowsHwdecCapabilitySnapshot.empty();
    }
  }
}

/// Shared per-process instance so the startup probe and every player entry
/// point share the exact same memory-only snapshot.
final sharedWindowsHwdecCapabilityService = WindowsHwdecCapabilityService();

final windowsHwdecCapabilityServiceProvider =
    Provider<WindowsHwdecCapabilityService>((ref) {
      return sharedWindowsHwdecCapabilityService;
    });
