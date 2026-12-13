import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/settings_glass_controls.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

void main() {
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
