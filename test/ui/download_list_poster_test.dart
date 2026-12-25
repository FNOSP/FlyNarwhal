import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/features/downloads/download_list_poster.dart';

// 1x1 transparent PNG.
const _transparentPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

Widget _app(Widget child) {
  return FluentApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Center(child: child),
  );
}

void main() {
  setUp(() {
    // Hover highlights are only reported in traditional highlight mode; the
    // widget test environment defaults to touch, which disables them.
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
  });
  tearDown(() {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
  });

  testWidgets('renders a 16:9 poster with the resolution badge', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const DownloadListPoster(quality: '1080p')));
    await tester.pumpAndSettle();

    final size = tester.getSize(find.byType(DownloadListPoster));
    expect(size.width, 104);
    expect(size.width / size.height, closeTo(16 / 9, 0.01));
    expect(find.text('1080p'), findsOneWidget);
    // No score is ever rendered.
    expect(find.textContaining('.'), findsNothing);
  });

  testWidgets('uses the downloaded local cover file when it exists', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('download-poster-test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/poster.png')
      ..writeAsBytesSync(base64Decode(_transparentPngBase64));

    await tester.pumpWidget(
      _app(
        DownloadListPoster(
          quality: '4k',
          localPosterPath: file.path,
          remotePosterPath: '/remote/poster.jpg',
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('4k'), findsOneWidget);
  });

  testWidgets(
    'shows overlay and hides badge when row hover is active, then plays on tap',
    (tester) async {
      var taps = 0;
      Widget poster({required bool hovered}) => _app(
        DownloadListPoster(
          quality: '4k',
          showHoverOverlay: hovered,
          onPlayTap: (_) => taps++,
        ),
      );
      await tester.pumpWidget(poster(hovered: false));
      await tester.pumpAndSettle();

      final playIcon = find.byWidgetPredicate(
        (widget) =>
            widget is SvgPicture &&
            widget.bytesLoader is SvgAssetLoader &&
            (widget.bytesLoader as SvgAssetLoader).assetName ==
                'assets/images/play_circle.svg',
      );
      expect(playIcon, findsOneWidget);
      double playOpacity() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(of: playIcon, matching: find.byType(AnimatedOpacity))
                .first,
          )
          .opacity;
      double badgeOpacity() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.text('4k'),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;
      expect(playOpacity(), 0);
      expect(badgeOpacity(), 1);

      await tester.pumpWidget(poster(hovered: true));
      await tester.pumpAndSettle();
      expect(playOpacity(), 1);
      expect(badgeOpacity(), 0);
      await tester.tap(find.byType(DownloadListPoster));
      await tester.pump();
      expect(taps, 1);
    },
  );

  testWidgets('hovering the poster alone does not show the overlay', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(DownloadListPoster(quality: '4k', onPlayTap: (_) {})),
    );
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(DownloadListPoster)));
    await tester.pumpAndSettle();

    final playIcon = find.byWidgetPredicate(
      (widget) =>
          widget is SvgPicture &&
          widget.bytesLoader is SvgAssetLoader &&
          (widget.bytesLoader as SvgAssetLoader).assetName ==
              'assets/images/play_circle.svg',
    );
    final opacity = tester
        .widget<AnimatedOpacity>(
          find
              .ancestor(of: playIcon, matching: find.byType(AnimatedOpacity))
              .first,
        )
        .opacity;
    expect(opacity, 0);
    expect(find.text('4k'), findsOneWidget);
  });

  testWidgets('no play button or tap affordance without onPlayTap', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const DownloadListPoster(quality: '4k')));
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(DownloadListPoster)));
    await tester.pumpAndSettle();

    expect(find.byType(SvgPicture), findsNothing);
  });
}
