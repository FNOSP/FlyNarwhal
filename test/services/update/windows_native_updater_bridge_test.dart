import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/services/update/windows_native_updater_bridge.dart';

void main() {
  group('ProcessWindowsNativeUpdaterBridge', () {
    late Directory temporaryDirectory;
    late File helperExecutable;

    setUp(() async {
      temporaryDirectory = await Directory.systemTemp.createTemp(
        'windows_native_updater_bridge_test_',
      );
      helperExecutable = File(
        '${temporaryDirectory.path}${Platform.pathSeparator}FlyNarwhalInstallHelper.exe',
      );
      await helperExecutable.writeAsBytes(const <int>[0]);
    });

    tearDown(() async {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    });

    test('parses recoveryArmed as an accepted commit handoff', () async {
      final bridge = ProcessWindowsNativeUpdaterBridge(
        helperExecutable: helperExecutable,
        processRunner: (_, __) async => ProcessResult(
          1,
          0,
          'recoveryArmed',
          '',
        ),
      );

      final response = await bridge.query(
        '123e4567-e89b-42d3-a456-426614174000',
      );

      expect(response.status, WindowsNativeTransactionStatus.recoveryArmed);
      expect(response.isAccepted, isTrue);
    });

    test('maps a missing protected endpoint to the dedicated error code',
        () async {
      final bridge = ProcessWindowsNativeUpdaterBridge(
        helperExecutable: helperExecutable,
        processRunner: (_, __) async => ProcessResult(
          1,
          2,
          '',
          'Protected endpoint is unavailable.',
        ),
      );

      final response = await bridge.query(
        '123e4567-e89b-42d3-a456-426614174000',
      );

      expect(response.status, WindowsNativeTransactionStatus.failed);
      expect(response.code, 'windows_protected_endpoint_missing');
    });

    test('maps an invalid protected endpoint to the dedicated error code',
        () async {
      final bridge = ProcessWindowsNativeUpdaterBridge(
        helperExecutable: helperExecutable,
        processRunner: (_, __) async => ProcessResult(
          1,
          2,
          '',
          'Protected endpoint descriptor is invalid.',
        ),
      );

      final response = await bridge.query(
        '123e4567-e89b-42d3-a456-426614174000',
      );

      expect(response.status, WindowsNativeTransactionStatus.failed);
      expect(response.code, 'windows_protected_endpoint_invalid');
    });

    test('maps recovery host task failures to the dedicated error code',
        () async {
      final bridge = ProcessWindowsNativeUpdaterBridge(
        helperExecutable: helperExecutable,
        processRunner: (_, __) async => ProcessResult(
          1,
          2,
          '',
          'Recovery host task could not be started.',
        ),
      );

      final response = await bridge.query(
        '123e4567-e89b-42d3-a456-426614174000',
      );

      expect(response.status, WindowsNativeTransactionStatus.failed);
      expect(response.code, 'windows_recovery_host_arm_failed');
    });

    test('maps restaged installer validation failures to the dedicated code',
        () async {
      final bridge = ProcessWindowsNativeUpdaterBridge(
        helperExecutable: helperExecutable,
        processRunner: (_, __) async => ProcessResult(
          1,
          2,
          '',
          'Restaged installer is missing or invalid.',
        ),
      );

      final response = await bridge.query(
        '123e4567-e89b-42d3-a456-426614174000',
      );

      expect(response.status, WindowsNativeTransactionStatus.failed);
      expect(response.code, 'windows_restaged_installer_invalid');
    });
  });
}
