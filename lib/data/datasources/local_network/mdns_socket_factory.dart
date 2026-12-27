import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:multicast_dns/multicast_dns.dart';

/// Windows error codes returned for interfaces that cannot join an IPv4
/// multicast group (for example Wi-Fi Direct / virtual adapters):
/// `WSAEINVAL`, `WSAEADDRNOTAVAIL` and `WSAENOPROTOOPT`.
const Set<int> ignoredWindowsMulticastJoinErrorCodes = <int>{
  10022,
  10049,
  10042,
};

/// Returns true only for genuine access-denied socket errors.
///
/// Transient socket errors must be retried by the browse loop instead of
/// terminating discovery with a permission failure.
bool isMdnsPermissionError(OSError? error) {
  final code = error?.errorCode;
  // Windows WSAEACCES and POSIX EACCES/EPERM.
  return code == 10013 || code == 13 || code == 1;
}

/// Creates the network interface factory passed to [MDnsClient.start].
///
/// On Windows, virtual VPN/hosted-network adapters and APIPA (`169.254.x.x`)
/// interfaces frequently cannot participate in LAN multicast. Joining them
/// causes `WSAENOPROTOOPT` / `WSAENETUNREACH` and can prevent the real LAN
/// interface from receiving mDNS responses. Other platforms keep the package
/// default so macOS/Linux behavior is unchanged.
NetworkInterfacesFactory createMdnsInterfacesFactory({bool? isWindows}) {
  if (!(isWindows ?? Platform.isWindows)) {
    return (type) => NetworkInterface.list(
      includeLinkLocal: true,
      type: type,
      includeLoopback: true,
    );
  }
  return (type) async {
    final all = await NetworkInterface.list(
      includeLinkLocal: true,
      type: type,
      includeLoopback: true,
    );
    final usable = all
        .where(
          (interface) => interface.addresses.any(
            (address) => !address.isLoopback && !_isLinkLocal(address),
          ),
        )
        .toList();
    // If no regular LAN interface exists, still try the full list rather than
    // silently disabling discovery.
    return usable.isNotEmpty ? usable : all;
  };
}

bool _isLinkLocal(InternetAddress address) {
  if (address.type == InternetAddressType.IPv4) {
    return address.address.startsWith('169.254.');
  }
  final lower = address.address.toLowerCase();
  return lower.startsWith('fe80:') ||
      lower.startsWith('fe9') ||
      lower.startsWith('fea') ||
      lower.startsWith('feb');
}

/// Creates the UDP socket factory passed to [MDnsClient].
///
/// `multicast_dns` always binds with `reusePort: true` and joins the multicast
/// group on every network interface without handling per-interface errors.
/// On Windows, Dart does not support `SO_REUSEPORT`, and virtual adapters may
/// reject `IP_ADD_MEMBERSHIP`, which would abort the entire mDNS browse
/// session even though the real LAN interface works fine.
RawDatagramSocketFactory createMdnsSocketFactory({bool? isWindows}) {
  if (!(isWindows ?? Platform.isWindows)) return RawDatagramSocket.bind;
  return (
    dynamic host,
    int port, {
    bool reuseAddress = true,
    bool reusePort = true,
    int ttl = 1,
  }) async {
    final socket = await RawDatagramSocket.bind(
      host,
      port,
      reuseAddress: reuseAddress,
      // Dart's Windows socket implementation does not support reusePort;
      // passing true logs a socket error and disables the requested behavior.
      reusePort: false,
      ttl: ttl,
    );
    return WindowsTolerantDatagramSocket(socket);
  };
}

/// Delegating socket that skips multicast joins rejected by unusable Windows
/// interfaces while preserving all other behavior of the underlying socket.
class WindowsTolerantDatagramSocket extends Stream<RawSocketEvent>
    implements RawDatagramSocket {
  WindowsTolerantDatagramSocket(this._inner) : super();

  final RawDatagramSocket _inner;

  @override
  void joinMulticast(InternetAddress group, [NetworkInterface? interface]) {
    try {
      _inner.joinMulticast(group, interface);
    } on OSError catch (error) {
      if (!_isIgnorableJoinError(error.errorCode)) rethrow;
    } on SocketException catch (error) {
      if (!_isIgnorableJoinError(error.osError?.errorCode)) rethrow;
    }
  }

  static bool _isIgnorableJoinError(int? errorCode) =>
      errorCode != null &&
      ignoredWindowsMulticastJoinErrorCodes.contains(errorCode);

  @override
  StreamSubscription<RawSocketEvent> listen(
    void Function(RawSocketEvent event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _inner.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  bool get readEventsEnabled => _inner.readEventsEnabled;

  @override
  set readEventsEnabled(bool value) => _inner.readEventsEnabled = value;

  @override
  bool get writeEventsEnabled => _inner.writeEventsEnabled;

  @override
  set writeEventsEnabled(bool value) => _inner.writeEventsEnabled = value;

  @override
  bool get multicastLoopback => _inner.multicastLoopback;

  @override
  set multicastLoopback(bool value) => _inner.multicastLoopback = value;

  @override
  int get multicastHops => _inner.multicastHops;

  @override
  set multicastHops(int value) => _inner.multicastHops = value;

  @override
  // ignore: deprecated_member_use
  NetworkInterface? get multicastInterface => _inner.multicastInterface;

  // ignore: deprecated_member_use
  @override
  set multicastInterface(NetworkInterface? value) =>
      // ignore: deprecated_member_use
      _inner.multicastInterface = value;

  @override
  bool get broadcastEnabled => _inner.broadcastEnabled;

  @override
  set broadcastEnabled(bool value) => _inner.broadcastEnabled = value;

  @override
  int get port => _inner.port;

  @override
  InternetAddress get address => _inner.address;

  @override
  void close() => _inner.close();

  @override
  int send(List<int> buffer, InternetAddress address, int port) =>
      _inner.send(buffer, address, port);

  @override
  Datagram? receive() => _inner.receive();

  @override
  void leaveMulticast(InternetAddress group, [NetworkInterface? interface]) {
    try {
      _inner.leaveMulticast(group, interface);
    } on OSError catch (error) {
      if (!_isIgnorableJoinError(error.errorCode)) rethrow;
    } on SocketException catch (error) {
      if (!_isIgnorableJoinError(error.osError?.errorCode)) rethrow;
    }
  }

  @override
  Uint8List getRawOption(RawSocketOption option) => _inner.getRawOption(option);

  @override
  void setRawOption(RawSocketOption option) => _inner.setRawOption(option);
}
