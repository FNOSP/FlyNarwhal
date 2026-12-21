import 'package:fly_narwhal/ui/shared/metadata_icon.dart';

import 'dart:ui' show PointerDeviceKind;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/metadata.dart';
import 'package:fly_narwhal/ui/shared/metadata_credits.dart';

Finder _personPlaceholder() => find.byWidgetPredicate((widget) {
  if (widget is! Image || widget.image is! AssetImage) return false;
  final name = (widget.image as AssetImage).assetName;
  return name == 'assets/images/person_placeholder_light.png' ||
      name == 'assets/images/person_placeholder_dark.png';
});

void main() {
  Future<void> mount(
    WidgetTester tester, {
    bool disabled = false,
    int count = 2,
  }) async {
    var credits = <Map<String, dynamic>>[
      {
        'name': 'Alice',
        'person_guid': 'a',
        'job': 'Actor',
        'role': 'Hero',
        'order': 0,
      },
      {
        'name': 'Bob',
        'person_guid': 'b',
        'job': 'Director',
        'role': '',
        'order': 1,
      },
      for (var i = 2; i < count; i++)
        {'name': 'Extra $i', 'person_guid': 'p$i', 'job': 'Actor', 'order': i},
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          metadataPeopleProvider.overrideWith((ref, query) async => []),
        ],
        child: FluentApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: StatefulBuilder(
            builder: (context, setState) => ScaffoldPage(
              content: SingleChildScrollView(
                child: MetadataCredits(
                  credits: credits,
                  jobs: const ['Actor', 'Director'],
                  disabled: disabled,
                  onChanged: (value) => setState(() => credits = value),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'avatar drag auto-scrolls and keeps a stationary pointer over its destination',
    (tester) async {
      await mount(tester, count: 25);
      final start = tester.getCenter(_personPlaceholder().first);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: start);
      await mouse.down(start);
      final view = tester.getRect(find.byType(SingleChildScrollView).first);
      final end = Offset(start.dx, view.bottom - 20);
      await mouse.moveTo(end);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 200));
      final scroller = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(scroller.position.pixels, greaterThan(100));
      await mouse.up();
      await tester.pumpAndSettle();
      final items = tester
          .widget<MetadataCredits>(find.byType(MetadataCredits))
          .credits;
      expect(
        items.indexWhere((item) => item['name'] == 'Alice'),
        greaterThan(7),
      );
      expect(
        items.map((item) => item['order']),
        orderedEquals(List.generate(25, (i) => i)),
      );
      expect(
        (tester.getCenter(find.text('Alice')).dy - end.dy).abs(),
        lessThan(48),
      );
      await mouse.removePointer();
    },
  );

  testWidgets('drag reorders and edit updates role', (tester) async {
    await mount(tester);
    expect(find.text('Alice'), findsOneWidget);
    expect(_personPlaceholder(), findsNWidgets(2));
    expect(find.textContaining('Hero'), findsOneWidget);
    final row = tester.getSize(find.byKey(const ValueKey('credit-row-0')));
    expect(row.height, 68);
    await tester.drag(
      find.byKey(const ValueKey('credit-drag-0')),
      const Offset(0, 76),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Bob')).dy,
      lessThan(tester.getTopLeft(find.text('Alice')).dy),
    );
    await tester.tap(find.byKey(const ValueKey('credit-edit-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('credit-role')),
      'Villain',
    );
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Villain'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('credit-delete-0')));
    await tester.pumpAndSettle();
    expect(find.text('Bob'), findsNothing);
  });

  testWidgets('mouse drags from text with complete card feedback', (
    tester,
  ) async {
    await mount(tester);
    final initialBob = tester.getTopLeft(find.text('Bob')).dy;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.text('Alice')));
    await mouse.down(tester.getCenter(find.text('Alice')));
    await mouse.moveBy(const Offset(0, 76));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    final feedback = find.byKey(const ValueKey('credit-drag-feedback'));
    expect(feedback, findsOneWidget);
    expect(
      find.descendant(of: feedback, matching: find.text('Alice')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: feedback, matching: find.textContaining('Hero')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: feedback, matching: _personPlaceholder()),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: feedback,
        matching: find.byWidgetPredicate(
          (w) => w is MetadataIcon && w.icon == FluentIcons.edit,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: feedback,
        matching: find.byWidgetPredicate(
          (w) => w is MetadataIcon && w.icon == FluentIcons.delete,
        ),
      ),
      findsOneWidget,
    );
    expect(tester.getTopLeft(find.text('Bob')).dy, lessThan(initialBob));
    await mouse.up();
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Bob')).dy,
      lessThan(tester.getTopLeft(find.text('Alice')).dy),
    );
    await mouse.removePointer();
  });

  testWidgets('mouse cancellation and action buttons do not reorder', (
    tester,
  ) async {
    await mount(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    final start = tester.getCenter(find.text('Alice'));
    await mouse.addPointer(location: start);
    await mouse.down(start);
    await mouse.moveBy(const Offset(0, 76));
    await tester.pump();
    await mouse.moveTo(const Offset(790, 590));
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Alice')).dy,
      lessThan(tester.getTopLeft(find.text('Bob')).dy),
    );
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('credit-edit-0'))),
    );
    await mouse.down(
      tester.getCenter(find.byKey(const ValueKey('credit-edit-0'))),
    );
    await mouse.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('credit-drag-feedback')), findsNothing);
    expect(find.byKey(const ValueKey('credit-role')), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('credit-delete-1'))),
    );
    await mouse.down(
      tester.getCenter(find.byKey(const ValueKey('credit-delete-1'))),
    );
    await mouse.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('credit-drag-feedback')), findsNothing);
    expect(find.text('Bob'), findsNothing);
    await mouse.removePointer();
  });

  testWidgets('create person is a draft and disabled blocks editing', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('credit-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('credit-name')), 'Carol');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('credit-create')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Carol'), findsOneWidget);
    await mount(tester, disabled: true);
    await tester.tap(find.byKey(const ValueKey('credit-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('credit-name')), findsNothing);
  });
}
