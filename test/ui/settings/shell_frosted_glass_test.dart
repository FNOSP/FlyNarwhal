import 'dart:io';

import 'package:fly_narwhal/data/storage/fly_narwhal_settings.dart';
import 'package:fly_narwhal/data/storage/preferences_manager.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/layout/shell_sidebar.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'shell glass defaults on and is stored only for the active GUID',
    () async {
      SharedPreferences.setMockInitialValues({'shell_frosted_glass': false});
      final storage = await SharedPreferences.getInstance();
      final prefs = PreferencesManager(storage, languageFallback: () => 'en');
      SettingsNotifier forUser([String? guid]) =>
          SettingsNotifier(prefs, FlyNarwhalSettings(storage), userGuid: guid);
      final signedOut = forUser();
      final first = forUser(' first ');
      addTearDown(signedOut.dispose);
      addTearDown(first.dispose);

      expect(first.state.shellFrostedGlass, isTrue);
      expect(signedOut.state.shellFrostedGlass, isTrue);
      await signedOut.setShellFrostedGlass(false);
      expect(signedOut.state.shellFrostedGlass, isTrue);

      await first.setShellFrostedGlass(false);
      expect(first.state.shellFrostedGlass, isFalse);
      expect(storage.getBool('first::shell_frosted_glass'), isFalse);
      final reopened = forUser('first');
      final second = forUser('second');
      addTearDown(reopened.dispose);
      addTearDown(second.dispose);
      expect(reopened.state.shellFrostedGlass, isFalse);
      expect(second.state.shellFrostedGlass, isTrue);
    },
  );

  testWidgets('macOS shell switches between translucent and opaque colors', (
    tester,
  ) async {
    for (final dark in [false, true]) {
      for (final frosted in [false, true]) {
        await tester.pumpWidget(
          ShellGlass(dark: dark, frosted: frosted, child: const SizedBox()),
        );
        final background = tester.widget<ColoredBox>(find.byType(ColoredBox));
        expect(
          background.color,
          frosted
              ? Color(dark ? 0x14ffffff : 0x66ffffff)
              : Color(dark ? 0xff202020 : 0xfff3f3f3),
        );
      }
    }
  }, skip: !Platform.isMacOS);
}
