import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/login/login_js_injection.dart';

void main() {
  group('LoginJsInjectionBuilder', () {
    test('embeds auto-login credentials into JS output', () {
      final builder = LoginJsInjectionBuilder(
        autoLoginUsernameLiteral: jsonEncode('admin'),
        autoLoginPasswordLiteral: jsonEncode('secret123'),
        allowAutoLogin: true,
        rememberPasswordLabel: jsonEncode('Remember password'),
        usernameHistoryJsonLiteral: jsonEncode(['admin', 'user2']),
      );

      final js = builder.build();

      // Verify credentials are embedded
      expect(js, contains('var AUTO_LOGIN_USER = "admin";'));
      expect(js, contains('var AUTO_LOGIN_PASS = "secret123";'));
      expect(js, contains('var ALLOW_AUTO_LOGIN = true;'));
      expect(js, contains('"admin"'));
      expect(js, contains('"user2"'));
    });

    test('disables auto-login when allowAutoLogin is false', () {
      final builder = LoginJsInjectionBuilder(
        autoLoginUsernameLiteral: jsonEncode('admin'),
        autoLoginPasswordLiteral: jsonEncode(''),
        allowAutoLogin: false,
        rememberPasswordLabel: jsonEncode('Remember password'),
        usernameHistoryJsonLiteral: jsonEncode(<String>[]),
      );

      final js = builder.build();

      expect(js, contains('var ALLOW_AUTO_LOGIN = false;'));
      expect(js, contains('var AUTO_LOGIN_PASS = "";'));
    });

    test('handles special characters in credentials via jsonEncode', () {
      final builder = LoginJsInjectionBuilder(
        autoLoginUsernameLiteral: jsonEncode('user@nas.local'),
        autoLoginPasswordLiteral: jsonEncode('p@ss"w0rd\\'),
        allowAutoLogin: true,
        rememberPasswordLabel: jsonEncode('Remember password'),
        usernameHistoryJsonLiteral: jsonEncode(['user@nas.local']),
      );

      final js = builder.build();

      // jsonEncode properly escapes special characters
      expect(js, contains(jsonEncode('user@nas.local')));
      expect(js, contains(jsonEncode('p@ss"w0rd\\')));
    });

    test('auto-fill section supports form submission', () {
      final builder = LoginJsInjectionBuilder(
        autoLoginUsernameLiteral: jsonEncode('admin'),
        autoLoginPasswordLiteral: jsonEncode('pass'),
        allowAutoLogin: true,
        rememberPasswordLabel: jsonEncode('Remember password'),
        usernameHistoryJsonLiteral: jsonEncode(['admin']),
      );

      final js = builder.build();

      // Verify auto-fill and submit logic exists
      expect(js, contains('function autoFillAndSubmit()'));
      expect(js, contains('ensureRememberPasswordCheckbox()'));
      expect(js, contains('captureLogin()'));
    });
  });
}
