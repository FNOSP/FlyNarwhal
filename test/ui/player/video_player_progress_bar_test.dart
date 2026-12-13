import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/player/widgets/video_player_progress_bar.dart';

void main() {
  late List<double> seeks;
  setUp(() => seeks = []);

  Future<void> mount(WidgetTester tester, {bool deferred = true}) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 400,
            child: VideoPlayerProgressBar(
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
