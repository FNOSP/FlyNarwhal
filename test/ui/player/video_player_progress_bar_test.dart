import 'dart:async';
import 'dart:ui' as ui;

import 'package:fly_narwhal/providers/thumbnail/player_thumbnail_controller.dart';
import 'package:fly_narwhal/ui/features/player/widgets/thumbnail_preview.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/player/widgets/video_player_progress_bar.dart';

void main() {
  late List<double> seeks;
  setUp(() => seeks = []);

  Future<void> mount(
    WidgetTester tester, {
    bool deferred = true,
    Future<SpritePreview?> Function(Duration)? resolver,
    double width = 400,
  }) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: width,
            child: VideoPlayerProgressBar(
              thumbnailResolver: resolver,
              currentPosition: 1000,
              totalDuration: 100000,
              seekOnRelease: deferred,
              onSeek: seeks.add,
            ),
          ),
        ),
      ),
    );
  }

  SpritePreview preview() {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xffabcdef), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(16, 9);
    picture.dispose();
    return SpritePreview(
      image: image,
      srcRect: const Rect.fromLTWH(0, 0, 16, 9),
      aspectRatio: 16 / 9,
    );
  }

  testWidgets(
    'hover clone survives rebuild and is released on exit in a narrow window',
    (tester) async {
      final frame = preview();
      Future<SpritePreview?> resolve(Duration _) async => frame;
      await mount(tester, resolver: resolve, width: 200);
      final mouse = await tester.createGesture(
        kind: ui.PointerDeviceKind.mouse,
      );
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.byKey(playerProgressBarKey)));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(playerThumbnailPreviewKey), findsOneWidget);
      await mount(tester, resolver: resolve, width: 200);
      expect(frame.image.debugDisposed, isFalse);
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(frame.image.debugDisposed, isTrue);
      expect(find.byKey(playerThumbnailPreviewKey), findsNothing);
    },
  );

  testWidgets('late hover result is released after progress bar unmounts', (
    tester,
  ) async {
    final pending = Completer<SpritePreview?>();
    final frame = preview();
    await mount(tester, resolver: (_) => pending.future);
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byKey(playerProgressBarKey)));
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(frame);
    await tester.pump();
    expect(frame.image.debugDisposed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('STRM long drag previews without seeking until released', (
    tester,
  ) async {
    await mount(tester);
    final center = tester.getCenter(find.byKey(playerProgressBarKey));
    final gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 200));
    for (var i = 1; i <= 38; i++) {
      await gesture.moveTo(center + Offset(4.0 * i, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(seeks, isEmpty);
    expect(find.byKey(playerProgressBarTimestampKey), findsOneWidget);
    await gesture.up();
    expect(seeks, [0.88]);
  });

  testWidgets('cancelled STRM drag never seeks and a tap seeks once', (
    tester,
  ) async {
    await mount(tester);
    final center = tester.getCenter(find.byKey(playerProgressBarKey));
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(60, 0));
    await gesture.moveBy(const Offset(20, 0));
    await gesture.cancel();
    await tester.pump();
    expect(seeks, isEmpty);
    await tester.tapAt(center);
    expect(seeks, [0.5]);
  });

  testWidgets('other sources still seek during drag', (tester) async {
    await mount(tester, deferred: false);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(playerProgressBarKey)),
    );
    await gesture.moveBy(const Offset(60, 0));
    await gesture.moveBy(const Offset(40, 0));
    expect(seeks.last, 0.75);
    final count = seeks.length;
    await gesture.up();
    expect(seeks.length, count);
  });
}
