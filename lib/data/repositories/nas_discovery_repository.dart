import 'dart:async';

import '../../domain/discovery/lan_nas_discovery_service.dart';
import '../../domain/discovery/nas_discovery_parsing.dart';
import '../../domain/discovery/nas_discovery_result.dart';
import '../datasources/local_network/dns_sd_platform_adapter.dart';

/// Maps DNS-SD browse results to [NasDiscoveryResult]s, filters out services
/// that are clearly not fnOS devices, and merges repeated observations.
class NasDiscoveryRepository implements LanNasDiscoveryService {
  NasDiscoveryRepository(this._adapter);

  final DnsSdPlatformAdapter _adapter;

  @override
  Future<LanNasDiscoverySession> startDiscovery() async {
    final browse = await _adapter.startBrowsing(kFnMediaServiceType);
    return _NasDiscoverySession(browse, this);
  }

  /// Converts one resolved DNS-SD service to the domain model.
  ///
  /// Returns null when the service is not a fnOS/Trim Media device. Missing
  /// TXT records are tolerated: the result then only carries the SRV
  /// hostname/port and the decoded service instance name.
  NasDiscoveryResult? mapService(
    DnsSdServiceInfo info, {
    DateTime? discoveredAt,
  }) {
    final serviceType = normalizeServiceType(info.type);
    final txt = info.txt;
    final nasMachineId = _nonEmpty(txt['nasMachineId']);
    final nasId = _nonEmpty(txt['nasId']);
    final deviceId = _nonEmpty(txt['deviceId']);
    final serverGuid =
        _nonEmpty(txt['server_guid']) ?? _nonEmpty(txt['serverGuid']);
    final isFnOs = parseOptionalBool(txt['isFnOS']);
    final deviceName = _nonEmpty(txt['deviceName']);
    final nasHttpServer = _nonEmpty(txt['nasHttpServer']);

    final isFnService = serviceType == kFnMediaServiceTypeFqdn;
    final hasIdentity = nasId != null ||
        nasMachineId != null ||
        deviceId != null ||
        serverGuid != null;
    if (!isFnService && isFnOs != true && !hasIdentity) return null;

    final port = parseValidPort(info.port);
    final host = _nonEmpty(info.host);
    final instanceName = info.name.trim();
    final displayName = deviceName ??
        (instanceName.isNotEmpty
            ? displayNameFromInstance(instanceName)
            : (host ?? 'NAS'));

    final baseId = nasMachineId ??
        nasId ??
        deviceId ??
        serverGuid ??
        (instanceName.isNotEmpty
            ? instanceName
            : (host != null ? '$host:${port ?? ''}' : null));
    if (baseId == null || baseId.isEmpty) return null;

    final addresses = info.addresses
        .map((address) => address.trim())
        .where((address) => address.isNotEmpty)
        .toSet()
        .toList(growable: false);

    return NasDiscoveryResult(
      id: baseId,
      name: displayName,
      serviceInstanceName: instanceName,
      serviceType: serviceType,
      hostName: host,
      addresses: addresses,
      port: port,
      httpPort: parseValidPort(txt['httpPort']),
      httpsPort: parseValidPort(txt['httpsPort']),
      mainHttpPort: parseValidPort(txt['mainHttpPort']),
      fnIdPort: parseValidPort(txt['fnIdPort']),
      fnIdPortHttps: parseValidPort(txt['fnIdPortHttps']),
      nasId: nasId,
      nasMachineId: nasMachineId,
      deviceId: deviceId,
      serverGuid: serverGuid,
      isFnOs: isFnOs,
      nasHttpServer: nasHttpServer,
      textRecords: Map<String, String>.unmodifiable(txt),
      discoveredAt: discoveredAt ?? DateTime.now(),
    );
  }

  static String? _nonEmpty(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

class _NasDiscoverySession implements LanNasDiscoverySession {
  _NasDiscoverySession(this._browse, this._mapper) {
    _serviceSubscription = _browse.services.listen(
      _onService,
      onError: _onError,
    );
    _lostSubscription = _browse.lost.listen(_onLost, onError: _onError);
    unawaited(_browse.done.then((_) => _onBrowseDone()));
  }

  final DnsSdBrowseSession _browse;
  final NasDiscoveryRepository _mapper;
  final StreamController<List<NasDiscoveryResult>> _snapshots =
      StreamController<List<NasDiscoveryResult>>();
  final Completer<void> _done = Completer<void>();
  final Map<String, NasDiscoveryResult> _byId = <String, NasDiscoveryResult>{};
  final Map<String, String> _idByHandle = <String, String>{};
  final Map<String, Set<String>> _handlesById = <String, Set<String>>{};
  StreamSubscription<DnsSdServiceInfo>? _serviceSubscription;
  StreamSubscription<String>? _lostSubscription;
  bool _closed = false;

  @override
  Stream<List<NasDiscoveryResult>> get snapshots => _snapshots.stream;

  @override
  Future<void> get done => _done.future;

  void _onService(DnsSdServiceInfo info) {
    if (_closed) return;
    final result = _mapper.mapService(info);
    if (result == null) return;
    final handle = info.handle;
    final previousId = _idByHandle[handle];
    if (previousId != null && previousId != result.id) {
      _detachHandle(previousId, handle);
    }
    _idByHandle[handle] = result.id;
    _handlesById.putIfAbsent(result.id, () => <String>{}).add(handle);
    final existing = _byId[result.id];
    _byId[result.id] = existing == null ? result : existing.mergeWith(result);
    _emitSnapshot();
  }

  void _onLost(String handle) {
    if (_closed) return;
    final id = _idByHandle.remove(handle);
    if (id == null) return;
    _detachHandle(id, handle);
  }

  void _detachHandle(String id, String handle) {
    final handles = _handlesById[id];
    if (handles == null) return;
    handles.remove(handle);
    if (handles.isNotEmpty) return;
    _handlesById.remove(id);
    _byId.remove(id);
    _emitSnapshot();
  }

  void _emitSnapshot() {
    if (_snapshots.isClosed) return;
    final snapshot = _byId.values.toList(growable: false)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _snapshots.add(snapshot);
  }

  void _onError(Object error, StackTrace stackTrace) {
    if (_closed) return;
    if (!_snapshots.isClosed) {
      _snapshots.addError(error, stackTrace);
    }
  }

  void _onBrowseDone() {
    if (_closed) return;
    _closed = true;
    unawaited(_snapshots.close());
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> stop() async {
    if (_closed) return _done.future;
    _closed = true;
    final serviceSubscription = _serviceSubscription;
    _serviceSubscription = null;
    final lostSubscription = _lostSubscription;
    _lostSubscription = null;
    await serviceSubscription?.cancel();
    await lostSubscription?.cancel();
    await _browse.stop();
    if (!_snapshots.isClosed) {
      unawaited(_snapshots.close());
    }
    if (!_done.isCompleted) _done.complete();
    return _done.future;
  }
}
