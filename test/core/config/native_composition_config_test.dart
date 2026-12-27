import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fly_narwhal/core/config/native_composition_config.dart';
import 'package:fly_narwhal/data/storage/player_settings_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NativeCompositionMode parsing', () {
    test('accepts the three modes case-insensitively with whitespace', () {
      expect(NativeCompositionMode.tryParse('off'), NativeCompositionMode.off);
      expect(
        NativeCompositionMode.tryParse(' PROBE '),
        NativeCompositionMode.probe,
      );
      expect(
        NativeCompositionMode.tryParse('Auto'),
        NativeCompositionMode.auto,
      );
    });

    test('rejects unknown and empty values', () {
      expect(NativeCompositionMode.tryParse(''), isNull);
      expect(NativeCompositionMode.tryParse(null), isNull);
      expect(NativeCompositionMode.tryParse('on'), isNull);
      expect(NativeCompositionMode.parseOr('bogus'), NativeCompositionMode.off);
    });
  });

  group('resolveNativeCompositionBuildMode', () {
    test('defaults to off when the dart-define is missing', () {
      expect(
        resolveNativeCompositionBuildMode(raw: ''),
        NativeCompositionMode.off,
      );
    });

    test('honours off/probe/auto and rejects unknown values', () {
      expect(
        resolveNativeCompositionBuildMode(raw: 'probe'),
        NativeCompositionMode.probe,
      );
      expect(
        resolveNativeCompositionBuildMode(raw: 'auto'),
        NativeCompositionMode.auto,
      );
      expect(
        resolveNativeCompositionBuildMode(raw: 'off'),
        NativeCompositionMode.off,
      );
      expect(
        resolveNativeCompositionBuildMode(raw: 'hdr'),
        NativeCompositionMode.off,
      );
    });
  });

  group('resolveNativeCompositionMode', () {
    test('runtime preference overrides build default', () {
      expect(
        resolveNativeCompositionMode(
          runtimePreference: NativeCompositionMode.off,
          buildMode: NativeCompositionMode.auto,
          platformSupported: true,
        ),
        NativeCompositionMode.off,
      );
      expect(
        resolveNativeCompositionMode(
          runtimePreference: NativeCompositionMode.probe,
          buildMode: NativeCompositionMode.off,
          platformSupported: true,
        ),
        NativeCompositionMode.probe,
      );
    });

    test('falls back to build mode when runtime preference is null', () {
      expect(
        resolveNativeCompositionMode(
          runtimePreference: null,
          buildMode: NativeCompositionMode.auto,
          platformSupported: true,
        ),
        NativeCompositionMode.auto,
      );
    });

    test('unsupported platforms always resolve to off', () {
      expect(
        resolveNativeCompositionMode(
          runtimePreference: NativeCompositionMode.auto,
          buildMode: NativeCompositionMode.auto,
          platformSupported: false,
        ),
        NativeCompositionMode.off,
      );
      expect(
        isNativeCompositionEnabled(
          runtimePreference: NativeCompositionMode.probe,
          platformSupported: false,
        ),
        isFalse,
      );
    });
  });

  group('PlayerSettingsManager native composition persistence', () {
    Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
      SharedPreferences.setMockInitialValues(values);
      return SharedPreferences.getInstance();
    }

    test('defaults to null when nothing is stored', () async {
      final prefs = await prefsWith({});
      expect(
        PlayerSettingsManager(prefs).getNativeCompositionModeRaw(),
        isNull,
      );
    });

    test('stores the mode per user guid', () async {
      final prefs = await prefsWith({});
      final alice = PlayerSettingsManager(prefs, userGuid: 'alice');
      await alice.setNativeCompositionMode('probe');

      expect(alice.getNativeCompositionModeRaw(), 'probe');
      expect(
        PlayerSettingsManager(
          prefs,
          userGuid: 'bob',
        ).getNativeCompositionModeRaw(),
        isNull,
      );
      expect(
        PlayerSettingsManager(prefs).getNativeCompositionModeRaw(),
        isNull,
      );
      expect(prefs.getString('alice::player_native_composition_mode'), 'probe');
    });

    test('clear removes the stored preference', () async {
      final prefs = await prefsWith({});
      final alice = PlayerSettingsManager(prefs, userGuid: 'alice');
      await alice.setNativeCompositionMode('auto');
      expect(alice.getNativeCompositionModeRaw(), 'auto');
      await alice.clearNativeCompositionMode();
      expect(alice.getNativeCompositionModeRaw(), isNull);
    });
  });
}
