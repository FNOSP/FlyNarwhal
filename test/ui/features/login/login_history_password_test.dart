import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/config/runtime_configuration.dart';
import 'package:fly_narwhal/core/security/password_cipher.dart';
import 'package:fly_narwhal/data/models/login_history.dart';
import 'package:fly_narwhal/data/storage/login_history_password_service.dart';

void main() {
  group('LoginHistoryPasswordService', () {
    late LoginHistoryPasswordService service;

    setUp(() {
      // Use a test-only secret bridge for deterministic crypto
      final bridge = MemorySecretBridge({
        RuntimeSecret.flyNarwhalSecret: utf8.encode('test-secret-key-32bytes-long!!'),
      });
      final config = NativeRuntimeConfiguration(bridge);
      final cipher = PasswordCipher(config);
      service = LoginHistoryPasswordService(cipher);
    });

    test('returns plain password when passwordEncrypted is false (NAS login)',
        () async {
      // NAS login stores password without encryption
      final entry = LoginHistory(
        host: '',
        port: 0,
        username: 'admin',
        password: 'plain-nas-password',
        passwordEncrypted: false,
        isHttps: true,
        rememberPassword: true,
        isNasLogin: true,
        fnId: 'test-fn-id',
      );

      final result = await service.decryptForDisplay(entry);

      expect(result.password, 'plain-nas-password');
      expect(result.shouldClear, false);
    });

    test('returns null password when password is null', () async {
      final entry = LoginHistory(
        host: '192.168.1.1',
        port: 5666,
        username: 'admin',
        password: null,
        isHttps: false,
        rememberPassword: false,
      );

      final result = await service.decryptForDisplay(entry);

      expect(result.password, isNull);
      expect(result.shouldClear, false);
    });

    test('returns null password when password is empty', () async {
      final entry = LoginHistory(
        host: '192.168.1.1',
        port: 5666,
        username: 'admin',
        password: '',
        isHttps: false,
        rememberPassword: false,
      );

      final result = await service.decryptForDisplay(entry);

      expect(result.password, isNull);
      expect(result.shouldClear, false);
    });

    test('decrypts encrypted password from normal login', () async {
      // Normal login encrypts password before storage
      const originalPassword = 'my-secure-password';
      final encrypted = await service.encryptForStorage(originalPassword);

      final entry = LoginHistory(
        host: '192.168.1.1',
        port: 5666,
        username: 'admin',
        password: encrypted,
        passwordEncrypted: true,
        isHttps: false,
        rememberPassword: true,
      );

      final result = await service.decryptForDisplay(entry);

      expect(result.password, originalPassword);
      expect(result.shouldClear, false);
    });

    test('encryptForStorage returns null for empty password', () async {
      final result = await service.encryptForStorage('');
      expect(result, isNull);
    });

    test('encryptForStorage returns null for null password', () async {
      final result = await service.encryptForStorage(null);
      expect(result, isNull);
    });
  });

  group('LoginHistory', () {
    test('NAS login equality by fnId + username + isHttps', () {
      final a = LoginHistory(
        host: '',
        port: 0,
        username: 'admin',
        isHttps: true,
        rememberPassword: true,
        isNasLogin: true,
        fnId: 'my-nas',
      );
      final b = LoginHistory(
        host: '',
        port: 0,
        username: 'admin',
        password: 'different-password',
        isHttps: true,
        rememberPassword: false,
        isNasLogin: true,
        fnId: 'my-nas',
      );

      expect(a, equals(b));
    });

    test('NAS login inequality when fnId differs', () {
      final a = LoginHistory(
        host: '',
        port: 0,
        username: 'admin',
        isHttps: true,
        rememberPassword: true,
        isNasLogin: true,
        fnId: 'nas-1',
      );
      final b = LoginHistory(
        host: '',
        port: 0,
        username: 'admin',
        isHttps: true,
        rememberPassword: true,
        isNasLogin: true,
        fnId: 'nas-2',
      );

      expect(a, isNot(equals(b)));
    });

    test('getEndpoint returns fnId for NAS login', () {
      final entry = LoginHistory(
        host: '',
        port: 0,
        username: 'admin',
        isHttps: true,
        rememberPassword: true,
        isNasLogin: true,
        fnId: 'my-nas-id',
      );

      expect(entry.getEndpoint(), 'my-nas-id');
    });

    test('getEndpoint returns FN Connect when fnId is empty', () {
      final entry = LoginHistory(
        host: '',
        port: 0,
        username: 'admin',
        isHttps: true,
        rememberPassword: true,
        isNasLogin: true,
        fnId: '',
      );

      expect(entry.getEndpoint(), 'FN Connect');
    });

    test('getEndpoint returns host:port for normal login', () {
      final entry = LoginHistory(
        host: '192.168.1.100',
        port: 5666,
        username: 'admin',
        isHttps: false,
        rememberPassword: true,
        displayHost: '192.168.1.100',
        displayPort: 5666,
      );

      expect(entry.getEndpoint(), '192.168.1.100:5666');
    });
  });
}
