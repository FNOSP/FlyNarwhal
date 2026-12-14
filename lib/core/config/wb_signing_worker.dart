import 'dart:async';
import 'dart:collection';
import 'dart:isolate';

import 'wb_signer_bridge_ffi.dart';
import 'wb_signer_selector.dart';

/// Serializes native signing on a single long-lived isolate.
final class WbSigningWorker {
  /// Creates a lazy worker. The factory must be isolate-safe.
  WbSigningWorker(this._load);

  /// Shared by all FNK2 data sources in the application isolate.
  static final shared = WbSigningWorker(tryLoadWbSigner);

  final WbSigner? Function() _load;
  final _pending = Queue<Completer<String?>>();
  Future<SendPort>? _port;
  bool _closed = false;

  /// Returns null only when no native signer is bundled.
  Future<String?> sign(String message) async {
    if (_closed) throw StateError('Signing worker stopped');
    final port = await (_port ??= _start());
    if (_closed) throw StateError('Signing worker stopped');
    final result = Completer<String?>();
    _pending.add(result);
    port.send(message);
    return result.future;
  }

  Future<SendPort> _start() async {
    final ready = Completer<SendPort>();
    final replies = ReceivePort();
    replies.listen((event) {
      switch (event) {
        case SendPort port:
          ready.complete(port);
        case null:
          replies.close();
          _closed = true;
          final error = StateError('Signing worker exited');
          if (!ready.isCompleted) ready.completeError(error);
          while (_pending.isNotEmpty) {
            _pending.removeFirst().completeError(error);
          }
        case (String? signature,):
          _pending.removeFirst().complete(signature);
        case (String error, String stack):
          _pending.removeFirst().completeError(
            StateError(error),
            StackTrace.fromString(stack),
          );
      }
    });
    try {
      await Isolate.spawn(
        _serve,
        (replies.sendPort, _load),
        onExit: replies.sendPort,
        debugName: 'wb-signing',
      );
    } catch (_) {
      replies.close();
      rethrow;
    }
    return ready.future;
  }

  static void _serve((SendPort, WbSigner? Function()) args) {
    final (reply, load) = args;
    final requests = ReceivePort();
    reply.send(requests.sendPort);
    WbSigner? signer;
    // Both ports are FIFO and signing is synchronous, so replies stay ordered.
    requests.listen((message) {
      if (message == null) {
        requests.close();
        return;
      }
      try {
        signer ??= load();
        reply.send((signer?.sign(message as String),));
      } catch (error, stack) {
        reply.send((error.toString(), stack.toString()));
      }
    });
  }

  /// Drains submitted messages before shutting down the worker.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    (await _port)?.send(null);
  }
}
