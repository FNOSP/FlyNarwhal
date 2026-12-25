/// Platform-independent DNS-SD service description, mirroring the fields the
/// FN Media apps receive from their NSD plugin (`handle`, `service.name`,
/// `service.type`, `service.host`, `service.addresses`, `service.port`,
/// `service.txt`).
class DnsSdServiceInfo {
  const DnsSdServiceInfo({
    required this.handle,
    required this.name,
    required this.type,
    required this.addresses,
    required this.txt,
    this.host,
    this.port,
  });

  /// Stable handle for this discovered service instance (the service FQDN).
  final String handle;

  /// Raw service instance name (for example `Rk5fTWVkaWE=`).
  final String name;

  /// Normalized DNS-SD service type (for example `_trim_media._tcp.local`).
  final String type;

  /// DNS-SD SRV target hostname, when resolved.
  final String? host;

  /// Resolved addresses (IPv4 and/or IPv6), possibly empty.
  final List<String> addresses;

  /// Valid SRV port, or null when it was not resolved or was invalid.
  final int? port;

  /// Raw TXT records. Maps directly onto `service.txt`.
  final Map<String, String> txt;
}

/// Abstracts the DNS-SD/mDNS transport so the discovery domain can run with
/// real networking or an in-memory fake in tests.
abstract class DnsSdPlatformAdapter {
  /// Starts continuously browsing [serviceType] (for example
  /// `_trim_media._tcp`) until the returned session is stopped.
  ///
  /// The returned session emits one [DnsSdServiceInfo] per resolved service
  /// instance, repeats discovery so newly joined devices appear, and reports
  /// devices that stop responding through [DnsSdBrowseSession.lost].
  Future<DnsSdBrowseSession> startBrowsing(String serviceType);
}

/// A running DNS-SD browse session.
abstract class DnsSdBrowseSession {
  /// Resolved service instances. Emitted when an instance is first seen and
  /// again whenever its resolved data changes.
  Stream<DnsSdServiceInfo> get services;

  /// Handles of previously emitted service instances that are no longer
  /// present on the network.
  Stream<String> get lost;

  /// Completes when browsing has been stopped.
  Future<void> get done;

  /// Stops browsing and releases sockets/timers. Idempotent.
  Future<void> stop();
}
