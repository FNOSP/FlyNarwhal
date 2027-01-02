import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/models/player_models.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/features/player/controllers/low_bandwidth_suggestion_policy.dart';
import 'package:fly_narwhal/ui/features/player/widgets/low_bandwidth_quality_toast.dart';
import 'package:fly_narwhal/ui/shared/toast.dart';

void main() {
  Widget buildApp(ProviderContainer container) => UncontrolledProviderScope(
    container: container,
    child: FluentApp(
      theme: FluentThemeData(brightness: Brightness.dark),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: Color(0xFF000000))),
          ToastHost(),
        ],
      ),
    ),
  );

  testWidgets(
    'plain text toast stays click-through while interactive receives taps',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(buildApp(container));

      final manager = container.read(toastManagerProvider.notifier);
      var tapped = 0;

      manager.showToast('Plain message');
      manager.showToast(
        'Interactive message',
        duration: const Duration(seconds: 20),
        contentBuilder: (context, dismiss) => GestureDetector(
          key: const Key('test-toast-action'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            tapped++;
            dismiss();
          },
          child: const Text('Clickable action'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final ignorePointers = tester.widgetList<IgnorePointer>(
        find.byType(IgnorePointer),
      );
      expect(
        ignorePointers.any((w) => w.ignoring == true),
        isTrue,
        reason: 'Plain text toast must remain click-through',
      );
      expect(
        ignorePointers.any((w) => w.ignoring == false),
        isTrue,
        reason: 'Interactive toast must accept pointer events',
      );

      await tester.tap(find.byKey(const Key('test-toast-action')));
      await tester.pump();
      expect(tapped, 1);

      // Let dismiss reverse animation finish.
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.text('Clickable action'), findsNothing);
      expect(find.text('Plain message'), findsOneWidget);

      // Plain message auto-dismisses on its default 2s lifetime.
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Plain message'), findsNothing);
    },
  );

  testWidgets(
    'interactive toast outlives default 2s and pause-on-hover works',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(buildApp(container));

      container
          .read(toastManagerProvider.notifier)
          .showToast(
            'Long toast',
            duration: const Duration(seconds: 20),
            contentBuilder: (context, dismiss) =>
                const Text('Long action body'),
          );
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Long action body'), findsOneWidget);

      // Hover over the toast -> timer is cancelled and stays alive.
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(tester.getCenter(find.text('Long action body')));
      await tester.pump(const Duration(seconds: 25));
      expect(find.text('Long action body'), findsOneWidget);

      // Moving mouse away reschedules dismissal.
      await gesture.moveTo(const Offset(5, 5));
      await tester.pump(const Duration(seconds: 21));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Long action body'), findsNothing);
    },
  );

  testWidgets(
    'low-bandwidth suggestion widget renders blue clickable resolution',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(buildApp(container));

      final quality = QualityResponse(bitrate: 1000000, resolution: '720');
      var selectCount = 0;
      final suggestion = LowBandwidthQualitySuggestion(
        quality: quality,
        measuredBytesPerSecond: 350000,
        sourceBitrateBps: 35546126,
      );

      container
          .read(toastManagerProvider.notifier)
          .showToast(
            'fallback text',
            style: ToastStyle.fluent,
            type: ToastType.info,
            duration: const Duration(seconds: 20),
            category: 'low-bandwidth-quality-suggestion',
            coalesce: true,
            contentBuilder: (context, dismiss) =>
                LowBandwidthQualityToastContent(
                  suggestion: suggestion,
                  onDismiss: dismiss,
                  onSelect: () async {
                    selectCount++;
                  },
                ),
          );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final actionFinder = find.byKey(
        LowBandwidthQualityToastContent.actionKey,
      );
      expect(actionFinder, findsOneWidget);
      final resolutionText = tester.widget<Text>(
        find.descendant(of: actionFinder, matching: find.byType(Text)),
      );
      expect(resolutionText.data, '720p');
      final richText = tester.widget<Text>(
        find.ancestor(of: actionFinder, matching: find.byType(Text)).first,
      );
      final plain = richText.textSpan?.toPlainText() ?? '';
      expect(plain, contains('与 NAS 的连接网速较慢，建议切换至'));
      expect(plain, contains('清晰度'));
      expect(plain, isNot(contains('Mbps')));
      expect(
        resolutionText.style?.color,
        LowBandwidthQualityToastContent.linkColor,
      );
      expect(selectCount, 0);

      await tester.tap(actionFinder);
      await tester.pump();
      expect(selectCount, 1);
      // Toast dismissed immediately on tap.
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(actionFinder, findsNothing);
    },
  );

  test('removeCategory removes matching toasts only', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final manager = container.read(toastManagerProvider.notifier);
    manager.showToast('keep me');
    manager.showToast('remove me', category: 'target', coalesce: true);
    manager.showToast('remove me too', category: 'target', coalesce: true);

    manager.removeCategory('target');
    final remaining = container.read(toastManagerProvider);
    expect(remaining.length, 1);
    expect(remaining.single.message, 'keep me');
  });
}
