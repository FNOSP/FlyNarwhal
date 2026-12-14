import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_remote_data_source.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_server_release_data_source.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/index.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/fly_narwhal_client_auth.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/providers/update_providers.dart';
import 'package:fly_narwhal/ui/features/settings/settings_screen.dart';
import 'package:fly_narwhal/ui/settings/settings_section.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:fly_narwhal/ui/shared/painting_glass.dart';
import 'package:fly_narwhal/ui/shared/toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A 32-byte FNK2 secret, base64url-encoded — only the prefix matters to the
/// probe gate, but a well-formed code keeps the rest of the page honest.
const String _fnk2Code = 'FNK2_AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// The signed-in user. Server settings and the code snapshot are stored under
/// this guid, and the version probe only runs after login.
const String _guid = 'e1c5e2b7-8a7d-4d4c-9a52-6f3c2a1b0d9e';

/// The FlyNarwhal server, mocked at the data-source boundary. `info` is
/// mutable so a test can flip the code's scope mid-flight and come back to
/// the app, which is exactly how an admin change reaches a running client.
class _FakeServer extends FlyNarwhalRemoteDataSource {
  _FakeServer({this.info, this.failureCode})
    : super(
        getToken: () => '',
        getCookie: () => '',
        getFnBaseUrl: () => '',
        getFlyNarwhalBaseUrl: () => '',
        getAuthCode: () => '',
      );

  ClientCodeInfo? info;
  final int? failureCode;
  int clientCodeCalls = 0;

  /// Newer than 2.0.0, so the version-gated write cards are drawn at all.
  static const String _version = '2.1.2';

  @override
  Future<ApiResult<SmartAnalysisResult<String>>> getVersion({
    String? baseUrl,
  }) async {
    return Success(
      SmartAnalysisResult<String>(code: 0, msg: 'ok', data: _version),
    );
  }

  @override
  Future<ApiResult<SmartAnalysisResult<ClientCodeInfo>>>
  getClientCodeInfo() async {
    clientCodeCalls++;
    final code = failureCode;
    if (code != null) {
      return ResultFailure(
        FailureInfo(
          code: code,
          message: 'rejected',
          displayMessage: 'rejected',
        ),
      );
    }
    return Success(
      SmartAnalysisResult<ClientCodeInfo>(code: 0, msg: 'ok', data: info!),
    );
  }
}

/// Answers api.github.com's `/releases/latest` without any network, so the
/// entry-time version check stays quiet.
class _FakeGitHub implements Interceptor {
  _FakeGitHub(this.tagName);

  final String tagName;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!options.uri.path.endsWith('/releases/latest')) {
      handler.next(options);
      return;
    }
    handler.resolve(
      Response<Object?>(
        requestOptions: options,
        statusCode: 200,
        data: {'tag_name': tagName, 'assets': <Object>[]},
      ),
    );
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) =>
      handler.next(response);

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) =>
      handler.next(err);
}

ClientCodeInfo _info({required String scope, String name = 'dev'}) {
  return ClientCodeInfo(
    name: name,
    expireTime: null,
    permanent: true,
    status: 'ACTIVE',
    scope: scope,
    boundDeviceId: null,
    boundDeviceLabel: null,
    serverTime: 0,
  );
}

void main() {
  late SharedPreferences prefs;

  Future<void> seedConfiguredServer({String code = _fnk2Code}) async {
    await prefs.setBool('$_guid::fly_narwhal_server_enabled', true);
    await prefs.setString(
      '$_guid::fly_narwhal_server_base_url',
      'http://192.168.1.1:5365',
    );
    await prefs.setString('$_guid::fly_narwhal_server_auth_code', code);
  }

  Future<void> seedSnapshot(ClientCodeInfo info) async {
    await prefs.setString(
      '$_guid::fly_narwhal_server_auth_code_meta',
      jsonEncode(info.toJson()),
    );
  }

  Future<ProviderContainer> pumpSettings(
    WidgetTester tester,
    _FakeServer server, {
    PaintingGlass? glass,
  }) async {
    // The write-gated cards sit far down the page; a tall viewport keeps them
    // built so their presence can be asserted directly.
    tester.view.physicalSize = const Size(1400, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        currentUserGuidProvider.overrideWithValue(_guid),
        flyNarwhalRemoteDataSourceProvider.overrideWithValue(server),
        flyNarwhalServerReleaseDataSourceProvider.overrideWithValue(
          FlyNarwhalServerReleaseDataSource(
            dio: Dio()..interceptors.add(_FakeGitHub('v2.1.2')),
            userAgent: 'test',
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: FluentApp(
          builder: glass == null
              ? null
              : (context, child) => OverlayGlass(palette: glass, child: child!),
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
    return container;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  testWidgets('entering settings pulls the current scope from /me', (
    tester,
  ) async {
    await seedConfiguredServer();
    final server = _FakeServer(info: _info(scope: 'READ_ONLY'));
    final container = await pumpSettings(tester, server);

    expect(server.clientCodeCalls, 1);
    expect(find.textContaining('dev · 永久 · 只读'), findsOneWidget);
    expect(container.read(flyNarwhalCanWriteServerConfigProvider), isFalse);
  });

  testWidgets(
    'a scope change made while the page is open hides the write cards',
    (tester) async {
      await seedConfiguredServer();
      final server = _FakeServer(info: _info(scope: 'READ_WRITE'));
      final container = await pumpSettings(tester, server);
      const cardKey = ValueKey('settings-fly-narwhal-smart-skip-config');

      expect(find.byKey(cardKey), findsOneWidget);
      expect(container.read(flyNarwhalCanWriteServerConfigProvider), isTrue);

      // The admin flips the code to read-only in another window; coming back to
      // the app must be enough — no button, no re-entry.
      server.info = _info(scope: 'READ_ONLY');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(server.clientCodeCalls, 2);
      expect(find.byKey(cardKey), findsNothing);
      expect(find.textContaining('dev · 永久 · 只读'), findsOneWidget);
      expect(container.read(flyNarwhalCanWriteServerConfigProvider), isFalse);
    },
  );

  testWidgets('regaining write access brings the cards back', (tester) async {
    await seedConfiguredServer();
    await seedSnapshot(_info(scope: 'READ_ONLY'));
    final server = _FakeServer(info: _info(scope: 'READ_WRITE'));
    await pumpSettings(tester, server);

    expect(find.textContaining('dev · 永久 · 读写'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-fly-narwhal-smart-skip-config')),
      findsOneWidget,
    );
  });

  testWidgets('a disabled code drops the stale snapshot', (tester) async {
    await seedConfiguredServer();
    await seedSnapshot(_info(scope: 'READ_WRITE'));
    final server = _FakeServer(failureCode: 4103);
    await pumpSettings(tester, server);

    expect(
      prefs.getString('$_guid::fly_narwhal_server_auth_code_meta'),
      isNull,
      reason: 'a rejected code must not keep advertising its old scope',
    );
    expect(find.textContaining('已填写飞鲸服务端授权码'), findsOneWidget);
  });

  testWidgets('glass auth dialog uses hand cursors only over its actions', (
    tester,
  ) async {
    await seedConfiguredServer(code: 'FN1_TEST');
    await pumpSettings(
      tester,
      _FakeServer(info: _info(scope: 'READ_ONLY')),
      glass: PaintingGlass.rhone,
    );
    await tester.tap(
      find.byKey(const ValueKey('settings-fly-narwhal-auth-code-edit')),
    );
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    final cancel = tester.getRect(
      find.byKey(const ValueKey('app-dialog-secondary')),
    );
    final confirm = tester.getRect(
      find.byKey(const ValueKey('app-dialog-primary')).first,
    );
    Future<void> checkCursor(Offset point, MouseCursor expected) async {
      await mouse.moveTo(point);
      await tester.pump();
      expect(
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
        expected,
        reason: 'at $point',
      );
    }

    await checkCursor(cancel.center, SystemMouseCursors.click);
    await checkCursor(
      cancel.centerRight - const Offset(4, 0),
      SystemMouseCursors.click,
    );
    await checkCursor(
      (cancel.centerRight + confirm.centerLeft) / 2,
      SystemMouseCursors.basic,
    );
    await checkCursor(
      confirm.centerLeft + const Offset(4, 0),
      SystemMouseCursors.click,
    );
    await checkCursor(confirm.center, SystemMouseCursors.click);
  });

  testWidgets('auth code is saved only by the confirm button', (tester) async {
    const prefKey = '$_guid::fly_narwhal_server_auth_code';
    const originalCode = 'FN1_TEST';
    const changedCode = 'FN1_CHANGED';
    await seedConfiguredServer(code: originalCode);
    await pumpSettings(tester, _FakeServer(info: _info(scope: 'READ_ONLY')));

    final edit = find.byKey(
      const ValueKey('settings-fly-narwhal-auth-code-edit'),
    );
    final input = find.byKey(
      const ValueKey('settings-fly-narwhal-auth-code-input'),
    );

    Future<void> openAndEdit() async {
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.enterText(input, changedCode);
    }

    await openAndEdit();
    final cancel = find.text('取消');
    final confirm = find.text('确定');
    expect(tester.getCenter(cancel).dx, lessThan(tester.getCenter(confirm).dx));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(input, findsOneWidget);
    expect(prefs.getString(prefKey), originalCode);

    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(prefs.getString(prefKey), originalCode);

    await openAndEdit();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(input, findsNothing);
    expect(prefs.getString(prefKey), changedCode);
  });

  testWidgets('a legacy FN1 code never asks /me', (tester) async {
    await seedConfiguredServer(code: 'FN1_TEST');
    final server = _FakeServer(info: _info(scope: 'READ_ONLY'));
    await pumpSettings(tester, server);

    expect(server.clientCodeCalls, 0);
  });
}
