import 'package:dio/dio.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/constants/app_constants.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_remote_data_source.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_server_release_data_source.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/index.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/providers/update_providers.dart';
import 'package:fly_narwhal/ui/features/settings/settings_screen.dart';
import 'package:fly_narwhal/ui/settings/settings_section.dart';
import 'package:fly_narwhal/ui/shared/toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A server that answers the version probe with a business error envelope,
/// exactly as the real interceptor does for 4109 (HTTP 401 + JSON body).
class _RejectingServer extends FlyNarwhalRemoteDataSource {
  _RejectingServer({required this.status, required this.body})
      : super(
          getToken: () => '',
          getCookie: () => '',
          getFnBaseUrl: () => '',
          getFlyNarwhalBaseUrl: () => '',
          getAuthCode: () => 'FN1_TEST',
        );

  final int status;
  final String body;

  @override
  Future<ApiResult<SmartAnalysisResult<String>>> getVersion({
    String? baseUrl,
  }) async {
    final request = RequestOptions(path: ApiEndpoints.flyNarwhalVersion);
    return ResultFailure(
      FlyNarwhalRemoteDataSource.debugParseBusinessFailure(
        DioException(
          requestOptions: request,
          type: DioExceptionType.badResponse,
          response: Response<Object?>(
            requestOptions: request,
            statusCode: status,
            data: body,
          ),
        ),
      ),
    );
  }
}

/// The signed-in user. Server settings are stored under this guid, and the
/// version probe only runs after login.
const String _guid = 'e1c5e2b7-8a7d-4d4c-9a52-6f3c2a1b0d9e';

void main() {
  late SharedPreferences prefs;

  Future<void> pumpSettings(
    WidgetTester tester,
    FlyNarwhalRemoteDataSource server,
  ) async {
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        currentUserGuidProvider.overrideWithValue(_guid),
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
    await prefs.setBool('$_guid::fly_narwhal_server_enabled', true);
    await prefs.setString(
      '$_guid::fly_narwhal_server_base_url',
      'http://192.168.31.73:5367',
    );
    await prefs.setString('$_guid::fly_narwhal_server_auth_code', 'FN1_TEST');
  });

  testWidgets(
    'a 4109 rejection on the version probe toasts the Chinese text, '
    'not the English server message',
    (tester) async {
      await pumpSettings(
        tester,
        _RejectingServer(
          status: 401,
          body: '{"code":4109,"msg":"Legacy authorization is disabled; '
              'upgrade the client and use a new authorization code",'
              '"isSuccess":false}',
        ),
      );

      expect(
        find.textContaining('获取飞鲸服务端版本失败：旧版授权方式已停用'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Legacy authorization is disabled'),
        findsNothing,
      );
    },
  );
}
