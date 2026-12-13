import 'dart:io' show Directory, Platform, exit, pid;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../core/window/player_shutdown.dart';
import '../core/constants/app_constants.dart';
import '../core/utils/log/app_talker.dart';
import '../core/window/app_shutdown.dart';
import '../data/datasources/remote/fly_narwhal_server_release_data_source.dart';
import '../data/datasources/remote/github_release_data_source.dart';
import '../data/repositories/update_repository_impl.dart';
import '../data/storage/github_release_response_cache.dart';
import '../data/storage/update_settings_store.dart';
import '../data/models/user_info.dart';
import '../domain/update/entities/update_models.dart';
import '../domain/update/repositories/update_repository.dart';
import '../domain/update/services/update_asset_selector.dart';
import '../domain/update/services/update_policy.dart';
import '../l10n/generated/app_localizations.dart';
import 'fly_narwhal_server_update_available_notifier.dart';
import '../services/update/app_version_service.dart';
import '../services/update/download_url_resolver.dart';
import '../services/update/linux_package_identity.dart';
import '../services/update/linux_update_installer.dart';
import '../services/update/macos_update_installer.dart';
import '../services/update/platform_update_installer.dart';
import '../services/update/windows_native_update_installer.dart';
import '../services/update/windows_native_updater_bridge.dart';
import '../services/update/windows_platform_update_recovery.dart';
import '../services/update/windows_portable_endpoint_registrar.dart';
import '../services/update/windows_update_install_stage_store.dart';
import '../services/update/windows_update_transaction_store.dart';
import '../services/update/sha256_verifier.dart';
import '../services/update/update_downloader.dart';
import '../services/update/update_file_store.dart';
import '../services/update/update_scheduler.dart';
import '../ui/features/update/update_controller.dart';
import '../ui/features/update/update_state.dart';
import '../ui/settings/app_language.dart';
import 'fly_narwhal_server_update_notifier.dart';
import 'providers.dart';

/// Provides persisted application update preferences.
final updateSettingsStoreProvider = Provider<UpdateSettingsStore>((ref) {
  final userGuid = ref.watch(currentUserGuidProvider);
  return UpdateSettingsStore(
    ref.watch(sharedPreferencesProvider),
    userGuid: userGuid,
  );
});

/// Provides package metadata and desktop platform detection.
final appVersionServiceProvider = Provider<AppVersionService>((ref) {
  return AppVersionService();
});

/// Provides the isolated GitHub client used exclusively by updates.
final updateDioProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      followRedirects: true,
    ),
  );
});

/// Provides the ETag cache that keeps conditional-request quota usage low.
final githubReleaseResponseCacheProvider =
    Provider<GitHubReleaseResponseCache>((ref) {
  return const FileGitHubReleaseResponseCache();
});

final githubReleaseDataSourceProvider =
    Provider<GitHubReleaseDataSource>((ref) {
  return GitHubReleaseDataSource(
    dio: ref.watch(updateDioProvider),
    userAgent: 'FlyNarwhal desktop client',
    responseCache: ref.watch(githubReleaseResponseCacheProvider),
  );
});

final updateRepositoryProvider = Provider<UpdateRepository>((ref) {
  return UpdateRepositoryImpl(ref.watch(githubReleaseDataSourceProvider));
});

final updatePolicyProvider = Provider<UpdatePolicy>((ref) {
  return const UpdatePolicy(UpdateAssetSelector());
});

final sha256VerifierProvider = Provider<Sha256Verifier>((ref) {
  return const Sha256Verifier();
});

final updateFileStoreProvider = Provider<UpdateFileStore>((ref) {
  return UpdateFileStore(sha256Verifier: ref.watch(sha256VerifierProvider));
});

final downloadUrlResolverProvider = Provider<DownloadUrlResolver>((ref) {
  return const DownloadUrlResolver();
});

final updateDownloaderProvider = Provider<UpdateDownloader>((ref) {
  return UpdateDownloader(
    dio: ref.watch(updateDioProvider),
    fileStore: ref.watch(updateFileStoreProvider),
    sha256Verifier: ref.watch(sha256VerifierProvider),
    downloadUrlResolver: ref.watch(downloadUrlResolverProvider),
  );
});

/// Shared update cache root, matching UpdateFileStore._defaultUpdatesDirectory.
Future<Directory> _defaultUpdateCacheDirectory() async {
  final temporaryRoot = await getTemporaryDirectory();
  return Directory(path.join(temporaryRoot.path, 'updates'));
}

/// macOS install record path, kept inside the update cache root.
String _macOSInstallRecordPath(String cacheRoot) {
  return path.join(cacheRoot, 'macos-install-record.json');
}

/// Linux install record path, kept inside the update cache root.
String _linuxInstallRecordPath(String cacheRoot) {
  return path.join(cacheRoot, 'linux-install-record.json');
}

final windowsUpdateInstallStageStoreProvider =
    Provider<WindowsUpdateInstallStageStore>((ref) {
  return WindowsUpdateInstallStageStore();
});

final windowsUpdateTransactionStoreProvider =
    Provider<WindowsUpdateTransactionStore>((ref) {
  return WindowsUpdateTransactionStore(
    applicationSupportDirectoryProvider:
        loadWindowsNativeUpdateSupportDirectory,
  );
});

final windowsDesktopUpdaterBridgeProvider =
    Provider<WindowsNativeUpdaterBridge>((ref) {
  return ProcessWindowsNativeUpdaterBridge();
});

final windowsNativeUpdateInstallerProvider =
    Provider<WindowsNativeUpdateInstaller>((ref) {
  return WindowsNativeUpdateInstaller(
    stageStore: ref.watch(windowsUpdateInstallStageStoreProvider),
    transactionStore: ref.watch(windowsUpdateTransactionStoreProvider),
    bridge: ref.watch(windowsDesktopUpdaterBridgeProvider),
  );
});

/// Registers the protected updater endpoint for portable Windows bundles.
final windowsPortableEndpointRegistrarProvider =
    Provider<WindowsPortableEndpointRegistrar>((ref) {
  return WindowsPortableEndpointRegistrar(
    transactionStore: ref.watch(windowsUpdateTransactionStoreProvider),
    appVersionService: ref.watch(appVersionServiceProvider),
  );
});

final platformUpdateInstallerProvider =
    Provider<PlatformUpdateInstaller>((ref) {
  if (kIsWeb) {
    return const UnsupportedPlatformUpdateInstaller();
  }
  if (Platform.isWindows) {
    return ref.watch(windowsNativeUpdateInstallerProvider);
  }
  if (Platform.isMacOS) {
    return ref.watch(macOSUpdateInstallerProvider);
  }
  if (Platform.isLinux) {
    return ref.watch(linuxUpdateInstallerProvider);
  }
  return const UnsupportedPlatformUpdateInstaller();
});

final macOSUpdateInstallerProvider = Provider<MacOSUpdateInstaller>((ref) {
  return MacOSUpdateInstaller(
    inputFactory: (request) async {
      final cacheRootDir = await _defaultUpdateCacheDirectory();
      final cacheRoot = cacheRootDir.path;
      await cacheRootDir.create(recursive: true);
      final appBundlePath = ref
              .watch(appVersionServiceProvider)
              .getCurrentPlatform()
              .appBundlePath ??
          '';
      return MacOSUpdateInstallInput(
        processId: pid,
        dmgFilePath: request.packageFile.path,
        currentAppBundlePath: appBundlePath,
        expectedAppBundlePath: appBundlePath,
        bundleIdentifier: macOSBundleIdentifier,
        cacheRootPath: cacheRoot,
        installRecordPath: _macOSInstallRecordPath(cacheRoot),
      );
    },
  );
});

final linuxUpdateInstallerProvider = Provider<LinuxUpdateInstaller>((ref) {
  final identity = LinuxPackageIdentity.fromConfiguration(
    configurations: const <LinuxPackageIdentityConfiguration>[
      LinuxPackageIdentityConfiguration(
        source: FlutterLinuxRunnerIdentity.source,
        packageName: FlutterLinuxRunnerIdentity.executableName,
        desktopId: FlutterLinuxRunnerIdentity.applicationId,
        executableName: FlutterLinuxRunnerIdentity.executableName,
        installedExecutablePath:
            '/usr/bin/${FlutterLinuxRunnerIdentity.executableName}',
      ),
    ],
  );
  return LinuxUpdateInstaller(
    identity: identity,
    inputFactory: (request) async {
      final cacheRootDir = await _defaultUpdateCacheDirectory();
      final cacheRoot = cacheRootDir.path;
      await cacheRootDir.create(recursive: true);
      final platform =
          ref.watch(appVersionServiceProvider).getCurrentPlatform();
      final packageType = const CanonicalUpdateAssetNameParser()
              .tryParse(request.candidate.asset.name)
              ?.packageType ??
          UpdatePackageType.appImage;
      return LinuxUpdateInstallInput(
        processId: pid,
        packageType: packageType,
        packageFilePath: request.packageFile.path,
        cacheRootPath: cacheRoot,
        installRecordPath: _linuxInstallRecordPath(cacheRoot),
        distributionFamily:
            platform.linuxFamily ?? LinuxDistributionFamily.other,
        distributionId: null,
        currentExecutablePath: platform.executablePath ?? '',
        appImageEnvironmentPath: platform.appImagePath,
      );
    },
  );
});

final updateInstallFailureRecoveryProvider =
    Provider<UpdateInstallFailureRecovery>((ref) {
  if (kIsWeb) {
    return () async => null;
  }
  if (Platform.isWindows) {
    final transactionStore = ref.watch(windowsUpdateTransactionStoreProvider);
    final registrar = ref.watch(windowsPortableEndpointRegistrarProvider);
    final recovery = WindowsPlatformUpdateRecovery(
      stageStore: ref.watch(windowsUpdateInstallStageStoreProvider),
      transactionStore: transactionStore,
      bridge: ref.watch(windowsDesktopUpdaterBridgeProvider),
    );
    return () async {
      // Portable bundles must register the protected endpoint before any
      // helper call, because query/recover also pass through the bootstrap.
      await registrar.ensureRegistered();
      return recovery.recoverFailure();
    };
  }
  if (Platform.isMacOS) {
    final installer = ref.watch(macOSUpdateInstallerProvider);
    return () async {
      final cacheRootDir = await _defaultUpdateCacheDirectory();
      return installer.recoverFailure(
        _macOSInstallRecordPath(cacheRootDir.path),
      );
    };
  }
  if (Platform.isLinux) {
    final installer = ref.watch(linuxUpdateInstallerProvider);
    return () async {
      final cacheRootDir = await _defaultUpdateCacheDirectory();
      return installer
          .recoverFailure(_linuxInstallRecordPath(cacheRootDir.path));
    };
  }
  return () async => null;
});

final updateExitRequesterProvider = Provider<UpdateExitRequester>((ref) {
  if (kIsWeb) {
    return () async {};
  }
  if (Platform.isWindows) {
    // Every platform's installer helper blocks until this process exits, so
    // the Windows path must end the process too. Closing only the window
    // leaves the process alive and the install never starts.
    return () async {
      AppTalker.info(
        'UpdateInstall',
        'Exit requester shutting the app down so the install worker can proceed.',
      );
      final shutdown = AppShutdown.handler;
      if (shutdown != null) {
        await shutdown();
        return;
      }
      exit(0);
    };
  }
  if (Platform.isMacOS || Platform.isLinux) {
    // The detached platform helper waits for the current process to exit
    // before replacing the running app bundle or package.
    return () async {
      AppTalker.info(
        'UpdateInstall',
        'Exit requester terminating the process so the install worker can proceed.',
      );
      await PlayerShutdown.drain();
      exit(0);
    };
  }
  return () async {};
});

/// Provides global update discovery state for title bars and settings.
final updateControllerProvider =
    StateNotifierProvider<UpdateController, UpdateState>((ref) {
  return UpdateController(
    repository: ref.watch(updateRepositoryProvider),
    policy: ref.watch(updatePolicyProvider),
    settingsStore: ref.watch(updateSettingsStoreProvider),
    appVersionService: ref.watch(appVersionServiceProvider),
    downloader: ref.watch(updateDownloaderProvider),
    installer: ref.watch(platformUpdateInstallerProvider),
    exitRequester: ref.watch(updateExitRequesterProvider),
    installFailureRecovery: ref.watch(updateInstallFailureRecoveryProvider),
  );
});

final currentAppVersionProvider = FutureProvider<String>((ref) {
  return ref.watch(appVersionServiceProvider).getCurrentVersionText();
});

/// Fetches tagged releases from the FlyNarwhal server repository.
final flyNarwhalServerReleaseDataSourceProvider =
    Provider<FlyNarwhalServerReleaseDataSource>((ref) {
  return FlyNarwhalServerReleaseDataSource(
    dio: ref.watch(updateDioProvider),
    userAgent: 'FlyNarwhal desktop client',
  );
});

/// Snapshot of the settings the server-update flow reads. Keeping this in its
/// own provider means the notifier depends on a *different* provider element
/// than the `settingsProvider` it listens to, so a settings change re-runs the
/// listener instead of invalidating (and disposing) the notifier mid-flight.
final flyNarwhalServerUpdateSettingsProvider = Provider<SettingsState>((ref) {
  return ref.watch(settingsProvider);
});

/// Reports a newer server release than the connected server runs, so the user
/// can update it from the fnOS app center. Holds the new version, or null.
///
/// Enablement reads [flyNarwhalServerUpdateSettingsProvider] rather than
/// watching it, so toggling the server does not rebuild the notifier.
final flyNarwhalServerUpdateAvailableProvider = StateNotifierProvider<
    FlyNarwhalServerUpdateAvailableNotifier,
    String?>((ref) {
  return FlyNarwhalServerUpdateAvailableNotifier(
    fetchLatestRelease: () => ref
        .read(flyNarwhalServerReleaseDataSourceProvider)
        .fetchLatest(),
    isEnabled: () => ref
        .read(flyNarwhalServerUpdateSettingsProvider)
        .isFlyNarwhalServerAvailable,
  );
});

/// Coordinates the FlyNarwhal server self-update check and install flow.
final flyNarwhalServerUpdateProvider = StateNotifierProvider<
    FlyNarwhalServerUpdateNotifier, FlyNarwhalServerUpdateState>((ref) {
  final releaseDataSource =
      ref.watch(flyNarwhalServerReleaseDataSourceProvider);
  final updateSettingsStore = ref.watch(updateSettingsStoreProvider);
  final notifier = FlyNarwhalServerUpdateNotifier(
    dataSource: ref.watch(flyNarwhalRemoteDataSourceProvider),
    fetchServerRelease: releaseDataSource.fetchByTag,
    targetVersion: AppConstants.flyNarwhalServerVersion,
    isEnabled: () =>
        ref.read(flyNarwhalServerUpdateSettingsProvider)
            .isFlyNarwhalServerAvailable,
    getProxyUrl: () => updateSettingsStore.proxyUrl,
    getL10n: () => lookupAppLocalizations(
      AppLanguage.localeFromValue(ref.read(settingsProvider).language),
    ),
  );

  // Re-check when the server is enabled.
  ref.listen<SettingsState>(flyNarwhalServerUpdateSettingsProvider,
      (previous, next) {
    final wasEnabled = previous?.flyNarwhalServerEnabled ?? false;
    if (!wasEnabled && next.flyNarwhalServerEnabled) {
      notifier.checkServerUpdate();
    }
  });

  // Re-check when the logged-in user changes.
  ref.listen<AsyncValue<UserInfo?>>(userInfoProvider, (previous, next) {
    if (previous?.valueOrNull?.guid != next.valueOrNull?.guid) {
      notifier.checkServerUpdate();
    }
  });

  // Ride along with the client's manual "check for updates".
  ref.listen<UpdateState>(updateControllerProvider, (previous, next) {
    final wasChecking = previous?.phase == UpdatePhase.checking;
    if (!wasChecking && next.phase == UpdatePhase.checking) {
      notifier.checkServerUpdate();
    }
  });

  return notifier;
});

/// Starts one root-scoped automatic update scheduler for desktop platforms.
final updateSchedulerProvider = Provider<UpdateScheduler>((ref) {
  final scheduler = UpdateScheduler(
    checkForUpdates: () {
      ref.read(flyNarwhalServerUpdateProvider.notifier).checkServerUpdate();
      return ref
          .read(updateControllerProvider.notifier)
          .handleAutomaticCheck();
    },
    startupDelay: const Duration(seconds: 30),
    interval: const Duration(hours: 4),
    isSupportedPlatform:
        !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux),
  );
  ref.onDispose(scheduler.dispose);
  return scheduler;
});
