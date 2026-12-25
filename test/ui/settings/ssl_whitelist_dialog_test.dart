import 'dart:ui' show PointerDeviceKind;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/config/appearance_theme.dart';
import 'package:fly_narwhal/core/network/ssl/ssl_trust_manager.dart';
import 'package:fly_narwhal/data/storage/fly_narwhal_settings.dart';
import 'package:fly_narwhal/data/storage/preferences_manager.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/card_expander_item.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/ssl_whitelist_dialog.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:fly_narwhal/ui/shared/painting_glass.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _hostA = 'nas.example.com';
const _fpA1 = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';
const _fpA2 = 'b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90a1';
const _hostB = 'files.example.org';
const _fpB = '0f1e2d3c4b5a69788796a5b4c3d2e1f00f1e2d3c4b5a69788796a5b4c3d2e1f0';
const _hostC = 'legacy-old.test';
const _fpC = 'deadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeef';

SslTrustEntry _entry(String host, String fp, DateTime? addedAt) =>
    SslTrustEntry(host: host, fingerprintSha256: fp, addedAt: addedAt);

List<SslTrustEntry> _sampleEntries() => [
  _entry(_hostA, _fpA1, DateTime(2026, 12, 21, 10, 0)),
  _entry(_hostA, _fpA2, DateTime(2026, 12, 20, 9, 30)),
  _entry(_hostB, _fpB, DateTime(2026, 12, 19, 8, 15)),
  _entry(_hostC, _fpC, null),
];

Finder _removeButton(String host, String fingerprint) => find.descendant(
  of: find.byKey(
    ValueKey('settings-ssl-whitelist-remove-$host-$fingerprint'),
  ),
  matching: find.byType(IconButton),
);

Finder _dialogPrimary() => find.descendant(
  of: find.byKey(const ValueKey('app-dialog-primary')),
  matching: find.byType(FilledButton),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SslTrustManager.instance.resetForTesting();
  });

  tearDown(() {
    SslTrustManager.instance.resetForTesting();
  });

  Future<SettingsNotifier> pumpDialog(
    WidgetTester tester, {
    required List<SslTrustEntry> entries,
    bool rhone = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await SharedPreferences.getInstance();
    final prefs = PreferencesManager(storage, languageFallback: () => 'zh-Hans');
    final flySettings = FlyNarwhalSettings(storage);
    SslTrustManager.instance.hydrate(entries.toSet());
    final notifier = SettingsNotifier(prefs, flySettings);

    tester.view.physicalSize = const Size(900, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    Widget child = const SslWhitelistDialog(inline: true);
    if (rhone) {
      child = OverlayGlass(
        palette: PaintingGlass.rhone,
        child: SettingsCardTheme(
          appearance: AppearanceTheme.rhone,
          child: child,
        ),
      );
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsProvider.overrideWith((ref) => notifier)],
        child: FluentApp(
          debugShowCheckedModeBanner: false,
          locale: const Locale('zh'),
          supportedLocales: const [Locale('zh'), Locale('en')],
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: FluentThemeData(brightness: Brightness.dark),
          darkTheme: FluentThemeData(brightness: Brightness.dark),
          themeMode: ThemeMode.dark,
          home: ScaffoldPage(
            content: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: child,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return notifier;
  }

  testWidgets('inline list groups certificates by host and shows delete icons', (
    tester,
  ) async {
    await pumpDialog(tester, entries: _sampleEntries());

    expect(tester.takeException(), isNull);

    // One card per host, in first-appearance order.
    expect(find.byType(SettingsCard), findsNWidgets(3));
    expect(find.byKey(const ValueKey('settings-ssl-whitelist-host-$_hostA')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-ssl-whitelist-host-$_hostB')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-ssl-whitelist-host-$_hostC')), findsOneWidget);

    // Every certificate row renders.
    expect(find.byKey(ValueKey('settings-ssl-whitelist-item-$_hostA-$_fpA1')), findsOneWidget);
    expect(find.byKey(ValueKey('settings-ssl-whitelist-item-$_hostA-$_fpA2')), findsOneWidget);
    expect(find.byKey(ValueKey('settings-ssl-whitelist-item-$_hostB-$_fpB')), findsOneWidget);
    expect(find.byKey(ValueKey('settings-ssl-whitelist-item-$_hostC-$_fpC')), findsOneWidget);

    // Short fingerprints and timestamps.
    expect(find.text('a1b2c3d4'), findsOneWidget);
    expect(find.text('b2c3d4e5'), findsOneWidget);
    expect(find.text('0f1e2d3c'), findsOneWidget);
    expect(find.text('deadbeef'), findsOneWidget);
    expect(find.text('添加时间：2026-12-21 10:00'), findsOneWidget);
    expect(find.text('添加时间：2026-12-20 09:30'), findsOneWidget);
    expect(find.text('添加时间：2026-12-19 08:15'), findsOneWidget);

    // Remove buttons are icon-only trash buttons, one per certificate.
    expect(find.byIcon(FluentIcons.delete), findsNWidgets(4));
    expect(
      _removeButton(_hostA, _fpA1),
      findsOneWidget,
    );
    expect(find.byTooltip('移除'), findsNWidgets(4));
    expect(find.text('全部清除'), findsOneWidget);
  });

  testWidgets('clear-all is a liquid glass capsule under Rhône', (tester) async {
    await pumpDialog(tester, entries: _sampleEntries());

    final clearAll = find.ancestor(
      of: find.text('全部清除'),
      matching: find.byType(PaintingGlassCapsule),
    );
    expect(clearAll, findsOneWidget);

    final capsule = tester.widget<PaintingGlassCapsule>(clearAll);
    expect(capsule.height, 36);

    // Hover brightens the capsule like the toolbar pills.
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(clearAll));
    await tester.pumpAndSettle();
    expect(tester.widget<PaintingGlassCapsule>(clearAll).active, isTrue);
    await gesture.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.widget<PaintingGlassCapsule>(clearAll).active, isFalse);

    // Tapping still opens the confirmation dialog.
    await tester.tap(clearAll);
    await tester.pumpAndSettle();
    expect(find.text('清除全部信任的证书'), findsOneWidget);
  });

  testWidgets('clear-all falls back to the Fluent button without a painting', (
    tester,
  ) async {
    await pumpDialog(tester, entries: _sampleEntries(), rhone: false);

    expect(find.byType(PaintingGlassCapsule), findsNothing);
    expect(find.byTooltip('全部清除'), findsNothing);
    expect(
      find.ancestor(
        of: find.text('全部清除'),
        matching: find.byType(Button),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('全部清除'));
    await tester.pumpAndSettle();
    expect(find.text('清除全部信任的证书'), findsOneWidget);
  });

  testWidgets('Rhône card and text styles use theme tokens', (tester) async {
    await pumpDialog(tester, entries: _sampleEntries());

    // Cards go through the shared SettingsCard glass surface.
    expect(find.byType(PaintingCardGlass), findsNWidgets(3));

    final context = tester.element(find.byType(SslWhitelistDialog));
    final theme = FluentTheme.of(context);

    final hostLabel = tester.widget<Text>(
      find.byKey(const ValueKey('settings-ssl-whitelist-host-label-$_hostA')),
    );
    expect(hostLabel.style, theme.typography.bodyStrong);

    final fingerprint = tester.widget<Text>(find.text('a1b2c3d4'));
    expect(fingerprint.style?.fontSize, theme.typography.caption?.fontSize);
    expect(fingerprint.style?.color, theme.resources.textFillColorSecondary);

    final timestamp = tester.widget<Text>(find.text('添加时间：2026-12-21 10:00'));
    expect(timestamp.style?.fontSize, theme.typography.caption?.fontSize);
    expect(timestamp.style?.color, theme.resources.textFillColorSecondary);
  });

  testWidgets('confirming delete removes only that certificate', (tester) async {
    await pumpDialog(tester, entries: _sampleEntries());

    await tester.tap(_removeButton(_hostA, _fpA1));
    await tester.pumpAndSettle();

    expect(find.text('移除信任的证书'), findsOneWidget);
    expect(find.text('移除后，再次访问「$_hostA」时该证书会重新校验。'), findsOneWidget);

    await tester.tap(_dialogPrimary());
    await tester.pumpAndSettle();

    expect(find.byKey(ValueKey('settings-ssl-whitelist-item-$_hostA-$_fpA1')), findsNothing);
    expect(find.byKey(ValueKey('settings-ssl-whitelist-item-$_hostA-$_fpA2')), findsOneWidget);
    expect(find.byKey(ValueKey('settings-ssl-whitelist-item-$_hostB-$_fpB')), findsOneWidget);
    expect(find.byIcon(FluentIcons.delete), findsNWidgets(3));
    expect(SslTrustManager.instance.persistedEntries.length, 3);
  });

  testWidgets('clear all removes every certificate', (tester) async {
    await pumpDialog(tester, entries: _sampleEntries());

    await tester.tap(find.text('全部清除'));
    await tester.pumpAndSettle();

    expect(find.text('清除全部信任的证书'), findsOneWidget);
    await tester.tap(_dialogPrimary());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('settings-ssl-whitelist-empty')), findsOneWidget);
    expect(find.byType(SettingsCard), findsOneWidget); // empty state card
    expect(find.byIcon(FluentIcons.delete), findsNothing);
    expect(SslTrustManager.instance.persistedEntries, isEmpty);
  });

  testWidgets('empty list shows the empty state card', (tester) async {
    await pumpDialog(tester, entries: const []);

    expect(find.byKey(const ValueKey('settings-ssl-whitelist-empty')), findsOneWidget);
    expect(find.text('全部清除'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
