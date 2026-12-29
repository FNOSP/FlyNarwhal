import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:fly_narwhal/ui/features/player/widgets/player_video_surface.dart';

import 'fakes/native_composition_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('resolveNativeCompositionFit', () {
    test('PiP crops to fill and everything else is contain', () {
      expect(
        resolveNativeCompositionFit(isPipMode: true),
        NativeCompositionFit.cover,
      );
      expect(
        resolveNativeCompositionFit(isPipMode: false),
        NativeCompositionFit.contain,
      );
    });
  });

  group('PlayerVideoPlaceholder', () {
    testWidgets('renders an opaque cover only when visible', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              SizedBox(width: 100, height: 100),
              PlayerVideoPlaceholder(visible: true),
            ],
          ),
        ),
      );
      expect(find.byType(ColoredBox), findsOneWidget);

      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              SizedBox(width: 100, height: 100),
              PlayerVideoPlaceholder(visible: false),
            ],
          ),
        ),
      );
      expect(find.byType(ColoredBox), findsNothing);
    });
  });

  group('PlayerVideoSurface', () {
    /// In flutter_tester the engine has no `flutter/platform_views` handler,
    /// so the AppKitView creation call replies with an empty map; the widget
    /// then keeps its layout and the controller still receives viewport
    /// commands.
    void mockEnginePlatformViews() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('flutter/platform_views'),
            (call) async => <String, Object?>{},
          );
    }

    Future<NativeCompositionController> readyController(
      FakeCompositionCommands commands,
      FakeCompositionEvents events,
    ) async {
      mockEnginePlatformViews();
      final player = createFakeCompositionPlayer();
      final controller = NativeCompositionController.create(
        player,
        options: kTestCompositionOptions,
        commands: commands,
        events: events,
      );
      await Future<void>.delayed(Duration.zero);
      events.controller.add(
        compositionEvent(
          hostId: controller.hostId,
          op: 'contextReady',
          eventSeq: 1,
        ),
      );
      await controller.ready;
      addTearDown(() async {
        await controller.dispose();
        await player.dispose();
      });
      return controller;
    }

    testWidgets('pushes a contain viewport to the host', (tester) async {
      await tester.runAsync(() async {
        final commands = FakeCompositionCommands();
        final events = FakeCompositionEvents();
        final controller = await readyController(commands, events);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              width: 800,
              height: 600,
              child: PlayerVideoSurface(controller: controller),
            ),
          ),
        );
        await tester.pump();
        final viewport = commands.payloadFor('viewport');
        expect(viewport['fit'], 'contain');
        expect(viewport['revision'], 1);
      });
    });

    testWidgets('fill ratio pushes contain with aspect override', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final commands = FakeCompositionCommands();
        final events = FakeCompositionEvents();
        final controller = await readyController(commands, events);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              width: 800,
              height: 600,
              child: PlayerVideoSurface(
                controller: controller,
                fillRatio: 16 / 9,
              ),
            ),
          ),
        );
        await tester.pump();
        final viewport = commands.payloadFor('viewport');
        expect(viewport['fit'], 'contain');
        expect(viewport['aspectOverride'], closeTo(16 / 9, 0.0001));
      });
    });

    testWidgets('PiP uses cover fit without an aspect override', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final commands = FakeCompositionCommands();
        final events = FakeCompositionEvents();
        final controller = await readyController(commands, events);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              width: 800,
              height: 600,
              child: PlayerVideoSurface(
                controller: controller,
                fillRatio: 16 / 9,
                isPipMode: true,
              ),
            ),
          ),
        );
        await tester.pump();
        final viewport = commands.payloadFor('viewport');
        expect(viewport['fit'], 'cover');
        expect(viewport['aspectOverride'], isNull);
      });
    });

    testWidgets('onSurfaceReady is called once across parent rebuilds', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final commands = FakeCompositionCommands();
        final events = FakeCompositionEvents();
        final controller = await readyController(commands, events);

        var readyCalls = 0;
        Widget buildTree(Color color) {
          return Directionality(
            textDirection: TextDirection.ltr,
            child: ColoredBox(
              color: color,
              child: SizedBox(
                width: 800,
                height: 600,
                child: PlayerVideoSurface(
                  controller: controller,
                  onSurfaceReady: () => readyCalls++,
                ),
              ),
            ),
          );
        }

        await tester.pumpWidget(buildTree(const Color(0xFF000000)));
        await tester.pump();
        await Future<void>.delayed(Duration.zero);
        expect(readyCalls, 1);

        for (var i = 0; i < 5; i++) {
          await tester.pumpWidget(buildTree(const Color(0xFF000001)));
          await tester.pump();
        }
        await Future<void>.delayed(Duration.zero);
        expect(readyCalls, 1);
      });
    });
  });
}
