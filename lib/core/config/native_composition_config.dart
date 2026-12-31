import 'package:flutter/foundation.dart';

/// Native composition build/runtime modes.
///
/// The three values are identical for the compile-time `NATIVE_COMPOSITION`
/// dart-define and the per-user runtime preference stored in
/// [PlayerSettingsManager], so one vocabulary describes both:
///
/// * [off] - always use the existing texture output path.
/// * [probe] - explicitly request the native composition host and
///   report failures instead of silently masking them.
/// * [auto] - request the native host but allow the controlled fallback to
///   the texture path (and the gpu renderer retry) when the host is
///   unavailable on this machine.
enum NativeCompositionMode {
  off,
  probe,
  auto;

  /// Stable string used in preferences and the dart-define.
  String get value => name;

  /// Parses [raw], or returns null when it is not a recognized mode.
  static NativeCompositionMode? tryParse(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toLowerCase();
    for (final mode in NativeCompositionMode.values) {
      if (mode.value == normalized) return mode;
    }
    return null;
  }

  /// Parses [raw] and falls back to [fallback] for unknown values.
  static NativeCompositionMode parseOr(
    String? raw, {
    NativeCompositionMode fallback = NativeCompositionMode.off,
  }) {
    return tryParse(raw) ?? fallback;
  }
}

/// Build-time native composition default, read from
/// `--dart-define=NATIVE_COMPOSITION=off|probe|auto`.
///
/// Defaults to [NativeCompositionMode.off] when the define is absent or
/// unrecognized so a build never enables the new host by accident.
const String kNativeCompositionBuildDefine = String.fromEnvironment(
  'NATIVE_COMPOSITION',
);

/// Resolves the build-time native composition mode.
///
/// Unrecognized values fall back to [NativeCompositionMode.off].
NativeCompositionMode resolveNativeCompositionBuildMode({
  String raw = kNativeCompositionBuildDefine,
}) {
  return NativeCompositionMode.parseOr(
    raw,
    fallback: NativeCompositionMode.off,
  );
}

/// Whether the runtime supports a native composition host.
///
/// macOS uses the AppKit composition backend and Windows uses a top-level
/// D3D11 underlay popup beneath the host window; every other platform forces
/// the texture path regardless of the configured mode.
bool get isNativeCompositionPlatformSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows);

/// Resolves the effective mode: a per-user runtime preference overrides the
/// build-time default, and unsupported platforms always resolve to [off].
NativeCompositionMode resolveNativeCompositionMode({
  required NativeCompositionMode? runtimePreference,
  NativeCompositionMode? buildMode,
  bool? platformSupported,
}) {
  if (!(platformSupported ?? isNativeCompositionPlatformSupported)) {
    return NativeCompositionMode.off;
  }
  return runtimePreference ?? buildMode ?? resolveNativeCompositionBuildMode();
}

/// Convenience wrapper around [resolveNativeCompositionMode] for callers that
/// only need a yes/no answer.
bool isNativeCompositionEnabled({
  required NativeCompositionMode? runtimePreference,
  NativeCompositionMode? buildMode,
  bool? platformSupported,
}) {
  return resolveNativeCompositionMode(
        runtimePreference: runtimePreference,
        buildMode: buildMode,
        platformSupported: platformSupported,
      ) !=
      NativeCompositionMode.off;
}
