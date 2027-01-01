import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('desktop libmpv archives use one immutable release', () {
    final lock = jsonDecode(
      File('scripts/libmpv/libmpv.lock.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final macos = lock['macos'] as Map<String, dynamic>;
    final windows = lock['windows'] as Map<String, dynamic>;

    expect(macos['repo'], windows['repo']);
    expect(macos['tag'], windows['tag']);
    expect(macos['tag'], isNot('latest'));
    expect(macos['archiveSha256'], matches(RegExp(r'^[a-f0-9]{64}$')));
    final targets = windows['targets'] as Map<String, dynamic>;
    expect(targets.keys, unorderedEquals(['x64', 'arm64']));
    for (final target in targets.values.cast<Map<String, dynamic>>()) {
      expect(target['archiveSha256'], matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(target['dllSha256'], matches(RegExp(r'^[a-f0-9]{64}$')));
    }
  });
}
