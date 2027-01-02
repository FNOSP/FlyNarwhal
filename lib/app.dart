import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyDownEvent,
        LogicalKeyboardKey,
        MethodChannel,
        PhysicalKeyboardKey,
        SelectionChangedCause;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';
import 'package:system_info2/system_info2.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart' as acrylic;
import 'package:macos_window_utils/macos_window_utils.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'core/config/appearance_theme.dart';
import 'core/config/config_namespace.dart';
import 'core/config/runtime_configuration.dart';
import 'core/config/secret_bridge_selector.dart';
import 'core/identity/instance_id.dart';
import 'core/network/ssl/ssl_trust_manager.dart';
import 'core/network/ssl/ssl_trust_persistence.dart';
import 'core/security/password_cipher.dart';
import 'core/window/desktop_display_service.dart';
import 'core/window/display_change_reconciler.dart';
import 'core/window/app_shutdown.dart';
import 'core/window/player_shutdown.dart';
import 'core/window/window_geometry.dart';
import 'data/storage/main_window_settings_store.dart';
import 'core/utils/index.dart';
import 'data/storage/account_settings_store.dart';
import 'data/storage/kmp_preferences_migration_service.dart';
import 'data/storage/kmp_windows_preferences_reader.dart';
import 'data/storage/legacy_config_migration.dart';
import 'data/storage/update_settings_store.dart';
import 'data/storage/windows_preferences_schema.dart';
import 'providers/fly_narwhal_server_capabilities.dart';
import 'providers/fly_narwhal_server_update_available_notifier.dart';
import 'providers/providers.dart';
import 'providers/reporting_providers.dart';
import 'providers/update_providers.dart';
import 'services/update/update_scheduler.dart';
import 'services/watch_time_tracker.dart';
import 'services/window/main_window_lifecycle_controller.dart';
import 'l10n/generated/app_localizations.dart';
import 'tooling/driver_test_mode.dart';
import 'ui/navigation/app_router.dart';
import 'ui/settings/app_language.dart';
import 'ui/settings/ui_font_scale.dart';
import 'ui/shared/ssl_trust_dialog_host.dart';
import 'ui/shared/windows_startup_screen.dart';
import 'ui/shared/windows_preferences_recovery_notice.dart';
import 'ui/shared/overlay_glass.dart';
import 'ui/shared/painting_glass.dart';
import 'ui/shared/toast.dart';
import 'ui/shared/celebration_overlay.dart';
import 'ui/shared/linux_window_corner_clip.dart';
import 'ui/features/player/services/linux_hwdec_capability_service.dart';
import 'ui/features/player/services/windows_hwdec_capability_service.dart';

/// Windows clipboard-history (Win+V) paste workaround.
///
/// Choosing an item in the Win+V panel makes Windows synthesize a Ctrl+V chord
/// from raw injected key events that carry no scan code. Flutter's Windows
/// embedder reads the Control modifier state while processing that chord and,
/// because the whole injected sequence is flushed at once, it sees Control
/// already released: the V key-down reaches the framework as a bare "V", so the
/// default `Ctrl+V -> PasteTextIntent` shortcut never fires and nothing is
/// pasted. The injected V is still recognizable — with no scan code it cannot be
/// mapped to a physical key, so its `physicalKey` never equals
/// [PhysicalKeyboardKey.keyV] (a physical V always does). Detect that case and
/// run the paste action ourselves so every text field accepts clipboard-history
/// pastes. A physical Ctrl+V is unaffected (Control is genuinely held, so it is
/// left to the default shortcut).
void _installWindowsClipboardHistoryPasteFallback() {
  if (kIsWeb || !Platform.isWindows) return;
  HardwareKeyboard.instance.addHandler((event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.keyV) {
      return false;
    }
    // A genuine Ctrl+V arrives with Control pressed and is already handled by
    // the framework; only rescue the modifier-less injected variant, which is
    // identified by its empty scan code (unresolvable physical key). The
    // control character is checked too in case the embedder ever preserves it.
    if (HardwareKeyboard.instance.isControlPressed) return false;
    final isInjected = event.physicalKey != PhysicalKeyboardKey.keyV ||
        event.character == '\u0016';
    if (!isInjected) return false;
    final context = FocusManager.instance.primaryFocus?.context;
    if (context != null) {
      Actions.maybeInvoke(
        context,
        const PasteTextIntent(SelectionChangedCause.keyboard),
      );
    }
    return true;
  });
}

MainWindowLifecycleController? mainWindowLifecycleController;

const _windowChannel = MethodChannel('fly_narwhal/window');
const _startupChannel = MethodChannel('fly_narwhal/startup');

Future<void> _reportWindowsStartupState(String state) async {
  if (kIsWeb || !Platform.isWindows) return;
  try {
    await _startupChannel.invokeMethod<bool>('setState', state)
        .timeout(const Duration(seconds: 2));
  } catch (_) {
    // A stale runner must not prevent the Flutter UI from starting.
  }
}

/// The watch-time tracker shared with the window lifecycle controller, so a
/// window close checkpoints the same session the players report into.
/// Null on platforms without desktop window management.
WatchTimeTracker? _watchTimeTracker;

Future<void> bootstrapApp() async {
  var startupComplete = false;
  var mainFramePending = false;
  var mainFrameFailed = false;
  Zone? bootstrapZone;
  // Keep the whole bootstrap chain inside one guarded zone.
  await runZonedGuarded(() async {
    bootstrapZone = Zone.current;
    WidgetsFlutterBinding.ensureInitialized();
    // The Windows runner shows its initially hidden window on the first frame.
    // Present an independent root before any plugin, shader, or configuration
    // work so an initialization failure cannot leave only a hidden process.
    if (!kIsWeb && Platform.isWindows) {
      runApp(const WindowsStartupScreen());
      // Let the first frame reach the native runner before synchronous plugin
      // initialization can block the UI isolate.
      await WidgetsBinding.instance.endOfFrame;
    }
    _installWindowsClipboardHistoryPasteFallback();
    if (!kIsWeb && Platform.isWindows) {
      try {
        await LiquidGlassWidgets.initialize().timeout(const Duration(seconds: 8));
      } catch (error) {
        // Shaders also load lazily; failure or slow prewarm is not fatal.
        debugPrint('Optional shader warmup unavailable: $error');
      }
    } else {
      await LiquidGlassWidgets.initialize();
    }
    final talker = !kIsWeb && Platform.isWindows
        ? await AppTalker.initialize().timeout(
            const Duration(seconds: 8),
            onTimeout: () => AppTalker.instance,
          ).catchError((Object error) {
            debugPrint('Log initialization unavailable: $error');
            return AppTalker.instance;
          })
        : await AppTalker.initialize();

    // Register global Flutter and platform error hooks before app startup.
    await setupErrorHooks(talker);
    if (!kIsWeb && Platform.isWindows) {
      final originalFlutterError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (mainFramePending && !mainFrameFailed) {
          mainFrameFailed = true;
          unawaited(_reportWindowsStartupState('failed'));
          unawaited(windowManager.setPreventClose(false).catchError((Object _) {}));
          WidgetsBinding.instance.addPostFrameCallback((_) {
            runApp(const WindowsStartupScreen(failed: true));
          });
        }
        originalFlutterError?.call(details);
      };
    }

    AppTalker.info('Bootstrap', 'Bootstrap start');

    // Initialize MediaKit before any player widgets are built.
    MediaKit.ensureInitialized();
    PlayerShutdown.install();
    AppTalker.info('Bootstrap', 'MediaKit initialized');
    if (!kIsWeb && Platform.isWindows) {
      // Run the native D3D11/CUDA capability probe once per launch and keep the
      // snapshot only in memory (never persisted to SharedPreferences).
      unawaited(
        sharedWindowsHwdecCapabilityService.probeOnce().then((snapshot) {
          AppTalker.info(
            'Hwdec',
            'Startup hwdec capability probe: apis=${snapshot.supportedApis()} '
                'adapters=${snapshot.adapters}',
          );
        }),
      );
    }
    if (!kIsWeb && Platform.isLinux) {
      // Probe VA-API / NVDEC / VDPAU natively once per launch, cached in memory
      // only (never written to SharedPreferences).
      unawaited(
        sharedLinuxHwdecCapabilityService.probeOnce().then((snapshot) {
          AppTalker.info(
            'Hwdec',
            'Startup Linux hwdec capability probe: '
                'apis=${snapshot.supportedApis()} adapters=${snapshot.adapters} '
                'cudaDriverInitialized=${snapshot.cudaDriverInitialized} '
                'nvcuvidAvailable=${snapshot.nvcuvidAvailable}',
          );
        }),
      );
    }

    // Local development builds use their own preference namespace so the
    // server URL, login session and FlyNarwhal auth code never collide with
    // the release build's settings. Must run before the first
    // SharedPreferences.getInstance() call.
    final configNamespace = resolveConfigNamespace();
    if (!kIsWeb && Platform.isWindows) {
      // Both legacy and Async APIs use this projection before typed getters or
      // namespace migration run. Invalid fields force a memory-only session.
      WindowsPreferencesRecovery.validator = (values) => Map<String, Object>.from(
        validateWindowsPreferences(values, namespace: configNamespace)
            .safePreferences,
      );
    }
    final preferencesPrefix = preferencesPrefixForNamespace(configNamespace);
    if (preferencesPrefix != null && !kIsWeb) {
      final copiedKeys =
          await LegacyConfigMigration().copyInto(configNamespace);
      SharedPreferences.setPrefix(preferencesPrefix);
      AppTalker.info(
        'Prefs',
        'Config namespace: $configNamespace (prefix: $preferencesPrefix, '
            'legacy keys copied: $copiedKeys)',
      );
    } else {
      AppTalker.info(
        'Prefs',
        'Config namespace: $configNamespace (legacy shared keys)',
      );
    }

    // Preferences are needed before the desktop window is shown so its saved
    // geometry can be validated against the current display arrangement.
    final prefs = await SharedPreferences.getInstance();
    AppTalker.info('Prefs', 'SharedPreferences ready');

    // Load the certificate trust whitelist before any request can be issued, so
    // an already-trusted host never prompts again on this launch.
    final accountSettingsStore = AccountSettingsStore(prefs);
    SslTrustPersistence.install(accountSettingsStore);
    SslTrustManager.instance.hydrate(SslTrustPersistence.read());
    _applyDriverAutoTrust();
    AppTalker.info(
      'SslTrust',
      'hydrated ${SslTrustManager.instance.persistedEntries.length} trusted certificate(s)',
    );

    // Apply desktop-only window initialization and cache tuning.
    if (_isDesktopPlatform()) {
      AppTalker.info('Window', 'Desktop initialization start');
      final freeMemoryBytes = SysInfo.getFreePhysicalMemory();
      if (freeMemoryBytes > 0) {
        PaintingBinding.instance.imageCache.maximumSizeBytes =
            (freeMemoryBytes * 0.05).round().clamp(1, 192 * 1024 * 1024);
      }

      await acrylic.Window.initialize();
      if (Platform.isMacOS) {
        await WindowManipulator.setMaterial(NSVisualEffectViewMaterial.sidebar);
      }

      if (Platform.isWindows) {
        await acrylic.Window.hideWindowControls();
      }

      await windowManager.ensureInitialized();
      await windowManager.setPreventClose(true);

      const defaultWindowSize = Size(1280, 720);
      // Smallest size the user may shrink the main (non-player) window to.
      const mainWindowMinimumSize = Size(800, 450);
      final savedState = MainWindowSettingsStore(prefs).read();

      // Displays are resolved regardless of whether saved geometry exists:
      // they validate restored bounds and shrink the default size on screens
      // whose scaled work area is smaller than 1280x720 so the window never
      // overflows the visible area.
      List<DesktopDisplayGeometry> displays = const [];
      try {
        displays = await const DesktopDisplayService().getDisplays();
      } catch (error, stackTrace) {
        AppTalker.warning('Window', 'Display discovery failed: $error');
        AppTalker.instance.handle(error, stackTrace);
      }

      Rect? restoredBounds;
      if (savedState != null) {
        restoredBounds = WindowGeometry.normalizeMainWindowBounds(
          savedState.bounds,
          displays,
          fallbackSize: defaultWindowSize,
          minimumSize: mainWindowMinimumSize,
        );
      }

      // Startup size for launches without restorable geometry: the default
      // size with any axis exceeding the primary display's scaled work area
      // shrunk to fit it (e.g. a portrait 1080p screen starts at
      // 1080x720 instead of overflowing).
      final startupSize = WindowGeometry.fitSizeToWorkArea(
        defaultWindowSize,
        displays,
      );
      // The minimum follows the same rule so displays with a smaller scaled
      // work area never end up with a minimum larger than the visible area.
      final minimumSize = WindowGeometry.fitSizeToWorkArea(
        mainWindowMinimumSize,
        displays,
      );
      AppTalker.info(
        'Window',
        'Startup size ${startupSize.width.toStringAsFixed(0)}x'
            '${startupSize.height.toStringAsFixed(0)} '
            '(default ${defaultWindowSize.width.toStringAsFixed(0)}x'
            '${defaultWindowSize.height.toStringAsFixed(0)}, '
            'minimum ${minimumSize.width.toStringAsFixed(0)}x'
            '${minimumSize.height.toStringAsFixed(0)}, '
            'displays=${displays.length}, '
            'restored=${WindowGeometry.describeRect(restoredBounds)}, '
            'saved=${WindowGeometry.describeRect(savedState?.bounds)})',
      );
      AppTalker.info(
        'Window',
        'Startup displays: ${WindowGeometry.describeDisplays(displays)}',
      );

      final windowOptions = WindowOptions(
        title: '飞鲸影视',
        size: restoredBounds?.size ?? startupSize,
        center: restoredBounds == null,
        titleBarStyle: TitleBarStyle.hidden,
        // Let the Flutter-side rounded clip (_LinuxWindowCornerClip) show
        // through instead of a solid native corner behind it.
        backgroundColor: Platform.isLinux ? Colors.transparent : null,
      );

      Future<void> showConfiguredWindow() async {
        await windowManager.setMinimumSize(minimumSize);
        if (restoredBounds != null) {
          await windowManager.setBounds(restoredBounds);
        }
        if (savedState?.isMaximized == true) {
          await windowManager.maximize();
        }
        await windowManager.show();
        await windowManager.focus();
      }

      if (Platform.isWindows) {
        // The plugin callback is a VoidCallback and does not await an async
        // callback. Explicitly await each operation before reporting readiness.
        await windowManager.waitUntilReadyToShow(windowOptions);
        await showConfiguredWindow();
      } else {
        await windowManager.waitUntilReadyToShow(windowOptions, () async {
          await showConfiguredWindow();
        });
      }
      // The tracker is created before the provider scope exists, so closing
      // the window checkpoints through this instance; the ProviderScope
      // override below makes it the app-wide one.
      final watchTimeTracker = WatchTimeTracker(prefs);
      _watchTimeTracker = watchTimeTracker;
      mainWindowLifecycleController = MainWindowLifecycleController(
        prefs,
        onBeforeClose: watchTimeTracker.checkpoint,
      )..start();
      // Re-fit the window whenever the display arrangement changes, so a
      // window clamped against a transitional or since-removed screen does
      // not stay stranded there for the rest of the session. The observer is
      // retained by the binding for the app's lifetime.
      DisplayChangeReconciler(minimumSize: mainWindowMinimumSize).start();
      AppShutdown.register(() {
        watchTimeTracker.checkpoint();
        return mainWindowLifecycleController!.requestShutdown();
      });
      AppShutdown.register(mainWindowLifecycleController!.requestShutdown);
      AppTalker.info('Window', 'Desktop initialization complete');
    }

    // Run the idempotent KMP migration before providers access preferences.
    if (!kIsWeb && Platform.isWindows) {
      await _runKmpMigration(prefs);
    }
    await _repairInstanceIdSegments(prefs);
    await UpdateSettingsStore(prefs).initialize();

    // Start the widget tree after all startup services are prepared.
    AppTalker.info('Bootstrap', 'runApp start');
    mainFramePending = !kIsWeb && Platform.isWindows;
    runApp(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          // Share the instance the window lifecycle controller checkpoints
          // on close, so the whole app has a single stopwatch.
          if (_watchTimeTracker != null)
            watchTimeTrackerProvider.overrideWithValue(_watchTimeTracker!),
        ],
        child: const _UpdateSchedulerHost(child: MyApp()),
      ),
    );
    startupComplete = true;
    if (!kIsWeb && Platform.isWindows) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        mainFramePending = false;
        if (!mainFrameFailed) {
          unawaited(_reportWindowsStartupState('ready'));
        }
      });
    }
  }, (error, stackTrace) {
    try {
      AppTalker.error(
        'Zone',
        message: ErrorDescriber.formatUncaughtError(error, stackTrace),
        error: error,
        stackTrace: stackTrace,
      );
    } catch (_) {
      // The startup error UI must not depend on logging being operational.
    }
    if (!startupComplete && !kIsWeb && Platform.isWindows) {
      // Startup may have enabled close interception before installing its
      // lifecycle listener. Release it so the error window can be closed.
      bootstrapZone?.run(() {
        unawaited(_reportWindowsStartupState('failed'));
        unawaited(windowManager.setPreventClose(false).catchError((Object _) {}));
        runApp(const WindowsStartupScreen(failed: true));
      });
    }
  });
}

/// Repairs the descriptive segments of a persisted instance id: earlier builds
/// wrote the Dart SDK version (`macos-3122-fn-...`), the CPU architecture
/// (`macos-arm64-fn-...`) or the OS name instead of the hardware model
/// (`macos-m4pro-fn-...`). Runs on every launch and is a no-op once the stored
/// id is already in shape.
Future<void> _repairInstanceIdSegments(SharedPreferences preferences) async {
  const instanceKey = 'instance_id';
  final stored = preferences.getString(instanceKey);
  if (stored == null || stored.isEmpty) return;
  final environment = resolveInstanceIdEnvironment();
  final repaired = repairInstanceIdSegments(
    stored,
    deviceSegment: environment.deviceSegment,
    platformSegment: environment.platformSegment,
    machineSegment: environment.machineSegment,
  );
  if (repaired == stored) return;
  await preferences.setString(instanceKey, repaired);
  AppTalker.info('Migration', 'Repaired instance id: $stored -> $repaired');
}

/// Migrates KMP preferences without allowing a legacy-data issue to block UI.
Future<void> _runKmpMigration(SharedPreferences preferences) async {
  try {
    final accountSettingsStore = AccountSettingsStore(preferences);
    await accountSettingsStore.initializeSchema();
    final configuration = NativeRuntimeConfiguration(resolveSecretBridge());
    final rawValues = await KmpWindowsPreferencesReader().readAll();
    if (rawValues.isEmpty) {
      return;
    }

    final migrationService = KmpPreferencesMigrationService(
      accountSettingsStore: accountSettingsStore,
      passwordCipher: PasswordCipher(configuration),
    );
    final report = await migrationService.migrate(rawValues);
    AppTalker.info(
      'Migration',
      'KMP migration: alreadyCompleted=${report.alreadyCompleted} '
          'migrated=${report.migratedEntries} skipped=${report.skippedEntries}',
    );

    // Sync migrated login history to the key used by PreferencesManager.
    _syncMigratedLoginHistory(preferences, accountSettingsStore);
    _syncMigratedInstanceId(preferences, accountSettingsStore);
  } catch (error, stackTrace) {
    AppTalker.warning('Migration', 'KMP migration failed: $error');
    AppTalker.instance.handle(error, stackTrace);
  }
}

/// Copies migrated login history into the key consumed by PreferencesManager.
void _syncMigratedLoginHistory(
  SharedPreferences preferences,
  AccountSettingsStore accountSettingsStore,
) {
  const targetKey = 'login_history';
  if (preferences.getString(targetKey) != null) {
    return;
  }
  final migratedJson = accountSettingsStore.readGlobal<String>('loginHistory');
  if (migratedJson == null || migratedJson.isEmpty) {
    return;
  }
  preferences.setString(targetKey, migratedJson);
  AppTalker.info('Migration', 'Login history synced to PreferencesManager key');
}

/// Seeds the instance id used for server auth, plus the id the launch-report
/// keeps sending as `deviceId`.
///
/// A profile that already had a device id (KMP-migrated, or an earlier Flutter
/// build's `fallback_device_id`) keeps that id for reporting so the report
/// payload is unchanged; it is only converted to the instance format for auth.
void _syncMigratedInstanceId(
  SharedPreferences preferences,
  AccountSettingsStore accountSettingsStore,
) {
  const instanceKey = 'instance_id';
  const reportDeviceKey = 'report_device_id';
  final migratedId =
      accountSettingsStore.readGlobal<String>('fallbackDeviceId');
  final previousDeviceId = preferences.getString('fallback_device_id') ??
      (migratedId != null && migratedId.trim().isNotEmpty
          ? migratedId.trim()
          : null);
  final environment = resolveInstanceIdEnvironment();

  if (preferences.getString(instanceKey) == null) {
    final instanceId = previousDeviceId != null
        ? toInstanceIdFormat(previousDeviceId,
            deviceSegment: environment.deviceSegment,
            platformSegment: environment.platformSegment,
            machineSegment: environment.machineSegment)
        : generateInstanceId(
            deviceSegment: environment.deviceSegment,
            platformSegment: environment.platformSegment,
            machineSegment: environment.machineSegment);
    preferences.setString(instanceKey, instanceId);
    AppTalker.info(
        'Migration', 'Instance id seeded into PreferencesManager key');
  }

  if (preferences.getString(reportDeviceKey) == null) {
    final reportDeviceId = previousDeviceId ??
        generateInstanceId(
          deviceSegment: environment.os,
          platformSegment: environment.arch,
          client: legacyReportClientTag,
        );
    preferences.setString(reportDeviceKey, reportDeviceId);
  }
}

/// Pre-approves hosts named by `--dart-define=SSL_AUTO_TRUST_HOSTS` (comma
/// separated), so automated driver runs against a self-signed test server do
/// not stall on the trust dialog.
void _applyDriverAutoTrust() {
  if (!kDriverTestMode) return;
  const raw = String.fromEnvironment('SSL_AUTO_TRUST_HOSTS');
  if (raw.trim().isEmpty) return;

  for (final host in raw.split(',')) {
    final normalized = SslTrustManager.normalizeHost(host);
    if (normalized.isEmpty) continue;
    // A wildcard fingerprint: any certificate presented by this host is
    // accepted for the duration of the run. Test-only.
    SslTrustManager.instance.addTemporary(
      SslTrustEntry(host: normalized, fingerprintSha256: wildcardFingerprint),
    );
  }
}

bool _isDesktopPlatform() {
  return !kIsWeb &&
      (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
}

class _UpdateSchedulerHost extends ConsumerStatefulWidget {
  const _UpdateSchedulerHost({required this.child});

  final Widget child;

  @override
  ConsumerState<_UpdateSchedulerHost> createState() =>
      _UpdateSchedulerHostState();
}

class _UpdateSchedulerHostState extends ConsumerState<_UpdateSchedulerHost>
    with WidgetsBindingObserver {
  UpdateScheduler? _scheduler;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final scheduler = ref.read(updateSchedulerProvider);
      // Instantiate the server-update notifier so its reactive triggers
      // (server enable, login change, manual check) are registered up front.
      ref.read(flyNarwhalServerUpdateProvider);
      // Ask the server which version it runs at launch (when the server is
      // enabled and configured) so a newer release can be announced.
      _maybeRunLaunchServerCheck();
      // Register the one-shot per-user settings migration listener before any
      // UI reads settings, so the first successful login migrates + clears the
      // global namespace exactly once.
      ref.read(userGuidMigrationBootstrapperProvider);
      scheduler.start();
      _scheduler = scheduler;
      unawaited(_reportLaunch());
    });
  }

  /// Checks at launch whether the repository has a newer server release.
  ///
  /// Called once the FlyNarwhal settings are readable; see
  /// [_maybeRunLaunchServerCheck] for when that is.
  Future<void> _checkServerUpdateAtLaunch() async {
    final settings = ref.read(settingsProvider);
    if (!settings.isFlyNarwhalServerAvailable) return;
    // This host wraps MyApp, so it sits above the MaterialApp's Localizations
    // scope and cannot resolve AppLocalizations from its own context.
    final l10n = lookupAppLocalizations(
      AppLanguage.localeFromValue(settings.language),
    );
    // Invalidate before waiting: the providers that build the request
    // (settings -> data source) are invalidated when the user guid arrives,
    // and a cached probe would carry the previous (unscoped) authorization
    // code — which the server rejects.
    final probe = await ref.refresh(serverVersionProbeProvider.future);
    if (!mounted || !probe.capabilities.versionKnown) return;

    final version = await ref
        .read(flyNarwhalServerUpdateAvailableProvider.notifier)
        .check(probe.capabilities.rawVersion);
    if (!mounted) return;
    showServerUpdateAvailableToast(ref, l10n, version);
  }

  /// True once the launch server check has been started this session.
  bool _launchServerCheckStarted = false;

  /// Starts the launch server check as soon as the settings that apply to the
  /// signed-in user are readable, and only once.
  ///
  /// The FlyNarwhal connection settings are stored per user guid, and the guid
  /// only becomes known once the first user-info load returns. Sampling before
  /// that reads the previous (global) namespace and the probe itself skips
  /// while the guid is unknown, so the check always waits for the guid —
  /// otherwise a leftover global configuration would consume the one-shot
  /// flag on a probe that never runs, and the post-login home would miss the
  /// legacy-authorization notice.
  void _maybeRunLaunchServerCheck() {
    if (_launchServerCheckStarted) return;
    if (ref.read(currentUserGuidProvider) == null) return;
    if (!ref.read(settingsProvider).isFlyNarwhalServerAvailable) return;
    _launchServerCheckStarted = true;
    unawaited(_checkServerUpdateAtLaunch());
  }

  Future<void> _reportLaunch() async {
    try {
      await ref.read(reportingServiceProvider).reportLaunch();
    } catch (error, stackTrace) {
      AppTalker.warning('Reporting', 'Launch reporting failed: $error');
      AppTalker.instance.handle(error, stackTrace);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Persist any in-flight watch session before the process can be torn
    // down. The tracker keeps counting while the app is backgrounded (macOS
    // only hides the window), so a checkpoint here never ends the session.
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        ref.read(watchTimeTrackerProvider).checkpoint();
      case AppLifecycleState.resumed:
        break;
    }

    final scheduler = _scheduler;
    if (scheduler == null) return;
    switch (state) {
      case AppLifecycleState.resumed:
        scheduler.handleLifecycleState(
          UpdateSchedulerLifecycleState.foreground,
        );
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        scheduler.handleLifecycleState(
          UpdateSchedulerLifecycleState.background,
        );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_scheduler?.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The FlyNarwhal settings are user-scoped, so on a restart with a saved
    // session they only become readable once the first user-info load provides
    // the guid. Pick the launch check up at that point instead of sampling
    // once on the first frame.
    ref.listen(currentUserGuidProvider, (previous, next) {
      if (next == null || next == previous) return;
      // Let the providers that rebuild from the guid (server settings, data
      // source) settle first: running the check inline reads the previous
      // scope, whose authorization code the server rejects.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybeRunLaunchServerCheck();
      });
    });
    ref.listen(settingsProvider, (previous, next) {
      if (previous?.isFlyNarwhalServerAvailable ==
          next.isFlyNarwhalServerAvailable) {
        return;
      }
      _maybeRunLaunchServerCheck();
    });
    return widget.child;
  }
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

/// Serializes native appearance updates and suppresses duplicate settings.
/// Exposed so the asynchronous ordering can be regression-tested without AppKit.
@visibleForTesting
class ShellAppearanceSynchronizer {
  ShellAppearanceSynchronizer(this._apply);

  final Future<void> Function(String mode) _apply;
  String? _requested;
  Future<void> _queue = Future<void>.value();

  Future<void> sync(String mode) {
    if (_requested == mode) return _queue;
    _requested = mode;
    _queue = _queue.then((_) async {
      try {
        await _apply(mode);
      } catch (error) {
        if (_requested == mode) _requested = null;
        AppTalker.warning(
          'Window',
          'Failed to sync native shell appearance: $error',
        );
      }
    });
    return _queue;
  }
}

class _MyAppState extends ConsumerState<MyApp> {
  int _dismissedRecoveryRevision = -1;

  late final ShellAppearanceSynchronizer _shellAppearance =
      ShellAppearanceSynchronizer((mode) async {
        await _windowChannel.invokeMethod<void>('setShellAppearance', {
          'mode': mode,
        });
      });

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final platformBrightness = MediaQuery.of(context).platformBrightness;
    final isDark = settings.appearanceMode.isDark(platformBrightness);

    final router = ref.watch(routerProvider);

    if (!kIsWeb && Platform.isMacOS) {
      _shellAppearance.sync(settings.appearanceMode.name);
    }

    final custom = settings.appearanceTheme == AppearanceTheme.custom
        ? settings.selectedCustom
        : null;
    final customAccent = custom?.accent?.toAccentColor() ?? Colors.blue;
    final glass = custom?.useGlass == true
        ? PaintingGlass.custom(customAccent.normal)
        : PaintingGlass.forTheme(settings.appearanceTheme);
    return FluentApp.router(
      title: '飞鲸影视',
      debugShowCheckedModeBanner: false,
      locale: AppLanguage.localeFromValue(settings.language),
      supportedLocales: const <Locale>[
        Locale('zh'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        Locale('en'),
      ],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        ...AppLocalizations.localizationsDelegates,
        ...FluentLocalizations.localizationsDelegates,
      ],
      theme: FluentThemeData(
        brightness: isDark ? Brightness.dark : Brightness.light,
        accentColor: custom != null
            ? customAccent
            : glass?.accent.toAccentColor() ??
                  switch (settings.appearanceTheme) {
                    AppearanceTheme.almondBlossom => const Color(
                      0xff006258,
                    ).toAccentColor(),
                    AppearanceTheme.impressionSunrise => const Color(
                      0xffb03c21,
                    ).toAccentColor(),
                    _ => Colors.blue,
                  },
        fontFamily: AppFonts.primaryFor(settings.language),
      ),
      routeInformationParser: router.routeInformationParser,
      routerDelegate: router.routerDelegate,
      routeInformationProvider: router.routeInformationProvider,
      builder: (context, child) {
        // Applied above the Navigator, so the scale reaches every route,
        // dialog and the self-drawn window caption.
        final content = OverlayGlass(
          palette: glass,
          tint: settings.liquidGlassTint,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(
                UiFontScale.factorFromValue(settings.uiFontScale),
              ),
            ),
            child: _LinuxWindowCornerClip(
              child: _MouseBackNavigationListener(
                router: router,
                navigationStackNotifier: ref.read(
                  navigationStackProvider.notifier,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ?child,
                    const ToastHost(),
                    const SslTrustDialogHost(),
                    const CelebrationOverlayHost(),
                    if (!kIsWeb && Platform.isWindows)
                      ValueListenableBuilder<int>(
                        valueListenable: WindowsPreferencesRecovery.revision,
                        builder: (context, revision, _) {
                          final events = WindowsPreferencesRecovery.events;
                          if (events.isEmpty ||
                              _dismissedRecoveryRevision == revision) {
                            return const SizedBox.shrink();
                          }
                          return WindowsPreferencesRecoveryNotice(
                            temporary: events.any((event) =>
                                event.mode != PreferencesRecoveryMode.backup),
                            writeFailure: events.any((event) =>
                                event.mode == PreferencesRecoveryMode.writeFailure),
                            preservedPath: events
                                .map((event) => event.preservedPath)
                                .whereType<String>()
                                .firstOrNull,
                            onDismiss: () => setState(() {
                              _dismissedRecoveryRevision = revision;
                            }),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        if (kIsWeb || !Platform.isMacOS) return content;
        return MacosTopEdgeAppearance(
          router: router,
          isDark: isDark,
          applyShade: (shade) => _windowChannel.invokeMethod<void>(
            'setTopEdgeDimColor',
            {'a': 128, 'r': shade, 'g': shade, 'b': shade},
          ),
          child: content,
        );
      },
    );
  }
}

/// Synchronizes the native top edge without rebuilding the Router subtree.
class MacosTopEdgeAppearance extends StatefulWidget {
  const MacosTopEdgeAppearance({
    super.key,
    required this.router,
    required this.isDark,
    required this.applyShade,
    required this.child,
  });

  final GoRouter router;
  final bool isDark;
  final Future<void> Function(int shade) applyShade;
  final Widget child;

  @override
  State<MacosTopEdgeAppearance> createState() => _MacosTopEdgeAppearanceState();
}

class _MacosTopEdgeAppearanceState extends State<MacosTopEdgeAppearance> {
  bool _pending = false;

  @override
  void initState() {
    super.initState();
    widget.router.routerDelegate.addListener(_scheduleSync);
    _scheduleSync();
  }

  @override
  void didUpdateWidget(MacosTopEdgeAppearance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.router != widget.router) {
      oldWidget.router.routerDelegate.removeListener(_scheduleSync);
      widget.router.routerDelegate.addListener(_scheduleSync);
    }
    if (oldWidget.router != widget.router ||
        oldWidget.isDark != widget.isDark) {
      _scheduleSync();
    }
  }

  @override
  void dispose() {
    widget.router.routerDelegate.removeListener(_scheduleSync);
    super.dispose();
  }

  void _scheduleSync() {
    // GoRouter can notify synchronously while its Router is mounting.
    if (_pending) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      if (!mounted) return;
      final routes = widget.router.routerDelegate.currentConfiguration;
      final path = routes.isEmpty ? '' : routes.last.matchedLocation;
      final darkCaption =
          widget.isDark ||
          path.startsWith('/player/') ||
          path.startsWith('/live/');
      unawaited(widget.applyShade(darkCaption ? 0x20 : 0xF3));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// GTK's frameless window (TitleBarStyle.hidden) has square corners on Linux;
/// clip the whole app to a rounded rect so the window edges look rounded too.
class _LinuxWindowCornerClip extends StatelessWidget {
  const _LinuxWindowCornerClip({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || !Platform.isLinux) {
      return child;
    }
    return LinuxWindowCornerClip(child: child);
  }
}

class _MouseBackNavigationListener extends StatelessWidget {
  const _MouseBackNavigationListener({
    required this.router,
    required this.navigationStackNotifier,
    required this.child,
  });

  final GoRouter router;
  final NavigationStackNotifier navigationStackNotifier;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      child: child,
    );
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (event.buttons != kBackMouseButton) {
      return;
    }

    final previousPath = navigationStackNotifier.pop();
    if (previousPath != null && previousPath.isNotEmpty) {
      router.go(previousPath);
      return;
    }

    if (router.canPop()) {
      router.pop();
      return;
    }

    if (router.routeInformationProvider.value.uri.path != '/home') {
      router.go('/home');
    }
  }
}
