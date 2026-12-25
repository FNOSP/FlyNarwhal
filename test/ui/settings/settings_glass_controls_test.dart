import 'dart:ui' show PointerDeviceKind;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/config/appearance_theme.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/card_expander_item.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/settings_glass_controls.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

List<ShapeDecoration> _g2Decorations(WidgetTester tester, Finder textBox) =>
    tester
        .widgetList<DecoratedBox>(
          find.ancestor(
            of: textBox,
            matching: find.byType(DecoratedBox),
          ),
        )
        .map((box) => box.decoration)
        .whereType<ShapeDecoration>()
        .where((decoration) => decoration.shape is RoundedSuperellipseBorder)
        .toList();

ShapeDecoration _baseDecoration(WidgetTester tester, Finder textBox) =>
    _g2Decorations(tester, textBox).firstWhere(
      (decoration) => decoration.color != null,
    );

ShapeDecoration _insetDecoration(WidgetTester tester, Finder textBox) =>
    _g2Decorations(tester, textBox).firstWhere(
      (decoration) => decoration.gradient != null,
    );

void main() {
  testWidgets('painting cards use a lighter inset than plain dark cards', (
    tester,
  ) async {
    const editor = SettingsGlassTextBox(inputKey: ValueKey('editor'));
    await tester.pumpWidget(
      FluentApp(
        theme: FluentThemeData(brightness: Brightness.dark),
        home: const Column(
          children: [
            editor,
            SettingsCardTheme(
              appearance: AppearanceTheme.starryNight,
              child: editor,
            ),
          ],
        ),
      ),
    );
    final fields = find.byType(TextBox);
    final plain = _baseDecoration(tester, fields.first).color!;
    final painting = _baseDecoration(tester, fields.last).color!;
    expect(painting.a, lessThan(plain.a));
    expect(painting.computeLuminance(), lessThan(.1));
  });

  testWidgets('glass editor retains masked input and focus across themes', (
    tester,
  ) async {
    const key = ValueKey('masked-input');
    final field = find.byKey(key);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        FluentApp(
          theme: FluentThemeData(
            brightness: brightness,
            accentColor: Colors.purple,
          ),
          home: const Center(
            child: SettingsGlassTextBox(inputKey: key, obscureText: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await mouse.moveTo(const Offset(-10, -10));
      await tester.pump();
      final box = tester.widget<TextBox>(field);
      final theme = FluentTheme.of(tester.element(field));
      expect(theme.brightness, brightness);
      expect(
        box.placeholderStyle?.color,
        theme.resources.textFillColorTertiary,
      );
      final idle = _baseDecoration(tester, field).color!;
      final inset = _insetDecoration(tester, field).gradient! as LinearGradient;
      expect(idle.computeLuminance(), lessThan(.1));
      expect(idle.a, lessThan(.2));
      expect(
        inset.colors.first.computeLuminance(),
        lessThan(inset.colors.last.computeLuminance()),
      );
      await mouse.moveTo(tester.getCenter(field));
      await tester.pump();
      final hovered = _baseDecoration(tester, field).color!;
      expect(hovered.a, lessThan(idle.a));
      expect(find.byType(GlassContainer), findsOneWidget);
      await tester.tap(field);
      await tester.pump();
      await tester.enterText(field, 'sample');
      await tester.pump();
      final editor = tester.widget<EditableText>(find.byType(EditableText));
      expect(editor.focusNode.hasFocus, isTrue, reason: brightness.name);
      expect(editor.obscureText, isTrue);
      expect(editor.controller.text, 'sample');
      expect(
        _insetDecoration(tester, field).shape,
        isA<RoundedSuperellipseBorder>().having(
          (shape) => shape.side.color,
          'side color',
          theme.accentColor.defaultBrushFor(brightness),
        ),
      );
    }
  });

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

  testWidgets('sliders restore refraction inside painting glass cards', (
    tester,
  ) async {
    await tester.pumpWidget(
      const FluentApp(
        home: SettingsCardTheme(
          appearance: AppearanceTheme.rhone,
          child: SettingsCard(
            child: SettingsGlassSlider(value: 50, onChanged: _noop),
          ),
        ),
      ),
    );
    final ancestors = tester
        .widgetList<InheritedLiquidGlass>(
          find.ancestor(
            of: find.byType(GlassSlider),
            matching: find.byType(InheritedLiquidGlass),
          ),
        )
        .toList();
    expect(ancestors.first.avoidsRefraction, isFalse);
    expect(ancestors.any((widget) => widget.avoidsRefraction), isTrue);
  });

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

void _noop(double _) {}
