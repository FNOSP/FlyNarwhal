import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/segmented_slider.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

void main() {
  testWidgets('resets the moving glass only when fully outside the viewport', (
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
            Column(
              children: [
                StatefulBuilder(
                  builder: (context, update) => SegmentedSlider<String>(
                    values: const ['Light', 'Dark', 'System'],
                    selected: changes.lastOrNull ?? 'Dark',
                    labelBuilder: (value) => value,
                    onChanged: (value) => update(() => changes.add(value)),
                  ),
                ),
                const SizedBox(height: 1500),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final control = find.byType(GlassSegmentedControl);
    final original = tester.state(control);
    Future<void> select(String label) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.text(label).first),
      );
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();
      await gesture.up();
      await tester.pump();
    }

    await select('Light');
    scroll.jumpTo(8);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump();
    expect(tester.state(control), same(original));
    scroll.jumpTo(400);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump();
    scroll.jumpTo(0);
    await tester.pump();
    expect(original.mounted, isFalse);
    expect(tester.widget<GlassSegmentedControl>(control).selectedIndex, 0);
    expect(changes, ['Light']);
    await select('System');
    await tester.pumpAndSettle();
    expect(changes, ['Light', 'System']);
  });
}
