import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/core/config/appearance_theme.dart';
import 'package:fly_narwhal/data/storage/fly_narwhal_settings.dart';
import 'package:fly_narwhal/data/storage/preferences_manager.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/layout/animated_painting.dart';
import 'package:fly_narwhal/ui/features/layout/appearance_background.dart';
import 'package:fly_narwhal/ui/features/layout/gallery_background.dart';
import 'package:fly_narwhal/ui/features/settings/appearance_theme_picker.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/card_expander_item.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/changelog_dialog.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/settings_form_section.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/settings_glass_controls.dart';
import 'package:fly_narwhal/ui/shared/dialogs/app_dialog.dart';
import 'package:fly_narwhal/ui/shared/glass_dropdown_button.dart';
import 'package:fly_narwhal/ui/shared/glass_menu_flyout.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:fly_narwhal/ui/shared/tip_box.dart';
import 'package:fly_narwhal/ui/shared/painting_glass.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassButton, GlassContainer;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fly_narwhal/ui/shared/g2_corner.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('removed themes are unavailable and stored selections use carbon', () {
    const removed = ['film', 'emulsion', 'grit', 'relief', 'damask'];
    for (final macOS in [false, true]) {
      final available = AppearanceTheme.available(macOS: macOS)
          .map((theme) => theme.name);
      for (final name in removed) {
        expect(available, isNot(contains(name)));
        expect(
          AppearanceTheme.resolve(name, macOS: macOS, legacyGlass: false),
          AppearanceTheme.carbon,
        );
      }
    }
  });

  testWidgets('settings groups share one surface across rows', (tester) async {
    for (final appearance in [
      AppearanceTheme.rhone,
      AppearanceTheme.veryPeri,
      AppearanceTheme.waterLilies,
      AppearanceTheme.starryNight,
      AppearanceTheme.carbon,
    ]) {
      await tester.pumpWidget(
        FluentApp(
          home: SettingsCardTheme(
            appearance: appearance,
            child: const GroupedSettingsRows(
              children: [Text('First'), Text('Second')],
            ),
          ),
        ),
      );
      if (appearance == AppearanceTheme.carbon) {
        expect(find.byType(GlassContainer), findsNothing);
        expect(find.byType(G2Card), findsOneWidget);
        continue;
      }
      final surface = tester.widget<GlassContainer>(
        find.byType(GlassContainer),
      );
      final usesRhoneGlass =
          appearance == AppearanceTheme.rhone ||
          appearance == AppearanceTheme.waterLilies ||
          appearance == AppearanceTheme.starryNight;
      expect(
        surface.settings?.glassColor,
        usesRhoneGlass
            ? PaintingGlass.rhone.tint
            : Colors.white.withValues(alpha: .05),
      );
      final layer = surface.child as DecoratedBox;
      final gradient =
          (layer.decoration as ShapeDecoration).gradient as LinearGradient;
      expect(
        gradient.colors.last,
        (usesRhoneGlass ? PaintingGlass.rhone.accent : Colors.white).withValues(
          alpha: .065,
        ),
      );
      expect(surface.settings?.blur, 4);
      expect(find.byType(Card), findsNothing);
    }
  });

  testWidgets('Rhone glass excludes standalone card margins', (tester) async {
    await tester.pumpWidget(
      const FluentApp(
        home: Center(
          child: SettingsCardTheme(
            appearance: AppearanceTheme.rhone,
            child: CardExpanderItem(heading: Text('Updates')),
          ),
        ),
      ),
    );
    final filter = find.byType(GlassContainer);
    expect(filter, findsOneWidget);
    final card = tester.getRect(find.byType(CardExpanderItem));
    expect(
      tester.getRect(filter),
      const EdgeInsets.only(bottom: 8).deflateRect(card),
    );
  });

  testWidgets('Painting themes replace Fluent form cards in subpages', (
    tester,
  ) async {
    for (final appearance in [
      AppearanceTheme.rhone,
      AppearanceTheme.veryPeri,
      AppearanceTheme.waterLilies,
      AppearanceTheme.starryNight,
      AppearanceTheme.carbon,
    ]) {
      await tester.pumpWidget(
        FluentApp(
          home: SettingsCardTheme(
            appearance: appearance,
            child: const SettingsFormSection(
              children: [Text('One'), Text('Two')],
            ),
          ),
        ),
      );
      final glass = appearance != AppearanceTheme.carbon;
      expect(
        find.byType(GlassContainer),
        glass ? findsOneWidget : findsNothing,
      );
      expect(find.byType(G2Card), glass ? findsNothing : findsOneWidget);
      expect(find.text('Two'), findsOneWidget);
    }
  });

  testWidgets('Rhone changelog uses a blurred card and light headings', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      if (const StringCodec().decodeMessage(message) != 'CHANGELOG.md') {
        return null;
      }
      return const StringCodec().encodeMessage(
        '## [1.0]\n\n### Fixed\n\n${List.filled(60, '- Example').join('\n')}',
      );
    });
    addTearDown(() {
      messenger.setMockMessageHandler('flutter/assets', null);
      rootBundle.evict('CHANGELOG.md');
    });
    await tester.pumpWidget(
      FluentApp(
        theme: FluentThemeData(brightness: Brightness.dark),
        home: const SettingsCardTheme(
          appearance: AppearanceTheme.rhone,
          child: SettingsCard(child: ChangelogContent()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final markdown = find.byType(MarkdownBody);
    final style = tester.widget<MarkdownBody>(markdown).styleSheet!;
    final foreground = FluentTheme.of(tester.element(markdown))
        .resources
        .textFillColorPrimary;
    expect(foreground.computeLuminance(), greaterThan(0.9));
    expect(style.h2?.color, foreground);
    expect(style.h3?.color, foreground);
    expect(
      find.ancestor(of: markdown, matching: find.byType(GlassContainer)),
      findsOneWidget,
    );
    final reader = find.byKey(const ValueKey('changelog-scrollbar'));
    final controller = tester.widget<Scrollbar>(reader).controller!;
    controller.jumpTo(120);
    await tester.pump();
    final initialHeight = tester.getSize(reader).height;
    addTearDown(tester.view.resetPhysicalSize);
    for (final delta in [240.0, -180.0]) {
      tester.view.physicalSize =
          Size(800, 600 + delta) * tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
      expect(tester.getSize(reader).height, initialHeight + delta);
      expect(controller.offset, 120);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('tooltip trigger uses a hand cursor', (tester) async {
    await tester.pumpWidget(
      const FluentApp(
        home: Center(
          child: TipBox(message: 'Help', child: Text('Hover here')),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Hover here')));
    await tester.pump();
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.click,
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Help'), findsOneWidget);
  });

  testWidgets('settings switch cursor follows enabled state', (tester) async {
    var enabled = true;
    late StateSetter update;
    await tester.pumpWidget(
      FluentApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return Center(
              child: CardExpanderItem(
                heading: const Text('Setting'),
                trailing: ToggleSwitch(
                  key: const ValueKey('switch'),
                  checked: false,
                  onChanged: enabled ? (_) {} : null,
                ),
              ),
            );
          },
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('switch'))));
    await tester.pump();
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.click,
    );
    update(() => enabled = false);
    await tester.pump();
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.basic,
    );
  });

  testWidgets('every built-in background renders in either brightness', (
    tester,
  ) async {
    for (final theme in AppearanceTheme.available(macOS: true)) {
      for (final dark in [false, true]) {
        for (final content in [false, true]) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: AppearanceBackground(
                theme: theme,
                dark: dark,
                content: content,
                child: const SizedBox.expand(),
              ),
            ),
          );
          expect(
            tester.takeException(),
            isNull,
            reason: '$theme $dark $content',
          );
        }
      }
    }
  });

  testWidgets('starry night shares one scrim across shell and content', (
    tester,
  ) async {
    Widget background({required bool content}) => Directionality(
      textDirection: TextDirection.ltr,
      child: AppearanceBackground(
        theme: AppearanceTheme.starryNight,
        dark: true,
        content: content,
        child: const SizedBox.expand(),
      ),
    );
    await tester.pumpWidget(background(content: false));
    expect(find.byType(GalleryBackground), findsOneWidget);
    await tester.pumpWidget(background(content: true));
    expect(find.byType(GalleryBackground), findsNothing);
    expect(find.byType(DecoratedBox), findsNothing);
  });

  const gallery = [
    AppearanceTheme.veryPeri,
    AppearanceTheme.rhone,
    AppearanceTheme.waterLilies,
    AppearanceTheme.almondBlossom,
  ];
  for (final painting in [
    ...gallery,
    AppearanceTheme.starryNight,
    AppearanceTheme.impressionSunrise,
  ]) {
    testWidgets(
      '${painting.name} moves without shifting content and respects reduced motion',
      (tester) async {
        // Discard asset-bundle futures left by earlier fake-async tests.
        rootBundle.clear();
        final boundary = GlobalKey();
        const content = ValueKey('content');
        Widget scene(AppearanceTheme theme, {bool reduced = false}) =>
            Directionality(
              textDirection: TextDirection.ltr,
              child: MediaQuery(
                data: MediaQueryData(disableAnimations: reduced),
                child: RepaintBoundary(
                  key: boundary,
                  child: AppearanceBackground(
                    theme: theme,
                    dark: !theme.isFixedLight,
                    child: const Center(
                      child: SizedBox(key: content, width: 100, height: 42),
                    ),
                  ),
                ),
              ),
            );
        Future<Uint8List?> pixels() => tester.runAsync(() async {
          final box =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await box.toImage(pixelRatio: .5);
          try {
            return (await image.toByteData())!.buffer.asUint8List();
          } finally {
            image.dispose();
          }
        });
        await tester.pumpWidget(scene(AppearanceTheme.carbon));
        final original = tester.getRect(find.byKey(content));
        final paintingCanvas = find.descendant(
          of: find.byType(AnimatedPainting),
          matching: find.byType(CustomPaint),
        );
        await tester.pumpWidget(scene(painting));
        // The load delay and periodic repaint use the test clock, but shader
        // loading and the animation's Stopwatch require real elapsed time.
        await tester.pump(const Duration(milliseconds: 300));
        for (var i = 0; i < 100 && paintingCanvas.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(paintingCanvas, findsOneWidget);
        expect(tester.getRect(find.byKey(content)), original);
        final first = (await pixels())!;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 850)),
        );
        await tester.pump(const Duration(milliseconds: 40));
        final second = (await pixels())!;
        expect(listEquals(first, second), isFalse);
        if (gallery.contains(painting)) {
          // At 800 x 600 the river and pond extend well below the first card row.
          final y = painting == AppearanceTheme.almondBlossom ? 64 : 176;
          final start = y * 400 * 4;
          final end = start + 400 * 4 * 10;
          expect(
            listEquals(first.sublist(start, end), second.sublist(start, end)),
            isFalse,
          );
        } else if (painting == AppearanceTheme.impressionSunrise) {
          // 800 x 600 viewport at half resolution, cropped by 94 logical px.
          bool moved(int x, int y) {
            final index = (y * 400 + x) * 4;
            return !listEquals(
              first.sublist(index, index + 80),
              second.sublist(index, index + 80),
            );
          }

          expect(moved(96, 58), isTrue, reason: 'mist');
          expect(moved(232, 145), isTrue, reason: 'sunlight on water');
          expect(moved(182, 173), isFalse, reason: 'boat');
        } else {
          expect(
            listEquals(
              first.sublist(first.length ~/ 4 * 3),
              second.sublist(first.length ~/ 4 * 3),
            ),
            isTrue,
          );
        }
        await tester.pumpWidget(scene(painting, reduced: true));
        await tester.pumpAndSettle();
        expect(paintingCanvas, findsNothing);
        expect(tester.hasRunningAnimations, isFalse);
        expect(tester.getRect(find.byKey(content)), original);
        final reducedFirst = (await pixels())!;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(listEquals(reducedFirst, (await pixels())!), isTrue);
      },
    );
  }

  test('catalog hides macOS-only glass and resolves invalid stored values', () {
    expect(AppearanceTheme.available(macOS: true), hasLength(45));
    final other = AppearanceTheme.available(macOS: false);
    expect(other, hasLength(44));
    expect(other, isNot(contains(AppearanceTheme.frostedGlass)));
    final catalog = AppearanceTheme.available(macOS: true).toList();
    expect(catalog.take(8), [
      AppearanceTheme.carbon,
      AppearanceTheme.frostedGlass,
      ...gallery,
      AppearanceTheme.starryNight,
      AppearanceTheme.impressionSunrise,
    ]);
    expect(other.skip(1).take(4), gallery);
    expect(catalog.sublist(16, 22), [
      AppearanceTheme.orientalTianqing,
      AppearanceTheme.orientalRouge,
      AppearanceTheme.orientalBamboo,
      AppearanceTheme.orientalApricot,
      AppearanceTheme.orientalIndigo,
      AppearanceTheme.orientalLotus,
    ]);
    expect(catalog.sublist(22, 27), [
      AppearanceTheme.pantoneRoseSerenity,
      AppearanceTheme.pantonePeach,
      AppearanceTheme.pantonePeri,
      AppearanceTheme.pantoneMocha,
      AppearanceTheme.pantoneAqua,
    ]);
    expect(catalog[27], AppearanceTheme.candySolidMint);
    for (final theme in catalog.where(
      (t) => t.isPosterInspired || t.isOriental,
    )) {
      expect(theme.isFixedLight, isTrue);
      expect(theme.supportsMode, isFalse);
    }
    expect(
      AppearanceTheme.resolve('frostedGlass', macOS: false, legacyGlass: true),
      AppearanceTheme.carbon,
    );
    expect(
      AppearanceTheme.resolve('missing', macOS: true, legacyGlass: true),
      AppearanceTheme.carbon,
    );
    expect(AppearanceMode.system.isDark(Brightness.dark), isTrue);
    expect(AppearanceMode.system.isDark(Brightness.light), isFalse);
  });

  test(
    'theme and independent modes survive reopening in the same account',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      SharedPreferences.setMockInitialValues({
        'alice::shell_frosted_glass': true,
        'alice::dark_mode': false,
      });
      final storage = await SharedPreferences.getInstance();
      final prefs = PreferencesManager(storage, languageFallback: () => 'en');
      SettingsNotifier open([String? guid]) {
        final notifier = SettingsNotifier(
          prefs,
          FlyNarwhalSettings(storage),
          userGuid: guid,
        );
        addTearDown(notifier.dispose);
        return notifier;
      }

      final alice = open(' alice ');
      expect(alice.state.appearanceTheme, AppearanceTheme.frostedGlass);
      expect(alice.state.appearanceMode, AppearanceMode.light);
      await alice.setAppearanceMode(AppearanceMode.system);
      await alice.setAppearanceTheme(AppearanceTheme.carbon);
      await alice.setAppearanceMode(AppearanceMode.light);
      for (final theme in gallery) {
        await alice.setAppearanceTheme(theme);
        expect(open('alice').state.appearanceTheme, theme);
        expect(
          alice.state.appearanceMode,
          theme == AppearanceTheme.almondBlossom
              ? AppearanceMode.light
              : AppearanceMode.dark,
        );
      }
      await alice.setAppearanceTheme(AppearanceTheme.starryNight);
      expect(open('alice').state.appearanceTheme, AppearanceTheme.starryNight);
      expect(alice.state.appearanceMode, AppearanceMode.dark);
      await alice.setAppearanceTheme(AppearanceTheme.impressionSunrise);
      expect(
        open('alice').state.appearanceTheme,
        AppearanceTheme.impressionSunrise,
      );
      expect(alice.state.appearanceMode, AppearanceMode.light);
      await alice.setAppearanceTheme(AppearanceTheme.amethyst);
      await alice.setAppearanceMode(AppearanceMode.light);
      expect(alice.state.appearanceMode, AppearanceMode.dark);
      final reopened = open('alice');
      expect(reopened.state.appearanceTheme, AppearanceTheme.amethyst);
      expect(reopened.state.appearanceMode, AppearanceMode.dark);
      await reopened.setAppearanceTheme(AppearanceTheme.carbon);
      expect(reopened.state.appearanceMode, AppearanceMode.light);
      await reopened.setAppearanceTheme(AppearanceTheme.frostedGlass);
      expect(reopened.state.appearanceMode, AppearanceMode.system);
      await reopened.setAppearanceTheme(AppearanceTheme.morandiBlue);
      expect(reopened.state.appearanceMode, AppearanceMode.system);
      await reopened.setAppearanceMode(AppearanceMode.light);
      await reopened.setAppearanceTheme(AppearanceTheme.morandiRose);
      await reopened.setAppearanceMode(AppearanceMode.dark);
      await reopened.setAppearanceTheme(AppearanceTheme.candySolidMint);
      expect(reopened.state.appearanceMode, AppearanceMode.light);
      final restored = open('alice');
      expect(restored.state.appearanceTheme, AppearanceTheme.candySolidMint);
      await restored.setAppearanceTheme(AppearanceTheme.morandiBlue);
      expect(restored.state.appearanceMode, AppearanceMode.light);
      await restored.setAppearanceTheme(AppearanceTheme.morandiRose);
      expect(restored.state.appearanceMode, AppearanceMode.dark);
      await restored.setAppearanceTheme(AppearanceTheme.pantoneRoseSerenity);
      expect(restored.state.appearanceMode, AppearanceMode.light);
      expect(
        open('alice').state.appearanceTheme,
        AppearanceTheme.pantoneRoseSerenity,
      );
      expect(open('bob').state.appearanceTheme, AppearanceTheme.carbon);
      await open().setAppearanceTheme(AppearanceTheme.amethyst);
      expect(storage.containsKey('appearance_theme'), isFalse);
    },
  );

  test('custom theme is scoped and retains blur and tone', () async {
    SharedPreferences.setMockInitialValues({
      'alice::appearance_theme': 'custom',
      'alice::custom_theme_selected': 'first',
      'alice::custom_themes': '[{"id":"first","path":"/tmp/image.jpg","name":"image.jpg","blur":50,"mode":"system"}]',
    });
    final store = await SharedPreferences.getInstance();
    final prefs = PreferencesManager(store, languageFallback: () => 'en');
    SettingsNotifier open(String id) =>
        SettingsNotifier(prefs, FlyNarwhalSettings(store), userGuid: id);
    final alice = open('alice');
    addTearDown(alice.dispose);
    expect(alice.state.appearanceTheme, AppearanceTheme.custom);
    expect(alice.state.selectedCustom!.blur, 50);
    expect(alice.state.appearanceMode, AppearanceMode.system);
    await alice.setCustomBlur(85);
    await alice.setAppearanceMode(AppearanceMode.light);
    final reopened = open('alice');
    addTearDown(reopened.dispose);
    expect(reopened.state.selectedCustom!.blur, 85);
    expect(reopened.state.appearanceMode, AppearanceMode.light);
    final bob = open('bob');
    addTearDown(bob.dispose);
    expect(bob.state.customThemes, isEmpty);
    expect(bob.state.appearanceTheme, AppearanceTheme.carbon);
  });

  test('custom images retain independent settings and selection', () async {
    SharedPreferences.setMockInitialValues({
      'alice::appearance_theme': 'custom',
      'alice::custom_theme_selected': 'first',
      'alice::custom_themes':
          '[{"id":"first","path":"/tmp/first.jpg","name":"first.jpg"},'
          '{"id":"second","path":"/tmp/second.jpg","name":"second.jpg"}]',
    });
    final store = await SharedPreferences.getInstance();
    final prefs = PreferencesManager(store, languageFallback: () => 'en');
    final settings = SettingsNotifier(
      prefs,
      FlyNarwhalSettings(store),
      userGuid: 'alice',
    );
    addTearDown(settings.dispose);
    expect(settings.state.selectedCustom!.blur, 50);
    expect(settings.state.selectedCustom!.opacity, 50);
    expect(settings.state.appearanceMode, AppearanceMode.system);
    expect(settings.state.selectedCustom!.useGlass, isFalse);
    await settings.setCustomGlass(true);
    await settings.setCustomAccent(const Color(0xff123456));
    await settings.setCustomOpacity(20);
    await settings.setCustomBlur(5);
    await settings.setAppearanceMode(AppearanceMode.dark);
    await settings.selectCustomTheme('second');
    expect(settings.state.selectedCustom!.blur, 50);
    expect(settings.state.selectedCustom!.opacity, 50);
    expect(settings.state.appearanceMode, AppearanceMode.system);
    await settings.setCustomOpacity(80);
    await settings.setAppearanceMode(AppearanceMode.light);
    await settings.selectCustomTheme('first');
    expect(settings.state.selectedCustom!.blur, 5);
    expect(settings.state.appearanceMode, AppearanceMode.dark);
    final reopened = SettingsNotifier(
      prefs,
      FlyNarwhalSettings(store),
      userGuid: 'alice',
    );
    addTearDown(reopened.dispose);
    expect(reopened.state.selectedCustomId, 'first');
    expect(reopened.state.selectedCustom!.blur, 5);
    expect(reopened.state.selectedCustom!.opacity, 20);
    expect(reopened.state.selectedCustom!.useGlass, isTrue);
    expect(reopened.state.selectedCustom!.accent, const Color(0xff123456));
    expect(reopened.state.appearanceMode, AppearanceMode.dark);
    await reopened.selectCustomTheme('second');
    expect(reopened.state.selectedCustom!.useGlass, isFalse);
    expect(reopened.state.selectedCustom!.accent, isNull);
    expect(reopened.state.selectedCustom!.opacity, 80);
    expect(reopened.state.appearanceMode, AppearanceMode.light);
  });

  for (final brightness in Brightness.values) {
    testWidgets('custom glass and accent controls in $brightness', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'alice::appearance_theme': 'custom',
        'alice::custom_theme_selected': 'first',
        'alice::custom_themes':
            '[{"id":"first","path":"/tmp/first.jpg","name":"same.jpg"},'
            '{"id":"second","path":"/tmp/second.jpg","name":"same.jpg"}]',
      });
      final store = await SharedPreferences.getInstance();
      final prefs = PreferencesManager(store, languageFallback: () => 'en');
      SettingsNotifier open() =>
          SettingsNotifier(prefs, FlyNarwhalSettings(store), userGuid: 'alice');
      final settings = open();
      addTearDown(settings.dispose);
      Future<void> render() => tester.pumpWidget(
        FluentApp(
          theme: FluentThemeData(brightness: brightness),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => OverlayGlass(
            palette: settings.state.selectedCustom!.useGlass
                ? PaintingGlass.custom(Colors.blue.normal)
                : null,
            child: child!,
          ),
          home: SingleChildScrollView(
            child: AppearanceThemePicker(
              settings: settings.state,
              enabled: true,
              onThemeChanged: (_) {},
              onModeChanged: (_) {},
              onAddImages: (_) async {},
              onSelectImage: (_) => fail('Delete must not select the card'),
              onDeleteImage: settings.deleteCustomTheme,
              onGlassChanged: settings.setCustomGlass,
              onAccentChanged: settings.setCustomAccent,
              onBlurChanged: (_) {},
              onOpacityChanged: (_) {},
              onLiquidGlassTintChanged: (_) {},
            ),
          ),
        ),
      );

      await render();
      await tester.pumpAndSettle();
      final toggle = find.byKey(const ValueKey('settings-custom-glass'));
      final tint = find.byKey(const ValueKey('settings-liquid-glass-tint-row'));
      expect(tint, findsNothing);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        pointer: 1,
      );
      await mouse.addPointer();
      addTearDown(mouse.removePointer);
      Future<void> expectHand(Finder target) async {
        await mouse.moveTo(tester.getCenter(target));
        await tester.pumpAndSettle();
        expect(
          tester.binding.mouseTracker.debugDeviceActiveCursor(1),
          SystemMouseCursors.click,
          reason: target.toString(),
        );
      }

      final accent = find.byKey(const ValueKey('settings-custom-accent'));
      await tester.ensureVisible(accent);
      await tester.pumpAndSettle();
      await tester.tap(accent);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ColorPicker>(find.byType(ColorPicker)).isHexInputVisible,
        isFalse,
      );
      expect(find.byType(SettingsGlassTextBox), findsNothing);
      final tabs = find.byKey(const ValueKey('settings-accent-tabs'));
      Future<void> selectTab(double x) async {
        final rect = tester.getRect(tabs);
        await tester.tapAt(Offset(rect.left + x * rect.width, rect.center.dy));
        await tester.pumpAndSettle();
      }

      await selectTab(.75);
      expect(find.byType(DropDownButton), findsOneWidget);
      expect(find.byType(SettingsGlassTextBox), findsNothing);
      expect(find.byType(Slider), findsNWidgets(3));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await expectHand(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await render();
      await tester.pumpAndSettle();
      expect(tint, findsOneWidget);
      final button = find.byKey(const ValueKey('settings-custom-accent'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await expectHand(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog<bool>), findsOneWidget);
      expect(find.byType(DialogGlass), findsOneWidget);
      await expectHand(find.byType(ColorPicker));
      await expectHand(
        find.byKey(const ValueKey('settings-accent-confirm')).first,
      );
      expect(
        tester.widget<ColorPicker>(find.byType(ColorPicker)).isHexInputVisible,
        isFalse,
      );
      final tabBounds = tester.getRect(tabs);
      final hexBounds = tester.getRect(
        find.byKey(const ValueKey('settings-accent-field-3')),
      );
      expect(find.byType(SettingsGlassTextBox), findsOneWidget);
      await selectTab(.75);
      await tester.pumpAndSettle();
      expect(tester.getRect(tabs), tabBounds);
      expect(
        tester.getRect(find.byKey(const ValueKey('settings-accent-field-3'))),
        hexBounds,
      );
      final red = find.byKey(const ValueKey('settings-accent-slider-0'));
      await tester.dragFrom(
        tester.getRect(red).centerLeft + const Offset(12, 0),
        const Offset(80, 0),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextBox>(
              find.byKey(const ValueKey('settings-accent-field-0')),
            )
            .controller!
            .text,
        isNot('0'),
      );
      expect(find.byType(SettingsGlassTextBox), findsNWidgets(4));
      final mode = find.byType(GlassDropDownButton);
      expect(mode, findsOneWidget);
      Finder field(int index) =>
          find.byKey(ValueKey('settings-accent-field-$index'));
      await tester.ensureVisible(field(3));
      await tester.pumpAndSettle();
      await tester.enterText(field(3), '#FF0000');
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(field(0)).controller!.text, '255');
      await tester.enterText(field(1), '255');
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(field(3)).controller!.text, '#FFFF00');
      await tester.tap(mode);
      await tester.pumpAndSettle();
      final trigger = tester.getRect(mode);
      final menu = tester.getRect(find.byType(GlassMenuFlyout));
      expect(menu.left, closeTo(trigger.left, 0.5));
      expect(menu.right, closeTo(trigger.right, 0.5));
      final selected = find.descendant(of: mode, matching: find.text('RGB'));
      double textStart(Finder label) {
        final paragraph = tester.renderObject<RenderParagraph>(label);
        final first = paragraph
            .getBoxesForSelection(
              const TextSelection(baseOffset: 0, extentOffset: 1),
            )
            .first;
        return paragraph.localToGlobal(Offset(first.left, first.top)).dx;
      }

      final start = textStart(selected);
      for (final label in ['RGB', 'HSV']) {
        final item = find.descendant(
          of: find.byType(GlassMenuFlyout),
          matching: find.text(label),
        );
        expect(textStart(item), closeTo(start, 0.6));
      }
      for (var i = 0; i < 3; i++) {
        final input = tester.getRect(field(i));
        final editor = find.descendant(
          of: field(i),
          matching: find.byType(EditableText),
        );
        expect(tester.getTopLeft(editor).dx, closeTo(start, 0.5));
        expect(input.left, closeTo(trigger.left, 0.5));
        expect(input.right, closeTo(trigger.right, 0.5));
      }
      await tester.tap(find.text('HSV'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(field(0)).controller!.text, '60');
      await tester.enterText(field(0), '120');
      await tester.pumpAndSettle();
      expect(tester.widget<TextBox>(field(3)).controller!.text, '#00FF00');
      await selectTab(.25);
      expect(
        tester.widget<ColorPicker>(find.byType(ColorPicker)).color.toARGB32(),
        0xff00ff00,
      );
      tester
          .widget<ColorPicker>(find.byType(ColorPicker))
          .onChanged(const Color(0xffabcdef));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ColorPicker), findsNothing);
      expect(settings.state.selectedCustom!.accent, isNull);
      await tester.tap(button);
      await tester.pumpAndSettle();
      tester
          .widget<ColorPicker>(find.byType(ColorPicker))
          .onChanged(const Color(0xff123456));
      await tester.pumpAndSettle();
      if (brightness == Brightness.light) {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      } else {
        await tester.tap(
          find.byKey(const ValueKey('settings-accent-confirm')).first,
        );
      }
      await tester.pumpAndSettle();
      await render();
      await tester.pumpAndSettle();
      expect(find.text('#123456'), findsOneWidget);
    });

    testWidgets('hover deletes only the targeted custom theme in $brightness', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        'alice::appearance_theme': 'custom',
        'alice::custom_theme_selected': 'first',
        'alice::custom_themes':
            '[{"id":"first","path":"/tmp/first.jpg","name":"same.jpg"},'
            '{"id":"second","path":"/tmp/second.jpg","name":"same.jpg"}]',
      });
      final store = await SharedPreferences.getInstance();
      final prefs = PreferencesManager(store, languageFallback: () => 'en');
      SettingsNotifier open() =>
          SettingsNotifier(prefs, FlyNarwhalSettings(store), userGuid: 'alice');
      final settings = open();
      addTearDown(settings.dispose);
      await tester.pumpWidget(
        FluentApp(
          theme: FluentThemeData(brightness: brightness),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SingleChildScrollView(
            child: AppearanceThemePicker(
              settings: settings.state,
              enabled: true,
              onThemeChanged: (_) {},
              onModeChanged: (_) {},
              onAddImages: (_) async {},
              onSelectImage: (_) => fail('Delete must not select the card'),
              onDeleteImage: settings.deleteCustomTheme,
              onGlassChanged: (_) {},
              onAccentChanged: (_) {},
              onBlurChanged: (_) {},
              onOpacityChanged: (_) {},
              onLiquidGlassTintChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      final second = find.byKey(const ValueKey('settings-custom-image-second'));
      final trash = find.byKey(const ValueKey('settings-custom-delete-second'));
      await tester.ensureVisible(second);
      await tester.pumpAndSettle();
      expect(trash, findsNothing);
      await mouse.moveTo(tester.getCenter(second));
      await tester.pumpAndSettle();
      expect(tester.widget(trash), isA<GlassButton>());
      final icon = tester.widget<Icon>(
        find.descendant(of: trash, matching: find.byIcon(FluentIcons.delete)),
      );
      expect(
        icon.color,
        brightness == Brightness.dark ? Colors.white : Colors.black,
      );
      expect(
        find.byKey(const ValueKey('settings-custom-delete-first')),
        findsNothing,
      );
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(trash, findsNothing);
      await mouse.moveTo(tester.getCenter(second));
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(trash));
      await tester.tap(trash);
      await tester.pumpAndSettle();
      expect(settings.state.customThemes.single.id, 'first');
      expect(settings.state.selectedCustomId, 'first');
      expect(settings.state.appearanceTheme, AppearanceTheme.custom);
      await settings.deleteCustomTheme('first');
      final reopened = open();
      addTearDown(reopened.dispose);
      expect(reopened.state.customThemes, isEmpty);
      expect(reopened.state.appearanceTheme, AppearanceTheme.carbon);
      expect(reopened.state.selectedCustomId, isNull);
    });
  }
  testWidgets(
    'non-macOS settings show no glass card and hide modes for dark themes',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        const settings = SettingsState(
          followSystemTheme: true,
          darkMode: false,
          navigationDisplayMode: 'LeftCompact',
          uiFontScale: 'default',
          language: 'en',
          flyNarwhalServerEnabled: false,
          flyNarwhalServerBaseUrl: '',
          hasFlyNarwhalAuthCode: false,
        );
        var current = settings;
        await tester.pumpWidget(
          FluentApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: StatefulBuilder(
              builder: (context, setState) => SingleChildScrollView(
                child: AppearanceThemePicker(
                  settings: current,
                  enabled: true,
                  onThemeChanged: (theme) => setState(
                    () => current = current.copyWith(appearanceTheme: theme),
                  ),
                  onModeChanged: (mode) => setState(
                    () => current = current.copyWith(carbonMode: mode),
                  ),
                  onAddImages: (_) async {},
                  onSelectImage: (_) {},
                  onDeleteImage: (_) {},
                  onGlassChanged: (_) {},
                  onAccentChanged: (_) {},
                  onBlurChanged: (_) {},
                  onOpacityChanged: (_) {},
                  onLiquidGlassTintChanged: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        for (final key in [
          'settings-appearance-theme-carbon',
          'settings-theme-page-next',
          'settings-custom-add',
        ]) {
          final target = find.byKey(ValueKey(key));
          await tester.ensureVisible(target);
          await mouse.moveTo(tester.getCenter(target));
          await tester.pump();
          expect(
            RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
            SystemMouseCursors.click,
            reason: key,
          );
        }
        expect(
          find.byKey(const ValueKey('settings-appearance-theme-frostedGlass')),
          findsNothing,
        );
        final slider = find.byKey(
          const ValueKey('settings-appearance-mode-slider'),
        );
        await tester.ensureVisible(slider);
        final l10n = AppLocalizations.of(tester.element(slider));
        final labels = {
          AppearanceMode.light: l10n.settingsAppearanceLight,
          AppearanceMode.dark: l10n.settingsAppearanceDark,
          AppearanceMode.system: l10n.settingsAppearanceFollowSystem,
        };
        for (final entry in labels.entries) {
          await tester.tap(
            find.descendant(of: slider, matching: find.text(entry.value)),
          );
          await tester.pumpAndSettle();
          expect(current.appearanceMode, entry.key);
        }
        final night = find.byKey(
          const ValueKey('settings-appearance-theme-starryNight'),
        );
        final grid = find
            .descendant(
              of: find.byType(AppearanceThemePicker),
              matching: find.byType(Wrap),
            )
            .first;
        await tester.ensureVisible(find.byType(AppearanceThemePicker));
        await tester.pumpAndSettle();
        final before = tester.getRect(grid);
        for (final theme in gallery) {
          await tester.tap(
            find.byKey(ValueKey('settings-appearance-theme-${theme.name}')),
          );
          await tester.pumpAndSettle();
          expect(current.appearanceTheme, theme);
          if (theme == AppearanceTheme.veryPeri) {
            expect(current.appearanceMode, AppearanceMode.dark);
            expect(
              find.byKey(const ValueKey('settings-custom-blur-row')),
              findsNothing,
            );
            expect(
              find.byKey(const ValueKey('settings-custom-opacity-row')),
              findsNothing,
            );
          }
          expect(tester.getRect(grid), before);
        }
        await tester.tap(night);
        await tester.pumpAndSettle();
        expect(current.appearanceTheme, AppearanceTheme.starryNight);
        expect(find.text('Fixed colors'), findsOneWidget);
        expect(tester.getRect(grid), before);
        expect(
          find.byKey(const ValueKey('settings-appearance-mode')),
          findsNothing,
        );
        await tester.tap(
          find.byKey(
            const ValueKey('settings-appearance-theme-impressionSunrise'),
          ),
        );
        await tester.pumpAndSettle();
        expect(current.appearanceTheme, AppearanceTheme.impressionSunrise);
        expect(current.appearanceMode, AppearanceMode.light);
        expect(tester.getRect(grid), before);
        expect(
          find.byKey(const ValueKey('settings-appearance-mode')),
          findsNothing,
        );
        for (var i = 0; i < 2; i++) {
          final next = find.byKey(const ValueKey('settings-theme-page-next'));
          await tester.ensureVisible(next);
          await tester.tap(next);
          await tester.pumpAndSettle();
        }
        final amber = find.byKey(
          const ValueKey('settings-appearance-theme-amber'),
        );
        await tester.ensureVisible(amber);
        await tester.tap(amber);
        await tester.pumpAndSettle();
        expect(current.appearanceMode, AppearanceMode.dark);
        expect(
          find.byKey(const ValueKey('settings-appearance-mode')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  test('liquid glass tint is scoped per account and clamped', () async {
    SharedPreferences.setMockInitialValues({
      'alice::liquid_glass_tint': 'not-a-number',
    });
    final store = await SharedPreferences.getInstance();
    final prefs = PreferencesManager(store, languageFallback: () => 'en');
    SettingsNotifier open(String id) {
      final notifier = SettingsNotifier(
        prefs,
        FlyNarwhalSettings(store),
        userGuid: id,
      );
      addTearDown(notifier.dispose);
      return notifier;
    }

    final alice = open('alice');
    expect(alice.state.liquidGlassTint, LiquidGlassTint.standard);
    await alice.setLiquidGlassTint(.82);
    expect(alice.state.liquidGlassTint, closeTo(.82, 1e-9));
    expect(open('alice').state.liquidGlassTint, closeTo(.82, 1e-9));
    expect(open('bob').state.liquidGlassTint, LiquidGlassTint.standard);
    await alice.setLiquidGlassTint(4);
    expect(alice.state.liquidGlassTint, LiquidGlassTint.tinted);
    await alice.setLiquidGlassTint(-2);
    expect(alice.state.liquidGlassTint, LiquidGlassTint.clear);
  });

  testWidgets(
    'liquid glass tint slider appears only for the four painting themes',
    (tester) async {
      const settings = SettingsState(
        followSystemTheme: true,
        darkMode: true,
        navigationDisplayMode: 'LeftCompact',
        uiFontScale: 'default',
        language: 'en',
        flyNarwhalServerEnabled: false,
        flyNarwhalServerBaseUrl: '',
        hasFlyNarwhalAuthCode: false,
        appearanceTheme: AppearanceTheme.rhone,
      );
      var current = settings;
      var enabled = true;
      final updates = <double>[];
      await tester.pumpWidget(
        FluentApp(
          theme: FluentThemeData(brightness: Brightness.dark),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: AppearanceThemePicker(
                settings: current,
                enabled: enabled,
                onThemeChanged: (theme) => setState(
                  () => current = current.copyWith(appearanceTheme: theme),
                ),
                onModeChanged: (mode) => setState(
                  () => current = current.copyWith(carbonMode: mode),
                ),
                onAddImages: (_) async {},
                onSelectImage: (_) {},
                onDeleteImage: (_) {},
                onGlassChanged: (_) {},
                onAccentChanged: (_) {},
                onBlurChanged: (_) {},
                onOpacityChanged: (_) {},
                onLiquidGlassTintChanged: (value) {
                  updates.add(value);
                  setState(
                    () => current = current.copyWith(liquidGlassTint: value),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      const row = ValueKey('settings-liquid-glass-tint-row');
      const slider = ValueKey('settings-liquid-glass-tint');
      expect(find.byKey(row), findsOneWidget);
      expect(find.text('Liquid Glass'), findsOneWidget);
      tester.widget<SettingsGlassSlider>(find.byKey(slider)).onChanged!(.85);
      await tester.pump();
      expect(updates, [.85]);
      expect(current.liquidGlassTint, .85);

      for (final theme in [
        AppearanceTheme.veryPeri,
        AppearanceTheme.waterLilies,
        AppearanceTheme.starryNight,
      ]) {
        await tester.tap(
          find.byKey(ValueKey('settings-appearance-theme-${theme.name}')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(row), findsOneWidget, reason: theme.name);
      }
      await tester.tap(
        find.byKey(const ValueKey('settings-appearance-theme-almondBlossom')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(row), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('settings-appearance-theme-rhone')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(row), findsOneWidget);
      enabled = false;
      await tester.pumpWidget(
        FluentApp(
          key: UniqueKey(),
          theme: FluentThemeData(brightness: Brightness.dark),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SingleChildScrollView(
            child: AppearanceThemePicker(
              settings: current,
              enabled: false,
              onThemeChanged: (_) {},
              onModeChanged: (_) {},
              onAddImages: (_) async {},
              onSelectImage: (_) {},
              onDeleteImage: (_) {},
              onGlassChanged: (_) {},
              onAccentChanged: (_) {},
              onBlurChanged: (_) {},
              onOpacityChanged: (_) {},
              onLiquidGlassTintChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<SettingsGlassSlider>(find.byKey(slider)).onChanged,
        isNull,
      );
    },
  );
}
