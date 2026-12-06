import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/config_namespace.dart';

/// 把正式版（未加命名空间）的本地配置一次性复制到新的命名空间。
///
/// 本地开发/打包的客户端在首次使用独立命名空间时，如果机器上已有正式版的
/// 登录态与服务端配置，复制一份到新命名空间，避免开发者需要重新登录、
/// 重新填写 fnOS 服务端地址与飞鲸授权码。
///
/// 复制通过 [SharedPreferencesAsync] 直接读写原始键完成：它不受
/// `SharedPreferences.setPrefix` 影响，且与 legacy API 共用底层存储
/// （macOS 的 `NSUserDefaults`、Linux/Windows 的 `shared_preferences.json`）。
class LegacyConfigMigration {
  LegacyConfigMigration({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  /// legacy `SharedPreferences` 的默认键前缀。
  static const String _legacyPrefix = 'flutter.';

  /// 标记键，写入后不再重复复制。
  static const String _markerKeySuffix = 'legacy_config_migrated';

  /// 需要复制的全局键。
  static const Set<String> _copiedKeys = {
    'auth_token',
    'base_url',
    'cookie_state',
    'login_history',
    // 保留设备身份：授权码与 instance id 绑定，换 id 会让旧授权码报 4104。
    'instance_id',
    'report_device_id',
    'fallback_device_id',
    'fly_narwhal_server_enabled',
    'fly_narwhal_server_base_url',
    'fly_narwhal_server_auth_code',
    'fly_narwhal_server_auth_code_meta',
  };

  /// 飞鲸服务端相关键允许带 `<guid>::` 用户作用域。
  static const Set<String> _flyNarwhalKeys = {
    'fly_narwhal_server_enabled',
    'fly_narwhal_server_base_url',
    'fly_narwhal_server_auth_code',
    'fly_narwhal_server_auth_code_meta',
  };

  /// 把 legacy 配置复制到 [namespace]，返回复制的键数量。
  ///
  /// [namespace] 为正式版命名空间时不做任何事。已有标记时也直接返回。
  Future<int> copyInto(String namespace) async {
    final normalized = namespace.trim().toLowerCase();
    if (normalized == kReleaseConfigNamespace) return 0;

    final markerKey = '$_legacyPrefix$normalized.$_markerKeySuffix';
    if (await _preferences.getBool(markerKey) == true) return 0;

    final all = await _preferences.getAll();
    final targetPrefix = '$_legacyPrefix$normalized.';
    var copied = 0;

    for (final entry in all.entries) {
      final sourceKey = entry.key;
      if (!sourceKey.startsWith(_legacyPrefix)) continue;
      // 跳过其他命名空间自己的键（例如已存在的 flutter.dev.*）。
      if (sourceKey.startsWith(targetPrefix)) continue;

      final rawKey = sourceKey.substring(_legacyPrefix.length);
      if (!_shouldCopy(rawKey)) continue;

      final targetKey = '$targetPrefix$rawKey';
      if (all.containsKey(targetKey)) continue;

      final value = entry.value;
      if (value == null) continue;
      try {
        await _writeValue(targetKey, value);
        copied++;
      } catch (_) {
        // 单项类型不支持或写入失败时跳过，不阻断启动。
      }
    }

    await _preferences.setBool(markerKey, true);
    return copied;
  }

  static bool _shouldCopy(String rawKey) {
    if (_copiedKeys.contains(rawKey)) return true;
    final separator = rawKey.indexOf('::');
    if (separator <= 0) return false;
    return _flyNarwhalKeys.contains(rawKey.substring(separator + 2));
  }

  Future<void> _writeValue(String key, Object value) {
    if (value is String) return _preferences.setString(key, value);
    if (value is bool) return _preferences.setBool(key, value);
    if (value is int) return _preferences.setInt(key, value);
    if (value is double) return _preferences.setDouble(key, value);
    if (value is List<String>) return _preferences.setStringList(key, value);
    throw ArgumentError.value(value, 'value', 'Unsupported preference type');
  }
}
