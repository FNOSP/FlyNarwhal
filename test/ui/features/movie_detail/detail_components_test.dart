import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/data/models/movie_detail_models.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/features/movie_detail/detail_components.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:fly_narwhal/ui/shared/painting_glass.dart';
import 'package:fly_narwhal/ui/features/player/widgets/subtitle_selection_panel.dart';

SubtitleStream _subtitle(String guid) => SubtitleStream(
  mediaGuid: 'm1',
  title: '',
  guid: guid,
  codecName: 'subrip',
  codecType: 'subtitle',
  language: 'chi',
  forced: 0,
  index: 0,
  isDefault: 1,
  isExternal: 0,
  format: 'srt',
  trimId: '',
  sourceId: '',
  source: '',
  createTime: 0,
  updateTime: 0,
  extraFile: 0,
  isBitmap: 0,
  fileSize: 0,
);

Future<void> _pumpWithLocalizations(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    FluentApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      home: ScaffoldPage(content: Center(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'opening the subtitle flyout does not paint a duplicate trigger',
    (tester) async {
      await _pumpWithLocalizations(
        tester,
        SubtitleStreamSelector(
          selectedLabel: '中文字幕：中文',
          subtitles: [_subtitle('sub-1')],
          selectedSubtitleGuid: 'sub-1',
          iso6391Map: const {},
          iso6392Map: const {},
          onChanged: (_) {},
        ),
      );

      await tester.tap(
        find.byKey(const ValueKey('movie-detail-subtitle-selector')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(SubtitleSelectionPanel), findsOneWidget);
      expect(
        find.byType(AnimatedRotation, skipOffstage: false).evaluate().length,
        1,
      );
    },
  );

  testWidgets('opening the stream flyout does not paint a duplicate trigger', (
    tester,
  ) async {
    await _pumpWithLocalizations(
      tester,
      StreamSelector<String>(
        selectedLabel: '英语音频',
        selectedValue: 'a1',
        items: [
          StreamOptionItem(title: '英语', value: 'a1'),
          StreamOptionItem(title: '中文', value: 'a2'),
        ],
        onChanged: (_) {},
      ),
    );

    await tester.tap(find.text('英语音频'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('中文'), findsWidgets);
    expect(
      find.byType(AnimatedRotation, skipOffstage: false).evaluate().length,
      1,
    );
  });

  testWidgets(
    'subtitle selector sizing copy does not scroll the page it sits in',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        FluentApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: OverlayGlass(
            palette: PaintingGlass.rhone,
            child: ScaffoldPage(
              content: SingleChildScrollView(
                controller: controller,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 600),
                    SubtitleStreamSelector(
                      selectedLabel: '中文字幕',
                      subtitles: [
                        _subtitle('sub-1'),
                        _subtitle('sub-2'),
                        _subtitle('sub-3'),
                      ],
                      selectedSubtitleGuid: 'sub-3',
                      iso6391Map: const {},
                      iso6392Map: const {},
                      onChanged: (_) {},
                    ),
                    const SizedBox(height: 2000),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.offset, 0);
    },
  );
}
