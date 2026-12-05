import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/identity/instance_id.dart';
import 'package:fly_narwhal/core/identity/mac_chip_model.dart';

void main() {
  group('resolveInstanceIdArch', () {
    test('takes the architecture from the trailing on "..." segment', () {
      expect(
        resolveInstanceIdArch(
          '3.14.2 (stable) (Tue Dec 1 00:07:37 2026 -0800) on "macos_arm64"',
        ),
        'arm64',
      );
      expect(
        resolveInstanceIdArch(
          '3.12.2 (stable) (Thu Jan 1 00:00:00 2026 +0000) on "macos_x64"',
        ),
        'x64',
      );
      expect(
        resolveInstanceIdArch(
          '3.9.0 (stable) (Tue Aug 6 00:00:00 2024 +0000) on "windows_x64"',
        ),
        'x64',
      );
      expect(
        resolveInstanceIdArch(
          '3.9.0 (stable) (Tue Aug 6 00:00:00 2024 +0000) on "linux_x64"',
        ),
        'x64',
      );
      expect(
        resolveInstanceIdArch(
          '3.9.0 (stable) (Tue Aug 6 00:00:00 2024 +0000) on "linux_arm64"',
        ),
        'arm64',
      );
    });

    test('falls back to unknown when the version carries no arch', () {
      expect(resolveInstanceIdArch('3.14.2 (stable)'), 'unknown');
      expect(resolveInstanceIdArch(''), 'unknown');
    });
  });

  group('normalizeChipModelSegment', () {
    test('compresses Apple silicon names', () {
      expect(normalizeChipModelSegment('Apple M4 Pro'), 'm4pro');
      expect(normalizeChipModelSegment('Apple M2 Ultra'), 'm2ultra');
      expect(normalizeChipModelSegment('Apple M3 Max'), 'm3max');
      expect(normalizeChipModelSegment('Apple M1'), 'm1');
    });

    test('compresses Intel Core names', () {
      expect(
        normalizeChipModelSegment('Intel(R) Core(TM) i9-9880H CPU @ 2.30GHz'),
        'i99880h',
      );
      expect(
        normalizeChipModelSegment('Intel(R) Core(TM) i7 9750H CPU @ 2.60GHz'),
        'i79750h',
      );
      expect(normalizeChipModelSegment('Intel(R) Xeon(R) W-2145 CPU'), 'xeon');
    });

    test('returns null when nothing recognizable is present', () {
      expect(normalizeChipModelSegment(''), isNull);
      expect(normalizeChipModelSegment('Virtual CPU'), isNull);
    });
  });

  group('resolveInstanceIdEnvironment', () {
    const version =
        '3.14.2 (stable) (Tue Dec 1 00:07:37 2026 -0800) on "macos_arm64"';

    test('uses the normalized chip model on macOS', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'macos',
        version: version,
        chipBrand: 'Apple M4 Pro',
      );

      expect(environment.arch, 'arm64');
      expect(environment.platformSegment, 'm4pro');
    });

    test('falls back to the arch when the chip cannot be read', () {
      expect(
        resolveInstanceIdPlatformSegment(
          os: 'macos',
          arch: 'arm64',
          chipBrand: null,
        ),
        'arm64',
      );
      expect(
        resolveInstanceIdPlatformSegment(
          os: 'macos',
          arch: 'arm64',
          chipBrand: 'Virtual CPU',
        ),
        'arm64',
      );
    });

    test('other systems keep the arch even if a chip brand is supplied', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'windows',
        version:
            '3.14.2 (stable) (Tue Dec 1 00:07:37 2026 -0800) on "windows_x64"',
        chipBrand: 'Apple M4 Pro',
      );

      expect(environment.platformSegment, 'x64');
    });
  });

  group('repairInstanceIdSegment', () {
    test('replaces an SDK-version segment and keeps the random tail', () {
      expect(
        repairInstanceIdSegment(
          'macos-3122-fn-f883abafbb15f84a',
          platformSegment: 'm4pro',
        ),
        'macos-m4pro-fn-f883abafbb15f84a',
      );
      expect(
        repairInstanceIdSegment(
          'windows-3142-fn-0000000000000000',
          platformSegment: 'x64',
        ),
        'windows-x64-fn-0000000000000000',
      );
    });

    test('replaces the CPU architecture on macOS with the chip model', () {
      expect(
        repairInstanceIdSegment(
          'macos-arm64-fn-f883abafbb15f84a',
          platformSegment: 'm4pro',
        ),
        'macos-m4pro-fn-f883abafbb15f84a',
      );
    });

    test('leaves already-correct ids untouched', () {
      const id = 'macos-m4pro-fn-3f9a2b7c14d8e6a0';
      expect(repairInstanceIdSegment(id, platformSegment: 'm4pro'), id);
      expect(repairInstanceIdSegment(id, platformSegment: 'm3max'), id);
    });

    test('ignores ids that are not four-segment fn ids', () {
      const legacy = 'macos-arm64-fly-3f9a2b7c14d8e6a0';
      expect(repairInstanceIdSegment(legacy, platformSegment: 'm4pro'), legacy);
      expect(
        repairInstanceIdSegment('jvm_9ef6d6c9', platformSegment: 'm4pro'),
        'jvm_9ef6d6c9',
      );
    });
  });

  test('generated ids carry the platform segment', () {
    final id = buildInstanceId(
      os: 'macos',
      platformSegment: 'm4pro',
      randomHex: 'f883abafbb15f84a',
    );

    expect(id, 'macos-m4pro-fn-f883abafbb15f84a');
    expect(id, matches(RegExp(r'^macos-m4pro-fn-[0-9a-f]{16}$')));
  });

  test('generateInstanceId produces 16 lowercase hex characters', () {
    final id = generateInstanceId(
      os: 'macos',
      platformSegment: 'm4pro',
      random: Random(42),
    );

    expect(id, matches(RegExp(r'^macos-m4pro-fn-[0-9a-f]{16}$')));
  });
}
