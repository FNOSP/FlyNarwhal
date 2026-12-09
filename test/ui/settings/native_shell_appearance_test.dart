import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/app.dart';

void main() {
  test('coalesces identical modes and serializes rapid changes', () async {
    final started = <String>[];
    final first = Completer<void>();
    final sync = ShellAppearanceSynchronizer((mode) async {
      started.add(mode);
      if (mode == 'dark') await first.future;
    });
    final dark = sync.sync('dark');
    final duplicate = sync.sync('dark');
    final light = sync.sync('light');
    final system = sync.sync('system');
    await Future<void>.delayed(Duration.zero);
    expect(started, ['dark']);
    first.complete();
    await Future.wait([dark, duplicate, light, system]);
    expect(started, ['dark', 'light', 'system']);
    await sync.sync('system');
    expect(started, ['dark', 'light', 'system']);
  });

  test('failed update can be retried', () async {
    var count = 0;
    final sync = ShellAppearanceSynchronizer((_) async {
      if (++count == 1) throw StateError('not ready');
    });
    await sync.sync('dark');
    await sync.sync('dark');
    expect(count, 2);
  });
}
