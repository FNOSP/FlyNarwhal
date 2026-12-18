import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/settings_glass_controls.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

void main() {
  testWidgets(
    'restore action stays beside its heading and respects disabled state',
    (tester) async {
      var resets = 0;
      const key = ValueKey('smart-skip-restore-defaults');
      for (final enabled in [false, true]) {
        await tester.pumpWidget(
          FluentApp(
            home: SettingsRestoreSection(
              buttonKey: key,
              label: 'Restore defaults',
              onPressed: enabled ? () => resets++ : null,
              child: Builder(
                builder: (context) => Text(
                  'Detection mode',
                  style: FluentTheme.of(context).typography.bodyStrong,
                ),
              ),
            ),
          ),
        );
        final button = find.byKey(key);
        expect(tester.widget<GlassButton>(button).enabled, enabled);
        expect(
          tester.getCenter(button).dy,
          closeTo(tester.getCenter(find.text('Detection mode')).dy, 1),
        );
        await tester.tap(button, warnIfMissed: enabled);
        await tester.pumpAndSettle();
        expect(resets, enabled ? 1 : 0);
      }
    },
  );

  testWidgets('glass switch lifts, drags and releases without resizing', (
    tester,
  ) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      FluentApp(
        theme: FluentThemeData(brightness: Brightness.dark),
        home: Center(
          child: SettingsGlassSwitch(value: false, onChanged: changes.add),
        ),
      ),
    );
    final toggle = find.byType(GlassSwitch);
    final bounds = tester.getRect(toggle);
    final gesture = await tester.startGesture(bounds.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    expect(tester.getRect(toggle), bounds);
    expect(changes, isEmpty);
    await gesture.moveBy(const Offset(6, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(14, 0));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(changes, [true]);
    expect(tester.getRect(toggle), bounds);
  });

  testWidgets(
    'glass switch supports keyboard, label clicks and disabled state',
    (tester) async {
      var value = false;
      Future<void> mount({required bool enabled}) => tester.pumpWidget(
        FluentApp(
          home: Center(
            child: SettingsGlassSwitch(
              value: value,
              onChanged: enabled ? (next) => value = next : null,
              content: const Text('Enabled'),
            ),
          ),
        ),
      );

      await mount(enabled: true);
      expect(find.byType(GlassSwitch), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(value, isTrue);
      await mount(enabled: true);
      await tester.tap(find.text('Enabled'));
      expect(value, isFalse);

      await mount(enabled: false);
      await tester.tap(find.text('Enabled'));
      await tester.tap(find.byType(GlassSwitch));
      expect(value, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
