import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/global_refresh.dart';
import 'package:fly_narwhal/ui/shared/rematched_poster.dart';

void main() {
  test(
    'frozen offscreen cards remain blocked until explicit refresh',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final provider = rematchedPosterProvider('sample');
      final subscription = container.listen(provider, (_, _) {});
      container.read(provider.notifier).state = true;
      subscription.close();
      await container.pump();
      expect(container.read(provider), isTrue);
      await container.read(globalRefreshManagerProvider).requestRefresh();
      await container.pump();
      expect(container.read(provider), isFalse);
    },
  );

  testWidgets(
    'successful matching preserves the card and blocks stale actions until refresh',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      var clicks = 0;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: FluentApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Column(
              children: [
                for (final id in ['sample', 'other'])
                  RematchedPoster(
                    guid: id,
                    coverHeight: 100,
                    child: SizedBox(
                      width: 200,
                      height: 140,
                      child: Button(onPressed: () => clicks++, child: Text(id)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      container.read(rematchedPosterProvider('sample').notifier).state = true;
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('rematched-poster-sample')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('rematched-poster-other')),
        findsNothing,
      );
      expect(find.text('sample'), findsOneWidget);
      await tester.tap(find.text('sample'), warnIfMissed: false);
      expect(clicks, 0);
      await tester.tap(find.text('other'));
      expect(clicks, 1);
      await container.read(globalRefreshManagerProvider).requestRefresh();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('rematched-poster-sample')),
        findsNothing,
      );
      await tester.tap(find.text('sample'));
      expect(clicks, 2);
      await tester.pumpAndSettle();
    },
  );
}
