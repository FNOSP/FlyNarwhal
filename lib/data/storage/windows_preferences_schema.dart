import '../../core/config/config_namespace.dart';

/// A non-destructive projection of raw Windows preferences. Quarantine contains
/// names only: callers must retain the original file separately if they persist
/// [safePreferences]. No preference values are included in diagnostics.
final class WindowsPreferencesSchemaResult {
  WindowsPreferencesSchemaResult._(
    Map<String, Object?> safePreferences,
    Set<String> quarantinedKeys,
  ) : safePreferences = Map.unmodifiable(safePreferences),
      quarantinedKeys = Set.unmodifiable(quarantinedKeys);

  final Map<String, Object?> safePreferences;
  final Set<String> quarantinedKeys;
}

/// Validates physical keys (including `flutter.`), before plugin typed getters
/// run. Only the selected namespace is inspected. Does not perform I/O, mutate
/// input, parse numeric strings, move GUIDs, or inspect JSON/password payloads.
/// Known real fields accept finite JSON numbers and normalize ints to doubles.
/// Unknown keys and ambiguous legacy representations are deliberately retained.
WindowsPreferencesSchemaResult validateWindowsPreferences(
  Map<String, Object?> rawPreferences, {
  required String namespace,
}) {
  final resolved = resolveConfigNamespace(raw: namespace);
  final prefix = preferencesPrefixForNamespace(resolved) ?? 'flutter.';
  final safe = Map<String, Object?>.of(rawPreferences);
  final quarantined = <String>{};
  for (final entry in rawPreferences.entries) {
    if (!entry.key.startsWith(prefix)) continue;
    final key = entry.key.substring(prefix.length);
    final type = _typeForKey(key);
    if (type != null && !type.accepts(entry.value)) {
      safe.remove(entry.key);
      quarantined.add(entry.key);
    } else if (type == _PreferenceType.real && entry.value is int) {
      // SharedPreferences.getDouble casts the cached value to double.
      safe[entry.key] = (entry.value as int).toDouble();
    }
  }
  return WindowsPreferencesSchemaResult._(safe, quarantined);
}

enum _PreferenceType {
  boolean,
  integer,
  real,
  string,
  strings;

  bool accepts(Object? value) => switch (this) {
    boolean => value is bool,
    integer => value is int,
    // JSON can encode a double without a fraction; the projection normalizes it.
    real => value is num && value.toDouble().isFinite,
    string => value is String,
    strings => value is List && value.every((item) => item is String),
  };
}

// PreferencesManager, PlayerSettingsManager, FlyNarwhalSettings and
// UserSettingsMigrator use global keys or exactly <opaque-guid>::<key>.
const _scopedBooleans = <String>{
  'follow_system_theme',
  'dark_mode',
  'smart_skip_enabled',
  'skip_intro',
  'skip_credits',
  'skip_recap',
  'skip_preview',
  'skip_commercial',
  'player_details_liquid_glass',
  'shell_frosted_glass',
  'donation_support_prompted',
  'donation_support_donated',
  'fly_narwhal_server_enabled',
  'player_auto_play',
  'player_force_h264',
  'player_force_sdr_color',
  'player_direct_link_cdn_range',
  'player_audio_passthrough',
  'danmaku_sync_playback_speed',
  'danmaku_debug',
  'danmaku_visible',
  'update.proxy_enabled',
  'update.include_prerelease',
  'update.auto_download',
};
const _scopedStrings = <String>{
  'navigation_display_mode',
  'ui_font_scale',
  'language',
  'episode_list_view_type',
  'custom_themes',
  'custom_theme_selected',
  'appearance_theme',
  'liquid_glass_tint',
  'fly_narwhal_server_base_url',
  'fly_narwhal_server_auth_code',
  'fly_narwhal_server_auth_code_meta',
  'player_quality_resolution',
  'player_netdisk_quality_resolution',
  'player_window_aspect_ratio',
  'player_decode_mode',
  'player_video_fill_mode_cache',
  'player_audio_output_device',
  'update.proxy_url',
};
const _scopedIntegers = <String>{
  'donation_support_last_prompt_seconds',
  'watch_time_seconds',
  'player_quality_bitrate',
  'update.schema_version',
  'update.last_successful_check_at',
  'update.legacy_last_check_at',
};
const _scopedReals = <String>{
  'sidebar_width',
  'player_volume',
  'player_speed',
  'danmaku_area',
  'danmaku_opacity',
  'danmaku_font_size',
  'danmaku_speed',
};
const _globalStrings = <String>{
  'auth_token',
  'base_url',
  'cookie_state',
  'login_history',
  'instance_id',
  'report_device_id',
  'fallback_device_id',
  'session.currentAccountId',
  'global.loginHistory',
  'global.fallbackDeviceId',
  'global.migration.kmp1.status',
  'global.migration.kmp1.report',
};

_PreferenceType? _typeForKey(String key) {
  if (_globalStrings.contains(key)) return _PreferenceType.string;
  if (key == 'schema.version') return _PreferenceType.integer;
  if (_isWindowComponent(key, 'main_window')) return _PreferenceType.real;
  if (const {
    'main_window_maximized',
    'player_window_maximized',
    'player_window_fullscreen',
    'global_settings_migrated',
    'video_download_disclaimer_accepted_v1',
  }.contains(key)) {
    return _PreferenceType.boolean;
  }
  // Dynamic keys whose complete structure is established by their writers.
  final parts = key.split('::');
  if (parts.length == 3 &&
      parts.first == 'libraryTitleBelow' &&
      parts[1].isNotEmpty &&
      parts[2].isNotEmpty) {
    return _PreferenceType.boolean;
  }
  if (parts.length == 2 &&
      parts.first == 'local_subtitle_picker_last_directory' &&
      parts.last.isNotEmpty) {
    return _PreferenceType.string;
  }
  // A dot could be part of another build namespace (e.g. dev.<guid>).
  // Leave ambiguous opaque IDs untouched rather than altering another scope.
  if (parts.length == 2 &&
      parts.first.trim().isNotEmpty &&
      parts.first == parts.first.trim() &&
      !parts.first.contains('.')) {
    key = parts.last;
  } else if (parts.length != 1) {
    return null;
  }
  if (_scopedBooleans.contains(key)) return _PreferenceType.boolean;
  if (_scopedStrings.contains(key)) return _PreferenceType.string;
  if (_scopedIntegers.contains(key)) return _PreferenceType.integer;
  if (_scopedReals.contains(key)) return _PreferenceType.real;
  if (RegExp(r'^player_cloud_play_mode_-?(0|[1-9][0-9]*)$').hasMatch(key)) {
    return _PreferenceType.string;
  }
  if (const {
    'carbon',
    'frostedGlass',
    'custom',
    'morandiRose',
    'morandiBlue',
    'morandiSage',
    'morandiMauve',
    'morandiCream',
    'morandiClay',
    'morandiTeal',
    'morandiTaupe',
  }.any((theme) => key == 'appearance_mode_$theme')) {
    return _PreferenceType.string;
  }
  if (const {
    'focusSearch',
    'togglePlayPause',
    'mute',
    'seekBackward',
    'seekForward',
    'volumeUp',
    'volumeDown',
    'toggleFullscreen',
    'exitFullscreen',
    'searchNext',
    'searchPrev',
    'searchSelect',
    'searchSwitchTab',
    'searchExit',
  }.any(
    (action) =>
        key == 'shortcut.$action.primary' ||
        key == 'shortcut.$action.secondary',
  )) {
    return _PreferenceType.string;
  }
  if (key == 'update.skipped_versions') return _PreferenceType.strings;
  if (_isWindowComponent(key, 'player_window') ||
      _isWindowComponent(key, 'pip_window')) {
    return _PreferenceType.real;
  }
  return null;
}

bool _isWindowComponent(String key, String window) => const [
  'width',
  'height',
  'center_x',
  'center_y',
  'left',
  'top',
].any((component) => key == '${window}_$component');
