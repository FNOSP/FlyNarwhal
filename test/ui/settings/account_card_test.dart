import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/models/user_info.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/settings/settings_screen.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:fly_narwhal/ui/shared/painting_glass.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AccountNotifier extends UserInfoNotifier {
  _AccountNotifier(Ref ref, bool admin)
    : super(
        ref.read(preferencesManagerProvider),
        ref.read(userRemoteDataSourceProvider),
        () async {},
      ) {
    state = AsyncValue.data(
      UserInfo(guid: 'account', username: 'Test user', isAdmin: admin ? 1 : 0),
    );
  }
}

void main() {
  for (final admin in [true, false]) {
    testWidgets('account actions and role badge (admin: $admin)', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            userInfoProvider.overrideWith(
              (ref) => _AccountNotifier(ref, admin),
            ),
          ],
          child: const FluentApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: NavigationView(
              content: OverlayGlass(
                palette: PaintingGlass.rhone,
                child: SettingsScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final badge = find.byKey(const ValueKey('settings-account-admin-badge'));
      final button = find.byKey(const ValueKey('settings-logout-button'));
      expect(badge, admin ? findsOneWidget : findsNothing);
      if (admin) {
        final decoration =
            tester.widget<Container>(badge).decoration as ShapeDecoration;
        expect(decoration.color, PaintingGlass.rhone.accent);
        expect(
          tester.getTopRight(badge).dx,
          closeTo(tester.getTopRight(button).dx, 1),
        );
      }
      final cancel = find.byKey(const ValueKey('app-dialog-secondary'));
      await tester.tapAt(
        tester.getCenter(find.byKey(const ValueKey('settings-logout'))),
      );
      await tester.pumpAndSettle();
      expect(cancel, findsNothing);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(cancel, findsOneWidget);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(cancel, findsNothing);
      expect(find.text('Test user'), findsOneWidget);
    });
  }
}
