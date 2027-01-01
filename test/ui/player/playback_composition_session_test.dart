import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:fly_narwhal/ui/features/player/services/playback_composition_session.dart';

import 'fakes/native_composition_fakes.dart';

void main() {
  group('PlaybackCompositionSession', () {
    late Player player;
    late FakeCompositionCommands commands;
    late FakeCompositionEvents events;
    late NativeCompositionController controller;
    late PlaybackCompositionSession session;

    Future<void> setUpNativeReady() async {
      commands = FakeCompositionCommands();
      events = FakeCompositionEvents();
      player = createFakeCompositionPlayer();
      controller = await createNativeReadyComposition(
        commands: commands,
        events: events,
        player: player,
      );
      session = PlaybackCompositionSession(
        controller: controller,
        firstFrameTimeout: const Duration(seconds: 30),
      );
    }

    Future<void> emitFirstFrame(int generation) async {
      events.controller.add(
        compositionEvent(
          hostId: controller.hostId,
          op: 'firstFrame',
          eventSeq: 2,
          mediaGen: generation,
          payload: const <String, Object?>{
            'evidence': 'submitted',
            'renderer': 'gpu-next',
            'colorRevision': 1,
            'widthPx': 1920,
            'heightPx': 1080,
          },
        ),
      );
      await Future<void>.delayed(Duration.zero);
    }

    tearDown(() async {
      await session.dispose();
      await player.dispose();
    });

    test(
      'beginMedia starts a new generation and clears stale waiters',
      () async {
        await setUpNativeReady();

        final genA = session.beginMedia(
          const PlaybackCompositionMediaRequest(
            requestToken: 1,
            openPaused: true,
          ),
        );
        expect(genA, 1);
        final pendingA = session.waitForFirstFrame(genA);

        final genB = session.beginMedia(
          const PlaybackCompositionMediaRequest(
            requestToken: 2,
            openPaused: true,
          ),
        );
        expect(genB, 2);

        final resultA = await pendingA;
        expect(
          resultA.firstFrame.outcome,
          NativeCompositionFirstFrameOutcome.superseded,
        );
        expect(resultA.isCurrentGeneration, isFalse);
        expect(session.shouldResumeAfterFirstFrame(resultA), isFalse);

        await emitFirstFrame(genB);
        final resultB = await session.waitForFirstFrame(genB);
        expect(
          resultB.firstFrame.outcome,
          NativeCompositionFirstFrameOutcome.submitted,
        );
        expect(resultB.isCurrentGeneration, isTrue);
        expect(session.shouldResumeAfterFirstFrame(resultB), isTrue);
      },
    );

    test(
      'only the current generation submitted frame resumes playback',
      () async {
        await setUpNativeReady();

        final genA = session.beginMedia(
          const PlaybackCompositionMediaRequest(
            requestToken: 1,
            openPaused: true,
          ),
        );
        final genB = session.beginMedia(
          const PlaybackCompositionMediaRequest(
            requestToken: 2,
            openPaused: true,
          ),
        );
        final genC = session.beginMedia(
          const PlaybackCompositionMediaRequest(
            requestToken: 3,
            openPaused: true,
          ),
        );

        // Stale frames from A and B must not resume C's request: they are
        // superseded before they ever submit.
        final resultA = await session.waitForFirstFrame(genA);
        expect(
          resultA.firstFrame.outcome,
          NativeCompositionFirstFrameOutcome.superseded,
        );
        final resultB = await session.waitForFirstFrame(genB);
        expect(
          resultB.firstFrame.outcome,
          NativeCompositionFirstFrameOutcome.superseded,
        );
        expect(session.isCurrentGeneration(genA), isFalse);
        expect(session.isCurrentGeneration(genB), isFalse);
        expect(session.isCurrentGeneration(genC), isTrue);

        await emitFirstFrame(genC);
        final resultC = await session.waitForFirstFrame(genC);
        expect(
          resultC.firstFrame.outcome,
          NativeCompositionFirstFrameOutcome.submitted,
        );
        expect(resultC.isCurrentGeneration, isTrue);
        expect(session.shouldResumeAfterFirstFrame(resultC), isTrue);
      },
    );

    test('does not resume when the media was not opened paused', () async {
      await setUpNativeReady();
      final gen = session.beginMedia(
        const PlaybackCompositionMediaRequest(
          requestToken: 1,
          openPaused: false,
        ),
      );
      await emitFirstFrame(gen);
      final result = await session.waitForFirstFrame(gen);
      expect(result.wasOpenedPaused, isFalse);
      expect(session.shouldResumeAfterFirstFrame(result), isFalse);
    });

    test('firstFrame timeout reports cancelled without hanging', () async {
      commands = FakeCompositionCommands();
      events = FakeCompositionEvents();
      player = createFakeCompositionPlayer();
      controller = await createNativeReadyComposition(
        commands: commands,
        events: events,
        player: player,
      );
      session = PlaybackCompositionSession(
        controller: controller,
        firstFrameTimeout: const Duration(milliseconds: 20),
      );
      final gen = session.beginMedia(
        const PlaybackCompositionMediaRequest(
          requestToken: 1,
          openPaused: true,
        ),
      );
      final result = await session.waitForFirstFrame(gen);
      expect(
        result.firstFrame.outcome,
        NativeCompositionFirstFrameOutcome.cancelled,
      );
      expect(result.firstFrame.reason, 'firstFrameTimeout');
      expect(result.canRevealSurface, isTrue);
      expect(session.shouldResumeAfterFirstFrame(result), isTrue);
      await emitFirstFrame(gen);
      expect(
        (await session.waitForFirstFrame(gen)).firstFrame.outcome,
        NativeCompositionFirstFrameOutcome.submitted,
      );
      session.beginMedia(
        const PlaybackCompositionMediaRequest(requestToken: 2),
      );
      expect(session.shouldResumeAfterFirstFrame(result), isFalse);
    });

    test(
      'resetTimeline sends resetTimeline and bumps the local generation',
      () {
        return setUpNativeReady().then((_) {
          session.beginMedia(
            const PlaybackCompositionMediaRequest(requestToken: 1),
          );
          expect(session.resetTimeline('seek', targetUs: 5000), 1);
          expect(session.resetTimeline('track', targetUs: 6000), 2);
          final resets = commands.envelopesFor('resetTimeline');
          expect(resets, hasLength(2));
          expect(
            commands.calls.where((c) => c.$1 == 'resetTimeline').length,
            2,
          );
          final first = resets.first['payload']! as Map;
          expect(first['reason'], 'seek');
          expect(first['targetUs'], 5000);
          expect(first['timelineGen'], 1);
        });
      },
    );

    test('dispose releases the controller idempotently', () async {
      await setUpNativeReady();
      await session.dispose();
      await session.dispose();
      // The plugin controller detached its binding exactly once.
      expect(commands.envelopesFor('detach'), hasLength(1));
    });

    test(
      'status events stream through the session and log unavailable',
      () async {
        await setUpNativeReady();
        final seen = <String>[];
        final sub = session.events.listen((event) {
          final status = event.status;
          if (status != null) seen.add(status.state.name);
        });
        events.controller.add(
          compositionEvent(
            hostId: controller.hostId,
            op: 'status',
            eventSeq: 2,
            payload: const <String, Object?>{'state': 'nativeReady'},
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(seen, isNotEmpty);
        await sub.cancel();
      },
    );

    test('texture fallback reports textureReady and never resumes', () async {
      final fallbackCommands = FakeCompositionCommands();
      fallbackCommands.responder = (method, arguments) {
        if (method == 'prepare') {
          return Future<Object?>.error(Exception('no host'));
        }
        return null;
      };
      final fallbackEvents = FakeCompositionEvents();
      player = createFakeCompositionPlayer();
      controller = NativeCompositionController.create(
        player,
        options: const CompositionOptions(
          platformSupportOverride: true,
          bindingTimeout: Duration(milliseconds: 50),
        ),
        commands: fallbackCommands,
        events: fallbackEvents,
      );
      session = PlaybackCompositionSession(controller: controller);
      final ready = await session.waitForReady();
      expect(ready.outcome, NativeCompositionReadyOutcome.textureReady);
      expect(session.isTextureFallback, isTrue);
      final gen = session.beginMedia(
        const PlaybackCompositionMediaRequest(
          requestToken: 1,
          openPaused: true,
        ),
      );
      final result = await session.waitForFirstFrame(gen);
      expect(
        result.firstFrame.outcome,
        isNot(NativeCompositionFirstFrameOutcome.submitted),
      );
      expect(session.shouldResumeAfterFirstFrame(result), isFalse);
    });
  });
}
