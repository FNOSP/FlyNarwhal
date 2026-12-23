import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/segmented_slider.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

void main() {
  testWidgets('trackpad two-finger scroll does not leave the glass lifted', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final changes = <String>[];
    await tester.pumpWidget(
      FluentApp(
        home: ListView(
          controller: scroll,
          children: [
            const SizedBox(height: 40),
            Center(
              child: StatefulBuilder(
                builder: (context, update) => SegmentedSlider<String>(
                  values: const ['Light', 'Dark', 'System'],
                  selected: changes.lastOrNull ?? 'System',
                  labelBuilder: (value) => value,
                  onChanged: (value) => update(() => changes.add(value)),
                ),
              ),
            ),
            const SizedBox(height: 1500),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    double liftedThickness() => tester
        .widgetList<AnimatedGlassIndicator>(find.byType(AnimatedGlassIndicator))
        .fold(0.0, (max, w) => w.thickness > max ? w.thickness : max);

    final center = tester.getCenter(find.byType(GlassSegmentedControl));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: center - const Offset(100, 100));
    await mouse.moveTo(center);
    await tester.pump();

    tester.binding.handlePointerEvent(
      PointerPanZoomStartEvent(pointer: 0, position: center),
    );
    await tester.pump();
    for (var i = 1; i <= 5; i++) {
      tester.binding.handlePointerEvent(
        PointerPanZoomUpdateEvent(
          pointer: 0,
          position: center,
          pan: Offset(0, -10.0 * i),
          panDelta: const Offset(0, -10),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(scroll.offset, greaterThan(0));

    tester.binding.handlePointerEvent(
      PointerPanZoomEndEvent(pointer: 0, position: center),
    );
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(liftedThickness(), lessThan(0.01));
    expect(changes, isEmpty);

    await tester.tap(find.text('Light').first);
    await tester.pumpAndSettle();
    expect(changes.toSet(), {'Light'});
  });
}
