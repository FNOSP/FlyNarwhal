import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('desktop libmpv archives use one pinned source build', () {
    final lock = jsonDecode(
      File('scripts/libmpv/libmpv.lock.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final macos = lock['macos'] as Map<String, dynamic>;
    final windows = lock['windows'] as Map<String, dynamic>;
    final linux = lock['linux'] as Map<String, dynamic>;
    final release = lock['release'] as Map<String, dynamic>;

    final tag = release['tag'] as String;
    final mpvVersion = lock['mpvVersion'] as String;
    final mpvCommit = lock['mpvCommit'] as String;
    final base = RegExp(
      r'^v([0-9]+\.[0-9]+\.[0-9]+)-([0-9]+)-g([a-f0-9]{10})$',
    );
    final match = base.firstMatch(mpvVersion)!;
    expect(match.group(3), mpvCommit.substring(0, 10));
    expect(mpvCommit, matches(RegExp(r'^[a-f0-9]{40}$')));
    expect(release['mpvBaseVersion'], match.group(1));
    expect(tag, 'libmpv-$mpvVersion');
    expect(tag, isNot('latest'));

    expect(macos['mpvVersion'], mpvVersion);
    expect(windows['mpvVersion'], mpvVersion);
    expect(linux['mpvVersion'], mpvVersion);
    expect(macos['archiveSha256'], matches(RegExp(r'^[a-f0-9]{64}$')));
    expect(macos['subdir'], '$mpvVersion-gpu-next');
    expect(
      macos['asset'],
      'libmpv-gpu-next-macos-universal-$mpvVersion-gpu-next.tar.gz',
    );
    expect(macos['minClientApiVersion'], '2.8');
    expect(macos['minOS'], '14.0');

    final winTargets = windows['targets'] as Map<String, dynamic>;
    expect(winTargets.keys, unorderedEquals(['x64', 'arm64']));
    for (final entry in winTargets.entries) {
      final target = entry.value as Map<String, dynamic>;
      expect(target['subdir'], '$mpvVersion-${entry.key}');
      expect(
        target['asset'],
        'libmpv-gpu-next-windows-${entry.key}-$mpvVersion.7z',
      );
      expect(target['archiveSha256'], matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(target['dllSha256'], matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(target['clientApiVersion'], '2.8');
    }

    final linuxTargets = linux['targets'] as Map<String, dynamic>;
    expect(linuxTargets.keys, unorderedEquals(['x64', 'arm64']));
    for (final entry in linuxTargets.entries) {
      final target = entry.value as Map<String, dynamic>;
      expect(
        target['asset'],
        'libmpv-gpu-next-linux-${entry.key}-$mpvVersion.tar.gz',
      );
      expect(target['archiveSha256'], matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(target['clientApiVersion'], '2.8');
      expect(target['mpvVersion'], mpvVersion);
    }
    expect(lock['patches'], isNotEmpty);
    expect(lock['libplaceboVersion'], '7.387.0');
  });
}
