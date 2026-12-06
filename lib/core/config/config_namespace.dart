/// 构建期配置命名空间。
///
/// 本地开发/本地打包的客户端与正式发布版共用同一份 `SharedPreferences`
/// 存储（macOS 的 `NSUserDefaults`、Linux/Windows 的 `shared_preferences.json`），
/// 键名相同会导致服务端地址、登录态与授权码互相覆盖。
///
/// 这里通过 `SharedPreferences.setPrefix` 给整个偏好存储加命名空间前缀：
///
/// - `release`：不设置前缀，沿用插件默认的 `flutter.`，与现有正式版数据兼容；
/// - 其他值（默认 `dev`）：所有键都加上 `flutter.<namespace>.` 前缀，
///   与正式版完全隔离。
const String kConfigNamespaceDefine = String.fromEnvironment(
  'FLY_NARWHAL_CONFIG_NAMESPACE',
);

/// 正式发布版使用的命名空间。它不改变键名，因此升级后数据原样保留。
const String kReleaseConfigNamespace = 'release';

/// 未显式传入 `--dart-define` 时使用的命名空间。
const String kDefaultConfigNamespace = 'dev';

/// 解析构建期配置命名空间。
///
/// 未传入（或只有空白）时返回 [kDefaultConfigNamespace]。命名空间大小写不敏感，
/// 统一转为小写。
String resolveConfigNamespace({String raw = kConfigNamespaceDefine}) {
  final normalized = raw.trim().toLowerCase();
  return normalized.isEmpty ? kDefaultConfigNamespace : normalized;
}

/// 返回该命名空间对应的 `SharedPreferences` 前缀。
///
/// 正式发布版返回 `null`，表示不调用 `setPrefix`、沿用插件默认前缀。
String? preferencesPrefixForNamespace(String namespace) {
  final normalized = namespace.trim().toLowerCase();
  if (normalized == kReleaseConfigNamespace) return null;
  return 'flutter.$normalized.';
}
