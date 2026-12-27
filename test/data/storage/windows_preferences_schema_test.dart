import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/data/storage/windows_preferences_schema.dart';

void main() {
  WindowsPreferencesSchemaResult validate(Map<String, Object?> raw) =>
      validateWindowsPreferences(raw, namespace: 'release');

  test('first-frame fields reject wrong storage types without coercion', () {
    final raw = <String, Object?>{
      'flutter.schema.version': '1',
      'flutter.session.currentAccountId': 12,
      'flutter.main_window_width': '1280',
      'flutter.main_window_height': null,
      'flutter.main_window_center_x': double.nan,
      'flutter.main_window_center_y': double.infinity,
      'flutter.main_window_maximized': 1,
      'flutter.dark_mode': 'true',
      'flutter.follow_system_theme': 0,
      'flutter.language': ['en'],
      'flutter.ui_font_scale': false,
      'flutter.navigation_display_mode': {},
      'flutter.shell_frosted_glass': 'false',
      'flutter.appearance_theme': 3,
      'flutter.instance_id': false,
      'flutter.report_device_id': 2,
      'flutter.global_settings_migrated': 'true',
    };
    final result = validate(raw);
    expect(result.safePreferences, isEmpty);
    expect(result.quarantinedKeys, raw.keys.toSet());
    expect(raw.length, 17);
  });

  test('namespace projection never touches another build or renames keys', () {
    final raw = <String, Object?>{
      'flutter.dark_mode': 'bad-release',
      'flutter.dev.dark_mode': 'bad-dev',
      'flutter.preview.dark_mode': 'bad-preview',
      'dark_mode': 'unprefixed',
      'flutter.device.dark_mode': 'unknown',
      'flutter.devExtra.dark_mode': 'unknown',
    };
    for (final namespace in ['release', 'dev', 'preview']) {
      final key = namespace == 'release'
          ? 'flutter.dark_mode'
          : 'flutter.$namespace.dark_mode';
      final result = validateWindowsPreferences(raw, namespace: namespace);
      expect(result.quarantinedKeys, {key});
      expect(result.safePreferences, Map.of(raw)..remove(key));
    }
    expect(
      validateWindowsPreferences(raw, namespace: ' DEV ').quarantinedKeys,
      {'flutter.dev.dark_mode'},
    );
    expect(validateWindowsPreferences(raw, namespace: '').quarantinedKeys, {
      'flutter.dev.dark_mode',
    });
  });

  test(
    'GUIDs remain opaque and isolated with no global fallback or copying',
    () {
      final raw = <String, Object?>{
        'flutter.dark_mode': true,
        'flutter.a::dark_mode': 'false',
        'flutter.b::dark_mode': false,
        'flutter.A::dark_mode': true,
        'flutter.a::language': 'en',
        'flutter.b::language': 1,
        'flutter.::dark_mode': 'unknown',
        'flutter. a ::dark_mode': 'unknown',
        'flutter.a::nested::dark_mode': 'unknown',
        'flutter.a::auth_token': 'not-a-scoped-contract',
        'flutter.a::main_window_width': 'not-a-scoped-contract',
      };
      final result = validate(raw);
      expect(result.quarantinedKeys, {
        'flutter.a::dark_mode',
        'flutter.b::language',
      });
      expect(
        result.safePreferences,
        Map.of(raw)
          ..remove('flutter.a::dark_mode')
          ..remove('flutter.b::language'),
      );
    },
  );

  test('scoped sidebar width is checked without touching another GUID', () {
    final result = validate({
      'flutter.a::sidebar_width': 'invalid',
      'flutter.b::sidebar_width': 320,
      'flutter.dev.a::sidebar_width': 'other namespace',
    });
    expect(result.quarantinedKeys, {'flutter.a::sidebar_width'});
    expect(result.safePreferences['flutter.b::sidebar_width'], 320.0);
    expect(result.safePreferences['flutter.b::sidebar_width'], isA<double>());
    expect(
      result.safePreferences['flutter.dev.a::sidebar_width'],
      'other namespace',
    );
  });

  test('JSON integers normalize to doubles only for known real fields', () {
    final raw = Map<String, Object?>.from(
      jsonDecode('''{
      "flutter.main_window_width": 1280,
      "flutter.main_window_left": -100,
      "flutter.a::player_volume": 1,
      "flutter.a::player_speed": 1.25,
      "flutter.a::danmaku_opacity": 1e-2,
      "flutter.a::watch_time_seconds": 12,
      "flutter.future_number": 1
    }''') as Map,
    );
    final result = validate(raw);
    expect(result.quarantinedKeys, isEmpty);
    for (final key in [
      'main_window_width',
      'main_window_left',
      'a::player_volume',
      'a::player_speed',
      'a::danmaku_opacity',
    ]) {
      expect(result.safePreferences['flutter.$key'], isA<double>());
    }
    expect(result.safePreferences['flutter.future_number'], isA<int>());
    expect(result.safePreferences['flutter.a::watch_time_seconds'], isA<int>());
    expect(raw['flutter.main_window_width'], isA<int>());
  });

  test(
    'numeric strings, fractional integers and non-finite reals quarantine',
    () {
      final raw = <String, Object?>{
        'flutter.player_volume': '1e0',
        'flutter.player_speed': 'NaN',
        'flutter.player_quality_bitrate': 1000.0,
        'flutter.watch_time_seconds': '42',
        'flutter.pip_window_top': double.negativeInfinity,
        'flutter.a::danmaku_speed': double.nan,
        'flutter.a::donation_support_last_prompt_seconds': true,
      };
      expect(validate(raw).quarantinedKeys, raw.keys.toSet());
    },
  );

  test('type schema does not invent enum, range, JSON or URL constraints', () {
    final raw = <String, Object?>{
      'flutter.main_window_left': -200.5,
      'flutter.main_window_width': -1.0,
      'flutter.player_volume': 42.0,
      'flutter.language': 'future-language',
      'flutter.navigation_display_mode': 'future-mode',
      'flutter.login_history': '{legacy or damaged JSON',
      'flutter.a::custom_themes': 'opaque JSON',
      'flutter.a::liquid_glass_tint': 'NaN',
      'flutter.base_url': 'custom protocol',
    };
    expect(validate(raw).safePreferences, raw);
    expect(validate(raw).quarantinedKeys, isEmpty);
  });

  test('player, update, support and dynamic field contracts', () {
    final invalid = <String, Object?>{
      'flutter.a::fly_narwhal_server_enabled': 'true',
      'flutter.a::fly_narwhal_server_auth_code_meta': {},
      'flutter.a::player_audio_passthrough': 'yes',
      'flutter.a::player_direct_link_cdn_range': 0,
      'flutter.a::player_quality_resolution': 1080,
      'flutter.a::player_netdisk_quality_resolution': 1080,
      'flutter.a::player_cloud_play_mode_42': false,
      'flutter.a::shortcut.focusSearch.primary': [],
      'flutter.a::appearance_mode_carbon': false,
      'flutter.libraryTitleBelow::media::a': 'yes',
      'flutter.local_subtitle_picker_last_directory::a': [],
      'flutter.a::update.proxy_enabled': 'true',
      'flutter.a::update.schema_version': '1',
      'flutter.a::update.last_successful_check_at': '123',
      'flutter.a::update.proxy_url': false,
      'flutter.a::update.skipped_versions': ['2.6.1', 1],
      'flutter.a::donation_support_donated': 1,
      'flutter.video_download_disclaimer_accepted_v1': 'true',
    };
    expect(validate(invalid).quarantinedKeys, invalid.keys.toSet());
    final valid = <String, Object?>{
      'flutter.a::update.skipped_versions': <dynamic>['2.6.1'],
      'flutter.b::update.skipped_versions': <String>[],
      'flutter.a::shortcut.focusSearch.primary': 'opaque binding',
      'flutter.a::player_cloud_play_mode_-1': 'future transport',
    };
    expect(validate(valid).safePreferences, valid);
  });

  test('unknown fields and ambiguous historical representations survive', () {
    final opaque = Object();
    final raw = <String, Object?>{
      'flutter.future': opaque,
      'flutter.future_null': null,
      'flutter.a::future': {'password': 'private'},
      'flutter.a::shortcut.future.primary': false,
      'flutter.a::appearance_mode_future': 7,
      'flutter.a::player_cloud_play_mode_future': [],
      'flutter.a::player_cloud_play_mode_01': false,
      'flutter.global.dark_mode': 'unknown legacy scope',
      'flutter.account.a.dark_mode': 'unknown legacy scope',
      'flutter.skipped_versions': '["2.6.1"]',
      'flutter.include_prerelease': 'true',
      'flutter.global.updates.lastCheckMillis': '123',
      'flutter.global.window.width': '1280',
    };
    final result = validate(raw);
    expect(result.safePreferences, raw);
    expect(result.quarantinedKeys, isEmpty);
    expect(identical(result.safePreferences['flutter.future'], opaque), isTrue);
  });

  test('valid user data and secret payloads are retained byte-for-byte', () {
    final raw = <String, Object?>{
      'flutter.login_history': '[{"password":"encrypted-payload"}]',
      'flutter.auth_token': 'secret-token',
      'flutter.cookie_state': 'secret-cookie',
      'flutter.a::fly_narwhal_server_auth_code': 'secret-code',
      'flutter.global.loginHistory': '[{"password":"legacy-payload"}]',
      'flutter.global.fallbackDeviceId': 'legacy-device',
      'flutter.a::custom_themes': '{"background":"user-image"}',
    };
    final result = validate(raw);
    expect(result.safePreferences, raw);
    expect(result.quarantinedKeys, isEmpty);
    expect(() => result.safePreferences.clear(), throwsUnsupportedError);
    expect(() => result.quarantinedKeys.clear(), throwsUnsupportedError);
  });

  test('quarantine reports names only and is idempotent', () {
    final raw = <String, Object?>{
      'flutter.auth_token': {'secret': 'never-report-this-value'},
      'flutter.player_speed': 1,
      'flutter.unknown': 'retained',
    };
    final result = validate(raw);
    expect(result.quarantinedKeys, {'flutter.auth_token'});
    expect(result.toString(), isNot(contains('never-report-this-value')));
    expect(result.quarantinedKeys.toString(), isNot(contains('secret')));
    final second = validate(result.safePreferences);
    expect(second.safePreferences, result.safePreferences);
    expect(second.quarantinedKeys, isEmpty);
    expect(raw['flutter.auth_token'], {'secret': 'never-report-this-value'});
  });
}
