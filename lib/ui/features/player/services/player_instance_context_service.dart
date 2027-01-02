import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/identity/instance_id.dart';
import '../../../../data/storage/preferences_manager.dart';
import '../../../../providers/providers.dart';
import 'linux_hwdec_capability_service.dart';
import 'windows_hwdec_capability_service.dart';

typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

class PlayerInstanceContext {
  final String instanceId;
  final String instanceName;

  /// The value the launch-report has always sent as `deviceId`: the id this
  /// service persisted before the device→instance rename, or the instance id
  /// for a profile that already had none. Only reporting reads it, so the
  /// report payload stays exactly what older builds sent.
  final String reportDeviceId;

  const PlayerInstanceContext({
    required this.instanceId,
    required this.instanceName,
    String? reportDeviceId,
  }) : reportDeviceId = reportDeviceId ?? instanceId;
}

// Keep base decode modes intact and only sanitize concrete hwdec APIs.
String sanitizePlayerDecodeMode(String mode, List<String> supportedHwdecApis) {
  switch (mode) {
    case 'auto':
    case 'no':
    case 'auto-copy':
    case 'auto-unsafe':
      return mode;
    default:
      return supportedHwdecApis.contains(mode) ? mode : 'auto';
  }
}

class PlayerInstanceContextService {
  PlayerInstanceContextService(
    this._preferencesManager, {
    ProcessRunner? processRunner,
    this._random,
    WindowsHwdecCapabilityService? hwdecCapabilityService,
    LinuxHwdecCapabilityService? linuxHwdecCapabilityService,
  }) : _processRunner = processRunner ?? Process.run,
       _hwdecCapabilityService =
           hwdecCapabilityService ?? sharedWindowsHwdecCapabilityService,
       _linuxHwdecCapabilityService =
           linuxHwdecCapabilityService ?? sharedLinuxHwdecCapabilityService;

  final PreferencesManager _preferencesManager;
  final ProcessRunner _processRunner;
  final Random? _random;
  final WindowsHwdecCapabilityService _hwdecCapabilityService;
  final LinuxHwdecCapabilityService _linuxHwdecCapabilityService;

  PlayerInstanceContext? _cachedContext;
  Completer<PlayerInstanceContext>? _pendingContext;

  /// Supported hwdec APIs from the per-launch native capability snapshot on
  /// Windows and Linux (memory-only, probed once per launch via native VA-API /
  /// D3D11 / CUDA). Pass [codec] to narrow to APIs capable of decoding that
  /// video codec. Without [codec] this returns every probed API and is used by
  /// sanitizePlayerDecodeMode to sanitize persisted preferences. If the native
  /// channel is unavailable (e.g. runner not rebuilt, MissingPluginException),
  /// probeOnce returns an unprobed empty snapshot: an empty result safely
  /// falls concrete hwdec preferences back to `auto`.
  Future<List<String>> loadSupportedHwdecApis({String? codec}) async {
    if (Platform.isWindows) {
      final snapshot = await _hwdecCapabilityService.probeOnce();
      return snapshot.supportedApis(codec: codec);
    }
    if (Platform.isLinux) {
      final snapshot = await _linuxHwdecCapabilityService.probeOnce();
      return snapshot.supportedApis(codec: codec);
    }
    if (Platform.isMacOS) {
      return const ['videotoolbox'];
    }
    return const [];
  }

  Future<PlayerInstanceContext> loadContext() async {
    final cached = _cachedContext;
    if (cached != null) {
      return cached;
    }

    final pending = _pendingContext;
    if (pending != null) {
      return pending.future;
    }

    final completer = Completer<PlayerInstanceContext>();
    _pendingContext = completer;

    try {
      final instanceIdResult = await _resolveInstanceId();
      final context = PlayerInstanceContext(
        instanceId: instanceIdResult.id,
        instanceName: await _resolveInstanceName(),
        reportDeviceId: instanceIdResult.reportDeviceId,
      );
      _cachedContext = context;
      completer.complete(context);
      return context;
    } catch (e, st) {
      completer.completeError(e, st);
      rethrow;
    } finally {
      _pendingContext = null;
    }
  }

  Future<({String id, String? reportDeviceId})> _resolveInstanceId() async {
    // Always use a persisted id; the startup migration syncs the KMP-migrated
    // id into this key so it is reused as-is instead of generating a new one.
    final savedId = _preferencesManager.getInstanceId();
    if (savedId != null && savedId.isNotEmpty) {
      return (
        id: savedId,
        reportDeviceId: _preferencesManager.getLegacyReportDeviceId(),
      );
    }

    // Persist a generated id so subsequent requests stay stable.
    final environment = resolveInstanceIdEnvironment();
    final randomHex = generateInstanceIdRandomHex(_random);
    final generatedId = buildInstanceId(
      deviceSegment: environment.deviceSegment,
      platformSegment: environment.platformSegment,
      machineSegment: environment.machineSegment,
      randomHex: randomHex,
    );
    final generatedReportDeviceId = buildInstanceId(
      deviceSegment: environment.os,
      platformSegment: environment.arch,
      randomHex: randomHex,
      client: legacyReportClientTag,
    );
    await _preferencesManager.saveInstanceId(generatedId);
    await _preferencesManager.saveLegacyReportDeviceId(generatedReportDeviceId);
    return (id: generatedId, reportDeviceId: generatedReportDeviceId);
  }

  Future<String> _resolveInstanceName() async {
    // Prefer the desktop machine name before falling back to generic host data.
    final windowsName = await _queryWindowsValue(
      '(Get-CimInstance Win32_ComputerSystem).Name',
    );
    if (windowsName != null && windowsName.trim().isNotEmpty) {
      return windowsName.trim();
    }

    final dnsHostName = await _queryWindowsValue(
      '(Get-CimInstance Win32_ComputerSystem).DNSHostName',
    );
    if (dnsHostName != null && dnsHostName.trim().isNotEmpty) {
      return dnsHostName.trim();
    }

    final localHostName = Platform.localHostname.trim();
    if (localHostName.isNotEmpty) {
      return localHostName;
    }

    return Platform.operatingSystem;
  }

  Future<String?> _queryWindowsValue(String script) async {
    if (!Platform.isWindows) {
      return null;
    }

    try {
      final result = await _processRunner(
        'powershell',
        ['-NoProfile', '-Command', script],
      );
      if (result.exitCode != 0) {
        return null;
      }
      final output = result.stdout?.toString().trim();
      if (output == null || output.isEmpty) {
        return null;
      }
      return output;
    } catch (_) {
      return null;
    }
  }
}

final playerInstanceContextServiceProvider =
    Provider<PlayerInstanceContextService>((ref) {
      return PlayerInstanceContextService(
        ref.watch(preferencesManagerProvider),
        hwdecCapabilityService: ref.watch(
          windowsHwdecCapabilityServiceProvider,
        ),
      );
    });
