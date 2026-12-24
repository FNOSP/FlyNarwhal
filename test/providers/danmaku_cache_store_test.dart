import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:fly_narwhal/data/models/fly_narwhal/danmaku.dart';
import 'package:fly_narwhal/data/storage/danmaku_cache_store.dart';
import 'package:fly_narwhal/providers/danmaku_controller.dart';

void main() {
  late Directory dir;
  late DanmakuCacheStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('danmaku-cache-test');
    store = DanmakuCacheStore(dir);
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  const danmaku = [
    Danmaku(text: 'hello', time: 1.5, color: '#FFFFFF'),
    Danmaku(text: 'world', time: 2.0, color: '#FF0000', mode: 4),
  ];

  test('save and load round-trips a danmaku list', () async {
    await store.save('item-1', danmaku);
    final loaded = await store.load('item-1');
    expect(loaded, isNotNull);
    expect(loaded!.length, 2);
    expect(loaded.first.text, 'hello');
    expect(loaded.first.time, 1.5);
    expect(loaded.last.mode, 4);
  });

  test('load returns null for an unknown key', () async {
    expect(await store.load('missing'), isNull);
  });

  test('delete removes a cached list', () async {
    await store.save('item-2', danmaku);
    expect(await store.load('item-2'), isNotNull);
    await store.delete('item-2');
    expect(await store.load('item-2'), isNull);
  });

  test('empty lists are not persisted', () async {
    await store.save('item-3', const []);
    expect(await store.load('item-3'), isNull);
    expect(dir.listSync(), isEmpty);
  });

  group('selectDanmakuList', () {
    const whole = [Danmaku(text: 'movie', time: 1, color: '#FFFFFF')];
    const ep1 = [Danmaku(text: 'ep1', time: 1, color: '#FFFFFF')];
    const ep2 = [Danmaku(text: 'ep2', time: 1, color: '#FFFFFF')];

    test('picks the named whole-work key for a movie', () {
      final result = selectDanmakuList(
        {danmakuWholeWorkKey: whole},
        0,
        allowLegacyKeyFallback: false,
      );
      expect(result.single.text, 'movie');
    });

    test('picks the episode ordinal key for an episode', () {
      final result = selectDanmakuList(
        {'1': ep1, '2': ep2},
        2,
        allowLegacyKeyFallback: false,
      );
      expect(result.single.text, 'ep2');
    });

    test('falls back to a single legacy entry when allowed', () {
      final result = selectDanmakuList(
        {'0': ep1},
        0,
        allowLegacyKeyFallback: true,
      );
      expect(result.single.text, 'ep1');
    });
  });
}
