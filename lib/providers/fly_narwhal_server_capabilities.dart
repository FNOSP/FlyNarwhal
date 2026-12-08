import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/utils/log/app_talker.dart';
import 'fly_narwhal_server_update_notifier.dart';
import 'providers.dart';
import 'update_providers.dart' show flyNarwhalServerUpdateAvailableProvider;

/// First server release that carries the whole-work danmaku key (a movie's
/// danmaku comes back under `default` instead of an episode ordinal), the
/// `/api/analysis/smart-skip-config` endpoint and the `/api/danmu/source-config`
/// endpoints. Anything older must be talked to with the pre-2.0.0 contract.
const String minServerVersionForModernContract = '2.0.0';

/// First server release with the scheduled thumbnail scan: the
/// `/api/analysis/thumbnails/scan/**` endpoints and the path-based adoption
/// that lets playback pick up scan-generated sprites.
const String minServerVersionForThumbnailScheduling = '2.1.0';

/// First server release with the server-wide GPU decode setting
/// (`/api/analysis/gpu-config`) that governs analysis and thumbnails.
const String minServerVersionForGlobalGpuDecode = '2.1.0';

/// What the connected FlyNarwhal server is known to support.
///
/// An old server and an unreachable one are deliberately indistinguishable from
/// the caller's side: both leave every capability flag false, so the client
/// falls back to the legacy contract instead of assuming a feature exists.
final class FlyNarwhalServerCapabilities {
  const FlyNarwhalServerCapabilities({
    required this.rawVersion,
    required this.versionKnown,
    required this.supportsModernContract,
    this.supportsThumbnailScheduling = false,
    this.supportsGlobalGpuDecode = false,
  });

  /// Unknown — the probe failed, timed out, or the server reported nothing.
  const FlyNarwhalServerCapabilities.unknown()
      : rawVersion = '',
        versionKnown = false,
        supportsModernContract = false,
        supportsThumbnailScheduling = false,
        supportsGlobalGpuDecode = false;

  /// Version exactly as the server reported it, or `''` when unknown.
  final String rawVersion;

  final bool versionKnown;

  /// Server is 2.0.0 or newer: it keys a whole-work danmaku response by
  /// `default` rather than by an episode ordinal (where a movie lands on `1`),
  /// and exposes `/api/analysis/smart-skip-config` plus the runtime-editable
  /// `/api/danmu/source-config` endpoints.
  final bool supportsModernContract;

  /// Server is 2.1.0 or newer: it exposes the scheduled thumbnail scan
  /// configuration endpoints (`/api/analysis/thumbnails/scan/**`).
  final bool supportsThumbnailScheduling;

  /// Server is 2.1.0 or newer: GPU hardware decode is a server-wide setting
  /// (the settings page's GPU card) rather than a per-user smart skip field.
  final bool supportsGlobalGpuDecode;

  static FlyNarwhalServerCapabilities fromVersion(String version) {
    final trimmed = version.trim();
    if (trimmed.isEmpty || trimmed == '0.0.0') {
      return const FlyNarwhalServerCapabilities.unknown();
    }
    final isModern = FlyNarwhalServerUpdateNotifier.compareVersions(
          trimmed,
          minServerVersionForModernContract,
        ) >=
        0;
    final supportsScheduling = FlyNarwhalServerUpdateNotifier.compareVersions(
          trimmed,
          minServerVersionForThumbnailScheduling,
        ) >=
        0;
    final supportsGpu = FlyNarwhalServerUpdateNotifier.compareVersions(
          trimmed,
          minServerVersionForGlobalGpuDecode,
        ) >=
        0;
    return FlyNarwhalServerCapabilities(
      rawVersion: trimmed,
      versionKnown: true,
      supportsModernContract: isModern,
      supportsThumbnailScheduling: supportsScheduling,
      supportsGlobalGpuDecode: supportsGpu,
    );
  }
}

/// Probes the server version on every read — there is no cache, by design.
///
/// The server can be updated (or rolled back) underneath a running client at
/// any time, so a cached answer would silently keep talking the wrong contract
/// until the app restarts. Callers that need a fresh answer refresh this
/// provider before use.
///
/// The provider keeps the failure to itself: a probe that runs on its own
/// (reading the version-gated cards) must not interrupt the user. Callers that
/// need the failure refresh [serverVersionProbeProvider] instead.
final flyNarwhalServerCapabilitiesProvider =
    FutureProvider<FlyNarwhalServerCapabilities>((ref) async {
  return (await ref.watch(serverVersionProbeProvider.future)).capabilities;
});

/// Probes the server version now, bypassing any previous result.
///
/// Returns the legacy capabilities when the probe fails, so callers can use the
/// answer directly without a second failure branch.
Future<FlyNarwhalServerCapabilities> probeFlyNarwhalServerCapabilities(
  WidgetRef ref,
) async {
  return (await ref.refresh(serverVersionProbeProvider.future)).capabilities;
}

/// One probe's outcome: the capabilities to apply, plus why the version could
/// not be read, if it could not.
final class FlyNarwhalServerProbeResult {
  const FlyNarwhalServerProbeResult({
    required this.capabilities,
    this.failure,
    this.failureCode,
  });

  final FlyNarwhalServerCapabilities capabilities;

  /// Why no version came back; null on success. A server that answers without
  /// a version counts too — the caller asked for a version and did not get one.
  final String? failure;

  /// The server's business error code behind [failure], when it sent one, so
  /// callers can show localized text instead of the server's message.
  final int? failureCode;

  FlyNarwhalServerProbeResult toResult() {
    if (failure != null || capabilities.versionKnown) return this;
    return FlyNarwhalServerProbeResult(
      capabilities: capabilities,
      failure: serverReturnedNoVersion,
    );
  }
}

/// [FlyNarwhalServerProbeResult.failure] marker: the server answered but
/// reported no version, as opposed to not answering at all. Callers map it to
/// their own localized text.
const String serverReturnedNoVersion = '\u0000no-version';

/// The single place the server version is read from.
///
/// [flyNarwhalServerCapabilitiesProvider] watches this, so the version-gated
/// widgets redraw from whichever probe produced the latest answer.
final serverVersionProbeProvider =
    FutureProvider<FlyNarwhalServerProbeResult>((ref) async {
  ref.watch(currentUserGuidProvider);
  return (await _probeServerVersion(ref.container)).toResult();
});

/// Re-probes the server now and reports a failure the user should be told
/// about.
///
/// Refreshes [serverVersionProbeProvider] rather than probing outside it: that
/// provider reads the settings fresh on every run (no `ref.watch` to freeze an
/// early answer), so refreshing it is safe even if a probe ran before the
/// settings loaded, and it's what lets [flyNarwhalServerCapabilitiesProvider] —
/// which watches it — redraw the version-gated cards from this same answer.
Future<FlyNarwhalServerProbeResult> probeFlyNarwhalServer(WidgetRef ref) async {
  final result = await ref.refresh(serverVersionProbeProvider.future);
  if (result.capabilities.versionKnown) {
    await ref
        .read(flyNarwhalServerUpdateAvailableProvider.notifier)
        .check(result.capabilities.rawVersion);
  }
  return result;
}

Future<FlyNarwhalServerProbeResult> _probeServerVersion(
  ProviderContainer container,
) async {
  final settings = container.read(settingsProvider);
  if (!settings.isFlyNarwhalServerAvailable) {
    // Not a failure: the test button reports "configure the server first".
    return const FlyNarwhalServerProbeResult(
      capabilities: FlyNarwhalServerCapabilities.unknown(),
    );
  }
  // The user-scoped server settings (and the request authorization) are only
  // readable once the guid is known; before login the probe would sign with
  // the global namespace and the server rejects it ("Invalid Signature"). No
  // request is made, so this is not reported as a probe failure either.
  if (container.read(currentUserGuidProvider) == null) {
    return const FlyNarwhalServerProbeResult(
      capabilities: FlyNarwhalServerCapabilities.unknown(),
    );
  }
  final result =
      await container.read(flyNarwhalRemoteDataSourceProvider).getVersion();
  final failure = result.failureOrNull;
  if (failure != null) {
    final message = failure.displayMessage.isNotEmpty
        ? failure.displayMessage
        : failure.message;
    AppTalker.warning('FlyNarwhalCapabilities', '探测服务端版本失败，按旧版处理: $message');
    return FlyNarwhalServerProbeResult(
      capabilities: const FlyNarwhalServerCapabilities.unknown(),
      failure: message,
      failureCode: failure.code,
    );
  }
  final version = result.dataOrNull?.data?.trim() ?? '';
  if (version.isEmpty) {
    AppTalker.warning('FlyNarwhalCapabilities', '服务端未返回版本号，按旧版处理');
    return const FlyNarwhalServerProbeResult(
      capabilities: FlyNarwhalServerCapabilities.unknown(),
      failure: serverReturnedNoVersion,
    );
  }
  final capabilities = FlyNarwhalServerCapabilities.fromVersion(version);
  AppTalker.info(
    'FlyNarwhalCapabilities',
    '服务端版本 $version, 新契约=${capabilities.supportsModernContract}',
  );
  return FlyNarwhalServerProbeResult(capabilities: capabilities);
}
