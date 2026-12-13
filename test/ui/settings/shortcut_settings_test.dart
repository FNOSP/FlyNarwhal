import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/storage/shortcut_settings_store.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/card_expander_item.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/shortcut_settings_dialog.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassButton;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'shortcut headings sit above cards and glass button restores bindings',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ShortcutSettingsStore(
        await SharedPreferences.getInstance(),
        userGuid: 'test',
      );
      const action = ShortcutActionId.focusSearch;
      final initial = store.getBinding(action).primary.keyId;
      await store.setBinding(action, store.getBinding(ShortcutActionId.mute));
      expect(store.getBinding(action).primary.keyId, isNot(initial));
      const referenceKey = ValueKey('original-restore');
      await tester.pumpWidget(
        FluentApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Button(
                key: referenceKey,
                onPressed: () {},
                child: Text(
                  AppLocalizations.of(context).shortcutsRestoreDefaults,
                ),
              ),
            ),
          ),
        ),
      );
      final originalSize = tester.getSize(find.byKey(referenceKey));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [shortcutSettingsStoreProvider.overrideWithValue(store)],
          child: const FluentApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: SingleChildScrollView(
              child: ShortcutSettingsDialog(inline: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final cards = find.byType(SettingsCard);
      expect(cards, findsNWidgets(2));
      final l10n = AppLocalizations.of(tester.element(cards.first));
      for (final (index, title) in [
        l10n.shortcutsSearch,
        l10n.shortcutsTabPlayback,
      ].indexed) {
        expect(
          tester.getBottomLeft(find.text(title)).dy,
          tester.getTopLeft(cards.at(index)).dy - 8,
        );
      }
      final search = tester.getCenter(find.text(l10n.shortcutsSearch));
      final restore = tester.getCenter(find.byType(GlassButton));
      expect(tester.getSize(find.byType(GlassButton)), originalSize);
      expect(search.dy, closeTo(restore.dy, 1));
      expect(search.dx, lessThan(restore.dx));
      await tester.tap(find.byType(GlassButton));
      await tester.pumpAndSettle();
      expect(store.getBinding(action).primary.keyId, initial);
    },
  );
}
