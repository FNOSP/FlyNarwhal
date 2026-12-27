import 'dart:async';
import 'dart:io';

import 'package:multicast_dns/multicast_dns.dart';

import '../../../domain/discovery/nas_discovery_failure.dart';
import '../../../domain/discovery/nas_discovery_parsing.dart';
import 'dns_sd_platform_adapter.dart';
import 'mdns_socket_factory.dart';

/// DNS-SD/mDNS adapter backed by the pure-Dart `multicast_dns` package.
///
/// Discovery runs continuously until the session is stopped: each round sends
/// a PTR query for `_trim_media._tcp`, resolves every responding instance
/// (SRV/TXT and A/AAAA), and reports newly discovered or changed devices.
/// Instances that stop responding for [staleAfter] are reported through
/// [DnsSdBrowseSession.lost]. It never scans IP ranges and never treats the
/// local browse interface as a NAS address.
class MdnsPlatformAdapter implements DnsSdPlatformAdapter {
  const MdnsPlatformAdapter({
    this.roundWindow = const Duration(milliseconds: 1000),
    this.roundGap = const Duration(milliseconds: 150),
    this.resolveTimeout = const Duration(milliseconds: 1000),
    this.staleAfter = const Duration(seconds: 8),
    this.maxConcurrentResolves = 4,
  });

  /// How long each PTR browse round listens before resolving its results.
  final Duration roundWindow;

  /// Pause between consecutive browse rounds.
  final Duration roundGap;

  /// Per-record timeout used when resolving an instance that responded.
  final Duration resolveTimeout;

  /// A device that has not responded for this long is reported as lost.
  final Duration staleAfter;

  /// Maximum number of services resolved in parallel per round.
  final int maxConcurrentResolves;

  @override
  Future<DnsSdBrowseSession> startBrowsing(String serviceType) async {
    final fqdn = normalizeServiceType(serviceType);
    if (fqdn.isEmpty) {
      throw const NasDiscoveryFailure(
        NasDiscoveryFailureType.browseFailed,
        'Empty DNS-SD service type',
      );
    }
    final session = _MdnsBrowseSession(
      serviceTypeFqdn: fqdn,
      roundWindow: roundWindow,
      roundGap: roundGap,
      resolveTimeout: resolveTimeout,
      staleAfter: staleAfter,
      maxConcurrentResolves: maxConcurrentResolves,
    );
    session.start();
    return session;
  }
}

class _MdnsBrowseSession implements DnsSdBrowseSession {
  _MdnsBrowseSession({
    required this.serviceTypeFqdn,
    required this.roundWindow,
    required this.roundGap,
    required this.resolveTimeout,
    required this.staleAfter,
    required this.maxConcurrentResolves,
  });

  final String serviceTypeFqdn;
  final Duration roundWindow;
  final Duration roundGap;
  final Duration resolveTimeout;
  final Duration staleAfter;
  final int maxConcurrentResolves;

  final StreamController<DnsSdServiceInfo> _controller =
      StreamController<DnsSdServiceInfo>();
  final StreamController<String> _lostController = StreamController<String>();
  final Completer<void> _done = Completer<void>();

  /// Tracked service handles (lower-cased instance FQDN) and the last time
  /// the device answered a browse round.
  final Map<String, DateTime> _tracked = <String, DateTime>{};

  /// Last emitted resolved data per handle, used to avoid emitting unchanged
  /// snapshots every round.
  final Map<String, String> _fingerprints = <String, String>{};

  Timer? _staleTimer;
  MDnsClient? _activeClient;
  bool _stopped = false;
  bool _finished = false;

  @override
  Stream<DnsSdServiceInfo> get services => _controller.stream;

  @override
  Stream<String> get lost => _lostController.stream;

  @override
  Future<void> get done => _done.future;

  void start() {
    _staleTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _pruneStale(),
    );
    unawaited(_runLoop());
  }

  Future<void> _runLoop() async {
    while (!_stopped) {
      try {
        await _runRound();
      } on NasDiscoveryFailure catch (failure) {
        if (_stopped) break;
        if (failure.type == NasDiscoveryFailureType.permissionDenied) {
          _reportError(failure);
          break;
        }
        // Transient socket/network failure: retry after a short pause.
        await Future<void>.delayed(const Duration(seconds: 1));
      } catch (_) {
        if (_stopped) break;
        // A single failed round must not terminate continuous discovery.
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      if (_stopped) break;
      await Future<void>.delayed(roundGap);
    }
    _finish();
  }

  Future<void> _runRound() async {
    final client = MDnsClient(
      rawDatagramSocketFactory: createMdnsSocketFactory(),
    );
    var clientStarted = false;
    try {
      try {
        await client.start(
          interfacesFactory: createMdnsInterfacesFactory(),
          // Socket stream errors (for example a Windows VPN adapter becoming
          // unreachable) must not escape as uncaught zone errors.
          onError: (Object error, StackTrace stackTrace) {},
        );
        clientStarted = true;
      } on SocketException catch (error) {
        throw NasDiscoveryFailure(
          isMdnsPermissionError(error.osError)
              ? NasDiscoveryFailureType.permissionDenied
              : NasDiscoveryFailureType.networkUnavailable,
          'Unable to open the mDNS socket: ${error.message}',
          cause: error,
        );
      } on OSError catch (error) {
        throw NasDiscoveryFailure(
          isMdnsPermissionError(error)
              ? NasDiscoveryFailureType.permissionDenied
              : NasDiscoveryFailureType.browseFailed,
          'Unable to join the mDNS multicast group: ${error.message}',
          cause: error,
        );
      } catch (error) {
        throw NasDiscoveryFailure(
          NasDiscoveryFailureType.browseFailed,
          'Unable to start mDNS browsing: $error',
          cause: error,
        );
      }
      if (_stopped) return;
      _activeClient = client;

      // canonical handle -> raw FQDN as announced
      final ptrs = <String, String>{};
      await for (final record in client.lookup<PtrResourceRecord>(
        ResourceRecordQuery.serverPointer(serviceTypeFqdn),
        timeout: roundWindow,
      )) {
        if (_stopped) return;
        final fqdn = record.domainName.trim();
        if (fqdn.isEmpty) continue;
        ptrs.putIfAbsent(fqdn.toLowerCase(), () => fqdn);
      }
      if (_stopped) return;

      final results = <DnsSdServiceInfo>[];
      final entries = ptrs.values.toList(growable: false);
      var nextIndex = 0;
      Future<void> worker() async {
        while (!_stopped) {
          final index = nextIndex++;
          if (index >= entries.length) return;
          final info = await _resolve(client, entries[index]);
          if (info != null && !_stopped) results.add(info);
        }
      }

      final workerCount = entries.isEmpty
          ? 0
          : (maxConcurrentResolves < entries.length
                ? maxConcurrentResolves
                : entries.length);
      await Future.wait(
        List<Future<void>>.generate(workerCount, (_) => worker()),
      );
      if (_stopped) return;

      final now = DateTime.now();
      // A PTR response keeps an already known device alive even if its
      // SRV/TXT resolution failed this round.
      for (final handle in ptrs.keys) {
        if (_tracked.containsKey(handle)) {
          _tracked[handle] = now;
        }
      }
      for (final info in results) {
        final handle = info.handle;
        _tracked[handle] = now;
        final fingerprint = _fingerprint(info);
        if (_fingerprints[handle] == fingerprint) continue;
        _fingerprints[handle] = fingerprint;
        if (!_controller.isClosed) _controller.add(info);
      }
    } finally {
      _activeClient = null;
      if (clientStarted) {
        try {
          client.stop();
        } catch (_) {
          // Client may already be stopped; cleanup is best-effort.
        }
      }
    }
  }

  Future<DnsSdServiceInfo?> _resolve(
    MDnsClient client,
    String instanceFqdn,
  ) async {
    try {
      final srvFuture = _firstOrNull(
        client.lookup<SrvResourceRecord>(
          ResourceRecordQuery.service(instanceFqdn),
          timeout: resolveTimeout,
        ),
      );
      final txtFuture = _firstOrNull(
        client.lookup<TxtResourceRecord>(
          ResourceRecordQuery.text(instanceFqdn),
          timeout: resolveTimeout,
        ),
      );
      final srv = await srvFuture;
      final txt = await txtFuture;
      if (_stopped) return null;

      final rawHost = srv?.target;
      final host = (rawHost != null && rawHost.isNotEmpty)
          ? rawHost.replaceAll(RegExp(r'\.+$'), '')
          : null;
      final port = parseValidPort(srv?.port);

      final addresses = <String>[];
      if (host != null) {
        final ipFutures = <Future<IPAddressResourceRecord?>>[
          _firstOrNull(
            client.lookup<IPAddressResourceRecord>(
              ResourceRecordQuery.addressIPv4(host),
              timeout: resolveTimeout,
            ),
          ),
          _firstOrNull(
            client.lookup<IPAddressResourceRecord>(
              ResourceRecordQuery.addressIPv6(host),
              timeout: resolveTimeout,
            ),
          ),
        ];
        for (final record in await Future.wait(ipFutures)) {
          final address = record?.address.address;
          if (address != null && !addresses.contains(address)) {
            addresses.add(address);
          }
        }
        if (!_stopped && addresses.isEmpty) {
          // Some responders announce SRV without A/AAAA; fall back to the
          // system resolver for the `.local` hostname (not an IP scan).
          for (final address in await _resolveHostname(host)) {
            if (!addresses.contains(address)) addresses.add(address);
          }
        }
      }
      if (_stopped) return null;

      final instanceName = instanceNameFromFqdn(instanceFqdn, serviceTypeFqdn);
      final txtRecords = parseTxtRecords(txt?.text ?? '');
      return DnsSdServiceInfo(
        handle: instanceFqdn.toLowerCase(),
        name: instanceName,
        type: serviceTypeFqdn,
        host: host,
        addresses: List<String>.unmodifiable(addresses),
        port: port,
        txt: Map<String, String>.unmodifiable(txtRecords),
      );
    } catch (_) {
      // A single failed resolution must not abort the browse session.
      return null;
    }
  }

  Future<List<String>> _resolveHostname(String host) async {
    try {
      final result = await InternetAddress.lookup(host)
          .timeout(const Duration(milliseconds: 600));
      return result.map((address) => address.address).toList(growable: false);
    } catch (_) {
      return const <String>[];
    }
  }

  Future<T?> _firstOrNull<T>(Stream<T> stream) async {
    try {
      return await stream.first;
    } catch (_) {
      return null;
    }
  }

  String _fingerprint(DnsSdServiceInfo info) {
    final keys = info.txt.keys.toList()..sort();
    final txt = keys.map((key) => '$key=${info.txt[key]}').join('&');
    return '${info.host}|${info.addresses.join(',')}|${info.port}|$txt';
  }

  void _pruneStale() {
    if (_stopped || _finished) return;
    final now = DateTime.now();
    final expired = <String>[];
    _tracked.removeWhere((handle, lastSeen) {
      if (now.difference(lastSeen) > staleAfter) {
        expired.add(handle);
        return true;
      }
      return false;
    });
    for (final handle in expired) {
      _fingerprints.remove(handle);
      if (!_lostController.isClosed) {
        _lostController.add(handle);
      }
    }
  }

  void _reportError(Object error) {
    if (!_controller.isClosed) {
      _controller.addError(error);
    }
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    _staleTimer?.cancel();
    _staleTimer = null;
    final client = _activeClient;
    _activeClient = null;
    if (client != null) {
      try {
        client.stop();
      } catch (_) {
        // Best-effort cleanup.
      }
    }
    if (!_controller.isClosed) unawaited(_controller.close());
    if (!_lostController.isClosed) unawaited(_lostController.close());
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> stop() async {
    if (_stopped) return _done.future;
    _stopped = true;
    _finish();
    return _done.future;
  }
}
