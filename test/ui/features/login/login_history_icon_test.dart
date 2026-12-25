import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/network/access_code_session.dart';
import 'package:fly_narwhal/data/models/login_history.dart';
import 'package:fly_narwhal/ui/features/login/widgets/login_history_icon.dart';

LoginHistory _history({
  String host = '',
  int port = 0,
  String displayHost = '',
  int? displayPort,
  bool isNasLogin = false,
  String fnId = '',
  String fnConnectUrl = '',
}) {
  return LoginHistory(
    host: host,
    port: port,
    username: 'admin',
    isHttps: true,
    rememberPassword: false,
    isNasLogin: isNasLogin,
    fnId: fnId,
    fnConnectUrl: fnConnectUrl,
    displayHost: displayHost,
    displayPort: displayPort,
  );
}

void main() {
  group('classifyLoginHistoryAddress — LAN', () {
    test('RFC1918 private IPv4 addresses with and without ports', () {
      final cases = [
        _history(host: '192.168.31.73', port: 5666, displayHost: '192.168.31.73', displayPort: 5666),
        _history(host: '10.0.0.15', port: 5666, displayHost: '10.0.0.15', displayPort: 5666),
        _history(host: '172.16.0.5', port: 5666, displayHost: '172.16.0.5', displayPort: 5666),
        _history(host: '172.31.255.254', port: 80, displayHost: '172.31.255.254', displayPort: 80),
        _history(host: '127.0.0.1', port: 5666, displayHost: '127.0.0.1', displayPort: 5666),
        _history(host: '169.254.1.2', port: 5666, displayHost: '169.254.1.2', displayPort: 5666),
        _history(host: 'http://192.168.1.10:5666', displayHost: 'https://192.168.1.10:5666'),
      ];
      for (final history in cases) {
        expect(
          classifyLoginHistoryAddress(history),
          LoginHistoryAddressKind.lan,
          reason: '${history.displayHost} should be LAN',
        );
      }
    });

    test('localhost and .local mDNS names are LAN', () {
      expect(
        classifyLoginHistoryAddress(_history(host: 'localhost', displayHost: 'localhost')),
        LoginHistoryAddressKind.lan,
      );
      expect(
        classifyLoginHistoryAddress(_history(host: 'nas.local', displayHost: 'nas.local')),
        LoginHistoryAddressKind.lan,
      );
    });

    test('IPv6 private/link-local/loopback hosts are LAN', () {
      for (final host in ['::1', 'fd00::1', 'fc00::abcd', 'fe80::1']) {
        expect(
          classifyLoginHistoryAddress(_history(host: host, displayHost: host)),
          LoginHistoryAddressKind.lan,
          reason: '$host should be LAN',
        );
      }
    });
  });

  group('classifyLoginHistoryAddress — FN ID', () {
    test('isNasLogin does not override the URL classification', () {
      final lan = _history(
        isNasLogin: true,
        fnId: '192.168.31.73:5666',
        displayHost: '192.168.31.73:5666',
        fnConnectUrl: 'http://192.168.31.73:5666',
      );
      final fnId = _history(
        isNasLogin: true,
        fnId: 'n6z8f2q1m8',
        displayHost: 'n6z8f2q1m8',
        fnConnectUrl: 'https://5ddd.com/n6z8f2q1m8',
      );
      final publicDomain = _history(
        isNasLogin: true,
        fnId: 'nas.kcyun.top:9506',
        displayHost: 'nas.kcyun.top:9506',
        fnConnectUrl: 'https://nas.kcyun.top:9506',
      );
      expect(classifyLoginHistoryAddress(lan), LoginHistoryAddressKind.lan);
      expect(classifyLoginHistoryAddress(fnId), LoginHistoryAddressKind.fnId);
      expect(
        classifyLoginHistoryAddress(publicDomain),
        LoginHistoryAddressKind.publicDomain,
      );
    });

    test('all recognized FN ID URL formats map to FN ID', () {
      final inputs = [
        'n6z8f2q1m8',
        '5ddd.com/n6z8f2q1m8',
        'https://5ddd.com/n6z8f2q1m8',
        'http://5ddd.com/n6z8f2q1m8',
        'fnos.net/n6z8f2q1m8',
        'https://fnos.net/n6z8f2q1m8',
        'n6z8f2q1m8.5ddd.com',
        'https://n6z8f2q1m8.5ddd.com',
        'https://n6z8f2q1m8.fnos.net',
        'https://n6z8f2q1m8.5ddd.com:443',
      ];
      for (final input in inputs) {
        expect(
          classifyLoginHistoryAddress(_history(displayHost: input, host: 'resolved.local')),
          LoginHistoryAddressKind.fnId,
          reason: '$input should be FN ID',
        );
      }
    });

    test('existing FN ID matcher rejects lookalike domains', () {
      expect(isFnIdLoginAddress('5ddd.com.evil.com/abc'), isFalse);
      expect(isFnIdLoginAddress('nas.example.com'), isFalse);
      expect(
        classifyLoginHistoryAddress(
          _history(
            host: '5ddd.com.evil.com',
            displayHost: 'https://5ddd.com.evil.com/abc',
          ),
        ),
        LoginHistoryAddressKind.publicDomain,
      );
    });
  });

  group('classifyLoginHistoryAddress — public domain', () {
    test('public domains and public IPs map to publicDomain', () {
      final cases = [
        _history(host: 'nas.example.com', displayHost: 'nas.example.com', displayPort: 5666),
        _history(host: 'nas.example.com', displayHost: 'https://nas.example.com:8443'),
        _history(host: '101.132.227.10', port: 7778, displayHost: '101.132.227.10', displayPort: 7778),
        _history(host: '8.8.8.8', displayHost: '8.8.8.8'),
        _history(host: '172.32.0.1', displayHost: '172.32.0.1'),
      ];
      for (final history in cases) {
        expect(
          classifyLoginHistoryAddress(history),
          LoginHistoryAddressKind.publicDomain,
          reason: '${history.displayHost} should be publicDomain',
        );
      }
    });
  });

  test('extractLoginAddressHost handles scheme/path/port', () {
    expect(extractLoginAddressHost('https://5ddd.com/abc'), '5ddd.com');
    expect(extractLoginAddressHost('192.168.1.2:5666'), '192.168.1.2');
    expect(extractLoginAddressHost('nas.example.com'), 'nas.example.com');
    expect(extractLoginAddressHost('[fd00::1]:5666'), 'fd00::1');
  });
}
