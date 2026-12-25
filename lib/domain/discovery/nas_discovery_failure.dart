/// Classified failures raised while starting or running LAN NAS discovery.
class NasDiscoveryFailure implements Exception {
  const NasDiscoveryFailure(
    this.type,
    this.message, {
    this.cause,
  });

  final NasDiscoveryFailureType type;
  final String message;
  final Object? cause;

  @override
  String toString() => 'NasDiscoveryFailure(${type.name}): $message';
}

enum NasDiscoveryFailureType {
  /// The current platform has no mDNS/DNS-SD implementation available.
  unsupported,

  /// The operating system denied multicast or local network access.
  permissionDenied,

  /// No usable network interface is available.
  networkUnavailable,

  /// Browsing could not be started.
  browseFailed,

  /// Any other unexpected failure.
  unknown,
}
