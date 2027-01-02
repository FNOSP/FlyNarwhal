import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'windows_hwdec_capability_service.dart';

const MethodChannel defaultLinuxHwdecCapabilityChannel = MethodChannel(
  'fly_narwhal/hwdec_capability',
);

const String _probeCapabilitiesMethod = 'probeCapabilities';

/// Display order of Linux hwdec APIs in the decoder picker.
const List<String> _linuxHwdecApiOrder = ['vaapi', 'vdpau', 'nvdec'];

/// In-memory result of the Linux native hardware decode capability probe.
///
/// Never persisted to disk: every app launch runs one fresh native probe via
/// dlopen(VA-API / CUDA / nvcuvid / VDPAU).
class LinuxHwdecCapabilitySnapshot {
  final Map<String, List<String>> codecsByApi;
  final List<String> adapters;
  final bool cudaDriverInitialized;
  final bool nvcuvidAvailable;

  /// True when the native MethodChannel call succeeded (even if it found zero
  /// usable hardware decoders); false when the probe itself failed/unavailable.
  final bool probed;

  LinuxHwdecCapabilitySnapshot({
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
                 final aRank = _linuxHwdecApiOrder.indexOf(a.key);
                 final bRank = _linuxHwdecApiOrder.indexOf(b.key);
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

  factory LinuxHwdecCapabilitySnapshot.empty({bool probed = false}) {
    return LinuxHwdecCapabilitySnapshot(codecsByApi: const {}, probed: probed);
  }

  factory LinuxHwdecCapabilitySnapshot.fromChannelResponse(Object? raw) {
    if (raw is! Map) {
      return LinuxHwdecCapabilitySnapshot.empty();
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

    return LinuxHwdecCapabilitySnapshot(
      codecsByApi: codecsByApi,
      adapters: List.unmodifiable(adapters),
      cudaDriverInitialized: raw['cudaDriverInitialized'] == true,
      nvcuvidAvailable: raw['nvcuvidAvailable'] == true,
    );
  }

  /// Supported Linux hwdec APIs in fixed `vaapi`, `vdpau`, `nvdec` order,
  /// optionally narrowed to those capable of decoding [codec]. With a null or
  /// unknown [codec], returns every machine-probed API in that order.
  List<String> supportedApis({String? codec}) {
    final apis = <String>[
      for (final api in _linuxHwdecApiOrder)
        if (codecsByApi.containsKey(api)) api,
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

/// Runs the Linux native hardware decoder capability probe at most once per
/// process and caches the result in memory for the lifetime of this app run.
///
/// In-flight calls are shared (single-flight); concurrent or later callers
/// await the same result instead of re-initializing VA-API or CUDA.
class LinuxHwdecCapabilityService {
  LinuxHwdecCapabilityService({MethodChannel? channel})
    : _channel = channel ?? defaultLinuxHwdecCapabilityChannel;

  final MethodChannel _channel;

  LinuxHwdecCapabilitySnapshot? _cachedSnapshot;
  Future<LinuxHwdecCapabilitySnapshot>? _pendingProbe;

  LinuxHwdecCapabilitySnapshot? get cachedSnapshot => _cachedSnapshot;

  Future<LinuxHwdecCapabilitySnapshot> probeOnce() {
    final cached = _cachedSnapshot;
    if (cached != null) return Future.value(cached);

    final pending = _pendingProbe;
    if (pending != null) return pending;

    final completer = Completer<LinuxHwdecCapabilitySnapshot>();
    _pendingProbe = completer.future;
    unawaited(
      _runProbe()
          .then(
            (snapshot) {
              _cachedSnapshot = snapshot;
              completer.complete(snapshot);
            },
            onError: (Object error, StackTrace stackTrace) {
              debugPrint('Linux hwdec capability probe failed: $error');
              final fallback = LinuxHwdecCapabilitySnapshot.empty();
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

  Future<LinuxHwdecCapabilitySnapshot> _runProbe() async {
    try {
      final raw = await _channel.invokeMethod<Object?>(
        _probeCapabilitiesMethod,
      );
      return LinuxHwdecCapabilitySnapshot.fromChannelResponse(raw);
    } on MissingPluginException {
      debugPrint('Linux hwdec capability channel is not registered');
      return LinuxHwdecCapabilitySnapshot.empty();
    } on PlatformException catch (error) {
      debugPrint('Linux hwdec capability platform error: ${error.message}');
      return LinuxHwdecCapabilitySnapshot.empty();
    }
  }
}

/// Shared per-process instance so the startup probe and every player entry
/// point share the exact same memory-only snapshot.
final sharedLinuxHwdecCapabilityService = LinuxHwdecCapabilityService();

final linuxHwdecCapabilityServiceProvider =
    Provider<LinuxHwdecCapabilityService>((ref) {
      return sharedLinuxHwdecCapabilityService;
    });
