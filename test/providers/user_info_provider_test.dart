import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fly_narwhal/core/constants/app_constants.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/user_remote_data_source.dart';
import 'package:fly_narwhal/data/models/user_info.dart';
import 'package:fly_narwhal/providers/providers.dart';

class MockUserRemoteDataSource extends Mock implements UserRemoteDataSource {}

void main() {
  late MockUserRemoteDataSource mockDataSource;

  ProviderContainer createContainer(SharedPreferences prefs) {
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        userRemoteDataSourceProvider.overrideWithValue(mockDataSource),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    mockDataSource = MockUserRemoteDataSource();
  });

  test('skips /user/info request when local session is missing', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = createContainer(prefs);

    await container.read(userInfoProvider.notifier).loadUserInfo();

    verifyNever(() => mockDataSource.getUserInfo());
    expect(container.read(userInfoProvider).valueOrNull, isNull);
    expect(container.read(authRefreshProvider), 0);
  });

  test('keeps session and stores user info when /user/info succeeds', () async {
    SharedPreferences.setMockInitialValues({
      StorageKeys.authToken: 'token',
      StorageKeys.baseUrl: 'https://example.com',
      StorageKeys.cookieState: 'Trim-MC-token=token',
    });
    final prefs = await SharedPreferences.getInstance();
    final container = createContainer(prefs);
    final user = UserInfo(guid: 'user-1', username: 'tester', isAdmin: 1);

    when(() => mockDataSource.getUserInfo())
        .thenAnswer((_) async => Success(user));

    await container.read(userInfoProvider.notifier).loadUserInfo();

    expect(container.read(userInfoProvider).valueOrNull, user);
    expect(container.read(preferencesManagerProvider).getToken(), 'token');
    expect(container.read(authRefreshProvider), 0);
  });

  test('clears local session when /user/info returns unauthorized', () async {
    SharedPreferences.setMockInitialValues({
      StorageKeys.authToken: 'expired-token',
      StorageKeys.baseUrl: 'https://example.com',
      StorageKeys.cookieState: 'Trim-MC-token=expired-token',
    });
    final prefs = await SharedPreferences.getInstance();
    final container = createContainer(prefs);

    when(() => mockDataSource.getUserInfo()).thenAnswer(
      (_) async => const ResultFailure(
        FailureInfo(
          message: 'unauthorized',
          code: ResponseCodes.unauthorized,
          displayMessage: 'unauthorized',
        ),
      ),
    );

    await container.read(userInfoProvider.notifier).loadUserInfo();

    final preferences = container.read(preferencesManagerProvider);
    expect(container.read(userInfoProvider).valueOrNull, isNull);
    expect(preferences.getToken(), isNull);
    expect(preferences.getBaseUrl(), isNull);
    expect(preferences.getCookie(), isNull);
    expect(container.read(authRefreshProvider), 1);
  });

  test(
    'clears local session when /user/info fails with non-auth error',
    () async {
      SharedPreferences.setMockInitialValues({
        StorageKeys.authToken: 'token',
        StorageKeys.baseUrl: 'https://example.com',
        StorageKeys.cookieState: 'Trim-MC-token=token',
      });
      final prefs = await SharedPreferences.getInstance();
      final container = createContainer(prefs);

      when(() => mockDataSource.getUserInfo()).thenAnswer(
        (_) async => const ResultFailure(
          FailureInfo(message: 'network down', displayMessage: 'network down'),
        ),
      );

      await container.read(userInfoProvider.notifier).loadUserInfo();

      final state = container.read(userInfoProvider);
      final preferences = container.read(preferencesManagerProvider);
      expect(state.valueOrNull, isNull);
      expect(preferences.getToken(), isNull);
      expect(preferences.getBaseUrl(), isNull);
      expect(preferences.getCookie(), isNull);
      expect(container.read(authRefreshProvider), 1);
    },
  );
}
