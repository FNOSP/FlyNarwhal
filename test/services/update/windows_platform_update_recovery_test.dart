import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/core/version/semantic_version.dart';
import 'package:fly_narwhal/domain/update/entities/update_models.dart';
import 'package:fly_narwhal/domain/update/entities/verified_update_artifact.dart';
import 'package:fly_narwhal/services/update/windows_native_updater_bridge.dart';
import 'package:fly_narwhal/services/update/windows_platform_update_recovery.dart';
import 'package:fly_narwhal/services/update/windows_update_install_stage_store.dart';
import 'package:fly_narwhal/services/update/windows_update_transaction_store.dart';

/// A scripted bridge returning canned responses for query and recover.
class _ScriptedBridge implements WindowsNativeUpdaterBridge {
  _ScriptedBridge({required this.queryResponse, required this.recoverResponse});

  final WindowsNativeUpdaterResponse queryResponse;
  final WindowsNativeUpdaterResponse recoverResponse;
  int recoverCalls = 0;

  @override
  Future<WindowsNativeUpdaterResponse> prepare(
    WindowsPendingInstallReceipt receipt,
  ) async {
    return const WindowsNativeUpdaterResponse(
      status: WindowsNativeTransactionStatus.prepared,
    );
  }

  @override
  Future<WindowsNativeUpdaterResponse> commit(
    WindowsPendingInstallReceipt receipt,
  ) async {
    return const WindowsNativeUpdaterResponse(
      status: WindowsNativeTransactionStatus.commitAccepted,
    );
  }

  @override
  Future<WindowsNativeUpdaterResponse> query(String transactionId) async {
    return queryResponse;
  }

  @override
  Future<WindowsNativeUpdaterResponse> recover(String transactionId) async {
    recoverCalls++;
    return recoverResponse;
  }

  @override
  Future<WindowsNativeUpdaterResponse> cancel(String transactionId) async {
    return const WindowsNativeUpdaterResponse(
      status: WindowsNativeTransactionStatus.cancelled,
    );
  }
}

void main() {
  group('WindowsPlatformUpdateRecovery', () {
    const transactionId = '123e4567-e89b-42d3-a456-426614174000';

    late Directory supportDirectory;
    late WindowsUpdateInstallStageStore stageStore;
    late WindowsUpdateTransactionStore transactionStore;

    setUp(() async {
      supportDirectory = await Directory.systemTemp.createTemp(
        'windows_platform_update_recovery_test_',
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

    // Builds a fully persisted stage plus active receipt so recoverFailure has
    // a durable transaction to reconcile.
    Future<void> seedActiveTransaction() async {
      final installerSource = File(
        '${supportDirectory.path}${Platform.pathSeparator}setup.exe',
      );
      final bytes = List<int>.generate(64, (index) => index);
      await installerSource.writeAsBytes(bytes);
      final digest = sha256.convert(bytes).toString();
      final candidate = UpdateCandidate(
        version: SemanticVersion.tryParse('9.9.9')!,
        releaseNotes: 'notes',
        releasePageUrl: Uri.parse('https://example.com/release'),
        asset: UpdateReleaseAsset(
          name: 'FlyNarwhal_Setup_Windows_amd64_9.9.9.exe',
          downloadUrl: Uri.parse('https://example.com/setup.exe'),
          sizeInBytes: bytes.length,
          digest: 'sha256:$digest',
          contentType: 'application/octet-stream',
        ),
        isPrerelease: false,
      );
      final artifact = VerifiedUpdateArtifact(
        candidate: candidate,
        file: installerSource,
        length: bytes.length,
        sha256: digest,
        verifiedAt: DateTime.now(),
      );
      final stage = await stageStore.createStage(
        artifact: artifact,
        transactionId: transactionId,
        operationId: 'operation-1',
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

    test('returns null when there is no active transaction', () async {
      final bridge = _ScriptedBridge(
        queryResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.completed,
        ),
        recoverResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.completed,
        ),
      );
      final recovery = WindowsPlatformUpdateRecovery(
        stageStore: stageStore,
        transactionStore: transactionStore,
        bridge: bridge,
      );

      final result = await recovery.recoverFailure();

      expect(result, isNull);
      expect(bridge.recoverCalls, 0);
    });

    test('treats a recoveryArmed handoff as an in-flight recovery', () async {
      await seedActiveTransaction();
      final bridge = _ScriptedBridge(
        queryResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.recoveryArmed,
        ),
        recoverResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.recoveryArmed,
        ),
      );
      final recovery = WindowsPlatformUpdateRecovery(
        stageStore: stageStore,
        transactionStore: transactionStore,
        bridge: bridge,
      );

      final result = await recovery.recoverFailure();

      expect(bridge.recoverCalls, 1);
      expect(result, isNotNull);
      expect(result!.code, 'windows_recovery_required');
      expect(result.isRetryable, isTrue);
    });

    test('maps an invalid protected endpoint to manual action', () async {
      await seedActiveTransaction();
      final bridge = _ScriptedBridge(
        queryResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.manualActionRequired,
          code: 'windows_protected_endpoint_invalid',
          technicalDetail: 'Protected endpoint descriptor is invalid.',
        ),
        recoverResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.manualActionRequired,
        ),
      );
      final recovery = WindowsPlatformUpdateRecovery(
        stageStore: stageStore,
        transactionStore: transactionStore,
        bridge: bridge,
      );

      final result = await recovery.recoverFailure();

      expect(bridge.recoverCalls, 0);
      expect(result, isNotNull);
      expect(result!.code, 'windows_manual_action_required');
      expect(result.isRetryable, isFalse);
    });

    test('clears the active receipt once the helper reports completion',
        () async {
      await seedActiveTransaction();
      final bridge = _ScriptedBridge(
        queryResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.completed,
        ),
        recoverResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.completed,
        ),
      );
      final recovery = WindowsPlatformUpdateRecovery(
        stageStore: stageStore,
        transactionStore: transactionStore,
        bridge: bridge,
      );

      final result = await recovery.recoverFailure();

      expect(result, isNull);
      expect(await transactionStore.loadActive(), isNull);
    });

    test('clears the active receipt when the transaction failed terminally',
        () async {
      await seedActiveTransaction();
      final bridge = _ScriptedBridge(
        queryResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.failed,
          code: 'windows_helper_trust_failure',
          technicalDetail: 'The durable transaction ended unsuccessfully.',
        ),
        recoverResponse: const WindowsNativeUpdaterResponse(
          status: WindowsNativeTransactionStatus.failed,
        ),
      );
      final recovery = WindowsPlatformUpdateRecovery(
        stageStore: stageStore,
        transactionStore: transactionStore,
        bridge: bridge,
      );

      final result = await recovery.recoverFailure();

      // The receipt must be released so future installs are not blocked.
      expect(bridge.recoverCalls, 0);
      expect(result, isNotNull);
      expect(result!.isRetryable, isFalse);
      expect(await transactionStore.loadActive(), isNull);
    });
  });
}
