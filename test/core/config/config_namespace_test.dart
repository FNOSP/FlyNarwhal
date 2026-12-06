import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/config/config_namespace.dart';

void main() {
  group('resolveConfigNamespace', () {
    test('defaults to dev when the define is empty', () {
      expect(resolveConfigNamespace(raw: ''), 'dev');
      expect(resolveConfigNamespace(raw: '   '), 'dev');
    });

    test('normalizes whitespace and case', () {
      expect(resolveConfigNamespace(raw: '  DEV '), 'dev');
      expect(resolveConfigNamespace(raw: 'Staging'), 'staging');
    });

    test('keeps release as the release namespace', () {
      expect(resolveConfigNamespace(raw: 'release'), 'release');
      expect(resolveConfigNamespace(raw: ' RELEASE '), 'release');
    });
  });

  group('preferencesPrefixForNamespace', () {
    test('release keeps the legacy unprefixed keyspace', () {
      expect(preferencesPrefixForNamespace('release'), isNull);
    });

    test('dev uses an isolated prefix', () {
      expect(preferencesPrefixForNamespace('dev'), 'flutter.dev.');
    });

    test('custom namespaces get their own prefix', () {
      expect(preferencesPrefixForNamespace('staging'), 'flutter.staging.');
    });
  });
}
