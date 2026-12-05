import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/identity/linux_machine_id.dart';

void main() {
  group('shortMachineId', () {
    test('keeps the first 8 lowercase alphanumerics', () {
      expect(
        shortMachineId('A1B2C3D4E5F6A7B8C9D0E1F2A3B4C5D6'),
        'a1b2c3d4',
      );
    });

    test('keeps a shorter id as is', () {
      expect(shortMachineId('abc123'), 'abc123');
    });

    test('returns null when nothing usable is left', () {
      expect(shortMachineId(null), isNull);
      expect(shortMachineId(''), isNull);
      expect(shortMachineId('----'), isNull);
    });
  });
}
