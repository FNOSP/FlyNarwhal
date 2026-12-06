import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fly_narwhal/data/storage/fly_narwhal_settings.dart';
import 'package:fly_narwhal/providers/fly_narwhal_client_auth.dart';
import 'package:fly_narwhal/providers/fly_narwhal_server_capabilities.dart';
import 'package:fly_narwhal/providers/providers.dart';

/// The legacy-authorization notices must follow the server-reported status:
/// disabled servers restrict features and show the "regenerate your code"
/// warning (case A); still-allowed servers >= 2.1.0 show the deprecation-soon
/// warning without restricting anything (case B). Unconfigured users, old
/// servers (no status header), and FNK2 codes never see either.
void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  ProviderContainer containerWith({
    required bool enabled,
    required String baseUrl,
    required String code,
    LegacyAuthServerStatus status = LegacyAuthServerStatus.unknown,
    FlyNarwhalServerCapabilities capabilities =
        const FlyNarwhalServerCapabilities.unknown(),
    String? userGuid = 'test-user-guid',
  }) {
    final settings = FlyNarwhalSettings(prefs);
    settings.setEnabled(enabled);
    settings.setBaseUrl(baseUrl);
    settings.setAuthCode(code);
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      flyNarwhalSettingsProvider.overrideWithValue(settings),
      currentUserGuidProvider.overrideWithValue(userGuid),
      flyNarwhalLegacyAuthStatusProvider.overrideWith((ref) => status),
      flyNarwhalServerCapabilitiesProvider.overrideWith((ref) async => capabilities),
    ]);
    // Force the settings state to reload from the overridden storage.
    container.read(settingsProvider);
    return container;
  }

  const configured = (enabled: true, baseUrl: 'http://nas:5365');
  const fn1 = 'FN1_abc';
  const fnk2 = 'FNK2_AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8';
  final modern = FlyNarwhalServerCapabilities.fromVersion('2.1.0-fnapp');
  final oldServer = FlyNarwhalServerCapabilities.fromVersion('1.9.0');

  test('unconfigured server never warns', () {
    final c = containerWith(
        enabled: false,
        baseUrl: '',
        code: '',
        status: LegacyAuthServerStatus.disabled);
    expect(c.read(legacyAuthNoticeProvider), LegacyAuthNotice.none);
  });

  test('enabled but empty url/code never warns', () {
    final c = containerWith(
        enabled: true,
        baseUrl: '',
        code: '',
        status: LegacyAuthServerStatus.disabled);
    expect(c.read(legacyAuthNoticeProvider), LegacyAuthNotice.none);
  });

  test('FN1 code on an old server without status header does not warn', () {
    final c = containerWith(
        enabled: configured.enabled,
        baseUrl: configured.baseUrl,
        code: fn1,
        status: LegacyAuthServerStatus.unknown,
        capabilities: modern);
    expect(c.read(legacyAuthNoticeProvider), LegacyAuthNotice.none);
    expect(c.read(legacyAuthRestrictedProvider), isFalse);
  });

  test(
      'FN1 code on an old server that answers the version probe but sends no '
      'status header never warns and never gates features', () async {
    // This is the pre-X-Fn-Auth-Status server: it answers /api/config/version
    // fine (so the version is known and modern-looking) but knows nothing
    // about the legacy/disabled distinction — the client must not invent one.
    final c = containerWith(
        enabled: configured.enabled,
        baseUrl: configured.baseUrl,
        code: fn1,
        status: LegacyAuthServerStatus.unknown,
        capabilities: modern);
    await c.read(flyNarwhalServerCapabilitiesProvider.future);
    expect(c.read(legacyAuthNoticeProvider), LegacyAuthNotice.none);
    expect(c.read(legacyAuthRestrictedProvider), isFalse);
    expect(c.read(legacyAuthDeprecationSoonProvider), isFalse);
  });

  test('the old server also never warns for a pre-2.1.0 reported version', () {
    final c = containerWith(
        enabled: configured.enabled,
        baseUrl: configured.baseUrl,
        code: fn1,
        status: LegacyAuthServerStatus.unknown,
        capabilities: oldServer);
    expect(c.read(legacyAuthNoticeProvider), LegacyAuthNotice.none);
  });

  test('FN1 code with legacy disabled restricts and warns (case A)', () {
    final c = containerWith(
        enabled: configured.enabled,
        baseUrl: configured.baseUrl,
        code: fn1,
        status: LegacyAuthServerStatus.disabled,
        capabilities: modern);
    expect(c.read(legacyAuthRestrictedProvider), isTrue);
    expect(c.read(legacyAuthNoticeProvider), LegacyAuthNotice.restricted);
    expect(c.read(legacyAuthDeprecationSoonProvider), isFalse);
  });

  test('FN1 code allowed on a modern server only deprecates (case B)', () async {
    final c = containerWith(
        enabled: configured.enabled,
        baseUrl: configured.baseUrl,
        code: fn1,
        status: LegacyAuthServerStatus.allowed,
        capabilities: modern);
    await c.read(flyNarwhalServerCapabilitiesProvider.future);
    expect(c.read(legacyAuthRestrictedProvider), isFalse);
    expect(c.read(legacyAuthDeprecationSoonProvider), isTrue);
    expect(c.read(legacyAuthNoticeProvider), LegacyAuthNotice.deprecating);
  });

  test('FN1 code allowed on a pre-2.1.0 server does not warn', () async {
    final c = containerWith(
        enabled: configured.enabled,
        baseUrl: configured.baseUrl,
        code: fn1,
        status: LegacyAuthServerStatus.allowed,
        capabilities: oldServer);
    await c.read(flyNarwhalServerCapabilitiesProvider.future);
    expect(c.read(legacyAuthNoticeProvider), LegacyAuthNotice.none);
  });

  test('FN1 code allowed while the version is still unknown does not warn', () {
    final c = containerWith(
        enabled: configured.enabled,
        baseUrl: configured.baseUrl,
        code: fn1,
        status: LegacyAuthServerStatus.allowed);
    expect(c.read(legacyAuthNoticeProvider), LegacyAuthNotice.none);
  });

  test('FNK2 code never warns even when legacy is disabled', () {
    final c = containerWith(
        enabled: configured.enabled,
        baseUrl: configured.baseUrl,
        code: fnk2,
        status: LegacyAuthServerStatus.disabled,
        capabilities: modern);
    expect(c.read(legacyAuthNoticeProvider), LegacyAuthNotice.none);
  });

  test('legacy notice waits for the user scope (no guid, no notice)', () {
    // Before the first user-info load the settings provider falls back to the
    // global namespace, which may still hold an FN1 code from before the
    // per-user split. Neither notice may fire from that stale value: doing so
    // latches the once-per-launch dialog for users already on an FNK2 code.
    final deprecated = containerWith(
        enabled: configured.enabled,
        baseUrl: configured.baseUrl,
        code: fn1,
        status: LegacyAuthServerStatus.allowed,
        capabilities: modern,
        userGuid: null);
    expect(deprecated.read(legacyAuthNoticeProvider), LegacyAuthNotice.none);
    expect(deprecated.read(legacyAuthDeprecationSoonProvider), isFalse);

    final restricted = containerWith(
        enabled: configured.enabled,
        baseUrl: configured.baseUrl,
        code: fn1,
        status: LegacyAuthServerStatus.disabled,
        capabilities: modern,
        userGuid: null);
    expect(restricted.read(legacyAuthNoticeProvider), LegacyAuthNotice.none);
    expect(restricted.read(legacyAuthRestrictedProvider), isFalse);
  });

  test('legacy FN1 codes keep write access to server config', () {
    final c = containerWith(
        enabled: configured.enabled,
        baseUrl: configured.baseUrl,
        code: fn1,
        status: LegacyAuthServerStatus.allowed,
        capabilities: modern);
    expect(c.read(flyNarwhalCanWriteServerConfigProvider), isTrue);
  });
}
