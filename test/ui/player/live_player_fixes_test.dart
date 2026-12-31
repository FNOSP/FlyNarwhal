import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/features/player/live_player_screen.dart';

void main() {
  group('LivePlayerTopBar', () {
    Widget buildHarness({
      required String title,
      bool showLiveMeta = true,
      Widget? debugButton,
    }) {
      return FluentApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...FluentLocalizations.localizationsDelegates,
        ],
        supportedLocales: const [Locale('zh'), Locale('en')],
        locale: const Locale('zh'),
        home: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LivePlayerTopBar(
                title: title,
                liveBadgeText: '直播中',
                showLiveMeta: showLiveMeta,
                isMacOS: false,
                needsTrafficLightInset: false,
                backButton: const SizedBox(
                  key: ValueKey('live-back-button'),
                  width: 34,
                  height: 34,
                ),
                debugButton: debugButton,
              ),
            ),
          ],
        ),
      );
    }

    testWidgets(
      'pins minimize, maximize, and close buttons to top-right on Linux',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        await tester.binding.setSurfaceSize(const Size(1280, 720));
        addTearDown(() async {
          debugDefaultTargetPlatformOverride = null;
          await tester.binding.setSurfaceSize(null);
        });

        await tester.pumpWidget(buildHarness(title: 'CCTV-1'));
        await tester.pump();

        final backRect =
            tester.getRect(find.byKey(const ValueKey('live-back-button')));
        final badgeRect =
            tester.getRect(find.byKey(const ValueKey('live-status-badge')));
        final pinRect = tester.getRect(
          find.byKey(const ValueKey('live-window-caption-pin-button')),
        );
        final minimizeRect = tester.getRect(
          find.byKey(const ValueKey('live-window-minimize-button')),
        );
        final maximizeRect = tester.getRect(
          find.byKey(const ValueKey('live-window-maximize-button')),
        );
        final closeRect = tester.getRect(
          find.byKey(const ValueKey('live-window-close-button')),
        );

        // Close button sits flush against the 16px right inset of the 1280px window.
        expect(closeRect.right, closeTo(1280 - 16, 1.0));
        // Order from left to right: back -> badge -> ... -> pin -> min -> max -> close.
        expect(backRect.left, closeTo(16, 1.0));
        expect(badgeRect.right, lessThan(400));
        expect(pinRect.left, greaterThan(1000));
        expect(pinRect.right, lessThan(minimizeRect.left));
        expect(minimizeRect.center.dx, lessThan(maximizeRect.center.dx));
        expect(maximizeRect.center.dx, lessThan(closeRect.center.dx));
        // All top-bar controls stay near the top edge.
        expect(closeRect.top, lessThan(20));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'keeps window caption controls anchored at top-right with very long title',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        await tester.binding.setSurfaceSize(const Size(960, 540));
        addTearDown(() async {
          debugDefaultTargetPlatformOverride = null;
          await tester.binding.setSurfaceSize(null);
        });

        await tester.pumpWidget(
          buildHarness(
            title: '超长测试电视频道名称' * 12,
          ),
        );
        await tester.pump();

        final closeRect = tester.getRect(
          find.byKey(const ValueKey('live-window-close-button')),
        );
        expect(closeRect.right, closeTo(960 - 16, 1.0));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders top-right caption controls during loading/pre-initialized state',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        await tester.binding.setSurfaceSize(const Size(1000, 600));
        addTearDown(() async {
          debugDefaultTargetPlatformOverride = null;
          await tester.binding.setSurfaceSize(null);
        });

        await tester.pumpWidget(
          buildHarness(title: '', showLiveMeta: false),
        );
        await tester.pump();

        expect(find.byKey(const ValueKey('live-status-badge')), findsNothing);
        final closeRect = tester.getRect(
          find.byKey(const ValueKey('live-window-close-button')),
        );
        expect(closeRect.right, closeTo(1000 - 16, 1.0));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'keeps debug button between pin and window caption controls anchored at top-right',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        await tester.binding.setSurfaceSize(const Size(1280, 720));
        addTearDown(() async {
          debugDefaultTargetPlatformOverride = null;
          await tester.binding.setSurfaceSize(null);
        });

        await tester.pumpWidget(
          buildHarness(
            title: 'CCTV-1',
            debugButton: const SizedBox(
              key: ValueKey('live-debug-overlay-button'),
              width: 34,
              height: 34,
            ),
          ),
        );
        await tester.pump();

        final pinRect = tester.getRect(
          find.byKey(const ValueKey('live-window-caption-pin-button')),
        );
        final debugRect = tester.getRect(
          find.byKey(const ValueKey('live-debug-overlay-button')),
        );
        final minimizeRect = tester.getRect(
          find.byKey(const ValueKey('live-window-minimize-button')),
        );
        final closeRect = tester.getRect(
          find.byKey(const ValueKey('live-window-close-button')),
        );

        expect(pinRect.right, lessThan(debugRect.left));
        expect(debugRect.right, lessThan(minimizeRect.left));
        expect(closeRect.right, closeTo(1280 - 16, 1.0));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
