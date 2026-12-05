import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/identity/instance_id.dart';
import 'package:fly_narwhal/core/identity/mac_hardware.dart';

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

    test('uses the hardware model and the chip model on macOS', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'macos',
        version: version,
        chipBrand: 'Apple M4 Pro',
        modelIdentifier: 'Mac16,8',
      );

      expect(environment.arch, 'arm64');
      expect(environment.deviceSegment, 'mac');
      expect(environment.platformSegment, 'm4pro');
    });

    test('falls back to the OS name and arch when macOS values are missing',
        () {
      final environment = resolveInstanceIdEnvironment(
        os: 'macos',
        version: version,
        chipBrand: 'Virtual CPU',
        modelIdentifier: '',
      );

      expect(environment.deviceSegment, 'macos');
      expect(environment.platformSegment, 'arm64');
    });

    test('uses the normalized device name on Windows', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'windows',
        version:
            '3.14.2 (stable) (Tue Dec 1 00:07:37 2026 -0800) on "windows_x64"',
        localHostname: 'VA6J500',
      );

      expect(environment.arch, 'x64');
      expect(environment.deviceSegment, 'windows');
      expect(environment.platformSegment, 'va6j500');
    });

    test('Windows falls back to the arch when the device name is empty', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'windows',
        version:
            '3.14.2 (stable) (Tue Dec 1 00:07:37 2026 -0800) on "windows_x64"',
        localHostname: '   ',
      );

      expect(environment.platformSegment, 'x64');
    });

    test('uses the distribution id and machine id on Linux', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'linux',
        version:
            '3.14.2 (stable) (Tue Dec 1 00:07:37 2026 -0800) on "linux_arm64"',
        chipBrand: 'Apple M4 Pro',
        localHostname: 'VA6J500',
        modelIdentifier: 'Mac16,8',
        distribution: 'Ubuntu',
        machineId: 'A1B2C3D4E5F6A7B8C9D0E1F2A3B4C5D6',
      );

      expect(environment.deviceSegment, 'ubuntu');
      expect(environment.platformSegment, isNull);
      expect(environment.machineSegment, 'a1b2c3d4');
    });

    test('non-Linux systems have no machine segment', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'macos',
        version: version,
        chipBrand: 'Apple M4 Pro',
        modelIdentifier: 'Mac16,8',
        machineId: 'a1b2c3d4e5f6',
      );

      expect(environment.machineSegment, isNull);
    });

    test('Linux falls back to the OS name without a distribution', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'linux',
        version:
            '3.14.2 (stable) (Tue Dec 1 00:07:37 2026 -0800) on "linux_x64"',
        distribution: '   ',
        machineId: '',
      );

      expect(environment.deviceSegment, 'linux');
      expect(environment.platformSegment, isNull);
      expect(environment.machineSegment, isNull);
    });
  });

  group('resolveInstanceIdDeviceSegment', () {
    test('keeps only the model family', () {
      expect(
        resolveInstanceIdDeviceSegment(
          os: 'macos',
          modelIdentifier: 'Mac16,8',
        ),
        'mac',
      );
      expect(
        resolveInstanceIdDeviceSegment(
          os: 'macos',
          modelIdentifier: 'MacBookPro18,3',
        ),
        'macbookpro',
      );
    });

    test('uses the Linux distribution id', () {
      expect(
        resolveInstanceIdDeviceSegment(os: 'linux', distribution: 'Ubuntu'),
        'ubuntu',
      );
      expect(
        resolveInstanceIdDeviceSegment(
          os: 'linux',
          distribution: 'opensuse-tumbleweed',
        ),
        'opensusetumbleweed',
      );
    });

    test('falls back to the OS name', () {
      expect(
        resolveInstanceIdDeviceSegment(os: 'macos', modelIdentifier: null),
        'macos',
      );
      expect(
        resolveInstanceIdDeviceSegment(os: 'windows', modelIdentifier: 'Mac16,8'),
        'windows',
      );
      expect(
        resolveInstanceIdDeviceSegment(os: 'linux', distribution: null),
        'linux',
      );
      expect(
        resolveInstanceIdDeviceSegment(os: 'linux', distribution: '   '),
        'linux',
      );
    });
  });

  group('repairInstanceIdSegments', () {
    test('replaces legacy segments and truncates the random tail', () {
      expect(
        repairInstanceIdSegments(
          'macos-3122-fn-f883abafbb15f84a',
          deviceSegment: 'mac',
          platformSegment: 'm4pro',
        ),
        'mac-m4pro-fn-f883ab',
      );
      expect(
        repairInstanceIdSegments(
          'windows-3142-fn-0000000000000000',
          deviceSegment: 'windows',
          platformSegment: 'x64',
        ),
        'windows-x64-fn-000000',
      );
    });

    test('replaces macOS arch and OS name with model and chip', () {
      expect(
        repairInstanceIdSegments(
          'macos-arm64-fn-f883abafbb15f84a',
          deviceSegment: 'mac',
          platformSegment: 'm4pro',
        ),
        'mac-m4pro-fn-f883ab',
      );
    });

    test('replaces the CPU architecture with the device name on Windows', () {
      expect(
        repairInstanceIdSegments(
          'windows-x64-fn-f883abafbb15f84a',
          deviceSegment: 'windows',
          platformSegment: 'va6j500',
        ),
        'windows-va6j500-fn-f883ab',
      );
    });

    test('drops the architecture and adds the machine segment on Linux', () {
      expect(
        repairInstanceIdSegments(
          'linux-x64-fn-f883abafbb15f84a',
          deviceSegment: 'ubuntu',
          machineSegment: '1a2b3c4d',
        ),
        'ubuntu-1a2b3c4d-fn-f883ab',
      );
      expect(
        repairInstanceIdSegments(
          'linux-x64-fn-f883abafbb15f84a',
          deviceSegment: 'ubuntu',
        ),
        'ubuntu-fn-f883ab',
      );
    });

    test('drops the architecture a previous build wrote on Linux', () {
      expect(
        repairInstanceIdSegments(
          'ubuntu-x64-fn-f883ab',
          deviceSegment: 'ubuntu',
          machineSegment: '1a2b3c4d',
        ),
        'ubuntu-1a2b3c4d-fn-f883ab',
      );
      expect(
        repairInstanceIdSegments(
          'ubuntu-x64-1a2b3c4d-fn-f883ab',
          deviceSegment: 'ubuntu',
          machineSegment: '1a2b3c4d',
        ),
        'ubuntu-1a2b3c4d-fn-f883ab',
      );
    });

    test('keeps a specific device segment when Linux resolves only linux', () {
      const id = 'ubuntu-1a2b3c4d-fn-3f9a2b';
      expect(
        repairInstanceIdSegments(id, deviceSegment: 'linux'),
        id,
      );
    });

    test('updates a different stored machine segment', () {
      expect(
        repairInstanceIdSegments(
          'ubuntu-ffffffff-fn-f883ab',
          deviceSegment: 'ubuntu',
          machineSegment: '1a2b3c4d',
        ),
        'ubuntu-1a2b3c4d-fn-f883ab',
      );
    });

    test('keeps the stored machine segment when the current one is missing',
        () {
      const id = 'ubuntu-1a2b3c4d-fn-f883ab';
      expect(
        repairInstanceIdSegments(id, deviceSegment: 'ubuntu'),
        id,
      );
    });

    test('leaves already-correct ids untouched', () {
      const id = 'mac-m4pro-fn-3f9a2b';
      expect(
        repairInstanceIdSegments(
          id,
          deviceSegment: 'mac',
          platformSegment: 'm4pro',
        ),
        id,
      );
    });

    test('drops the model number written by the previous build', () {
      expect(
        repairInstanceIdSegments(
          'mac168-m4pro-fn-f883abafbb15f84a',
          deviceSegment: 'mac',
          platformSegment: 'm4pro',
        ),
        'mac-m4pro-fn-f883ab',
      );
    });

    test('replaces a model that no longer matches the current machine', () {
      expect(
        repairInstanceIdSegments(
          'mac-m4pro-fn-3f9a2b7c14d8e6a0',
          deviceSegment: 'macbookpro',
          platformSegment: 'm4pro',
        ),
        'macbookpro-m4pro-fn-3f9a2b',
      );
    });

    test('ignores ids that are not four-segment fn ids', () {
      const legacy = 'macos-arm64-fly-3f9a2b7c14d8e6a0';
      expect(
        repairInstanceIdSegments(
          legacy,
          deviceSegment: 'mac',
          platformSegment: 'm4pro',
        ),
        legacy,
      );
      expect(
        repairInstanceIdSegments(
          'jvm_9ef6d6c9',
          deviceSegment: 'mac',
          platformSegment: 'm4pro',
        ),
        'jvm_9ef6d6c9',
      );
    });
  });

  test('generated ids carry the device, platform and machine segments', () {
    final id = buildInstanceId(
      deviceSegment: 'ubuntu',
      platformSegment: 'x64',
      machineSegment: '1a2b3c4d',
      randomHex: 'f883ab',
    );

    expect(id, 'ubuntu-x64-1a2b3c4d-fn-f883ab');
    expect(
      id,
      matches(RegExp(r'^ubuntu-x64-[a-z0-9]+-fn-[0-9a-f]{6}$')),
    );
  });

  test('Linux ids omit the platform segment', () {
    expect(
      buildInstanceId(
        deviceSegment: 'ubuntu',
        machineSegment: '1a2b3c4d',
        randomHex: 'f883ab',
      ),
      'ubuntu-1a2b3c4d-fn-f883ab',
    );
    expect(
      buildInstanceId(
        deviceSegment: 'ubuntu',
        randomHex: 'f883ab',
      ),
      'ubuntu-fn-f883ab',
    );
  });

  test('generated ids omit the machine segment when it is null', () {
    final id = buildInstanceId(
      deviceSegment: 'mac',
      platformSegment: 'm4pro',
      randomHex: 'f883ab',
    );

    expect(id, 'mac-m4pro-fn-f883ab');
  });

  test('generateInstanceId produces 6 lowercase hex characters', () {
    final id = generateInstanceId(
      deviceSegment: 'mac',
      platformSegment: 'm4pro',
      random: Random(42),
    );

    expect(id, matches(RegExp(r'^mac-m4pro-fn-[0-9a-f]{6}$')));
  });

  test('toInstanceIdFormat truncates a migrated random part to 6', () {
    expect(
      toInstanceIdFormat(
        'flutter_3f9a2b7c-14d8-e6a0-0000-000000000000',
        deviceSegment: 'windows',
        platformSegment: 'x64',
      ),
      'windows-x64-fn-3f9a2b',
    );
  });
}
