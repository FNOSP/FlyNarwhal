import 'nas_discovery_result.dart';

/// Discovers NAS devices advertised on the local network (DNS-SD/mDNS).
abstract class LanNasDiscoveryService {
  /// Starts a continuous discovery session.
  ///
  /// The session keeps browsing until [LanNasDiscoverySession.stop] is called
  /// or the user leaves the discovery dialog. [snapshots] emits cumulative
  /// device lists whenever devices are added, updated or removed.
  Future<LanNasDiscoverySession> startDiscovery();
}

/// A single discovery session. Stopping is idempotent and releases all
/// sockets and timers owned by the session.
abstract class LanNasDiscoverySession {
  /// Cumulative device snapshots, newest observation merged per device id.
  Stream<List<NasDiscoveryResult>> get snapshots;

  /// Completes when the session has been stopped.
  Future<void> get done;

  /// Cancels the session and releases its resources.
  Future<void> stop();
}
