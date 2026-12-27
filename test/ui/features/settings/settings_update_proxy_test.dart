import 'dart:async';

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

    testWidgets('saves a valid custom address after typing without Enter', (
      tester,
    ) async {
      final saved = <String>[];
      await tester.pumpWidget(
        _buildHost(
          proxyUrl: 'https://old.example/',
          onProxyPresetChanged: (value) async => saved.add(value),
        ),
      );
      await tester.pumpAndSettle();
      final input = find.byKey(
        const ValueKey('settings-update-proxy-url-input'),
      );

      await tester.enterText(input, 'https://mirror.example/gh///');
      await tester.pump(const Duration(milliseconds: 500));
      expect(saved, isEmpty);
      await tester.pump(const Duration(milliseconds: 150));
      expect(saved, ['https://mirror.example/gh/']);
      // Do not change the editing value or move the cursor during typing.
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: input, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        'https://mirror.example/gh///',
      );
      tester.binding.focusManager.primaryFocus?.unfocus();
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: input, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        'https://mirror.example/gh/',
      );
      expect(saved, hasLength(1));
    });

    testWidgets('invalid drafts are not saved and show an error on blur', (
      tester,
    ) async {
      final saved = <String>[];
      await tester.pumpWidget(
        _buildHost(
          proxyUrl: 'https://old.example/',
          onProxyPresetChanged: (value) async => saved.add(value),
        ),
      );
      await tester.pumpAndSettle();
      final input = find.byKey(
        const ValueKey('settings-update-proxy-url-input'),
      );
      final error = find.byKey(
        const ValueKey('settings-update-proxy-url-error'),
      );
      for (final invalid in [
        'http://mirror.example/',
        'https://mirror.example:8443/',
        'https://mirror.example/?x=1',
      ]) {
        await tester.tap(input);
        await tester.pump();
        expect(tester.widget<TextBox>(input).focusNode!.hasFocus, isTrue);
        await tester.enterText(input, invalid);
        await tester.pump(const Duration(milliseconds: 700));
        expect(saved, isEmpty);
        expect(error, findsNothing);
        tester.widget<TextBox>(input).focusNode!.unfocus();
        await tester.pump();
        await tester.pump();
        expect(error, findsOneWidget, reason: invalid);
      }
      await tester.enterText(input, 'https://new.example');
      await tester.pump(const Duration(milliseconds: 700));
      expect(error, findsNothing);
      expect(saved, ['https://new.example/']);
    });

    testWidgets('flushes a valid pending draft when controls are removed', (
      tester,
    ) async {
      final saved = <String>[];
      await tester.pumpWidget(
        _buildHost(
          proxyUrl: 'https://old.example/',
          onProxyPresetChanged: (value) async => saved.add(value),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('settings-update-proxy-url-input')),
        'https://new.example/gh///',
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(saved, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(saved, ['https://new.example/gh/']);
    });

    testWidgets('serializes delayed saves and retains a newer draft', (
      tester,
    ) async {
      final firstSave = Completer<void>();
      final saved = <String>[];
      Future<void> save(String value) async {
        saved.add(value);
        if (saved.length == 1) await firstSave.future;
      }

      await tester.pumpWidget(
        _buildHost(
          proxyUrl: 'https://old.example/',
          onProxyPresetChanged: save,
        ),
      );
      await tester.pumpAndSettle();
      final input = find.byKey(
        const ValueKey('settings-update-proxy-url-input'),
      );
      await tester.enterText(input, 'https://first.example');
      await tester.pump(const Duration(milliseconds: 700));
      expect(saved, ['https://first.example/']);

      await tester.enterText(input, 'https://second.example');
      await tester.pump(const Duration(milliseconds: 700));
      // Simulate the parent reporting completion of the older save.
      await tester.pumpWidget(
        _buildHost(
          proxyUrl: 'https://first.example/',
          onProxyPresetChanged: save,
        ),
      );
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: input, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        'https://second.example',
      );
      expect(saved, ['https://first.example/']);
      firstSave.complete();
      await tester.pump();
      expect(saved, ['https://first.example/', 'https://second.example/']);
    });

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
