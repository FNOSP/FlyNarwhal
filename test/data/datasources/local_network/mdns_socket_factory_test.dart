import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/datasources/local_network/mdns_socket_factory.dart';

void main() {
  group('isMdnsPermissionError', () {
    test('recognizes only genuine access-denied errors', () {
      expect(isMdnsPermissionError(const OSError('denied', 10013)), isTrue);
      expect(isMdnsPermissionError(const OSError('denied', 13)), isTrue);
      expect(isMdnsPermissionError(const OSError('denied', 1)), isTrue);
      expect(
        isMdnsPermissionError(const OSError('no protocol option', 10042)),
        isFalse,
      );
      expect(
        isMdnsPermissionError(const OSError('unreachable', 1232)),
        isFalse,
      );
      expect(isMdnsPermissionError(null), isFalse);
    });
  });

  group('WindowsTolerantDatagramSocket', () {
    for (final code in ignoredWindowsMulticastJoinErrorCodes) {
      test('ignores OSError $code from joinMulticast and leaveMulticast', () {
        final inner = _FakeRawDatagramSocket(
          joinError: OSError('unsupported interface', code),
        );
        final socket = WindowsTolerantDatagramSocket(inner);
        final group = InternetAddress('224.0.0.251');

        expect(() => socket.joinMulticast(group), returnsNormally);
        expect(() => socket.leaveMulticast(group), returnsNormally);
        expect(inner.joinCalls, 2);
      });

      test('ignores SocketException wrapping OSError $code', () {
        final inner = _FakeRawDatagramSocket(
          joinError: SocketException(
            'unsupported interface',
            osError: OSError('unsupported interface', code),
          ),
        );
        final socket = WindowsTolerantDatagramSocket(inner);
        final group = InternetAddress('224.0.0.251');

        expect(() => socket.joinMulticast(group), returnsNormally);
        expect(() => socket.leaveMulticast(group), returnsNormally);
      });
    }

    test('rethrows unexpected multicast join errors', () {
      final inner = _FakeRawDatagramSocket(
        joinError: const OSError('access denied', 10013),
      );
      final socket = WindowsTolerantDatagramSocket(inner);
      final group = InternetAddress('224.0.0.251');

      expect(() => socket.joinMulticast(group), throwsA(isA<OSError>()));
    });

    test('delegates datagram operations to the underlying socket', () {
      final inner = _FakeRawDatagramSocket();
      final socket = WindowsTolerantDatagramSocket(inner);
      final target = InternetAddress('224.0.0.251');

      expect(socket.send([1, 2, 3], target, 5353), 3);
      expect(socket.receive()?.data, [4, 5]);
      socket.close();
      expect(inner.closed, isTrue);
    });
  });
}

class _FakeRawDatagramSocket extends Stream<RawSocketEvent>
    implements RawDatagramSocket {
  _FakeRawDatagramSocket({this.joinError});

  final Object? joinError;
  int joinCalls = 0;
  bool closed = false;

  @override
  StreamSubscription<RawSocketEvent> listen(
    void Function(RawSocketEvent event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => const Stream<RawSocketEvent>.empty().listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  bool readEventsEnabled = true;

  @override
  bool writeEventsEnabled = true;

  @override
  bool multicastLoopback = true;

  @override
  int multicastHops = 1;

  @override
  // ignore: deprecated_member_use
  NetworkInterface? multicastInterface;

  @override
  bool broadcastEnabled = false;

  @override
  int get port => 5353;

  @override
  InternetAddress get address => InternetAddress.anyIPv4;

  @override
  void close() => closed = true;

  @override
  int send(List<int> buffer, InternetAddress address, int port) =>
      buffer.length;

  @override
  Datagram? receive() =>
      Datagram(Uint8List.fromList([4, 5]), InternetAddress.anyIPv4, 5353);

  @override
  void joinMulticast(InternetAddress group, [NetworkInterface? interface]) {
    joinCalls++;
    if (joinError != null) throw joinError!;
  }

  @override
  void leaveMulticast(InternetAddress group, [NetworkInterface? interface]) {
    joinCalls++;
    if (joinError != null) throw joinError!;
  }

  @override
  Uint8List getRawOption(RawSocketOption option) => Uint8List(0);

  @override
  void setRawOption(RawSocketOption option) {}
}
