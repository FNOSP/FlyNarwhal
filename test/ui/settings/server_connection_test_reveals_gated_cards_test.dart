import 'dart:async';

import 'package:dio/dio.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_remote_data_source.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_server_release_data_source.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/index.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/fly_narwhal_server_capabilities.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/providers/update_providers.dart';
import 'package:fly_narwhal/ui/features/settings/settings_screen.dart';
import 'package:fly_narwhal/ui/settings/settings_section.dart';
import 'package:fly_narwhal/ui/shared/toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The FlyNarwhal server, mocked at the data-source boundary. [version] is
/// mutable so a test can simulate the server being upgraded while the client
/// keeps running.
class _FakeServer extends FlyNarwhalRemoteDataSource {
  _FakeServer({required this.version})
    : super(
        getToken: () => '',
        getCookie: () => '',
        getFnBaseUrl: () => '',
        getFlyNarwhalBaseUrl: () => '',
        getAuthCode: () => '',
      );

  String version;
  Completer<void>? delay;
  int versionCalls = 0;

  @override
  Future<ApiResult<SmartAnalysisResult<String>>> getVersion({
    String? baseUrl,
  }) async {
    versionCalls++;
    if (delay case final gate?) await gate.future;
    return Success(
      SmartAnalysisResult<String>(code: 0, msg: 'ok', data: version),
    );
  }
}

/// The signed-in user. The version probe only runs after login, when the
/// user-scoped server settings and the request authorization are readable.
const String _guid = 'e1c5e2b7-8a7d-4d4c-9a52-6f3c2a1b0d9e';
final _signedInUserGuidProvider = StateProvider<String?>((ref) => _guid);

void main() {
  late SharedPreferences prefs;
  late ProviderContainer container;

  Future<void> seedConfiguredServer(String baseUrl) async {
    // The server settings are scoped by the signed-in guid.
    await prefs.setBool('$_guid::fly_narwhal_server_enabled', true);
    await prefs.setString('$_guid::fly_narwhal_server_base_url', baseUrl);
    await prefs.setString('$_guid::fly_narwhal_server_auth_code', 'FN1_TEST');
  }

  Future<void> pumpSettings(WidgetTester tester, _FakeServer server) async {
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        currentUserGuidProvider.overrideWith(
          (ref) => ref.watch(_signedInUserGuidProvider),
        ),
        flyNarwhalRemoteDataSourceProvider.overrideWithValue(server),
        flyNarwhalServerReleaseDataSourceProvider.overrideWithValue(
          FlyNarwhalServerReleaseDataSource(dio: Dio(), userAgent: 'test'),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: FluentApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...FluentLocalizations.localizationsDelegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: const Stack(
            children: [
              SettingsScreen(section: SettingsSection.server),
              ToastHost(),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets(
    'Test re-probes and reveals the gated cards after an in-place server upgrade',
    (tester) async {
      // Regression test for probeFlyNarwhalServer bypassing
      // serverVersionProbeProvider: entering the page cached "legacy" for this
      // address, then the server was upgraded to 2.1.0 without the address or
      // auth code changing. Clicking "Test" must publish the fresh answer to
      // flyNarwhalServerCapabilitiesProvider — not just toast it — or the
      // 2.0.0/2.1.0-gated cards stay hidden even though the toast says 2.1.0.
      const baseUrl = 'http://192.168.31.73:5367';
      await seedConfiguredServer(baseUrl);
      final server = _FakeServer(version: '1.9.0');
      await pumpSettings(tester, server);

      expect(find.text('智能跳过配置'), findsNothing);
      expect(find.text('连接与授权'), findsOneWidget);
      expect(find.text('智能分析'), findsNothing);

      server.version = '2.1.0';
      final testButton = find
          .byKey(const ValueKey('settings-fly-narwhal-test'))
          .first;
      await tester.ensureVisible(testButton);
      await tester.pumpAndSettle();
      await tester.tap(testButton);
      await tester.pumpAndSettle();

      expect(find.textContaining('飞鲸服务端连接成功，当前服务端版本号：2.1.0'), findsOneWidget);
      expect(find.text('智能跳过配置'), findsOneWidget);
      expect(find.text('弹弹play 弹幕源'), findsOneWidget);
      expect(find.text('视频预览图生成'), findsOneWidget);
      expect(find.text('智能分析'), findsOneWidget);
      expect(find.text('弹幕'), findsOneWidget);
      expect(find.text('预览图'), findsOneWidget);
      expect(find.text('硬件加速'), findsOneWidget);
      expect(find.text('GPU 硬件加速'), findsOneWidget);
    },
  );

  test(
    'version probe retries after the settings deep link gains a user',
    () async {
      await seedConfiguredServer('http://192.168.31.73:5367');
      final server = _FakeServer(version: '2.1.0');
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          _signedInUserGuidProvider.overrideWith((ref) => null),
          currentUserGuidProvider.overrideWith(
            (ref) => ref.watch(_signedInUserGuidProvider),
          ),
          flyNarwhalRemoteDataSourceProvider.overrideWithValue(server),
        ],
      );
      addTearDown(container.dispose);
      expect(
        (await container.read(serverVersionProbeProvider.future))
            .capabilities
            .versionKnown,
        isFalse,
      );
      expect(server.versionCalls, 0);
      container.read(_signedInUserGuidProvider.notifier).state = _guid;
      expect(
        (await container.read(serverVersionProbeProvider.future))
            .capabilities
            .supportsThumbnailScheduling,
        isTrue,
      );
      expect(server.versionCalls, 1);
    },
  );

  test('Version probe does not run before login', () async {
    // Signed out, the app reads the global namespace; the configured server
    // must still not be probed — there is no guid to scope the request with.
    await prefs.setBool('fly_narwhal_server_enabled', true);
    await prefs.setString(
      'fly_narwhal_server_base_url',
      'http://192.168.31.73:5367',
    );
    await prefs.setString('fly_narwhal_server_auth_code', 'FN1_TEST');
    final server = _FakeServer(version: '2.1.0');
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        currentUserGuidProvider.overrideWith((ref) => null),
        flyNarwhalRemoteDataSourceProvider.overrideWithValue(server),
      ],
    );
    addTearDown(container.dispose);

    final skipped = await container.read(serverVersionProbeProvider.future);
    expect(skipped.failure, isNull);
    expect(server.versionCalls, 0);
  });

  testWidgets('logout skips the global server without a failure toast', (
    tester,
  ) async {
    await seedConfiguredServer('http://localhost:5367');
    await prefs.setBool('fly_narwhal_server_enabled', true);
    await prefs.setString(
      'fly_narwhal_server_base_url',
      'http://localhost:5368',
    );
    await prefs.setString('fly_narwhal_server_auth_code', 'FN1_GLOBAL');
    final server = _FakeServer(version: '1.9.0');
    await pumpSettings(tester, server);
    final calls = server.versionCalls;
    expect(calls, greaterThan(0));

    container.read(_signedInUserGuidProvider.notifier).state = null;
    await tester.pumpAndSettle();
    final result = await container.read(serverVersionProbeProvider.future);
    expect(result.capabilities.versionKnown, isFalse);
    expect(result.failure, isNull);
    expect(server.versionCalls, calls);
    expect(find.textContaining('获取飞鲸服务端版本失败'), findsNothing);
  });

  testWidgets(
    'a late failure is silent after the session changes for the same user',
    (tester) async {
      await seedConfiguredServer('http://localhost:5367');
      final gate = Completer<void>();
      final server = _FakeServer(version: '')..delay = gate;
      await pumpSettings(tester, server);
      expect(server.versionCalls, greaterThan(0));
      container.read(authRefreshProvider.notifier).state++;
      gate.complete();
      await tester.pumpAndSettle();
      final result = await container.read(serverVersionProbeProvider.future);
      expect(result.failure, serverReturnedNoVersion);
      expect(find.textContaining('获取飞鲸服务端版本失败'), findsNothing);
    },
  );

  testWidgets('a blank version from the server still shows a failure', (
    tester,
  ) async {
    await seedConfiguredServer('http://localhost:5367');
    final server = _FakeServer(version: '   ');
    await pumpSettings(tester, server);
    expect(server.versionCalls, greaterThan(0));
    final result = await container.read(serverVersionProbeProvider.future);
    expect(result.failure, serverReturnedNoVersion);
    expect(find.textContaining('FlyNarwhal 服务端未返回版本号'), findsOneWidget);
  });
}
