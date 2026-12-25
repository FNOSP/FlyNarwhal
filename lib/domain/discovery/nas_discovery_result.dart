import 'dart:io' show InternetAddress, InternetAddressType;

/// Domain model for a NAS discovered on the local network via DNS-SD/mDNS.
///
/// The FN Media apps browse the `_trim_media._tcp` service type. The bundled
/// TXT records are optional; the model therefore keeps every identity,
/// address and port field nullable and only guarantees the service instance
/// name and type.
class NasDiscoveryResult {
  const NasDiscoveryResult({
    required this.id,
    required this.name,
    required this.serviceInstanceName,
    required this.serviceType,
    required this.discoveredAt,
    this.hostName,
    this.addresses = const <String>[],
    this.port,
    this.httpPort,
    this.httpsPort,
    this.mainHttpPort,
    this.fnIdPort,
    this.fnIdPortHttps,
    this.nasId,
    this.nasMachineId,
    this.deviceId,
    this.serverGuid,
    this.isFnOs,
    this.nasHttpServer,
    this.textRecords = const <String, String>{},
  });

  /// Stable identity: TXT identity fields first, then `server_guid`, then the
  /// raw service instance name. The current IP address is deliberately never
  /// used as the sole identity because DHCP may reassign it.
  final String id;

  /// Display name. Either the TXT `deviceName` or the Base64-decoded service
  /// instance name (`Rk5fTWVkaWE=` -> `FN_Media`).
  final String name;

  /// Raw DNS-SD service instance name (for example `Rk5fTWVkaWE=`).
  final String serviceInstanceName;

  /// Normalized DNS-SD service type (for example `_trim_media._tcp.local`).
  final String serviceType;

  /// DNS-SD SRV target hostname (for example `EVANGELION-01.local`).
  final String? hostName;

  /// Resolved host addresses (IPv4 and/or IPv6).
  final List<String> addresses;

  /// DNS-SD SRV port, when advertised and valid.
  final int? port;

  final int? httpPort;
  final int? httpsPort;
  final int? mainHttpPort;
  final int? fnIdPort;
  final int? fnIdPortHttps;

  final String? nasId;
  final String? nasMachineId;
  final String? deviceId;
  final String? serverGuid;
  final bool? isFnOs;
  final String? nasHttpServer;

  /// Parsed TXT records. Values are kept as plain strings.
  final Map<String, String> textRecords;

  final DateTime discoveredAt;

  /// Picks the most usable address: a private IPv4 address first, then any
  /// IPv4 address, then a routable IPv6 address, then anything left.
  String? get preferredAddress {
    if (addresses.isEmpty) return null;
    String? otherIpv4;
    String? routableIpv6;
    for (final address in addresses) {
      final parsed = InternetAddress.tryParse(address);
      if (parsed == null) continue;
      if (parsed.type == InternetAddressType.IPv4) {
        if (_isPrivateIpv4(parsed)) return address;
        otherIpv4 ??= address;
      } else if (!parsed.isLinkLocal && !parsed.isLoopback) {
        routableIpv6 ??= address;
      }
    }
    return otherIpv4 ?? routableIpv6 ?? addresses.first;
  }

  /// Host to type into the login form: the resolved address, falling back to
  /// the SRV hostname when no address was resolved.
  String? get preferredHost => preferredAddress ?? hostName;

  /// Port to connect to, following the documented priority: an explicit
  /// HTTPS port, then the HTTP ports from TXT, then the DNS-SD SRV port, then
  /// the standard fnOS web port.
  int get loginPort =>
      httpsPort ?? httpPort ?? mainHttpPort ?? port ?? 5666;

  /// Whether [loginPort] refers to an HTTPS endpoint.
  bool get loginUsesHttps => httpsPort != null;

  /// A human-readable endpoint such as `192.168.31.73:8005`.
  String get endpointLabel {
    final host = preferredHost;
    if (host == null || host.isEmpty) return '';
    final formattedHost = host.contains(':') ? '[$host]' : host;
    return port == null ? formattedHost : '$formattedHost:$port';
  }

  /// True when [port] is a valid port number.
  static bool isValidPort(int? port) =>
      port != null && port >= 1 && port <= 65535;

  /// Merges a newer observation of the same device into this one, keeping the
  /// existing identity and the latest addresses, ports and records.
  NasDiscoveryResult mergeWith(NasDiscoveryResult newer) {
    return NasDiscoveryResult(
      id: id,
      name: newer.name.isNotEmpty ? newer.name : name,
      serviceInstanceName: serviceInstanceName,
      serviceType:
          newer.serviceType.isNotEmpty ? newer.serviceType : serviceType,
      hostName: newer.hostName ?? hostName,
      addresses: newer.addresses.isNotEmpty ? newer.addresses : addresses,
      port: newer.port ?? port,
      httpPort: newer.httpPort ?? httpPort,
      httpsPort: newer.httpsPort ?? httpsPort,
      mainHttpPort: newer.mainHttpPort ?? mainHttpPort,
      fnIdPort: newer.fnIdPort ?? fnIdPort,
      fnIdPortHttps: newer.fnIdPortHttps ?? fnIdPortHttps,
      nasId: newer.nasId ?? nasId,
      nasMachineId: newer.nasMachineId ?? nasMachineId,
      deviceId: newer.deviceId ?? deviceId,
      serverGuid: newer.serverGuid ?? serverGuid,
      isFnOs: newer.isFnOs ?? isFnOs,
      nasHttpServer: newer.nasHttpServer ?? nasHttpServer,
      textRecords:
          newer.textRecords.isNotEmpty ? newer.textRecords : textRecords,
      discoveredAt: newer.discoveredAt,
    );
  }

  static bool _isPrivateIpv4(InternetAddress address) {
    final raw = address.rawAddress;
    if (raw.length != 4) return false;
    final a = raw[0];
    final b = raw[1];
    return a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168);
  }
}
