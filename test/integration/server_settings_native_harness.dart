// Native-only harness for driving the real settings forms against a disposable
// local server. Run with `flutter run -d macos -t` and this file's path,
// passing LIVE_AUTOSAVE_URL and LIVE_AUTH_CODE via --dart-define.
import 'dart:convert';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_driver/driver_extension.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fly_narwhal/data/models/file_models.dart';
import 'package:fly_narwhal/providers/file_providers.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/fly_narwhal_client_auth.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/settings/settings_screen.dart';
import 'package:fly_narwhal/ui/features/settings/settings_subpage.dart';
import 'package:fly_narwhal/ui/settings/settings_page.dart';
import 'package:fly_narwhal/ui/settings/settings_section.dart';
import 'package:fly_narwhal/ui/shared/toast.dart';

Future<void> main() async {
  const url = String.fromEnvironment('LIVE_AUTOSAVE_URL');
  const code = String.fromEnvironment('LIVE_AUTH_CODE');
  const guid = 'native-autosave-e2e';
  if (!['127.0.0.1', 'localhost', '::1'].contains(Uri.tryParse(url)?.host) ||
      code.isEmpty) {
    throw StateError('Use a disposable local server and test authorization.');
  }
  late final GoRouter router;
  late final ProviderContainer container;
  enableFlutterDriverExtension(
    handler: (path) async {
      if (path == 'seed-cpu-only') {
        final ds = container.read(flyNarwhalRemoteDataSourceProvider);
        final result = await ds.saveGpuDecodeConfig(
          hwAccel: 'none',
          hwAccelEnabled: true,
          hwAccelCpuFallback: true,
        );
        return result.getOrThrow().isSuccess() ? 'ok' : 'failed';
      }
      if (path == 'read-connection') {
        final state = container.read(settingsProvider);
        return jsonEncode({
          'enabled': state.flyNarwhalServerEnabled,
          'url': state.flyNarwhalServerBaseUrl,
          'hasCode': state.hasFlyNarwhalAuthCode,
        });
      }
      if (path == 'read-smart-skip' ||
          path == 'read-danmu' ||
          path == 'read-gpu' ||
          path == 'read-scan') {
        final ds = container.read(flyNarwhalRemoteDataSourceProvider);
        return jsonEncode(switch (path) {
          'read-smart-skip' => (await ds.getSmartSkipConfig(
            userGuid: guid,
          )).getOrThrow().data!.toJson(),
          'read-danmu' =>
            (await ds.getDanmuSourceConfig()).getOrThrow().data!.toJson(),
          'read-gpu' => switch ((await ds.getGpuDecodeConfig())
              .getOrThrow()
              .data!) {
            final c => {
              'device': c.hwAccel,
              'enabled': c.hwAccelEnabled,
              'fallback': c.hwAccelCpuFallback,
            },
          },
          _ => switch ((await ds.getThumbnailScanConfig()).getOrThrow().data!) {
            final c => {
              'cron': c.cron,
              'enabled': c.enabled,
              'dirs': c.dirs,
              'lastRunId': c.lastRunId,
            },
          },
        });
      }
      final routePath = Uri.tryParse(path ?? '')?.path;
      if (routePath == SettingsSection.server.path ||
          SettingsPage.values.any(
            (page) =>
                page.section == SettingsSection.server &&
                page.path == routePath,
          )) {
        router.go(path!);
        return 'ok';
      }
      return 'not a server settings route';
    },
  );
  WidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({
    '$guid::fly_narwhal_server_enabled': true,
    '$guid::fly_narwhal_server_base_url': url,
    '$guid::fly_narwhal_server_auth_code': code,
  });
  final prefs = await SharedPreferences.getInstance();
  router = GoRouter(
    initialLocation: SettingsSection.server.path,
    routes: [
      GoRoute(
        path: SettingsSection.server.path,
        builder: (_, _) =>
            const SettingsScreen(section: SettingsSection.server),
      ),
      for (final page in SettingsPage.values.where(
        (p) => p.section == SettingsSection.server,
      ))
        GoRoute(
          path: page.path,
          builder: (_, state) => SettingsSubpage(page: page, state: state),
        ),
    ],
  );
  container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      currentUserGuidProvider.overrideWithValue(guid),
      // The file tree is synthetic; all server settings reads/writes are live.
      authorizedDirsProvider.overrideWith(
        (_) async => [AuthDir(path: '/nonexistent/autosave-native-e2e')],
      ),
      filesByPathProvider.overrideWith((_, _) async => []),
      flyNarwhalCanWriteServerConfigProvider.overrideWithValue(true),
    ],
  );
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: FluentApp.router(
        routerConfig: router,
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (_, child) => Stack(children: [child!, const ToastHost()]),
      ),
    ),
  );
}
