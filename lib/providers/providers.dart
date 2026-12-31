import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:uuid/uuid.dart';

import 'dart:io';

import '../core/config/appearance_theme.dart';
import '../core/config/runtime_configuration.dart';
import '../core/config/secret_bridge_selector.dart';
import '../core/constants/app_constants.dart';
import '../core/identity/instance_id.dart';
import '../core/network/dio_client.dart';
import '../core/network/ssl/ssl_trust_manager.dart';
import '../core/network/ssl/ssl_trust_persistence.dart';
import '../core/network/ssl/ssl_trust_aware_file_service.dart';
import '../core/security/password_cipher.dart';
import '../core/utils/log/app_talker.dart';
import '../core/utils/log/error_log_exporter.dart';
import '../data/datasources/remote/fly_narwhal_remote_data_source.dart';
import '../data/datasources/remote/media_remote_data_source.dart';
import '../data/datasources/remote/video_download_remote_data_source.dart';
import '../data/datasources/remote/file_remote_data_source.dart';
import '../data/datasources/remote/subtitle_remote_data_source.dart';
import '../data/datasources/remote/tag_remote_data_source.dart';
import '../data/datasources/remote/user_remote_data_source.dart';
import '../data/models/user_info.dart';
import '../data/repositories/tag_repository_impl.dart';
import '../data/storage/account_settings_store.dart';
import '../data/storage/danmaku_cache_store.dart';
import '../data/storage/fly_narwhal_settings.dart';
import '../data/storage/thumbnail_sprite_cache.dart';
import '../data/models/fly_narwhal/index.dart';
import '../data/storage/login_history_password_service.dart';
import '../data/storage/player_settings_store.dart';
import '../data/storage/preferences_manager.dart';
import '../data/storage/shortcut_settings_store.dart';
import '../data/storage/user_settings_migrator.dart';
import '../domain/repositories/i_tag_repository.dart';
import '../l10n/generated/app_localizations.dart';
import '../services/watch_time_tracker.dart';
import '../ui/settings/app_language.dart';
import '../ui/shared/toast.dart';
import 'danmaku_controller.dart';
import 'danmu_source_config_controller.dart';
import 'fly_narwhal_client_auth.dart';
import 'fly_narwhal_connection_test_notifier.dart';
import 'smart_analysis_controller.dart';
import 'smart_analysis_status_controller.dart';
import 'gpu_decode_config_controller.dart';
import 'smart_skip_config_controller.dart';
import 'smart_skip_settings_controller.dart';
import 'skip_switches_controller.dart';
import 'season_analysis_status_controller.dart';
import 'episode_analysis_controller.dart';
import 'thumbnail/thumbnail_menu_controller.dart';
import 'thumbnail/player_thumbnail_controller.dart';
import 'thumbnail/thumbnail_scan_config_controller.dart';
import 'update_providers.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences not initialized');
});

final preferencesManagerProvider = Provider<PreferencesManager>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return PreferencesManager(prefs);
});

// 累计观看时长统计器：播放器在播放/暂停/退出时上报，用于达到阈值后
// 自动弹出「支持作者」弹框。
final watchTimeTrackerProvider = Provider<WatchTimeTracker>((ref) {
  return WatchTimeTracker(ref.watch(sharedPreferencesProvider));
});

final accountSettingsStoreProvider = Provider<AccountSettingsStore>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return AccountSettingsStore(prefs);
});

// 当前登录用户的 guid，未登录返回 null。设置项隔离、迁移统一依赖它。
final currentUserGuidProvider = Provider<String?>((ref) {
  final userInfo = ref.watch(userInfoProvider).valueOrNull;
  final guid = userInfo?.guid.trim();
  return (guid == null || guid.isEmpty) ? null : guid;
});

// 一次性把全局设置迁移到当前用户命名空间的协调器。
final userSettingsMigratorProvider = Provider<UserSettingsMigrator>((ref) {
  return UserSettingsMigrator(ref.watch(sharedPreferencesProvider));
});

// 挂载 userInfoProvider 监听：第一个成功登录的 guid 触发一次迁移（fire-and-forget）。
// 迁移标记位（global_settings_migrated）在协调器内部检查，后续用户不重复迁移。
final userGuidMigrationBootstrapperProvider = Provider<void>((ref) {
  final migrator = ref.watch(userSettingsMigratorProvider);
  ref.listen<AsyncValue<UserInfo?>>(userInfoProvider, (previous, next) {
    final prevGuid = previous?.valueOrNull?.guid.trim();
    final nextGuid = next.valueOrNull?.guid.trim();
    if (nextGuid == null || nextGuid.isEmpty) return;
    if (nextGuid == prevGuid) return;
    unawaited(migrator.migrateForUser(nextGuid));
  }, fireImmediately: true);
  return;
});

final runtimeConfigurationProvider = Provider<RuntimeConfiguration>((ref) {
  return NativeRuntimeConfiguration(resolveSecretBridge());
});

final errorLogExporterProvider = Provider<ErrorLogExporter>((ref) {
  return DesktopErrorLogExporter();
});

final passwordCipherProvider = Provider<PasswordCipher>((ref) {
  final configuration = ref.watch(runtimeConfigurationProvider);
  return PasswordCipher(configuration);
});

final loginHistoryPasswordServiceProvider =
    Provider<LoginHistoryPasswordService>((ref) {
      final passwordCipher = ref.watch(passwordCipherProvider);
      return LoginHistoryPasswordService(passwordCipher);
    });

final authRefreshProvider = StateProvider<int>((ref) => 0);

class SessionStateController {
  SessionStateController(this._ref);

  final Ref _ref;

  // Clear all persisted auth state and force router re-evaluation.
  Future<void> invalidateSession() async {
    _ref.read(userInfoProvider.notifier).clear();
    final prefs = _ref.read(preferencesManagerProvider);
    await prefs.clear();
    _ref.read(authRefreshProvider.notifier).state++;
  }
}

final sessionStateControllerProvider = Provider<SessionStateController>((ref) {
  return SessionStateController(ref);
});

final lastNavigationKeyProvider = StateProvider<String?>((ref) => null);
final navigationStackProvider =
    StateNotifierProvider<NavigationStackNotifier, List<String>>(
      (ref) => NavigationStackNotifier(),
    );

class NavigationStackNotifier extends StateNotifier<List<String>> {
  NavigationStackNotifier() : super(const []);

  /// The page the player was entered from. The player routes live outside the
  /// [ShellRoute] so they never reach the stack; remember the current top
  /// separately when navigating into the player so exiting the player can
  /// return to the originating page.
  String? playerSourcePath;

  void pushPath(String path) {
    if (path.isEmpty) return;
    if (state.isNotEmpty && state.last == path) return;
    final updated = [...state, path];
    if (updated.length > 20) {
      updated.removeAt(0);
    }
    state = updated;
  }

  String? leaveSettings() {
    final updated = [...state];
    while (updated.isNotEmpty) {
      final segments = Uri.parse(updated.last).pathSegments;
      if (segments.isEmpty || segments.first != 'settings') break;
      updated.removeLast();
    }
    state = updated;
    return updated.isEmpty ? null : updated.last;
  }

  String? pop() {
    if (state.length <= 1) return null;
    final updated = [...state]..removeLast();
    state = updated;
    return updated.isNotEmpty ? updated.last : null;
  }
}

/// Records the cast member clicked when entering the person detail page, so
/// returning to [mediaPath] can scroll the cast row back to that person.
/// Mirrors the fnOS Web behavior where the clicked actor id is carried by
/// the back-navigation route state.
class CastScrollReturnTarget {
  const CastScrollReturnTarget({
    required this.mediaPath,
    required this.personGuid,
  });

  /// URI string of the page the person was clicked from, e.g. `/movie/<guid>`.
  final String mediaPath;

  /// The person guid of the clicked cast member.
  final String personGuid;
}

final castScrollReturnTargetProvider = StateProvider<CastScrollReturnTarget?>(
  (ref) => null,
);

final dioClientProvider = Provider<DioClient>((ref) {
  final prefsManager = ref.watch(preferencesManagerProvider);
  return DioClient.withCallbacks(
    getToken: () => prefsManager.getToken() ?? '',
    getCookie: () => prefsManager.getCookie() ?? '',
    getBaseUrl: () => prefsManager.getBaseUrl() ?? '',
    persistSslTrustEntry: SslTrustPersistence.persist,
  );
});

/// Exposes the certificate-trust registry to the UI. The registry itself is a
/// singleton because it is consulted from the TLS handshake, where no `Ref`
/// exists.
final sslTrustManagerProvider = Provider<SslTrustManager>((ref) {
  return SslTrustManager.instance;
});

final tagRemoteDataSourceProvider = Provider<TagRemoteDataSource>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  return TagRemoteDataSource(dioClient);
});

final iTagRepositoryProvider = Provider<ITagRepository>((ref) {
  final remoteDataSource = ref.watch(tagRemoteDataSourceProvider);
  // Rebuild when the UI language changes so tag requests carry the matching
  // `lan` value and the language-keyed data source cache starts fresh.
  final language = ref.watch(
    settingsProvider.select((s) => AppLanguage.tagLanFromValue(s.language)),
  );
  return TagRepositoryImpl(remoteDataSource, language: language);
});

/// Download tasks share the authenticated media client.
final videoDownloadRemoteDataSourceProvider =
    Provider<VideoDownloadRemoteDataSource>((ref) {
      return VideoDownloadRemoteDataSource(ref.watch(dioClientProvider));
    });

final mediaRemoteDataSourceProvider = Provider<MediaRemoteDataSource>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  return MediaRemoteDataSource(dioClient);
});

// User remote data source provider
final userRemoteDataSourceProvider = Provider<UserRemoteDataSource>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  return UserRemoteDataSource(dioClient);
});

// File browsing remote data source provider
final fileRemoteDataSourceProvider = Provider<FileRemoteDataSource>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  return FileRemoteDataSource(dioClient);
});

// Subtitle search / download remote data source provider
final subtitleRemoteDataSourceProvider = Provider<SubtitleRemoteDataSource>((
  ref,
) {
  final dioClient = ref.watch(dioClientProvider);
  return SubtitleRemoteDataSource(dioClient);
});

final flyNarwhalSettingsProvider = Provider<FlyNarwhalSettings>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final userGuid = ref.watch(currentUserGuidProvider);
  return FlyNarwhalSettings(prefs, userGuid: userGuid);
});

final Provider<FlyNarwhalRemoteDataSource>
flyNarwhalRemoteDataSourceProvider = Provider<FlyNarwhalRemoteDataSource>((
  ref,
) {
  final prefsManager = ref.watch(preferencesManagerProvider);
  // Watched so the data source is rebuilt when the connection settings (or the
  // user scope they come from) change; the callbacks below read them live, so
  // a request never signs with a scope that was swapped out in between.
  ref.watch(flyNarwhalSettingsProvider);
  final runtimeConfiguration = ref.watch(runtimeConfigurationProvider);
  final clientVersionCache = ref.watch(_flyNarwhalClientVersionCacheProvider);
  DateTime? lastClientVersionToastAt;
  DateTime? lastAuthCodeToastAt;
  return FlyNarwhalRemoteDataSource(
    getToken: () => prefsManager.getToken() ?? '',
    getCookie: () => prefsManager.getCookie() ?? '',
    getFnBaseUrl: () => prefsManager.getBaseUrl() ?? '',
    getFlyNarwhalBaseUrl: () =>
        ref.read(flyNarwhalSettingsProvider).baseUrl ?? '',
    getFlyNarwhalServerEnabled: () =>
        ref.read(flyNarwhalSettingsProvider).enabled,
    getAuthCode: () => ref.read(flyNarwhalSettingsProvider).authCode ?? '',
    getClientVersion: () => clientVersionCache.value,
    getInstanceId: () => _ensureInstanceId(prefsManager),
    onClientVersionTooLow: (message) {
      // Polling loops would otherwise stack the same upgrade prompt.
      final now = DateTime.now();
      if (lastClientVersionToastAt != null &&
          now.difference(lastClientVersionToastAt!) <
              const Duration(seconds: 15)) {
        return;
      }
      lastClientVersionToastAt = now;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            message,
            type: ToastType.failed,
            category: 'fly-narwhal-client-version',
          );
    },
    onAuthCodeRejected: (code, message) {
      final now = DateTime.now();
      if (lastAuthCodeToastAt != null &&
          now.difference(lastAuthCodeToastAt!) < const Duration(seconds: 15)) {
        return;
      }
      lastAuthCodeToastAt = now;
      final l10n = lookupAppLocalizations(
        AppLanguage.localeFromValue(ref.read(settingsProvider).language),
      );
      final localized = switch (code) {
        ResponseCodes.authCodeInvalid => l10n.authCodeInvalid,
        ResponseCodes.authCodeExpired => l10n.authCodeExpired,
        ResponseCodes.authCodeDisabled => l10n.authCodeDisabled,
        ResponseCodes.authCodeDeviceMismatch => l10n.authCodeDeviceMismatch,
        ResponseCodes.authCodeRateLimited => l10n.authCodeRateLimited,
        ResponseCodes.authCodeReplayed => l10n.authCodeReplayed,
        ResponseCodes.authCodeReadOnly => l10n.authCodeReadOnly,
        ResponseCodes.authCodeLegacyDisabled => l10n.authCodeLegacyDisabled,
        _ => message,
      };
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            localized,
            type: ToastType.failed,
            category: 'fly-narwhal-auth-code',
          );
      // A read-only rejection may mean the admin changed the scope: refresh.
      if (code == ResponseCodes.authCodeReadOnly) {
        unawaited(ref.refresh(clientCodeInfoProbeProvider.future));
      }
    },
    onLegacyAuthMode: () {
      ref.read(flyNarwhalNewAuthSystemProvider.notifier).state = true;
    },
    onLegacyAuthStatus: (status) {
      if (status == null) return;
      ref.read(flyNarwhalLegacyAuthStatusProvider.notifier).state = status == 1
          ? LegacyAuthServerStatus.disabled
          : LegacyAuthServerStatus.allowed;
    },
    runtimeConfiguration: runtimeConfiguration,
  );
});

/// Returns the persisted instance id, generating and persisting one on first
/// use. The player context service does the same lazily, but activation can
/// happen before any playback, so the auth path must not depend on it.
String _ensureInstanceId(PreferencesManager prefsManager) {
  final existing = prefsManager.getInstanceId();
  if (existing != null && existing.isNotEmpty) {
    return existing;
  }
  final environment = resolveInstanceIdEnvironment();
  final generated = generateInstanceId(
    deviceSegment: environment.deviceSegment,
    platformSegment: environment.platformSegment,
    machineSegment: environment.machineSegment,
  );
  unawaited(prefsManager.saveInstanceId(generated));
  return generated;
}

final smartSkipConfigControllerProvider =
    StateNotifierProvider<SmartSkipConfigController, SmartSkipConfigState>((
      ref,
    ) {
      return SmartSkipConfigController(
        ref.watch(flyNarwhalRemoteDataSourceProvider),
        getL10n: () => lookupAppLocalizations(
          AppLanguage.localeFromValue(ref.read(settingsProvider).language),
        ),
      );
    });

final gpuDecodeConfigControllerProvider =
    StateNotifierProvider<GpuDecodeConfigController, GpuDecodeConfigState>((
      ref,
    ) {
      return GpuDecodeConfigController(
        ref.watch(flyNarwhalRemoteDataSourceProvider),
      );
    });

final danmuSourceConfigControllerProvider =
    StateNotifierProvider<DanmuSourceConfigController, DanmuSourceConfigState>((
      ref,
    ) {
      return DanmuSourceConfigController(
        ref.watch(flyNarwhalRemoteDataSourceProvider),
        getL10n: () => lookupAppLocalizations(
          AppLanguage.localeFromValue(ref.read(settingsProvider).language),
        ),
      );
    });

class _ClientVersionCache {
  String value = '';
}

// 版本头注入是同步的，这里提前把 APP_FULL_VERSION/pubspec 解析结果缓存成字符串。
final _flyNarwhalClientVersionCacheProvider = Provider<_ClientVersionCache>((
  ref,
) {
  final cache = _ClientVersionCache();
  ref
      .read(currentAppVersionProvider.future)
      .then((version) {
        cache.value = version;
      })
      .catchError((_) {});
  return cache;
});

final flyNarwhalConnectionTestProvider =
    StateNotifierProvider<
      FlyNarwhalConnectionTestNotifier,
      AsyncValue<String?>
    >((ref) {
      final dataSource = ref.watch(flyNarwhalRemoteDataSourceProvider);
      return FlyNarwhalConnectionTestNotifier(
        dataSource,
        () => lookupAppLocalizations(
          AppLanguage.localeFromValue(ref.read(settingsProvider).language),
        ),
      );
    });

final smartAnalysisControllerProvider =
    StateNotifierProvider<
      SmartAnalysisController,
      SmartAnalysisSubmissionState
    >((ref) {
      final flyNarwhalDataSource = ref.watch(
        flyNarwhalRemoteDataSourceProvider,
      );
      final mediaDataSource = ref.watch(mediaRemoteDataSourceProvider);
      return SmartAnalysisController(
        flyNarwhalDataSource,
        mediaDataSource,
        getL10n: () => lookupAppLocalizations(
          AppLanguage.localeFromValue(ref.read(settingsProvider).language),
        ),
        // These run outside the season page's lifetime (a submission can finish
        // long after the user navigated away), so they must not resurrect a season
        // whose page is gone.
        startSeasonPolling: (seasonGuid) {
          ref
              .read(seasonAnalysisStatusControllerProvider.notifier)
              .startForcedBackgroundPolling(seasonGuid);
        },
        // Draw the "准备中" status immediately after PREPARING is accepted,
        // before the slow episode collection and analyze submission.
        startSeasonPreparedPolling: (seasonGuid) {
          ref
              .read(seasonAnalysisStatusControllerProvider.notifier)
              .startBackgroundPolling(seasonGuid);
        },
        resolveUserGuid: () => ref.read(currentUserGuidProvider),
        // media/stream probe identifies the client like the player does (md5 of
        // the login token) when detecting netdisk/STRM media.
        resolveToken: () => ref.read(preferencesManagerProvider).getToken(),
        isLegacyLimited: () => ref.read(legacyAuthRestrictedProvider),
      );
    });

final smartAnalysisStatusControllerProvider =
    StateNotifierProvider<
      SmartAnalysisStatusController,
      SmartAnalysisStatusState
    >((ref) {
      final dataSource = ref.watch(flyNarwhalRemoteDataSourceProvider);
      final settings = ref.watch(flyNarwhalSettingsProvider);
      return SmartAnalysisStatusController(dataSource, settings);
    });

final smartSkipSettingsControllerProvider =
    StateNotifierProvider<SmartSkipSettingsController, SmartSkipSettingsState>((
      ref,
    ) {
      final controller = SmartSkipSettingsController(
        ref.watch(preferencesManagerProvider),
      );
      ref.listen<AsyncValue<UserInfo?>>(userInfoProvider, (previous, next) {
        controller.updateUserInfo(next.valueOrNull);
      }, fireImmediately: true);
      return controller;
    });

final skipSwitchesControllerProvider =
    StateNotifierProvider<SkipSwitchesController, SkipSwitchesState>((ref) {
      final controller = SkipSwitchesController(
        ref.watch(preferencesManagerProvider),
      );
      ref.listen<AsyncValue<UserInfo?>>(userInfoProvider, (previous, next) {
        controller.updateUserInfo(next.valueOrNull);
      }, fireImmediately: true);
      return controller;
    });

final seasonAnalysisStatusControllerProvider =
    StateNotifierProvider<
      SeasonAnalysisStatusController,
      Map<String, SeasonAnalysisStatusEntry>
    >((ref) {
      return SeasonAnalysisStatusController(
        ref.watch(flyNarwhalRemoteDataSourceProvider),
      );
    });

final episodeAnalysisControllerProvider =
    StateNotifierProvider<EpisodeAnalysisController, EpisodeAnalysisState>((
      ref,
    ) {
      return EpisodeAnalysisController(
        ref.watch(flyNarwhalRemoteDataSourceProvider),
      );
    });

final thumbnailSpriteCacheProvider = Provider<ThumbnailSpriteCache>((ref) {
  return ThumbnailSpriteCache();
});

final thumbnailMenuControllerProvider =
    StateNotifierProvider.family<
      ThumbnailMenuController,
      ThumbnailMenuState,
      String
    >((ref, guid) {
      return ThumbnailMenuController(
        ref.watch(flyNarwhalRemoteDataSourceProvider),
        ref.watch(flyNarwhalSettingsProvider),
        guid,
        isLegacyLimited: () => ref.read(legacyAuthRestrictedProvider),
      );
    });

/// Identifies the movie and its optional server-side thumbnail lookup path.
typedef PlayerThumbnailSource = ({String guid, String? filePath});

/// The last player leaving a movie releases its decoded sheets, not its files.
final playerThumbnailControllerProvider = StateNotifierProvider.autoDispose
    .family<PlayerThumbnailController, ThumbnailMetadata?, PlayerThumbnailSource>(
      (ref, source) {
        final controller = PlayerThumbnailController(
          ref.watch(flyNarwhalRemoteDataSourceProvider),
          ref.watch(flyNarwhalSettingsProvider),
          ref.watch(thumbnailSpriteCacheProvider),
          ThumbnailDecodedSheetCache(),
          source.guid,
        );
        unawaited(controller.init(filePath: source.filePath));
        return controller;
      },
    );

final thumbnailScanConfigControllerProvider =
    StateNotifierProvider<
      ThumbnailScanConfigController,
      ThumbnailScanConfigState
    >((ref) {
      return ThumbnailScanConfigController(
        ref.watch(flyNarwhalRemoteDataSourceProvider),
        getL10n: () => lookupAppLocalizations(
          AppLanguage.localeFromValue(ref.read(settingsProvider).language),
        ),
      );
    });

/// Drops the decoded sprite sheets of every live player controller.
void dropAllDecodedSpriteSheets(ProviderContainer container) {
  for (final element in container.getAllProviderElements()) {
    final provider = element.origin;
    final argument = provider.argument;
    if (provider.from != playerThumbnailControllerProvider ||
        argument is! PlayerThumbnailSource) {
      continue;
    }
    container
        .read(playerThumbnailControllerProvider(argument).notifier)
        .dropDecodedSheets();
  }
}

final danmakuCacheStoreProvider = Provider<DanmakuCacheStore>((ref) {
  return DanmakuCacheStore();
});

final danmakuControllerProvider =
    StateNotifierProvider<DanmakuController, DanmakuState>((ref) {
      final dataSource = ref.watch(flyNarwhalRemoteDataSourceProvider);
      final settingsManager = ref.watch(playerSettingsManagerProvider);
      final controller = DanmakuController(
        dataSource,
        settingsManager,
        () {
          final settings = ref.read(settingsProvider);
          return settings.flyNarwhalServerEnabled &&
              settings.flyNarwhalServerBaseUrl.isNotEmpty &&
              settings.hasFlyNarwhalAuthCode;
        },
        ref.watch(danmakuCacheStoreProvider),
      );
      ref.listen<SettingsState>(settingsProvider, (previous, next) {
        final wasAvailable =
            previous != null &&
            previous.flyNarwhalServerEnabled &&
            previous.flyNarwhalServerBaseUrl.isNotEmpty &&
            previous.hasFlyNarwhalAuthCode;
        final isAvailable =
            next.flyNarwhalServerEnabled &&
            next.flyNarwhalServerBaseUrl.isNotEmpty &&
            next.hasFlyNarwhalAuthCode;
        if (wasAvailable && !isAvailable) {
          controller.clear();
        }
      });
      return controller;
    });

class CustomAppearance {
  const CustomAppearance({
    required this.id,
    required this.path,
    required this.name,
    this.blur = 50,
    this.opacity = 50,
    this.useGlass = false,
    this.accent,
    this.mode = AppearanceMode.system,
  });
  final String id, path, name;
  final double blur, opacity;
  final AppearanceMode mode;

  /// Enables glass surfaces for this background only.
  final bool useGlass;

  /// Null preserves the original Fluent blue swatch.
  final ui.Color? accent;

  CustomAppearance copyWith({
    bool? useGlass,
    ui.Color? accent,
    double? blur,
    double? opacity,
    AppearanceMode? mode,
  }) => CustomAppearance(
    useGlass: useGlass ?? this.useGlass,
    accent: accent ?? this.accent,
    id: id,
    path: path,
    name: name,
    blur: blur ?? this.blur,
    opacity: opacity ?? this.opacity,
    mode: mode ?? this.mode,
  );
  Map<String, Object> toJson() => {
    'id': id,
    'path': path,
    'name': name,
    'useGlass': useGlass,
    if (accent != null) 'accent': accent!.toARGB32(),
    'blur': blur,
    'opacity': opacity,
    'mode': mode.name,
  };
  static List<CustomAppearance> decode(String? input) {
    if (input == null) return [];
    try {
      return (jsonDecode(input) as List)
          .whereType<Map<String, dynamic>>()
          .map(
            (x) => CustomAppearance(
              id: x['id'] as String,
              useGlass: x['useGlass'] == true,
              accent: switch (x['accent']) {
                int value when value >= 0xff000000 && value <= 0xffffffff =>
                  ui.Color(value),
                _ => null,
              },
              path: x['path'] as String,
              name: x['name'] as String,
              blur: ((x['blur'] as num?)?.toDouble() ?? 50).clamp(0, 100),
              opacity: ((x['opacity'] as num?)?.toDouble() ?? 50).clamp(0, 100),
              mode: AppearanceMode.fromStored(
                x['mode'] as String?,
                AppearanceMode.system,
              ),
            ),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }
}

class SettingsState {
  final bool followSystemTheme;
  final bool darkMode;
  final String navigationDisplayMode;
  final String uiFontScale;
  final String language;
  final bool flyNarwhalServerEnabled;
  final String flyNarwhalServerBaseUrl;
  final bool hasFlyNarwhalAuthCode;
  final bool playerDetailsLiquidGlass;
  final bool videoDebugEnabled;
  final bool shellFrostedGlass;
  final AppearanceTheme appearanceTheme;
  final List<CustomAppearance> customThemes;
  final String? selectedCustomId;
  CustomAppearance? get selectedCustom =>
      customThemes.where((x) => x.id == selectedCustomId).firstOrNull;
  final AppearanceMode? carbonMode;
  final AppearanceMode? frostedMode;
  final Map<AppearanceTheme, AppearanceMode> themeModes;
  final double liquidGlassTint;

  AppearanceMode modeFor(AppearanceTheme theme) {
    if (theme == AppearanceTheme.custom) {
      return selectedCustom?.mode ?? AppearanceMode.system;
    }
    if (!theme.supportsMode) {
      return theme.isFixedLight ? AppearanceMode.light : AppearanceMode.dark;
    }
    if (theme.isMorandi) return themeModes[theme] ?? AppearanceMode.system;
    final legacyMode = followSystemTheme
        ? AppearanceMode.system
        : darkMode
        ? AppearanceMode.dark
        : AppearanceMode.light;
    return (theme == AppearanceTheme.frostedGlass ? frostedMode : carbonMode) ??
        legacyMode;
  }

  AppearanceMode get appearanceMode => modeFor(appearanceTheme);

  final List<SslTrustEntry> sslWhitelist;

  const SettingsState({
    required this.followSystemTheme,
    required this.darkMode,
    required this.navigationDisplayMode,
    required this.uiFontScale,
    required this.language,
    required this.flyNarwhalServerEnabled,
    required this.flyNarwhalServerBaseUrl,
    required this.hasFlyNarwhalAuthCode,
    this.playerDetailsLiquidGlass = true,
    this.videoDebugEnabled = false,
    this.shellFrostedGlass = true,
    this.appearanceTheme = AppearanceTheme.carbon,
    this.customThemes = const [],
    this.selectedCustomId,
    this.carbonMode,
    this.frostedMode,
    this.themeModes = const {},
    this.liquidGlassTint = LiquidGlassTint.standard,
    this.sslWhitelist = const <SslTrustEntry>[],
  });

  // Whether the FlyNarwhal server is fully configured and ready to use
  bool get isFlyNarwhalServerAvailable {
    return flyNarwhalServerEnabled &&
        flyNarwhalServerBaseUrl.isNotEmpty &&
        hasFlyNarwhalAuthCode;
  }

  SettingsState copyWith({
    bool? followSystemTheme,
    bool? darkMode,
    String? navigationDisplayMode,
    String? uiFontScale,
    String? language,
    bool? flyNarwhalServerEnabled,
    String? flyNarwhalServerBaseUrl,
    bool? hasFlyNarwhalAuthCode,
    bool? playerDetailsLiquidGlass,
    bool? videoDebugEnabled,
    bool? shellFrostedGlass,
    AppearanceTheme? appearanceTheme,
    List<CustomAppearance>? customThemes,
    String? selectedCustomId,
    bool clearSelectedCustom = false,
    AppearanceMode? carbonMode,
    AppearanceMode? frostedMode,
    Map<AppearanceTheme, AppearanceMode>? themeModes,
    double? liquidGlassTint,
    List<SslTrustEntry>? sslWhitelist,
  }) {
    return SettingsState(
      followSystemTheme: followSystemTheme ?? this.followSystemTheme,
      darkMode: darkMode ?? this.darkMode,
      navigationDisplayMode:
          navigationDisplayMode ?? this.navigationDisplayMode,
      uiFontScale: uiFontScale ?? this.uiFontScale,
      language: language ?? this.language,
      flyNarwhalServerEnabled:
          flyNarwhalServerEnabled ?? this.flyNarwhalServerEnabled,
      flyNarwhalServerBaseUrl:
          flyNarwhalServerBaseUrl ?? this.flyNarwhalServerBaseUrl,
      hasFlyNarwhalAuthCode:
          hasFlyNarwhalAuthCode ?? this.hasFlyNarwhalAuthCode,
      playerDetailsLiquidGlass:
          playerDetailsLiquidGlass ?? this.playerDetailsLiquidGlass,
      videoDebugEnabled: videoDebugEnabled ?? this.videoDebugEnabled,
      shellFrostedGlass: shellFrostedGlass ?? this.shellFrostedGlass,
      appearanceTheme: appearanceTheme ?? this.appearanceTheme,
      customThemes: customThemes ?? this.customThemes,
      selectedCustomId: clearSelectedCustom
          ? null
          : selectedCustomId ?? this.selectedCustomId,
      carbonMode: carbonMode ?? this.carbonMode,
      frostedMode: frostedMode ?? this.frostedMode,
      themeModes: themeModes ?? this.themeModes,
      liquidGlassTint: liquidGlassTint ?? this.liquidGlassTint,
      sslWhitelist: sslWhitelist ?? this.sslWhitelist,
    );
  }
}

class SettingsNotifier extends StateNotifier<SettingsState> {
  SettingsNotifier(this._prefs, this._flyNarwhalSettings, {String? userGuid})
    : _userGuid = PreferencesManager.normalizeGuid(userGuid),
      super(
        SettingsState(
          followSystemTheme: _prefs.getFollowSystemTheme(userGuid: userGuid),
          darkMode: _prefs.getDarkMode(userGuid: userGuid),
          navigationDisplayMode: _prefs.getNavigationDisplayMode(
            userGuid: userGuid,
          ),
          uiFontScale: _prefs.getUiFontScale(userGuid: userGuid),
          language: _prefs.getLanguage(userGuid: userGuid),
          flyNarwhalServerEnabled: _flyNarwhalSettings.enabled,
          flyNarwhalServerBaseUrl: _flyNarwhalSettings.baseUrl?.trim() ?? '',
          hasFlyNarwhalAuthCode:
              _flyNarwhalSettings.authCode?.trim().isNotEmpty ?? false,
          playerDetailsLiquidGlass: _prefs.getPlayerDetailsLiquidGlass(
            userGuid: userGuid,
          ),
          videoDebugEnabled: _prefs.getVideoDebugEnabled(userGuid: userGuid),
          shellFrostedGlass: _prefs.getShellFrostedGlass(userGuid: userGuid),
          appearanceTheme: _initialAppearance(_prefs, userGuid),
          customThemes: CustomAppearance.decode(
            _prefs.getCustomThemes(userGuid),
          ),
          selectedCustomId: _prefs.getSelectedCustomTheme(userGuid),
          carbonMode: _loadAppearanceMode(
            _prefs,
            AppearanceTheme.carbon,
            userGuid,
          ),
          frostedMode: _loadAppearanceMode(
            _prefs,
            AppearanceTheme.frostedGlass,
            userGuid,
          ),
          themeModes: {
            for (final theme in AppearanceTheme.values.where(
              (t) => t.isMorandi,
            ))
              theme: ?_loadAppearanceMode(_prefs, theme, userGuid),
          },
          liquidGlassTint: _prefs.getLiquidGlassTint(userGuid),
          sslWhitelist: SslTrustManager.instance.persistedEntries.toList(),
        ),
      ) {
    // 首次运行（该作用域无语言记录）时固化系统语言推断结果，
    // 使后续系统语言变化不再影响已确定的界面语言。
    if (!_prefs.hasStoredLanguage(userGuid: _userGuid)) {
      unawaited(_prefs.saveLanguage(state.language, userGuid: _userGuid));
    }
  }

  final PreferencesManager _prefs;
  final FlyNarwhalSettings _flyNarwhalSettings;
  final String? _userGuid;

  static AppearanceTheme _initialAppearance(
    PreferencesManager prefs,
    String? guid,
  ) {
    final theme = AppearanceTheme.resolve(
      prefs.getAppearanceTheme(guid),
      macOS: supportsFrostedGlass,
      legacyGlass: prefs.hadFrostedGlassEnabled(guid),
    );
    if (theme == AppearanceTheme.custom) {
      final selected = prefs.getSelectedCustomTheme(guid);
      if (!CustomAppearance.decode(prefs.getCustomThemes(guid))
          .any((x) => x.id == selected)) {
        return AppearanceTheme.carbon;
      }
    }
    return theme;
  }

  Future<void> _customWrites = Future.value();
  Future<void> _saveCustomThemes(String guid, List<CustomAppearance> themes) {
    final encoded = jsonEncode(themes.map((x) => x.toJson()).toList());
    _customWrites = _customWrites
        .catchError((_) {})
        .then((_) => _prefs.saveCustomThemes(encoded, guid));
    return _customWrites;
  }

  static AppearanceMode? _loadAppearanceMode(
    PreferencesManager prefs,
    AppearanceTheme theme,
    String? guid,
  ) {
    final stored = prefs.getAppearanceMode(theme.name, guid);
    return AppearanceMode.values
        .where((mode) => mode.name == stored)
        .firstOrNull;
  }

  Future<void> _appearanceWrites = Future.value();

  Future<void> setAppearanceTheme(AppearanceTheme theme) async {
    final guid = _userGuid;
    if (guid == null ||
        !AppearanceTheme.available(macOS: supportsFrostedGlass)
            .contains(theme)) {
      return;
    }
    state = state.copyWith(appearanceTheme: theme);
    _appearanceWrites = _appearanceWrites
        .catchError((_) {})
        .then((_) => _prefs.saveAppearanceTheme(theme.name, guid));
    await _appearanceWrites;
  }

  Future<void> setAppearanceMode(AppearanceMode mode) async {
    final guid = _userGuid;
    final theme = state.appearanceTheme;
    if (guid == null || !theme.supportsMode) return;
    if (theme == AppearanceTheme.custom) {
      final current = state.selectedCustom;
      if (current == null) return;
      await _updateCustom(current.copyWith(mode: mode));
      return;
    }
    state = theme.isMorandi
        ? state.copyWith(themeModes: {...state.themeModes, theme: mode})
        : theme == AppearanceTheme.frostedGlass
        ? state.copyWith(frostedMode: mode)
        : state.copyWith(carbonMode: mode);
    await _prefs.saveAppearanceMode(theme.name, mode.name, guid);
  }

  Future<void> setLiquidGlassTint(double value) async {
    final userGuid = _userGuid;
    if (userGuid == null) return;
    final tint = LiquidGlassTint.clamp(value);
    state = state.copyWith(liquidGlassTint: tint);
    await _prefs.saveLiquidGlassTint(tint, userGuid);
  }

  Future<void> _updateCustom(CustomAppearance value) async {
    final guid = _userGuid;
    if (guid == null) return;
    final themes = [
      for (final x in state.customThemes)
        if (x.id == value.id) value else x,
    ];
    state = state.copyWith(customThemes: themes);
    await _saveCustomThemes(guid, themes);
  }

  /// Changes glass surfaces for the selected background.
  Future<void> setCustomGlass(bool enabled) async {
    final theme = state.selectedCustom;
    if (theme != null) await _updateCustom(theme.copyWith(useGlass: enabled));
  }

  /// Saves an opaque accent for the selected background.
  Future<void> setCustomAccent(ui.Color color) async {
    final theme = state.selectedCustom;
    if (theme != null)
      await _updateCustom(theme.copyWith(accent: color.withAlpha(255)));
  }

  Future<void> setCustomBlur(double value) async {
    final theme = state.selectedCustom;
    if (theme != null) {
      await _updateCustom(theme.copyWith(blur: value.clamp(0, 100)));
    }
  }

  Future<void> setCustomOpacity(double value) async {
    final theme = state.selectedCustom;
    if (theme != null) {
      await _updateCustom(theme.copyWith(opacity: value.clamp(0, 100)));
    }
  }

  Future<void> selectCustomTheme(String id) async {
    final guid = _userGuid;
    if (guid == null || !state.customThemes.any((x) => x.id == id)) return;
    state = state.copyWith(
      appearanceTheme: AppearanceTheme.custom,
      selectedCustomId: id,
    );
    _appearanceWrites = _appearanceWrites.catchError((_) {}).then((_) async {
      await _prefs.saveSelectedCustomTheme(id, guid);
      await _prefs.saveAppearanceTheme(AppearanceTheme.custom.name, guid);
    });
    await _appearanceWrites;
  }

  /// Removes an imported background without touching the original image.
  Future<void> deleteCustomTheme(String id) async {
    final guid = _userGuid;
    final image = state.customThemes.where((x) => x.id == id).firstOrNull;
    if (guid == null || image == null) return;
    final selected = state.selectedCustomId == id;
    final active = selected && state.appearanceTheme == AppearanceTheme.custom;
    final themes = state.customThemes.where((x) => x.id != id).toList();
    state = state.copyWith(
      customThemes: themes,
      clearSelectedCustom: selected,
      appearanceTheme: active ? AppearanceTheme.carbon : state.appearanceTheme,
    );
    if (selected) {
      _appearanceWrites = _appearanceWrites.catchError((_) {}).then((_) async {
        if (active)
          await _prefs.saveAppearanceTheme(AppearanceTheme.carbon.name, guid);
        await _prefs.saveSelectedCustomTheme(null, guid);
      });
    }
    await Future.wait([_appearanceWrites, _saveCustomThemes(guid, themes)]);
    if (p.basename(image.path) != id ||
        p.basename(p.dirname(image.path)) != 'appearance_images' ||
        id == '.' ||
        id == '..')
      return;
    try {
      final dir = await getApplicationSupportDirectory();
      if (image.path == p.join(dir.path, 'appearance_images', id)) {
        await File(image.path).delete();
      }
    } on FileSystemException {
      // The imported copy may already have been removed outside the app.
    }
  }

  Future<void> addCustomImages(List<XFile> files) async {
    final guid = _userGuid;
    if (guid == null) return;
    final dir = Directory(
      p.join(
        (await getApplicationSupportDirectory()).path,
        'appearance_images',
      ),
    );
    await dir.create(recursive: true);
    for (final file in files) {
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      codec.dispose();
      final id = const Uuid().v4();
      final path = p.join(dir.path, id);
      await File(path).writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      final theme = CustomAppearance(id: id, path: path, name: file.name);
      final themes = [...state.customThemes, theme];
      state = state.copyWith(customThemes: themes);
      await _saveCustomThemes(guid, themes);
      if (!mounted) return;
      await selectCustomTheme(id);
    }
  }

  Future<void> setFollowSystemTheme(bool value) async {
    await _prefs.saveFollowSystemTheme(value, userGuid: _userGuid);
    state = state.copyWith(followSystemTheme: value);
  }

  Future<void> setDarkMode(bool value) async {
    await _prefs.saveDarkMode(value, userGuid: _userGuid);
    state = state.copyWith(darkMode: value);
  }

  Future<void> setNavigationDisplayMode(String value) async {
    await _prefs.saveNavigationDisplayMode(value, userGuid: _userGuid);
    state = state.copyWith(navigationDisplayMode: value);
  }

  Future<void> setPlayerDetailsLiquidGlass(bool value) async {
    await _prefs.savePlayerDetailsLiquidGlass(value, userGuid: _userGuid);
    state = state.copyWith(playerDetailsLiquidGlass: value);
  }

  Future<void> setShellFrostedGlass(bool value) async {
    final userGuid = _userGuid;
    if (userGuid == null) return;
    await _prefs.saveShellFrostedGlass(value, userGuid: userGuid);
    if (mounted) state = state.copyWith(shellFrostedGlass: value);
  }

  Future<void> setVideoDebugEnabled(bool value) async {
    await _prefs.saveVideoDebugEnabled(value, userGuid: _userGuid);
    if (mounted) state = state.copyWith(videoDebugEnabled: value);
  }

  Future<void> setUiFontScale(String value) async {
    await _prefs.saveUiFontScale(value, userGuid: _userGuid);
    state = state.copyWith(uiFontScale: value);
  }

  Future<void> setLanguage(String value) async {
    await _prefs.saveLanguage(value, userGuid: _userGuid);
    state = state.copyWith(language: value);
  }

  Future<void> setFlyNarwhalServerEnabled(bool value) async {
    await _flyNarwhalSettings.setEnabled(value);
    state = state.copyWith(flyNarwhalServerEnabled: value);
  }

  Future<void> setFlyNarwhalServerBaseUrl(String value) async {
    final normalizedBaseUrl = value.trim();
    await _flyNarwhalSettings.setBaseUrl(normalizedBaseUrl);
    state = state.copyWith(flyNarwhalServerBaseUrl: normalizedBaseUrl);
  }

  Future<void> setFlyNarwhalAuthCode(String value) async {
    final normalizedAuthCode = value.trim();
    await _flyNarwhalSettings.setAuthCode(normalizedAuthCode);
    state = state.copyWith(
      hasFlyNarwhalAuthCode: normalizedAuthCode.isNotEmpty,
    );
  }

  String getFlyNarwhalAuthCode() {
    return _flyNarwhalSettings.authCode ?? '';
  }

  /// Forgets a trusted certificate so the next request to that host is verified
  /// again. Updates the live manager too, otherwise the change would not take
  /// effect until restart.
  Future<void> removeSslWhitelistEntry(SslTrustEntry entry) async {
    SslTrustManager.instance.remove(entry);
    await SslTrustPersistence.remove(entry);
    state = state.copyWith(
      sslWhitelist: SslTrustManager.instance.persistedEntries.toList(),
    );
  }

  /// Forgets every trusted certificate.
  Future<void> clearSslWhitelist() async {
    SslTrustManager.instance.clear();
    await SslTrustPersistence.clear();
    state = state.copyWith(sslWhitelist: const <SslTrustEntry>[]);
  }

  bool get isFlyNarwhalServerAvailable {
    return state.flyNarwhalServerEnabled &&
        state.flyNarwhalServerBaseUrl.isNotEmpty &&
        state.hasFlyNarwhalAuthCode;
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, SettingsState>(
  (ref) {
    final prefs = ref.watch(preferencesManagerProvider);
    final flyNarwhalSettings = ref.watch(flyNarwhalSettingsProvider);
    final userGuid = ref.watch(currentUserGuidProvider);
    return SettingsNotifier(prefs, flyNarwhalSettings, userGuid: userGuid);
  },
);

class UserInfoNotifier extends StateNotifier<AsyncValue<UserInfo?>> {
  UserInfoNotifier(this._prefs, this._dataSource, this._invalidateSession)
    : super(const AsyncValue.data(null));

  final PreferencesManager _prefs;
  final UserRemoteDataSource _dataSource;
  final Future<void> Function() _invalidateSession;

  // Load user info only when the current session is authenticated.
  Future<void> loadUserInfo({bool force = false}) async {
    final token = _prefs.getToken();
    final baseUrl = _prefs.getBaseUrl();
    final isLoggedIn =
        token != null &&
        token.isNotEmpty &&
        baseUrl != null &&
        baseUrl.isNotEmpty;
    if (!isLoggedIn) {
      state = const AsyncValue.data(null);
      return;
    }

    if (!force) {
      if (state is AsyncLoading<UserInfo?>) {
        return;
      }
      if (state.valueOrNull != null) {
        return;
      }
    }

    state = const AsyncValue.loading();
    try {
      final result = await _dataSource.getUserInfo();
      state = AsyncValue.data(result.getOrThrow());
    } catch (_) {
      // Any user-info failure invalidates the local session and returns to login,
      // mirroring KMP LoginStateManager behavior.
      await _invalidateSession();
      state = const AsyncValue.data(null);
    }
  }

  // Clear cached user info without triggering a new request.
  void clear() {
    state = const AsyncValue.data(null);
  }
}

final userInfoProvider =
    StateNotifierProvider<UserInfoNotifier, AsyncValue<UserInfo?>>((ref) {
      final prefs = ref.watch(preferencesManagerProvider);
      final dataSource = ref.watch(userRemoteDataSourceProvider);
      return UserInfoNotifier(
        prefs,
        dataSource,
        ref.read(sessionStateControllerProvider).invalidateSession,
      );
    });

const _imageCacheKey = 'fly_narwhal_memory_cache';

final imageCacheManagerProvider = Provider<CacheManager>((ref) {
  const maxCacheBytes = 300 * 1024 * 1024;
  const maxCacheObjects = 100;
  return CacheManager(
    Config(
      _imageCacheKey,
      maxNrOfCacheObjects: maxCacheObjects,
      repo: _InMemoryCacheInfoRepository(
        maxObjects: maxCacheObjects,
        maxBytes: maxCacheBytes,
      ),
      fileSystem: IOFileSystem(_imageCacheKey),
      // Posters load over their own HttpClient, so they need the certificate
      // trust list applied here too.
      fileService: SslTrustAwareFileService(),
    ),
  );
});

/// Wipes every cached poster from disk.
///
/// [CacheManager.emptyCache] only removes files it can find through the cache
/// info repository, and this app indexes objects in memory alone, so after a
/// restart that repository is empty and the call deletes nothing. The cache
/// directory is therefore removed directly.
Future<void> clearImageCache(CacheManager cacheManager) async {
  await cacheManager.emptyCache();
  final directory = Directory(
    p.join((await getTemporaryDirectory()).path, _imageCacheKey),
  );
  if (await directory.exists()) {
    await directory.delete(recursive: true);
  }
}

class LoggingCacheManager extends CacheManager {
  LoggingCacheManager(super.config);

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    final resolvedKey = key ?? url;
    final cacheFile = await getFileFromCache(resolvedKey);
    final now = DateTime.now();
    if (cacheFile == null) {
      _logCacheDecision('network', url, resolvedKey, cacheFile);
    } else if (cacheFile.validTill.isBefore(now)) {
      _logCacheDecision('stale_network', url, resolvedKey, cacheFile);
    } else {
      _logCacheDecision('cache', url, resolvedKey, cacheFile);
    }
    yield* super.getFileStream(
      url,
      key: resolvedKey,
      headers: headers,
      withProgress: withProgress,
    );
  }

  void _logCacheDecision(
    String source,
    String url,
    String key,
    FileInfo? cacheFile,
  ) {
    final size = cacheFile?.file.lengthSync();
    final validTill = cacheFile?.validTill.toIso8601String();
    AppTalker.info(
      'ImageCache',
      'source=$source url=$url key=$key size=${size ?? '-'} validTill=${validTill ?? '-'}',
    );
  }
}

class _InMemoryCacheInfoRepository implements CacheInfoRepository {
  _InMemoryCacheInfoRepository({
    required this.maxObjects,
    required this.maxBytes,
  });

  final int maxObjects;
  final int maxBytes;
  final Map<String, CacheObject> _cacheObjects = {};
  final Map<int, CacheObject> _cacheObjectsById = {};
  int _nextId = 0;

  @override
  Future<CacheObject?> get(String url) {
    return Future.value(_cacheObjects[url]);
  }

  @override
  Future<List<CacheObject>> getAllObjects() async {
    return _cacheObjects.values.toList();
  }

  @override
  Future<List<CacheObject>> getObjectsOverCapacity(int capacity) async {
    final entries = _cacheObjects.values.toList()
      ..sort((a, b) => _touchedAt(a).compareTo(_touchedAt(b)));

    final toRemove = <CacheObject>[];
    var totalBytes = _totalBytes(entries);
    while (entries.length > maxObjects || totalBytes > maxBytes) {
      final removed = entries.removeAt(0);
      toRemove.add(removed);
      totalBytes -= removed.length ?? 0;
    }
    return toRemove;
  }

  @override
  Future<List<CacheObject>> getOldObjects(Duration maxAge) async {
    final threshold = DateTime.now().subtract(maxAge);
    return _cacheObjects.values
        .where((object) => _touchedAt(object).isBefore(threshold))
        .toList();
  }

  @override
  Future<CacheObject> insert(
    CacheObject cacheObject, {
    bool setTouchedToNow = true,
  }) async {
    final id = ++_nextId;
    final stored = _withId(cacheObject, id, setTouchedToNow: setTouchedToNow);
    _cacheObjects[stored.key] = stored;
    _cacheObjectsById[id] = stored;
    return stored;
  }

  @override
  Future<int> update(
    CacheObject cacheObject, {
    bool setTouchedToNow = true,
  }) async {
    final id = cacheObject.id;
    if (id == null || !_cacheObjectsById.containsKey(id)) {
      return 0;
    }
    final stored = _withId(cacheObject, id, setTouchedToNow: setTouchedToNow);
    _cacheObjects[stored.key] = stored;
    _cacheObjectsById[id] = stored;
    return 1;
  }

  @override
  Future updateOrInsert(CacheObject cacheObject) async {
    final id = cacheObject.id;
    if (id == null || !_cacheObjectsById.containsKey(id)) {
      return insert(cacheObject);
    }
    return update(cacheObject);
  }

  @override
  Future<int> delete(int id) async {
    final cacheObject = _cacheObjectsById.remove(id);
    if (cacheObject == null) {
      return 0;
    }
    _cacheObjects.remove(cacheObject.key);
    return 1;
  }

  @override
  Future<int> deleteAll(Iterable<int> ids) async {
    var deleted = 0;
    for (final id in ids) {
      deleted += await delete(id);
    }
    return deleted;
  }

  @override
  Future<bool> open() async {
    return true;
  }

  @override
  Future<bool> close() async {
    return true;
  }

  @override
  Future<void> deleteDataFile() async {
    _cacheObjects.clear();
    _cacheObjectsById.clear();
  }

  @override
  Future<bool> exists() async {
    return _cacheObjects.isNotEmpty;
  }

  DateTime _touchedAt(CacheObject cacheObject) {
    return cacheObject.touched ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  int _totalBytes(List<CacheObject> objects) {
    var total = 0;
    for (final object in objects) {
      total += object.length ?? 0;
    }
    return total;
  }

  CacheObject _withId(
    CacheObject cacheObject,
    int id, {
    required bool setTouchedToNow,
  }) {
    final map = cacheObject.toMap(setTouchedToNow: setTouchedToNow);
    map[CacheObject.columnId] = id;
    return CacheObject.fromMap(map);
  }
}

// Player settings manager provider
final playerSettingsManagerProvider = Provider<PlayerSettingsManager>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final userGuid = ref.watch(currentUserGuidProvider);
  return PlayerSettingsManager(prefs, userGuid: userGuid);
});

final shortcutSettingsStoreProvider = Provider<ShortcutSettingsStore>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final userGuid = ref.watch(currentUserGuidProvider);
  return ShortcutSettingsStore(prefs, userGuid: userGuid);
});
