import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/config/wb_signer_bridge_ffi.dart';
import 'package:fly_narwhal/core/config/wb_signing_worker.dart';

class _CountingSigner implements WbSigner {
  int count = 0;

  @override
  String sign(String message) {
    if (message == 'fail') throw StateError('signing failed');
    if (message == 'exit') Isolate.exit();
    return '${Isolate.current.debugName}:${++count}:$message';
  }
}

void main() {
  test(
    'concurrent first requests share a signer and preserve replies',
    () async {
      final worker = WbSigningWorker(_CountingSigner.new);
      addTearDown(worker.close);
      final results = await Future.wait([
        for (var i = 0; i < 20; i++) worker.sign('$i'),
      ]);
      expect(results, [for (var i = 0; i < 20; i++) 'wb-signing:${i + 1}:$i']);
    },
  );

  test('a signing failure does not drop or misroute the next reply', () async {
    final worker = WbSigningWorker(_CountingSigner.new);
    addTearDown(worker.close);
    final failed = expectLater(worker.sign('fail'), throwsStateError);
    expect(await worker.sign('next'), 'wb-signing:1:next');
    await failed;
  });

  test('retries a missing signer and caches only success', () async {
    var attempts = 0;
    final worker = WbSigningWorker(
      () => ++attempts == 1 ? null : _CountingSigner(),
    );
    addTearDown(worker.close);
    expect(await worker.sign('first'), isNull);
    expect(await worker.sign('second'), 'wb-signing:1:second');
    expect(await worker.sign('third'), 'wb-signing:2:third');
  });

  test('a missing development library produces no signature', () async {
    final worker = WbSigningWorker(() => null);
    addTearDown(worker.close);
    expect(await worker.sign('dev'), isNull);
  });

  test('worker exit fails all outstanding and subsequent requests', () async {
    final worker = WbSigningWorker(_CountingSigner.new);
    await Future.wait([
      expectLater(worker.sign('exit'), throwsStateError),
      expectLater(worker.sign('pending'), throwsStateError),
    ]);
    await expectLater(worker.sign('later'), throwsStateError);
  });
}
