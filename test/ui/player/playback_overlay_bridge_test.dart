import 'package:flutter/widgets.dart' show Rect;
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:fly_narwhal/data/models/fly_narwhal/danmaku.dart';
import 'package:fly_narwhal/data/models/player_models.dart';
import 'package:fly_narwhal/providers/danmaku_controller.dart'
    show DanmakuSettings;
import 'package:fly_narwhal/ui/features/player/services/playback_composition_session.dart';
import 'package:fly_narwhal/ui/features/player/services/playback_overlay_bridge.dart';
import 'package:fly_narwhal/ui/features/player/widgets/player_video_surface.dart';

import 'fakes/native_composition_fakes.dart';

Danmaku _d(
  String text,
  double timeMs, {
  String color = '#FFFFFF',
  int mode = 1,
}) => Danmaku(text: text, time: timeMs / 1000, color: color, mode: mode);

void main() {
  group('DanmakuWindowSource', () {
    test('sorts by start time and keeps same-timestamp order', () {
      final source = DanmakuWindowSource();
      source.replace([_d('late', 5000), _d('a', 1000), _d('b', 1000)]);
      expect(source.items.map((e) => e.text), ['a', 'b', 'late']);
      expect(source.items.map((e) => e.id), [1, 2, 0]);
    });

    test('emits windows of [position, position + 5s) and advances cursor', () {
      final source = DanmakuWindowSource();
      source.replace([
        _d('early', 500),
        _d('in-window', 2500),
        _d('edge', 6000),
        _d('far', 12000),
      ]);
      source.seekTo(0);
      final first = source.nextBatch(0)!;
      expect(first.items.map((e) => e.text), ['early', 'in-window']);
      expect(first.fromUs, 0);
      expect(first.toUs, 5 * 1000 * 1000);

      final second = source.nextBatch(5 * 1000 * 1000)!;
      expect(second.items.map((e) => e.text), ['edge']);
      expect(second.batchId, greaterThan(first.batchId));

      final third = source.nextBatch(10 * 1000 * 1000)!;
      expect(third.items.map((e) => e.text), ['far']);
      expect(source.nextBatch(15 * 1000 * 1000), isNull);
    });

    test('seekTo binary searches the first item at or after the target', () {
      final source = DanmakuWindowSource();
      source.replace([
        _d('t1', 1000),
        _d('t2', 2000),
        _d('t3', 3000),
        _d('t4', 4000),
      ]);
      source.seekTo(2_000_000);
      final batch = source.nextBatch(2_000_000)!;
      expect(batch.items.map((e) => e.text), ['t2', 't3', 't4']);
    });

    test('caps a batch at 128 items', () {
      final source = DanmakuWindowSource();
      source.replace(
        List.generate(
          200,
          (index) => _d('item$index', (1000 + index).toDouble()),
        ),
      );
      source.seekTo(0);
      final batch = source.nextBatch(0)!;
      expect(batch.items.length, DanmakuWindowSource.maxBatchItems);
    });

    test('maps color and danmaku mode kinds', () {
      final source = DanmakuWindowSource();
      source.replace([
        _d('top', 1000, color: '#FF0000', mode: 5),
        _d('bottom', 1000, color: '#00FF00', mode: 4),
        _d('scroll', 1000, color: 'zz', mode: 1),
      ]);
      // Sorted by start time (all equal) preserving source order: top, bottom, scroll
      expect(source.items[0].kind, DanmakuKind.top);
      expect(source.items[0].argb, 0xFFFF0000);
      expect(source.items[1].kind, DanmakuKind.bottom);
      expect(source.items[1].argb, 0xFF00FF00);
      expect(source.items[2].kind, DanmakuKind.scroll);
      expect(source.items[2].argb, 0xFFFFFFFF);
    });
  });

  group('resolveNativeSubtitleOwner', () {
    test('HLS overlay is owned by native text when native host active', () {
      expect(
        resolveNativeSubtitleOwner(
          useHlsSubtitleOverlay: true,
          isNativeHost: true,
          visible: true,
        ),
        SubtitleOwner.nativeText,
      );
    });
    test('non-active HLS overlay is owned by flutter', () {
      expect(
        resolveNativeSubtitleOwner(
          useHlsSubtitleOverlay: true,
          isNativeHost: false,
          visible: true,
        ),
        SubtitleOwner.flutterText,
      );
    });
    test('non-HLS tracks are owned by mpv on the native host', () {
      expect(
        resolveNativeSubtitleOwner(
          useHlsSubtitleOverlay: false,
          isNativeHost: true,
          visible: true,
        ),
        SubtitleOwner.mpv,
      );
      expect(
        resolveNativeSubtitleOwner(
          useHlsSubtitleOverlay: false,
          isNativeHost: false,
          visible: true,
        ),
        SubtitleOwner.none,
      );
    });
  });

  group('PlaybackOverlayBridge', () {
    late Player player;
    late FakeCompositionCommands commands;
    late FakeCompositionEvents events;
    late NativeCompositionController controller;
    late PlaybackCompositionSession session;
    late PlaybackOverlayBridge bridge;

    setUp(() async {
      commands = FakeCompositionCommands();
      events = FakeCompositionEvents();
      player = createFakeCompositionPlayer();
      controller = await createNativeReadyComposition(
        commands: commands,
        events: events,
        player: player,
      );
      session = PlaybackCompositionSession(controller: controller);
      bridge = PlaybackOverlayBridge(
        controller: controller,
        resetTimeline: (reason, {required int targetUs}) =>
            session.resetTimeline(reason, targetUs: targetUs),
      );
    });

    tearDown(() async {
      await session.dispose();
      await player.dispose();
    });

    test('pushSubtitle sends native lines only for nativeText owner', () {
      const settings = SubtitleSettings();
      bridge.pushSubtitle(
        owner: SubtitleOwner.nativeText,
        lines: const ['hello', 'world'],
        settings: settings,
        screenHeight: 720,
        fontFamily: 'SourceHanSansSC',
      );
      final nativePayload = commands.payloadFor('subtitle');
      expect(nativePayload['owner'], 'nativeText');
      expect(nativePayload['lines'], ['hello', 'world']);
      expect(nativePayload['revision'], 1);
      expect((nativePayload['style']! as Map)['fontFamily'], 'SourceHanSansSC');

      bridge.pushSubtitle(
        owner: SubtitleOwner.mpv,
        lines: const ['ignored'],
        settings: settings,
        screenHeight: 720,
        fontFamily: 'SourceHanSansSC',
      );
      final mpvPayload = commands.payloadFor('subtitle');
      expect(mpvPayload['owner'], 'mpv');
      expect(mpvPayload['lines'], isEmpty);
      expect(mpvPayload['revision'], 2);
    });

    test('pushNextDanmakuBatch skips when hidden', () {
      bridge.setDanmakuList([_d('x', 1000)], positionUs: 0);
      expect(
        bridge.pushNextDanmakuBatch(
          position: const Duration(seconds: 0),
          visible: false,
        ),
        isNull,
      );
      expect(commands.envelopesFor('danmaku'), isEmpty);
      final batch = bridge.pushNextDanmakuBatch(
        position: const Duration(seconds: 0),
        visible: true,
      );
      expect(batch, isNotNull);
      final sent = commands.envelopesFor('danmaku');
      expect(sent, hasLength(1));
      final payload = sent.first['payload']! as Map;
      expect(payload['batchId'], batch!.batchId);
      expect(payload['items'], hasLength(1));
    });

    test('onTimelineReset delegates to the reset callback with targetUs', () {
      bridge.setDanmakuList([_d('x', 4000)], positionUs: 0);
      final generation = bridge.onTimelineReset(targetUs: 3_500_000);
      expect(generation, 1);
      final resets = commands.envelopesFor('resetTimeline');
      expect(resets, hasLength(1));
      final payload = resets.first['payload']! as Map;
      expect(payload['reason'], 'seek');
      expect(payload['targetUs'], 3_500_000);
      expect(payload['timelineGen'], 1);
    });

    test('pushClock pushes position, rate and playing to the host', () {
      bridge.pushClock(
        position: const Duration(seconds: 3),
        rate: 1.5,
        playing: true,
        buffering: false,
      );
      final payload = commands.payloadFor('clock');
      expect(payload['positionUs'], 3000000);
      expect(payload['rate'], 1.5);
      expect(payload['playing'], isTrue);
      expect(payload['buffering'], isFalse);
    });

    test('pushOptions maps danmaku settings to overlay options', () {
      bridge.pushOptions(
        settings: const DanmakuSettings(),
        fontFamily: 'SourceHanSansSC',
        playbackRate: 1.0,
      );
      final payload = commands.payloadFor('options');
      expect(payload['font'], 'SourceHanSansSC');
      expect(payload['revision'], 1);
      expect(payload.containsKey('area'), isTrue);
    });
  });

  group('computeNativeCompositionGeometry', () {
    test('contain letterboxes a 16:9 video in 1000x800', () {
      final geometry = computeNativeCompositionGeometry(
        viewportWidth: 1000,
        viewportHeight: 800,
        ratio: 16 / 9,
      );
      expect(geometry.contentRect.left, 0);
      expect(geometry.contentRect.top, closeTo(118.75, 0.001));
      expect(geometry.contentRect.width, 1000);
      expect(geometry.contentRect.height, closeTo(562.5, 0.001));
      expect(geometry.visibleRect, geometry.contentRect);
    });

    test('cover overflows and clips to the viewport', () {
      final geometry = computeNativeCompositionGeometry(
        viewportWidth: 1000,
        viewportHeight: 800,
        ratio: 16 / 9,
        fit: NativeCompositionFit.cover,
      );
      expect(geometry.contentRect.left, closeTo(-211.11, 0.01));
      expect(geometry.contentRect.width, closeTo(1422.22, 0.01));
      expect(geometry.visibleRect.left, 0);
      expect(geometry.visibleRect.width, 1000);
      expect(geometry.visibleRect.height, 800);
    });

    test('fill matches the viewport exactly', () {
      final geometry = computeNativeCompositionGeometry(
        viewportWidth: 1000,
        viewportHeight: 800,
        ratio: 4 / 3,
        fit: NativeCompositionFit.fill,
      );
      expect(geometry.contentRect, const Rect.fromLTWH(0, 0, 1000, 800));
    });

    test('zero sizes yield zero rects', () {
      final geometry = computeNativeCompositionGeometry(
        viewportWidth: 0,
        viewportHeight: 0,
        ratio: 16 / 9,
      );
      expect(geometry.contentRect, Rect.zero);
      expect(geometry.visibleRect, Rect.zero);
    });
  });
}
