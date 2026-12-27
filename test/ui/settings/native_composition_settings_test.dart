import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fly_narwhal/core/config/native_composition_config.dart';
import 'package:fly_narwhal/data/storage/player_settings_store.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/settings/settings_screen.dart';
import 'package:fly_narwhal/ui/settings/settings_section.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:fly_narwhal/ui/shared/painting_glass.dart';

const String _guid = 'user-guid-native-composition';

void main() {
  Future<void> pumpGeneralSettings(
    WidgetTester tester,
    SharedPreferences prefs,
  ) async {
    tester.view.physicalSize = const Size(1600, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          currentUserGuidProvider.overrideWithValue(_guid),
        ],
        child: FluentApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...FluentLocalizations.localizationsDelegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: ScaffoldPage(
            content: OverlayGlass(
              palette: PaintingGlass.rhone,
              child: const SettingsScreen(section: SettingsSection.general),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('native composition group and three-way slider are shown', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await pumpGeneralSettings(tester, prefs);

    expect(find.text('Native composition'), findsOneWidget);
    expect(find.text('Native HDR composition'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-native-composition-row')),
      findsOneWidget,
    );
    final slider = find.byKey(
      const ValueKey('settings-native-composition-slider'),
    );
    expect(slider, findsOneWidget);
    final control = find.descendant(
      of: slider,
      matching: find.byType(GlassSegmentedControl),
    );
    expect(tester.widget<GlassSegmentedControl>(control).selectedIndex, 0);
  });

  testWidgets('selecting a mode persists it for the current user guid', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await pumpGeneralSettings(tester, prefs);

    final slider = find.byKey(
      const ValueKey('settings-native-composition-slider'),
    );
    GlassSegmentedControl control() => tester.widget<GlassSegmentedControl>(
      find.descendant(of: slider, matching: find.byType(GlassSegmentedControl)),
    );
    Future<void> select(String label) async {
      final segmentText = find.descendant(
        of: slider,
        matching: find.text(label),
      );
      expect(segmentText, findsOneWidget);
      await tester.tap(segmentText);
      await tester.pumpAndSettle();
    }

    await select('Probe');
    expect(
      PlayerSettingsManager(
        prefs,
        userGuid: _guid,
      ).getNativeCompositionModeRaw(),
      'probe',
    );
    expect(control().selectedIndex, 1);

    await select('Auto');
    expect(
      PlayerSettingsManager(
        prefs,
        userGuid: _guid,
      ).getNativeCompositionModeRaw(),
      'auto',
    );
    expect(control().selectedIndex, 2);

    // Another user is untouched.
    expect(
      PlayerSettingsManager(
        prefs,
        userGuid: 'someone-else',
      ).getNativeCompositionModeRaw(),
      isNull,
    );
  });

  testWidgets('stored mode is reflected on open', (tester) async {
    SharedPreferences.setMockInitialValues({
      '$_guid::player_native_composition_mode': 'auto',
    });
    final prefs = await SharedPreferences.getInstance();
    await pumpGeneralSettings(tester, prefs);

    final slider = find.byKey(
      const ValueKey('settings-native-composition-slider'),
    );
    final control = find.descendant(
      of: slider,
      matching: find.byType(GlassSegmentedControl),
    );
    expect(tester.widget<GlassSegmentedControl>(control).selectedIndex, 2);
  });

  test('default build mode resolves to off in tests', () {
    expect(resolveNativeCompositionBuildMode(), NativeCompositionMode.off);
  });
}
