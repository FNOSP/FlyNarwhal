import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/core/version/semantic_version.dart';
import 'package:fly_narwhal/domain/update/entities/update_models.dart';
import 'package:fly_narwhal/domain/update/entities/verified_update_artifact.dart';
import 'package:fly_narwhal/services/update/platform_update_installer.dart';
import 'package:fly_narwhal/services/update/windows_native_update_installer.dart';
import 'package:fly_narwhal/services/update/windows_native_updater_bridge.dart';
import 'package:fly_narwhal/services/update/windows_update_install_stage_store.dart';
import 'package:fly_narwhal/services/update/windows_update_transaction_store.dart';

/// A scripted bridge returning canned responses per command.
class _ScriptedBridge implements WindowsNativeUpdaterBridge {
  _ScriptedBridge({required this.queryResponse});

  final WindowsNativeUpdaterResponse queryResponse;
  int queryCalls = 0;
  int prepareCalls = 0;
  int commitCalls = 0;

  @override
  Future<WindowsNativeUpdaterResponse> prepare(
    WindowsPendingInstallReceipt receipt,
  ) async {
    prepareCalls++;
    return const WindowsNativeUpdaterResponse(
      status: WindowsNativeTransactionStatus.prepared,
    );
  }

  @override
  Future<WindowsNativeUpdaterResponse> commit(
    WindowsPendingInstallReceipt receipt,
  ) async {
    commitCalls++;
    return const WindowsNativeUpdaterResponse(
      status: WindowsNativeTransactionStatus.recoveryArmed,
    );
  }

  @override
  Future<WindowsNativeUpdaterResponse> query(String transactionId) async {
    queryCalls++;
    return queryResponse;
  }

  @override
  Future<WindowsNativeUpdaterResponse> recover(String transactionId) async {
    return const WindowsNativeUpdaterResponse(
      status: WindowsNativeTransactionStatus.recoveryRequired,
    );
  }

  @override
  Future<WindowsNativeUpdaterResponse> cancel(String transactionId) async {
    return const WindowsNativeUpdaterResponse(
      status: WindowsNativeTransactionStatus.cancelled,
    );
  }
}

void main() {
  group('WindowsNativeUpdateInstaller stale receipts', () {
    const staleTransactionId = '123e4567-e89b-42d3-a456-426614174000';

    late Directory supportDirectory;
    late WindowsUpdateInstallStageStore stageStore;
    late WindowsUpdateTransactionStore transactionStore;

    setUp(() async {
      supportDirectory = await Directory.systemTemp.createTemp(
        'windows_native_update_installer_test_',
      );
      stageStore = WindowsUpdateInstallStageStore(
        applicationSupportDirectoryProvider: () async => supportDirectory,
      );
      transactionStore = WindowsUpdateTransactionStore(
        applicationSupportDirectoryProvider: () async => supportDirectory,
      );
    });

    tearDown(() async {
      if (await supportDirectory.exists()) {
        await supportDirectory.delete(recursive: true);
      }
    });

    // Builds a verified artifact backed by a real temp file.
    Future<VerifiedUpdateArtifact> buildArtifact(
      String version,
      List<int> bytes,
    ) async {
      final installerSource = File(
        '${supportDirectory.path}${Platform.pathSeparator}$version.exe',
      );
      await installerSource.writeAsBytes(bytes);
      final digest = sha256.convert(bytes).toString();
      final candidate = UpdateCandidate(
        version: SemanticVersion.tryParse(version)!,
        releaseNotes: 'notes',
        releasePageUrl: Uri.parse('https://example.com/release'),
        asset: UpdateReleaseAsset(
          name: 'FlyNarwhal_Setup_Windows_amd64_$version.exe',
          downloadUrl: Uri.parse('https://example.com/setup.exe'),
          sizeInBytes: bytes.length,
          digest: 'sha256:$digest',
          contentType: 'application/octet-stream',
        ),
        isPrerelease: false,
      );
      return VerifiedUpdateArtifact(
        candidate: candidate,
        file: installerSource,
        length: bytes.length,
        sha256: digest,
        verifiedAt: DateTime.now(),
      );
    }

    // Persists an active receipt owned by a different operation.
    Future<void> seedStaleReceipt() async {
      final artifact = await buildArtifact(
        '9.9.8',
        List<int>.generate(32, (index) => index),
      );
      final stage = await stageStore.createStage(
        artifact: artifact,
        transactionId: staleTransactionId,
        operationId: 'operation-stale',
        architecture: 'x64',
      );
      final receipt = WindowsPendingInstallReceipt(
        schemaVersion: WindowsPendingInstallReceipt.currentSchemaVersion,
        transactionId: stage.transactionId,
        operationId: stage.authority.operationId,
        stagePath: stage.stageDirectory.path,
        stageProvenanceSha256: stage.provenanceSha256,
        expectedArtifactSha256: stage.authority.artifactSha256,
        expectedArtifactLength: stage.authority.artifactLength,
        candidateVersion: stage.authority.version,
        packageId: stage.authority.packageId,
        architecture: stage.authority.architecture,
      );
      await transactionStore.save(stage: stage, receipt: receipt);
      await transactionStore.saveActive(receipt);
    }

    test('reclaims a terminally failed stale transaction', () async {
      await seedStaleReceipt();
      final bridge = _ScriptedBridge(
        queryResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.failed,
        ),
      );
      final installer = WindowsNativeUpdateInstaller(
        stageStore: stageStore,
        transactionStore: transactionStore,
        bridge: bridge,
        architectureLoader: () async => 'x64',
      );
      final artifact = await buildArtifact(
        '9.9.9',
        List<int>.generate(64, (index) => index + 1),
      );

      final result = await installer.launch(
        PlatformUpdateInstallRequest(
          operationId: 'operation-fresh',
          artifact: artifact,
        ),
      );

      // The stale receipt is cleared and a fresh transaction is accepted.
      expect(result, isA<PlatformUpdateCommitAccepted>());
      expect(bridge.queryCalls, 1);
      expect(bridge.prepareCalls, 1);
      expect(bridge.commitCalls, 1);
      final active = await transactionStore.loadActive();
      expect(active, isNotNull);
      expect(active!.transactionId, isNot(staleTransactionId));
      expect(active.operationId, 'operation-fresh');
    });

    test('keeps refusing while the stale transaction is still active',
        () async {
      await seedStaleReceipt();
      final bridge = _ScriptedBridge(
        queryResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.prepared,
        ),
      );
      final installer = WindowsNativeUpdateInstaller(
        stageStore: stageStore,
        transactionStore: transactionStore,
        bridge: bridge,
        architectureLoader: () async => 'x64',
      );
      final artifact = await buildArtifact(
        '9.9.9',
        List<int>.generate(64, (index) => index + 1),
      );

      final result = await installer.launch(
        PlatformUpdateInstallRequest(
          operationId: 'operation-fresh',
          artifact: artifact,
        ),
      );

      expect(result, isA<PlatformUpdateInstallFailure>());
      expect((result as PlatformUpdateInstallFailure).code,
          'windows_transaction_busy');
      expect(bridge.prepareCalls, 0);
      final active = await transactionStore.loadActive();
      expect(active, isNotNull);
      expect(active!.transactionId, staleTransactionId);
    });
  });
}
