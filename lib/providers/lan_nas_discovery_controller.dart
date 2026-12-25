import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/datasources/local_network/dns_sd_platform_adapter.dart';
import '../data/datasources/local_network/mdns_platform_adapter.dart';
import '../data/repositories/nas_discovery_repository.dart';
import '../domain/discovery/lan_nas_discovery_service.dart';
import '../domain/discovery/nas_discovery_failure.dart';
import '../domain/discovery/nas_discovery_result.dart';

/// The DNS-SD platform adapter. Replace in tests with a fake.
final lanNasDiscoveryAdapterProvider = Provider<DnsSdPlatformAdapter>(
  (ref) => const MdnsPlatformAdapter(),
);

/// The discovery service used by the login page.
final lanNasDiscoveryServiceProvider = Provider<LanNasDiscoveryService>(
  (ref) => NasDiscoveryRepository(ref.watch(lanNasDiscoveryAdapterProvider)),
);

enum LanNasDiscoveryStatus { idle, scanning, error }

class LanNasDiscoveryState {
  const LanNasDiscoveryState._(
    this.status, {
    this.devices = const <NasDiscoveryResult>[],
    this.failure,
  });

  const LanNasDiscoveryState.idle() : this._(LanNasDiscoveryStatus.idle);

  const LanNasDiscoveryState.scanning({
    List<NasDiscoveryResult> devices = const <NasDiscoveryResult>[],
  }) : this._(LanNasDiscoveryStatus.scanning, devices: devices);

  const LanNasDiscoveryState.error(NasDiscoveryFailure failure)
      : this._(LanNasDiscoveryStatus.error, failure: failure);

  final LanNasDiscoveryStatus status;

  /// Devices currently present on the LAN, updated live while scanning.
  final List<NasDiscoveryResult> devices;
  final NasDiscoveryFailure? failure;

  bool get isScanning => status == LanNasDiscoveryStatus.scanning;
}

/// Drives one continuous LAN discovery session for the login page dialog.
///
/// Only one session may be active at a time; starting a new scan cancels the
/// previous one, and disposing the controller releases the mDNS sockets. The
/// session keeps listening until [stop] is called (the dialog closes).
class LanNasDiscoveryController extends StateNotifier<LanNasDiscoveryState> {
  LanNasDiscoveryController(this._service)
      : super(const LanNasDiscoveryState.idle());

  final LanNasDiscoveryService _service;
  LanNasDiscoverySession? _session;
  StreamSubscription<List<NasDiscoveryResult>>? _subscription;
  int _generation = 0;

  Future<void> start() async {
    final generation = ++_generation;
    await _stopCurrentSession();
    if (!mounted || generation != _generation) return;
    state = const LanNasDiscoveryState.scanning();
    try {
      final session = await _service.startDiscovery();
      if (!mounted || generation != _generation) {
        unawaited(session.stop());
        return;
      }
      _session = session;
      _subscription = session.snapshots.listen(
        (devices) {
          if (!mounted || generation != _generation) return;
          if (state.status != LanNasDiscoveryStatus.scanning) return;
          state = LanNasDiscoveryState.scanning(devices: devices);
        },
        onError: (Object error, StackTrace _) {
          if (!mounted || generation != _generation) return;
          state = LanNasDiscoveryState.error(_toFailure(error));
        },
      );
      unawaited(
        session.done.then((_) {
          if (!mounted || generation != _generation) return;
          if (state.status == LanNasDiscoveryStatus.scanning) {
            state = const LanNasDiscoveryState.error(
              NasDiscoveryFailure(
                NasDiscoveryFailureType.unknown,
                'Discovery session ended unexpectedly',
              ),
            );
          }
          _subscription = null;
          _session = null;
        }),
      );
    } catch (error) {
      if (!mounted || generation != _generation) return;
      state = LanNasDiscoveryState.error(_toFailure(error));
    }
  }

  Future<void> stop() async {
    _generation++;
    await _stopCurrentSession();
    if (mounted) {
      state = const LanNasDiscoveryState.idle();
    }
  }

  Future<void> _stopCurrentSession() async {
    final subscription = _subscription;
    _subscription = null;
    final session = _session;
    _session = null;
    await subscription?.cancel();
    await session?.stop();
  }

  NasDiscoveryFailure _toFailure(Object error) {
    if (error is NasDiscoveryFailure) return error;
    return NasDiscoveryFailure(
      NasDiscoveryFailureType.unknown,
      error.toString(),
      cause: error,
    );
  }

  @override
  void dispose() {
    _generation++;
    final subscription = _subscription;
    _subscription = null;
    final session = _session;
    _session = null;
    unawaited(subscription?.cancel());
    unawaited(session?.stop());
    super.dispose();
  }
}

final lanNasDiscoveryControllerProvider = StateNotifierProvider.autoDispose<
    LanNasDiscoveryController, LanNasDiscoveryState>(
  (ref) => LanNasDiscoveryController(ref.watch(lanNasDiscoveryServiceProvider)),
);
