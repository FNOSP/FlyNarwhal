import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/shared/dialogs/app_dialog.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:fly_narwhal/ui/shared/painting_glass.dart';
import 'package:fly_narwhal/ui/shared/toast.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

void main() {
  testWidgets(
    'Switching paintings changes open surfaces without resetting toast lifetime',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      var pressed = false;
      Widget app(PaintingGlass? glass) => UncontrolledProviderScope(
        container: container,
        child: FluentApp(
          theme: FluentThemeData(brightness: Brightness.dark),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: OverlayGlass(
            palette: glass,
            child: Stack(
              children: [
                AppDialog<void>(
                  title: 'Logout',
                  content: const Text('Continue?'),
                  secondaryButtonText: 'Cancel',
                  primaryButtonText: 'Confirm',
                  onPrimaryPressed: () {
                    pressed = true;
                  },
                ),
                const ToastHost(),
              ],
            ),
          ),
        ),
      );
      await tester.pumpWidget(app(null));
      container.read(toastManagerProvider.notifier).showToast('Submitted');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(GlassContainer), findsNothing);
      await tester.pumpWidget(app(PaintingGlass.rhone));
      expect(find.byType(GlassContainer), findsNWidgets(2));
      expect(find.text('Submitted'), findsOneWidget);
      expect(tester.getSize(find.byType(ToastGlass)).height, closeTo(40, 1));
      for (final palette in PaintingGlass.values) {
        await tester.pumpWidget(app(palette));
        for (final type in [DialogGlass, ToastGlass]) {
          final surface = tester.widget<GlassContainer>(
            find.descendant(
              of: find.byType(type),
              matching: find.byType(GlassContainer),
            ),
          );
          expect(surface.settings?.blur, palette.blur);
          final layer = surface.child as DecoratedBox;
          final decoration = layer.decoration as BoxDecoration;
          final gradient = decoration.gradient as LinearGradient;
          if (type == DialogGlass || palette == PaintingGlass.rhone) {
            expect(surface.settings?.glassColor, palette.dialogTint);
            expect(
              gradient.colors.first,
              palette.highlight.withValues(alpha: .12),
            );
            expect(
              gradient.colors.last,
              palette.accent.withValues(alpha: .065),
            );
          } else {
            for (final color in [
              surface.settings!.glassColor,
              ...gradient.colors,
            ]) {
              expect(color.r, color.g);
              expect(color.g, color.b);
            }
          }
        }
      }
      expect(tester.getSize(find.byType(DialogGlass)).height, lessThan(300));
      expect(tester.getSize(find.byType(DialogGlass)).width, 380);
      expect(
        tester.getCenter(find.text('Cancel')).dy,
        tester.getCenter(find.text('Confirm')).dy,
      );
      await tester.tap(find.text('Confirm'));
      expect(pressed, isTrue);
      await tester.pumpWidget(app(null));
      expect(find.byType(GlassContainer), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Submitted'), findsNothing);
    },
  );
}
