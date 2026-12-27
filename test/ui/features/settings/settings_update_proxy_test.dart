import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/storage/update_settings_store.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/features/settings/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingsUpdateControls proxy route', () {
    testWidgets(
      'Given a preset proxy, when the preset dropdown is shown, then it lists presets and the custom option',
      (tester) async {
        await tester.pumpWidget(
          _buildHost(proxyUrl: UpdateSettingsStore.presetProxyUrls.first),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(UpdateSettingsStore.presetProxyUrls.first),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('settings-update-proxy-url-input')),
          findsNothing,
        );

        await tester.tap(
          find.byKey(const ValueKey('settings-update-proxy-preset-dropdown')),
        );
        await tester.pumpAndSettle();

        for (final url in UpdateSettingsStore.presetProxyUrls) {
          expect(
            find.byKey(ValueKey('proxy-preset-$url')),
            findsOneWidget,
            reason: 'preset $url should be listed',
          );
        }
        expect(
          find.byKey(const ValueKey('proxy-preset-custom')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Given a preset proxy, when another preset is selected, then it is persisted',
      (tester) async {
        final saved = <String>[];
        await tester.pumpWidget(
          _buildHost(
            proxyUrl: UpdateSettingsStore.presetProxyUrls.first,
            onProxyPresetChanged: (value) async => saved.add(value),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('settings-update-proxy-preset-dropdown')),
        );
        await tester.pumpAndSettle();

        final next = UpdateSettingsStore.presetProxyUrls[1];
        await tester.tap(find.byKey(ValueKey('proxy-preset-$next')));
        await tester.pumpAndSettle();

        expect(saved, [next]);
        expect(find.text(next), findsOneWidget);
      },
    );

    testWidgets(
      'Given the custom option, when an invalid address is submitted, then an inline error is shown and nothing is saved',
      (tester) async {
        final saved = <String>[];
        await tester.pumpWidget(
          _buildHost(
            proxyUrl: UpdateSettingsStore.presetProxyUrls.first,
            onProxyPresetChanged: (value) async => saved.add(value),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('settings-update-proxy-preset-dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('proxy-preset-custom')));
        await tester.pumpAndSettle();

        final input = find.byKey(
          const ValueKey('settings-update-proxy-url-input'),
        );
        expect(input, findsOneWidget);

        await tester.enterText(input, 'http://insecure.example');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('settings-update-proxy-url-error')),
          findsOneWidget,
        );
        expect(saved, isEmpty);
      },
    );

    testWidgets(
      'Given the custom option, when a valid address without trailing slash is submitted, then it is normalized and saved',
      (tester) async {
        final saved = <String>[];
        await tester.pumpWidget(
          _buildHost(
            proxyUrl: UpdateSettingsStore.presetProxyUrls.first,
            onProxyPresetChanged: (value) async => saved.add(value),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('settings-update-proxy-preset-dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('proxy-preset-custom')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('settings-update-proxy-url-input')),
          'https://mirror.example.com/gh',
        );
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('settings-update-proxy-url-error')),
          findsNothing,
        );
        expect(saved, ['https://mirror.example.com/gh/']);
      },
    );

    testWidgets(
      'Given a custom address, when the controls build, then custom mode is pre-selected with the address filled in',
      (tester) async {
        await tester.pumpWidget(
          _buildHost(proxyUrl: 'https://mirror.example.com/gh/'),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('settings-update-proxy-url-input')),
          findsOneWidget,
        );
        final editable = tester.widget<EditableText>(
          find.descendant(
            of: find.byKey(const ValueKey('settings-update-proxy-url-input')),
            matching: find.byType(EditableText),
          ),
        );
        expect(editable.controller.text, 'https://mirror.example.com/gh/');
      },
    );
  });
}

Widget _buildHost({
  required String proxyUrl,
  Future<void> Function(String value)? onProxyPresetChanged,
}) {
  return FluentApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('zh', 'CN'),
    home: ScaffoldPage(
      content: SingleChildScrollView(
        child: SettingsUpdateControls(
          settings: UpdateSettings(
            isInitialized: true,
            isProxyEnabled: true,
            proxyUrl: proxyUrl,
            includePrerelease: false,
            autoDownload: false,
            lastSuccessfulCheckAt: null,
            skippedVersions: const <String>{},
          ),
          onIncludePrereleaseChanged: (_) {},
          onAutoDownloadChanged: (_) {},
          onProxyEnabledChanged: (_) {},
          onProxyPresetChanged: onProxyPresetChanged ?? (_) async {},
        ),
      ),
    ),
  );
}
