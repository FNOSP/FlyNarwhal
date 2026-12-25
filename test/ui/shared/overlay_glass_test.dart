import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/config/appearance_theme.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/shared/dialogs/app_dialog.dart';
import 'package:fly_narwhal/ui/shared/glass_dropdown_button.dart';
import 'package:fly_narwhal/ui/shared/glass_menu_flyout.dart';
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
          final decoration = layer.decoration as ShapeDecoration;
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

  testWidgets('Popovers and circle actions adopt the active painting glass', (
    tester,
  ) async {
    Widget app(PaintingGlass palette, {bool hovered = false}) => FluentApp(
      theme: FluentThemeData(brightness: Brightness.dark),
      home: OverlayGlass(
        palette: palette,
        child: ScaffoldPage(
          content: Column(
            children: [
              PopoverGlass(
                radius: 12,
                child: const SizedBox(
                  width: 200,
                  height: 100,
                  child: Text('p'),
                ),
              ),
              CircleGlassSurface(
                hovered: hovered,
                child: const Icon(FluentIcons.heart, size: 22),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pumpWidget(app(PaintingGlass.starryNight));
    final popover = tester.widget<GlassContainer>(
      find.descendant(
        of: find.byType(PopoverGlass),
        matching: find.byType(GlassContainer),
      ),
    );
    expect(popover.settings?.blur, PaintingGlass.starryNight.blur);
    expect(popover.settings?.glassColor, PaintingGlass.starryNight.dialogTint);

    final circle = tester.widget<GlassContainer>(
      find.descendant(
        of: find.byType(CircleGlassSurface),
        matching: find.byType(GlassContainer),
      ),
    );
    expect(circle.settings?.blur, 1.2);
    expect(
      circle.settings?.glassColor,
      PaintingGlass.starryNight.dialogTint.withValues(
        alpha: PaintingGlass.starryNight.dialogTint.a * .28,
      ),
    );
    expect(tester.getSize(find.byType(CircleGlassSurface)), const Size(56, 56));

    await tester.pumpWidget(app(PaintingGlass.starryNight, hovered: true));
    final hovered = tester.widget<GlassContainer>(
      find.descendant(
        of: find.byType(CircleGlassSurface),
        matching: find.byType(GlassContainer),
      ),
    );
    expect(hovered.settings!.lightIntensity, greaterThan(.28));
  });

  testWidgets('global tint adjusts painting glass colour and reflections', (
    tester,
  ) async {
    Future<(Color, LinearGradient)> surface(double tint) async {
      await tester.pumpWidget(
        FluentApp(
          theme: FluentThemeData(brightness: Brightness.dark),
          home: OverlayGlass(
            palette: PaintingGlass.starryNight,
            tint: tint,
            child: const PopoverGlass(child: SizedBox(width: 120, height: 60)),
          ),
        ),
      );
      final container = tester.widget<GlassContainer>(
        find.descendant(
          of: find.byType(PopoverGlass),
          matching: find.byType(GlassContainer),
        ),
      );
      final decoration =
          (container.child as DecoratedBox).decoration as ShapeDecoration;
      return (
        container.settings!.glassColor,
        decoration.gradient as LinearGradient,
      );
    }

    final (standardColor, standardGradient) = await surface(
      LiquidGlassTint.standard,
    );
    expect(standardColor, PaintingGlass.starryNight.dialogTint);
    expect(
      standardGradient.colors.last,
      PaintingGlass.starryNight.accent.withValues(alpha: .065),
    );

    final (clearColor, clearGradient) = await surface(LiquidGlassTint.clear);
    expect(clearColor, isNot(standardColor));
    expect(clearColor.a, lessThan(standardColor.a));
    expect(
      clearGradient.colors.last.a,
      lessThan(standardGradient.colors.last.a),
    );

    final (tintedColor, tintedGradient) = await surface(LiquidGlassTint.tinted);
    expect(tintedColor, isNot(standardColor));
    expect(tintedColor.a, greaterThan(standardColor.a));
    // Tinted glass deepens toward neutral dark gray, not the painting accent.
    expect((tintedColor.r - tintedColor.g).abs(), lessThan(.03));
    expect((tintedColor.g - tintedColor.b).abs(), lessThan(.03));
    expect(tintedColor.computeLuminance(), lessThan(.1));
    expect(
      tintedGradient.colors.last.a,
      closeTo(standardGradient.colors.last.a, 1e-9),
    );
  });

  testWidgets('GlassMenuFlyout uses painting glass and falls back to Fluent', (
    tester,
  ) async {
    var pressed = 0;
    final items = <MenuFlyoutItemBase>[
      MenuFlyoutItem(
        leading: const Icon(FluentIcons.edit),
        text: const Text('Edit'),
        closeAfterClick: false,
        onPressed: () => pressed++,
      ),
      const MenuFlyoutSeparator(),
      MenuFlyoutItem(text: const Text('Remove'), onPressed: () => pressed++),
    ];
    Widget app(PaintingGlass? palette) => FluentApp(
      theme: FluentThemeData(brightness: Brightness.dark),
      builder: (context, child) =>
          OverlayGlass(palette: palette, child: child!),
      home: ScaffoldPage(
        content: Align(
          alignment: Alignment.topLeft,
          child: _MenuOpener(items: items),
        ),
      ),
    );

    await tester.pumpWidget(app(null));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MenuFlyout), findsOneWidget);
    expect(find.byType(PopoverGlass), findsNothing);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);

    await tester.pumpWidget(
      FluentApp(
        key: UniqueKey(),
        theme: FluentThemeData(brightness: Brightness.dark),
        builder: (context, child) =>
            OverlayGlass(palette: PaintingGlass.starryNight, child: child!),
        home: ScaffoldPage(
          content: Align(
            alignment: Alignment.topLeft,
            child: _MenuOpener(items: items),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PopoverGlass), findsOneWidget);
    final surface = tester.widget<GlassContainer>(
      find.descendant(
        of: find.byType(PopoverGlass),
        matching: find.byType(GlassContainer),
      ),
    );
    expect(surface.settings?.blur, PaintingGlass.starryNight.blur);
    expect(surface.settings?.glassColor, PaintingGlass.starryNight.dialogTint);

    await tester.tap(find.text('Edit'));
    expect(pressed, 1);
    expect(
      overlayAccentColor(
        tester.element(find.byType(GlassMenuFlyout)),
        fallback: const Color(0xFF2173DF),
      ),
      PaintingGlass.starryNight.accent,
    );
    expect(foregroundOnAccent(PaintingGlass.starryNight.accent), Colors.black);
    expect(foregroundOnAccent(const Color(0xFF2173DF)), Colors.white);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
    'GlassDropDownButton opens a glass menu and falls back to Fluent',
    (tester) async {
      var chosen = '';
      final items = <MenuFlyoutItemBase>[
        MenuFlyoutItem(text: const Text('A'), onPressed: () => chosen = 'A'),
        MenuFlyoutItem(text: const Text('B'), onPressed: () => chosen = 'B'),
      ];
      Widget app(PaintingGlass? palette) => FluentApp(
        key: UniqueKey(),
        theme: FluentThemeData(brightness: Brightness.dark),
        builder: (context, child) =>
            OverlayGlass(palette: palette, child: child!),
        home: ScaffoldPage(
          content: Align(
            alignment: Alignment.topLeft,
            child: GlassDropDownButton(title: const Text('Pick'), items: items),
          ),
        ),
      );

      await tester.pumpWidget(app(null));
      expect(find.byType(DropDownButton), findsOneWidget);
      expect(find.byType(PaintingCardGlass), findsNothing);

      await tester.pumpWidget(app(PaintingGlass.starryNight));
      expect(find.byType(PaintingCardGlass), findsOneWidget);
      await tester.tap(find.text('Pick'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(GlassMenuFlyout), findsOneWidget);
      expect(find.byType(PopoverGlass), findsOneWidget);

      await tester.tap(find.text('B'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(chosen, 'B');
      await tester.pump(const Duration(seconds: 1));
    },
  );
}

class _MenuOpener extends StatefulWidget {
  const _MenuOpener({required this.items});

  final List<MenuFlyoutItemBase> items;

  @override
  State<_MenuOpener> createState() => _MenuOpenerState();
}

class _MenuOpenerState extends State<_MenuOpener> {
  final _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FlyoutTarget(
    controller: _controller,
    child: Button(
      onPressed: () => _controller.showFlyout<void>(
        builder: (_) => GlassMenuFlyout(items: widget.items),
      ),
      child: const Text('open'),
    ),
  );
}
