import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/identity/linux_distribution.dart';

void main() {
  group('parseOsReleaseId', () {
    test('reads the ID field', () {
      expect(
        parseOsReleaseId('''
NAME="Ubuntu"
ID=ubuntu
ID_LIKE=debian
VERSION_ID="24.04"
'''),
        'ubuntu',
      );
      expect(
        parseOsReleaseId('''
NAME="Arch Linux"
ID=arch
'''),
        'arch',
      );
    });

    test('handles quoted ID values', () {
      expect(parseOsReleaseId('ID="fedora"\n'), 'fedora');
      expect(parseOsReleaseId("ID='debian'\n"), 'debian');
    });

    test('falls back to the first ID_LIKE value', () {
      expect(
        parseOsReleaseId('NAME="Linux Mint"\nID_LIKE="ubuntu debian"\n'),
        'ubuntu',
      );
    });

    test('falls back to NAME', () {
      expect(parseOsReleaseId('NAME="Custom Distro"\n'), 'Custom Distro');
    });

    test('returns null when no identifier is present', () {
      expect(parseOsReleaseId(''), isNull);
      expect(parseOsReleaseId('# comment only\nVERSION=1\n'), isNull);
    });
  });
}
