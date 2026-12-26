import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/shared/filter_box.dart';

const Color _selectedColor = Color(0xFF2073DF);

Future<void> _pumpFilterBox(
  WidgetTester tester, {
  Map<String, FilterItem> initialSelectedFilters = const {},
}) async {
  await tester.pumpWidget(
    FluentApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      home: ScaffoldPage(
          content: SingleChildScrollView(
          child: FilterBox(
            categoryType: 'video',
            initialSelectedFilters: initialSelectedFilters,
            onFilterChanged: (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<Text> _allLabels(WidgetTester tester) {
  return tester
      .widgetList<Text>(find.text('全部'))
      .where((t) => t.style?.fontWeight == FontWeight.w600)
      .toList();
}

void main() {
  testWidgets('page scrolling reveals full filters and restores the grid', (
    tester,
  ) async {
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());
    tester.view.devicePixelRatio = 1;
    final scrollKey = GlobalKey<NestedScrollViewState>();

    for (final size in [
      const Size(1280, 900),
      const Size(740, 600),
      const Size(600, 400),
    ]) {
      tester.view.physicalSize = size;
      var open = true;
      await tester.pumpWidget(
        FluentApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: StatefulBuilder(
            builder: (context, setState) {
              return ScaffoldPage(
                content: NestedScrollView(
                  key: scrollKey,
                  headerSliverBuilder: (context, innerBoxIsScrolled) => [
                    SliverToBoxAdapter(
                      child: Column(
                        children: [
                          const SizedBox(height: 60),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: open
                                ? FilterBox(
                                    onFilterChanged: (_) {},
                                    onCollapse: () =>
                                        setState(() => open = false),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ],
                  body: GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisExtent: 100,
                        ),
                    itemCount: 90,
                    itemBuilder: (context, index) => Text('Media $index'),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.descendant(
          of: find.byType(FilterBox),
          matching: find.byType(Scrollable),
        ),
        findsNothing,
      );
      final state = scrollKey.currentState!;
      state.outerController.jumpTo(
        (state.outerController.position.maxScrollExtent - 100).clamp(
          0.0,
          double.infinity,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('收起').hitTestable(), findsOneWidget);
      await tester.tap(find.text('收起'));
      await tester.pumpAndSettle();
      expect(open, isFalse);
      expect(find.byType(FilterBox), findsNothing);
      expect(
        tester.getSize(find.byType(GridView)).height,
        greaterThan(size.height - 100),
      );
      expect(find.text('Media 6').hitTestable(), findsOneWidget);
      state.innerController.jumpTo(
        state.innerController.position.maxScrollExtent,
      );
      await tester.pumpAndSettle();
      expect(find.text('Media 89').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('every filter row defaults to the All option', (tester) async {
    await _pumpFilterBox(tester);
    final labels = _allLabels(tester);
    expect(labels, isNotEmpty);
    for (final text in labels) {
      expect(text.style?.color, _selectedColor,
          reason: 'row "${text.data}" should start on the All option');
    }
  });

  testWidgets('cleared placeholder still resolves to the All option',
      (tester) async {
    await _pumpFilterBox(tester, initialSelectedFilters: {
      FilterRowKey.genre: const FilterItem('', null),
      FilterRowKey.resolution: const FilterItem('', null),
    });
    final labels = _allLabels(tester);
    expect(labels, isNotEmpty);
    for (final text in labels) {
      expect(text.style?.color, _selectedColor);
    }
  });
}
