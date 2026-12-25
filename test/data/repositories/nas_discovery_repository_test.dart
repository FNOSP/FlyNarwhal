import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/data/datasources/local_network/dns_sd_platform_adapter.dart';
import 'package:fly_narwhal/data/repositories/nas_discovery_repository.dart';
import 'package:fly_narwhal/domain/discovery/nas_discovery_parsing.dart';

class _FakeBrowseSession implements DnsSdBrowseSession {
  _FakeBrowseSession();

  final StreamController<DnsSdServiceInfo> _services =
      StreamController<DnsSdServiceInfo>();
  final StreamController<String> _lost = StreamController<String>();
  final Completer<void> _done = Completer<void>();
  bool stopped = false;

  @override
  Stream<DnsSdServiceInfo> get services => _services.stream;

  @override
  Stream<String> get lost => _lost.stream;

  @override
  Future<void> get done => _done.future;

  void emit(DnsSdServiceInfo info) => _services.add(info);

  void lose(String handle) => _lost.add(handle);

  Future<void> finish() async {
    if (!_services.isClosed) {
      if (_services.hasListener) {
        await _services.close();
      } else {
        unawaited(_services.close());
      }
    }
    if (!_lost.isClosed) unawaited(_lost.close());
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> stop() async {
    stopped = true;
    await finish();
  }
}

class _FakeAdapter implements DnsSdPlatformAdapter {
  _FakeAdapter(this.session);

  final _FakeBrowseSession session;
  String? requestedServiceType;

  @override
  Future<DnsSdBrowseSession> startBrowsing(String serviceType) async {
    requestedServiceType = serviceType;
    return session;
  }
}

DnsSdServiceInfo info({
  String name = 'Rk5fTWVkaWE=',
  String type = kFnMediaServiceTypeFqdn,
  String? host = 'EVANGELION-01.local',
  List<String> addresses = const ['192.168.31.73'],
  int? port = 8005,
  Map<String, String> txt = const {
    'server_guid': '0292cbb6db954f449190a4c3b1df7391',
  },
  String handle = 'rk5ftwvkawe=._trim_media._tcp.local',
}) {
  return DnsSdServiceInfo(
    handle: handle,
    name: name,
    type: type,
    host: host,
    addresses: addresses,
    port: port,
    txt: txt,
  );
}

void main() {
  group('NasDiscoveryRepository', () {
    late _FakeBrowseSession session;
    late _FakeAdapter adapter;
    late NasDiscoveryRepository repository;

    setUp(() {
      session = _FakeBrowseSession();
      adapter = _FakeAdapter(session);
      repository = NasDiscoveryRepository(adapter);
    });

    test('browses _trim_media._tcp and maps SRV/TXT/A fields', () async {
      final discovery = await repository.startDiscovery();
      expect(adapter.requestedServiceType, kFnMediaServiceType);

      session.emit(info());
      final snapshot = await discovery.snapshots.first;

      expect(snapshot, hasLength(1));
      final device = snapshot.single;
      expect(device.id, '0292cbb6db954f449190a4c3b1df7391');
      expect(device.name, 'FN_Media');
      expect(device.serviceInstanceName, 'Rk5fTWVkaWE=');
      expect(device.hostName, 'EVANGELION-01.local');
      expect(device.addresses, ['192.168.31.73']);
      expect(device.port, 8005);
      expect(device.serverGuid, '0292cbb6db954f449190a4c3b1df7391');
      expect(device.endpointLabel, '192.168.31.73:8005');
      await discovery.stop();
    });

    test('dedupes by stable identity and merges repeated observations',
        () async {
      final discovery = await repository.startDiscovery();
      final snapshots = <List<dynamic>>[];
      final sub = discovery.snapshots.listen(snapshots.add);

      session.emit(info(
        handle: 'a._trim_media._tcp.local',
        addresses: const ['192.168.31.73'],
      ));
      session.emit(info(
        handle: 'a._trim_media._tcp.local',
        addresses: const ['192.168.31.74'],
      ));
      await session.finish();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(snapshots, hasLength(2));
      expect(snapshots.last, hasLength(1));
      expect(snapshots.last.single.addresses, ['192.168.31.74']);
      await discovery.stop();
    });

    test('uses TXT identity fields before instance name and server_guid',
        () async {
      final discovery = await repository.startDiscovery();
      session.emit(info(txt: {
        'nasMachineId': 'machine-1',
        'nasId': 'nas-2',
        'deviceId': 'device-3',
        'server_guid': 'guid-4',
        'deviceName': '书房 NAS',
      }));
      final device = (await discovery.snapshots.first).single;
      expect(device.id, 'machine-1');
      expect(device.name, '书房 NAS');
      await discovery.stop();
    });

    test('tolerates missing TXT and invalid ports', () async {
      final discovery = await repository.startDiscovery();
      session.emit(info(port: 70000, txt: const {}));
      final device = (await discovery.snapshots.first).single;
      expect(device.port, isNull);
      expect(device.id, 'Rk5fTWVkaWE=');
      expect(device.name, 'FN_Media');
      expect(device.loginPort, 5666);
      await discovery.stop();
    });

    test('filters out services without fnOS markers', () async {
      final discovery = await repository.startDiscovery();
      final sub = discovery.snapshots.listen((_) {});
      session.emit(info(type: '_other._tcp.local', txt: const {}));
      await Future<void>.delayed(Duration.zero);
      await session.finish();
      await sub.cancel();
      await discovery.stop();
      expect(repository.mapService(info(type: '_other._tcp.local', txt: const {})),
          isNull);
    });

    test('removes devices reported lost and adds them again when re-found',
        () async {
      final discovery = await repository.startDiscovery();
      final snapshots = <List<dynamic>>[];
      final sub = discovery.snapshots.listen(snapshots.add);

      session.emit(info());
      await Future<void>.delayed(Duration.zero);
      expect(snapshots.last, hasLength(1));

      session.lose('rk5ftwvkawe=._trim_media._tcp.local');
      await Future<void>.delayed(Duration.zero);
      expect(snapshots.last, isEmpty);

      session.emit(info());
      await Future<void>.delayed(Duration.zero);
      expect(snapshots.last, hasLength(1));

      await sub.cancel();
      await discovery.stop();
    });

    test('keeps emitting live updates for multiple devices', () async {
      final discovery = await repository.startDiscovery();
      final snapshots = <List<dynamic>>[];
      final sub = discovery.snapshots.listen(snapshots.add);

      session.emit(info());
      session.emit(info(
        name: 'OdJfTWVkaWE=',
        handle: 'odjftwvkawe=._trim_media._tcp.local',
        txt: const {'server_guid': 'other-guid'},
        addresses: const ['192.168.31.74'],
      ));
      await Future<void>.delayed(Duration.zero);
      expect(snapshots.last, hasLength(2));

      session.lose('rk5ftwvkawe=._trim_media._tcp.local');
      await Future<void>.delayed(Duration.zero);
      expect(snapshots.last, hasLength(1));
      expect(snapshots.last.single.id, 'other-guid');

      await sub.cancel();
      await discovery.stop();
    });

    test('stop is idempotent and closes the browse session', () async {
      final discovery = await repository.startDiscovery();
      await discovery.stop();
      await discovery.stop();
      expect(session.stopped, isTrue);
    });
  });
}
