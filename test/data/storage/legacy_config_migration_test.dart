import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/storage/legacy_config_migration.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const String _guid = 'user-guid';

void main() {
  late InMemorySharedPreferencesAsync store;
  late SharedPreferencesAsync preferences;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    store = InMemorySharedPreferencesAsync.withData({
      'flutter.auth_token': 'legacy-token',
      'flutter.base_url': 'http://legacy-nas:5666',
      'flutter.cookie_state': 'legacy-cookie',
      'flutter.login_history': '[]',
      'flutter.instance_id': 'instance-id',
      'flutter.fly_narwhal_server_enabled': true,
      'flutter.fly_narwhal_server_base_url': 'http://legacy-fly:5667',
      'flutter.$_guid::fly_narwhal_server_auth_code': 'FN1_LEGACY',
      // Unrelated settings must not be copied.
      'flutter.dark_mode': false,
      // Already-present target values must win.
      'flutter.dev.base_url': 'http://existing-dev:5666',
    });
    SharedPreferencesAsyncPlatform.instance = store;
    preferences = SharedPreferencesAsync();
  });

  test(
    'copies legacy server and session config into the dev namespace',
    () async {
      final copied = await LegacyConfigMigration(preferences: preferences)
          .copyInto('dev');

      expect(copied, greaterThan(0));
      expect(
        await preferences.getString('flutter.dev.auth_token'),
        'legacy-token',
      );
      // Existing dev value is not overwritten.
      expect(
        await preferences.getString('flutter.dev.base_url'),
        'http://existing-dev:5666',
      );
      expect(
        await preferences.getString('flutter.dev.cookie_state'),
        'legacy-cookie',
      );
      expect(
        await preferences.getString('flutter.dev.instance_id'),
        'instance-id',
      );
      expect(
        await preferences.getBool('flutter.dev.fly_narwhal_server_enabled'),
        true,
      );
      expect(
        await preferences.getString('flutter.dev.fly_narwhal_server_base_url'),
        'http://legacy-fly:5667',
      );
      // GUID-scoped keys keep their scope.
      expect(
        await preferences.getString(
          'flutter.dev.$_guid::fly_narwhal_server_auth_code',
        ),
        'FN1_LEGACY',
      );
      // Unrelated preferences stay behind.
      expect(await preferences.getBool('flutter.dev.dark_mode'), isNull);
      // Legacy keys are left untouched for the release build.
      expect(await preferences.getString('flutter.auth_token'), 'legacy-token');
    },
  );

  test('runs only once and never clobbers values edited afterwards', () async {
    final migration = LegacyConfigMigration(preferences: preferences);
    await migration.copyInto('dev');

    await preferences.setString('flutter.dev.auth_token', 'edited-in-dev');

    final copied = await migration.copyInto('dev');
    expect(copied, 0);
    expect(
      await preferences.getString('flutter.dev.auth_token'),
      'edited-in-dev',
    );
  });

  test('does nothing for the release namespace', () async {
    final copied = await LegacyConfigMigration(preferences: preferences)
        .copyInto('release');

    expect(copied, 0);
    expect(
      await preferences.getBool('flutter.release.legacy_config_migrated'),
      isNull,
    );
    expect(await preferences.getString('flutter.auth_token'), 'legacy-token');
  });
}
