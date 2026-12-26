import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/storage/legacy_update_preferences_migrator.dart';
import 'package:fly_narwhal/data/storage/update_settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UpdateSettingsStore proxy', () {
    test('defaults to the first preset proxy', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final preferences = await SharedPreferences.getInstance();
      final store = UpdateSettingsStore(preferences);
      await store.initialize();

      expect(store.proxyUrl, UpdateSettingsStore.defaultProxyUrl);
      expect(
        UpdateSettingsStore.presetProxyUrls,
        contains(UpdateSettingsStore.defaultProxyUrl),
      );
    });

    test('normalizeProxyUrl adds a trailing slash and rejects bad input', () {
      expect(
        UpdateSettingsStore.normalizeProxyUrl('https://example.com'),
        'https://example.com/',
      );
      expect(
        UpdateSettingsStore.normalizeProxyUrl('  https://example.com/gh///  '),
        'https://example.com/gh/',
      );
      expect(
        UpdateSettingsStore.normalizeProxyUrl('https://example.com/gh'),
        'https://example.com/gh/',
      );
      expect(
        UpdateSettingsStore.normalizeProxyUrl('http://example.com/'),
        isNull,
      );
      expect(UpdateSettingsStore.normalizeProxyUrl('example.com'), isNull);
      expect(UpdateSettingsStore.normalizeProxyUrl('https://'), isNull);
      expect(UpdateSettingsStore.normalizeProxyUrl(''), isNull);
      expect(
        UpdateSettingsStore.normalizeProxyUrl('https://user:pass@example.com/'),
        isNull,
      );
      expect(
        UpdateSettingsStore.normalizeProxyUrl('https://example.com/?a=1'),
        isNull,
      );
      expect(
        UpdateSettingsStore.normalizeProxyUrl('https://example.com/#x'),
        isNull,
      );
      expect(
        UpdateSettingsStore.normalizeProxyUrl('https://example.com:8443/'),
        isNull,
      );
    });

    test('setProxyUrl persists the normalized address', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final preferences = await SharedPreferences.getInstance();
      final store = UpdateSettingsStore(preferences);
      await store.initialize();

      await store.setProxyUrl('https://custom.example/gh');

      expect(store.proxyUrl, 'https://custom.example/gh/');
      expect(
        preferences.getString(UpdateSettingsKeys.proxyUrl),
        'https://custom.example/gh/',
      );
    });

    test('setProxyUrl rejects invalid addresses without writing', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final preferences = await SharedPreferences.getInstance();
      final store = UpdateSettingsStore(preferences);
      await store.initialize();

      await expectLater(
        store.setProxyUrl('ftp://example.com/'),
        throwsA(isA<FormatException>()),
      );
      expect(store.proxyUrl, UpdateSettingsStore.defaultProxyUrl);
    });

    test(
      'migrates a retired ghfast.top address to the default preset on initialize',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          UpdateSettingsKeys.proxyUrl: 'https://ghfast.top/',
        });
        final preferences = await SharedPreferences.getInstance();
        final store = UpdateSettingsStore(preferences);
        await store.initialize();

        expect(store.proxyUrl, UpdateSettingsStore.defaultProxyUrl);
        expect(
          preferences.getString(UpdateSettingsKeys.proxyUrl),
          UpdateSettingsStore.defaultProxyUrl,
        );
      },
    );

    test(
      'migrates a retired ghfast.top address in the user-scoped namespace',
      () async {
        const guid = 'user-guid';
        SharedPreferences.setMockInitialValues(<String, Object>{
          '$guid::${UpdateSettingsKeys.proxyUrl}': 'https://ghfast.top/',
        });
        final preferences = await SharedPreferences.getInstance();
        final store = UpdateSettingsStore(preferences, userGuid: guid);
        await store.initialize();

        expect(store.proxyUrl, UpdateSettingsStore.defaultProxyUrl);
        expect(
          preferences.getString('$guid::${UpdateSettingsKeys.proxyUrl}'),
          UpdateSettingsStore.defaultProxyUrl,
        );
      },
    );

    test(
      'leaves a working or custom address untouched',
      () async {
        const custom = 'https://mirror.example.com/gh/';
        SharedPreferences.setMockInitialValues(<String, Object>{
          UpdateSettingsKeys.proxyUrl: custom,
        });
        final preferences = await SharedPreferences.getInstance();
        final store = UpdateSettingsStore(preferences);
        await store.initialize();

        expect(store.proxyUrl, custom);
        expect(preferences.getString(UpdateSettingsKeys.proxyUrl), custom);
      },
    );
  });
}
