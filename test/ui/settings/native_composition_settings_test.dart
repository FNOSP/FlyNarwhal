import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fly_narwhal/data/storage/player_settings_store.dart';
import 'package:fly_narwhal/data/storage/preferences_manager.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/playback_settings.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/settings_glass_controls.dart';

const String _guid = 'user-guid-playback-settings';

void main() {
  Future<void> pumpPlaybackSettings(
    WidgetTester tester,
    SharedPreferences prefs,
  ) async {
    tester.view.physicalSize = const Size(1600, 1200);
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
          home: const ScaffoldPage(
            content: SingleChildScrollView(child: PlaybackSettingsView()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  SettingsGlassSwitch hdrSwitch(WidgetTester tester) =>
      tester.widget<SettingsGlassSwitch>(
        find.byKey(const ValueKey('settings-playback-hdr-switch')),
      );

  String? storedMode(SharedPreferences prefs) => PlayerSettingsManager(
    prefs,
    userGuid: _guid,
  ).getNativeCompositionModeRaw();

  testWidgets('HDR switch defaults to off when nothing is stored', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await pumpPlaybackSettings(tester, prefs);

    expect(find.text('HDR rendering'), findsOneWidget);
    expect(hdrSwitch(tester).value, isFalse);
    // The switch is the only control: no explicit On/Off label beside it.
    expect(hdrSwitch(tester).content, isNull);
    expect(find.text('On'), findsNothing);
    expect(find.text('Off'), findsNothing);
    expect(storedMode(prefs), isNull);
  });

  testWidgets('toggling on persists native composition for the current user', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await pumpPlaybackSettings(tester, prefs);

    hdrSwitch(tester).onChanged!(true);
    await tester.pumpAndSettle();

    expect(hdrSwitch(tester).value, isTrue);
    expect(hdrSwitch(tester).content, isNull);
    expect(find.text('On'), findsNothing);
    expect(storedMode(prefs), 'auto');
    // Another user is untouched.
    expect(
      PlayerSettingsManager(
        prefs,
        userGuid: 'someone-else',
      ).getNativeCompositionModeRaw(),
      isNull,
    );
  });

  testWidgets('toggling off persists the texture path', (tester) async {
    SharedPreferences.setMockInitialValues({
      '$_guid::player_native_composition_mode': 'auto',
    });
    final prefs = await SharedPreferences.getInstance();
    await pumpPlaybackSettings(tester, prefs);

    expect(hdrSwitch(tester).value, isTrue);

    hdrSwitch(tester).onChanged!(false);
    await tester.pumpAndSettle();

    expect(hdrSwitch(tester).value, isFalse);
    expect(storedMode(prefs), 'off');
  });

  testWidgets('a stored on-mode (auto or legacy probe) reads as on', (
    tester,
  ) async {
    for (final mode in ['auto', 'probe']) {
      SharedPreferences.setMockInitialValues({
        '$_guid::player_native_composition_mode': mode,
      });
      final prefs = await SharedPreferences.getInstance();
      await pumpPlaybackSettings(tester, prefs);
      expect(hdrSwitch(tester).value, isTrue, reason: 'stored $mode');
    }
  });

  testWidgets('video debug switch sits in playback settings without a label', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await pumpPlaybackSettings(tester, prefs);

    final debugSwitchFinder = find.byKey(
      const ValueKey('settings-playback-video-debug-switch'),
    );
    final debugSwitch = tester.widget<SettingsGlassSwitch>(debugSwitchFinder);
    expect(find.text('Video debug'), findsOneWidget);
    expect(debugSwitch.value, isFalse);
    // No explicit On/Off text rendered beside the switch.
    expect(debugSwitch.content, isNull);
    expect(find.text('On'), findsNothing);
    expect(find.text('Off'), findsNothing);

    debugSwitch.onChanged!(true);
    await tester.pumpAndSettle();

    expect(tester.widget<SettingsGlassSwitch>(debugSwitchFinder).value, isTrue);
    expect(
      PreferencesManager(prefs).getVideoDebugEnabled(userGuid: _guid),
      isTrue,
    );
  });

  testWidgets('HDR lives in the experimental group below video debug', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await pumpPlaybackSettings(tester, prefs);

    expect(find.text('Experimental'), findsOneWidget);
    final debugTop = tester
        .getTopLeft(
          find.byKey(const ValueKey('settings-playback-video-debug-row')),
        )
        .dy;
    final groupTitleTop = tester.getTopLeft(find.text('Experimental')).dy;
    final hdrTop = tester
        .getTopLeft(find.byKey(const ValueKey('settings-playback-hdr-row')))
        .dy;
    expect(debugTop, lessThan(groupTitleTop));
    expect(groupTitleTop, lessThan(hdrTop));
  });

  testWidgets('Linux hides the HDR row and its experimental group title', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await pumpPlaybackSettings(tester, prefs);

    expect(find.text('Video debug'), findsOneWidget);
    expect(find.text('HDR rendering'), findsNothing);
    expect(find.text('Experimental'), findsNothing);
    expect(
      find.byKey(const ValueKey('settings-playback-hdr-switch')),
      findsNothing,
    );
  });
}
