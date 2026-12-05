import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_constants.dart';
import '../core/network/api_result.dart';
import '../core/network/fly_narwhal_client_code.dart';
import '../data/models/fly_narwhal/index.dart';
import '../l10n/generated/app_localizations.dart';
import '../ui/settings/app_language.dart';
import 'fly_narwhal_server_capabilities.dart';
import 'fly_narwhal_server_update_notifier.dart';
import 'providers.dart';

/// Whether the connected server runs the new per-client authorization system.
///
/// Old and new servers can share the same version number (2.1.0), so the
/// version string alone cannot decide this: the signal is the passive
/// `X-Fn-Auth-Mode: legacy` response header (seen on any legacy-path request)
/// or a successful `/api/client/me` probe. Starts false and flips true once
/// observed; a server downgrade mid-session is picked up on the next probe.
final flyNarwhalNewAuthSystemProvider = StateProvider<bool>((ref) => false);

/// Legacy-authorization status as reported by the server's version probe via
/// the `X-Fn-Auth-Status` response header (0 = allowed, 1 = disabled). Old
/// servers never send the header, so this stays [unknown] and no legacy
/// notice is shown for them.
enum LegacyAuthServerStatus { unknown, allowed, disabled }

final flyNarwhalLegacyAuthStatusProvider =
    StateProvider<LegacyAuthServerStatus>((ref) => LegacyAuthServerStatus.unknown);

/// Process-lifetime flag: the once-per-launch deprecation dialog was shown.
final legacyAuthPromptShownProvider = StateProvider<bool>((ref) => false);

/// First server release whose version probe reports the legacy-authorization
/// status; below it the deprecation notice must not fire (the server cannot
/// confirm whether legacy mode is still honored).
const String minServerVersionForLegacyDeprecationNotice = '2.1.0';

bool _legacyNoticePrerequisites(Ref ref) {
  final settings = ref.watch(settingsProvider);
  // The server connection settings are user-scoped; until the guid is known
  // the settings provider falls back to the global namespace, which may still
  // hold an authorization code from before the per-user split. A legacy
  // notice derived from that stale value would latch the once-per-launch
  // dialog for a user who has since switched to an FNK2 code, so the notice
  // waits for the user scope like the launch server check does.
  if (ref.watch(currentUserGuidProvider) == null) return false;
  if (!settings.flyNarwhalServerEnabled ||
      settings.flyNarwhalServerBaseUrl.isEmpty ||
      !settings.hasFlyNarwhalAuthCode) {
    return false;
  }
  final code = ref.read(settingsProvider.notifier).getFlyNarwhalAuthCode();
  return FlyNarwhalClientCode.isLegacyFn1(code);
}

/// Case A: the user configured a legacy FN1 code and the server reported
/// legacy authorization disabled. Server features must not be used; the
/// "regenerate your authorization code" warning is shown.
final legacyAuthRestrictedProvider = Provider<bool>((ref) {
  if (!_legacyNoticePrerequisites(ref)) return false;
  return ref.watch(flyNarwhalLegacyAuthStatusProvider) ==
      LegacyAuthServerStatus.disabled;
});

/// Case B: legacy FN1 code on a server that still allows it (>= 2.1.0): all
/// features work, but the old authorization way is deprecated and the user
/// should obtain a new code soon.
final legacyAuthDeprecationSoonProvider = Provider<bool>((ref) {
  if (!_legacyNoticePrerequisites(ref)) return false;
  if (ref.watch(flyNarwhalLegacyAuthStatusProvider) !=
      LegacyAuthServerStatus.allowed) {
    return false;
  }
  final capabilities =
      ref.watch(flyNarwhalServerCapabilitiesProvider).valueOrNull;
  if (capabilities == null || !capabilities.versionKnown) return false;
  return FlyNarwhalServerUpdateNotifier.compareVersions(
        capabilities.rawVersion,
        minServerVersionForLegacyDeprecationNotice,
      ) >=
      0;
});

/// Which legacy-authorization notice the UI should show, if any. Restricted
/// wins: a server that disabled legacy mode must not be described as merely
/// "deprecating soon".
enum LegacyAuthNotice { none, restricted, deprecating }

final legacyAuthNoticeProvider = Provider<LegacyAuthNotice>((ref) {
  if (ref.watch(legacyAuthRestrictedProvider)) {
    return LegacyAuthNotice.restricted;
  }
  if (ref.watch(legacyAuthDeprecationSoonProvider)) {
    return LegacyAuthNotice.deprecating;
  }
  return LegacyAuthNotice.none;
});

/// Whether the configured code may edit server-side configuration. Legacy FN1
/// codes are always read/write (released-client compatibility); FNK2 codes
/// follow their activated scope, refreshed from /me.
final flyNarwhalCanWriteServerConfigProvider = Provider<bool>((ref) {
  final settings = ref.watch(settingsProvider);
  if (!settings.hasFlyNarwhalAuthCode) {
    return true;
  }
  final code = ref.read(settingsProvider.notifier).getFlyNarwhalAuthCode();
  if (!FlyNarwhalClientCode.isFnk2(code)) {
    return true;
  }
  final meta = ref.watch(flyNarwhalClientCodeMetaProvider);
  return meta?.isReadOnly != true;
});

/// Persisted metadata snapshot of the activated FNK2 code (name/expiry/scope).
final flyNarwhalClientCodeMetaProvider =
    StateProvider<ClientCodeInfo?>((ref) {
  final settings = ref.watch(flyNarwhalSettingsProvider);
  final raw = settings.authCodeMeta;
  if (raw == null || raw.isEmpty) return null;
  try {
    return ClientCodeInfo.fromJson(
      Map<String, dynamic>.from(jsonDecode(raw) as Map),
    );
  } catch (_) {
    return null;
  }
});

/// Activates a FNK2 code against the configured server. Returns null on
/// success (metadata persisted), or a localized error message on failure.
/// The caller saves the code itself only after this returns null.
Future<String?> activateFlyNarwhalClientCode(
  WidgetRef ref, {
  required String code,
  required String deviceLabel,
}) async {
  final l10n = lookupAppLocalizations(
    AppLanguage.localeFromValue(ref.read(settingsProvider).language),
  );
  final parsed = FlyNarwhalClientCode.tryParse(code);
  if (parsed == null) {
    return l10n.authCodeInvalid;
  }
  final notifier = ref.read(settingsProvider.notifier);
  final previousCode = notifier.getFlyNarwhalAuthCode();
  // Temporarily install the new code so the datasource signs with it.
  await notifier.setFlyNarwhalAuthCode(code);
  final datasource = ref.read(flyNarwhalRemoteDataSourceProvider);
  final result = await datasource.activateClientCode(
    deviceLabel: deviceLabel,
    platform: _platformName(),
  );
  final failure = result.failureOrNull;
  if (failure != null) {
    await notifier.setFlyNarwhalAuthCode(previousCode);
    return localizedAuthError(l10n, failure.code) ?? failure.displayMessage;
  }
  final info = result.dataOrNull?.data;
  if (info == null) {
    await notifier.setFlyNarwhalAuthCode(previousCode);
    return l10n.authCodeActivateFailed;
  }
  await ref.read(flyNarwhalSettingsProvider).setAuthCodeMeta(
        jsonEncode(info.toJson()),
      );
  ref.read(flyNarwhalClientCodeMetaProvider.notifier).state = info;
  ref.read(flyNarwhalNewAuthSystemProvider.notifier).state = true;
  return null;
}

/// What one `/me` probe did to the local snapshot.
enum ClientCodeRefreshOutcome {
  /// The server answered: the snapshot (and every gated card) now matches it.
  updated,

  /// The server refused the code itself. Hard rejections also drop the local
  /// snapshot; rate-limit/replay rejections leave it standing.
  rejected,

  /// No usable answer (network, old server, proxy page): the last snapshot
  /// stands and the user is not interrupted.
  failed,

  /// Nothing to ask — no server configured, or a legacy FN1 code, which has
  /// no `/me` endpoint and no scope at all.
  skipped,
}

/// Re-reads the configured FNK2 code's metadata from `/me` on every refresh.
///
/// The scope (`READ_WRITE` / `READ_ONLY`) only ever travels in this response
/// body — the server sets no header for it — so an admin flipping the code to
/// read-only is invisible until someone asks. Entering settings, returning to
/// the foreground, and a read-only rejection all refresh this provider; there
/// is no polling and no background timer.
final FutureProvider<ClientCodeRefreshOutcome> clientCodeInfoProbeProvider =
    FutureProvider<ClientCodeRefreshOutcome>((ref) async {
  final settings = ref.read(settingsProvider);
  if (!settings.isFlyNarwhalServerAvailable) {
    return ClientCodeRefreshOutcome.skipped;
  }
  final code = ref.read(settingsProvider.notifier).getFlyNarwhalAuthCode();
  if (!FlyNarwhalClientCode.isFnk2(code)) {
    return ClientCodeRefreshOutcome.skipped;
  }
  final ApiResult<SmartAnalysisResult<ClientCodeInfo>> result;
  try {
    result =
        await ref.read(flyNarwhalRemoteDataSourceProvider).getClientCodeInfo();
  } catch (_) {
    // Best-effort, like every other refresh on this path: an unexpected
    // throw must not turn into an unhandled async error.
    return ClientCodeRefreshOutcome.failed;
  }
  final failure = result.failureOrNull;
  if (failure != null) {
    // The auth codes themselves already reached the user through
    // onAuthCodeRejected; this only decides whether the snapshot can stand.
    switch (failure.code) {
      case ResponseCodes.authCodeInvalid:
      case ResponseCodes.authCodeExpired:
      case ResponseCodes.authCodeDisabled:
      case ResponseCodes.authCodeDeviceMismatch:
        // This device can no longer use the code: a stale name/expiry/scope
        // would be actively misleading, so drop back to "code filled in".
        await ref.read(flyNarwhalSettingsProvider).clearAuthCodeMeta();
        ref.read(flyNarwhalClientCodeMetaProvider.notifier).state = null;
        return ClientCodeRefreshOutcome.rejected;
      case ResponseCodes.authCodeRateLimited:
      case ResponseCodes.authCodeReplayed:
        // Transient: the same snapshot is right again on the next probe.
        return ClientCodeRefreshOutcome.rejected;
      default:
        return ClientCodeRefreshOutcome.failed;
    }
  }
  final info = result.dataOrNull?.data;
  if (info == null) {
    return ClientCodeRefreshOutcome.failed;
  }
  await ref.read(flyNarwhalSettingsProvider).setAuthCodeMeta(
        jsonEncode(info.toJson()),
      );
  ref.read(flyNarwhalClientCodeMetaProvider.notifier).state = info;
  ref.read(flyNarwhalNewAuthSystemProvider.notifier).state = true;
  return ClientCodeRefreshOutcome.updated;
});

/// The localized text for an auth-code rejection, or null when [code] is not
/// one of them. The single mapping shared by every surface that reports them.
String? localizedAuthError(AppLocalizations l10n, int? code) {
  return switch (code) {
    ResponseCodes.authCodeInvalid => l10n.authCodeInvalid,
    ResponseCodes.authCodeExpired => l10n.authCodeExpired,
    ResponseCodes.authCodeDisabled => l10n.authCodeDisabled,
    ResponseCodes.authCodeDeviceMismatch => l10n.authCodeDeviceMismatch,
    ResponseCodes.authCodeRateLimited => l10n.authCodeRateLimited,
    ResponseCodes.authCodeReplayed => l10n.authCodeReplayed,
    ResponseCodes.authCodeReadOnly => l10n.authCodeReadOnly,
    ResponseCodes.authCodeLegacyDisabled => l10n.authCodeLegacyDisabled,
    _ => null,
  };
}

String _platformName() {
  if (Platform.isMacOS) return 'macOS';
  if (Platform.isWindows) return 'Windows';
  if (Platform.isLinux) return 'Linux';
  return Platform.operatingSystem;
}