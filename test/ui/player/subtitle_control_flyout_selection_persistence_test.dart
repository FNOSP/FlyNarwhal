import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/data/models/movie_detail_models.dart';
import 'package:fly_narwhal/data/models/player_models.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/ui/features/player/widgets/subtitle_control_flyout.dart';

const _iso6391Map = <String, String>{
  'en': '英语',
  'de': '德语',
};

const _iso6392Map = <String, String>{
  'eng': '英语',
  'ger': '德语',
};

void main() {
  testWidgets(
      'Given subtitle flyout, When selecting another subtitle, Then flyout stays open',
      (WidgetTester tester) async {
    String? selectedGuid;

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      FluentApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: NavigationView(
          content: Center(
            child: SubtitleControlFlyout(
              subtitles: [
                _buildSubtitleStream(
                  guid: 'eng-subtitle',
                  language: 'eng',
                  title: 'English',
                  format: 'srt',
                  index: 1,
                ),
                _buildSubtitleStream(
                  guid: 'ger-subtitle',
                  language: 'ger',
                  title: 'German',
                  format: 'ass',
                  index: 2,
                ),
              ],
              selectedSubtitleGuid: 'eng-subtitle',
              iso6391Map: _iso6391Map,
              iso6392Map: _iso6392Map,
              subtitleSettings: const SubtitleSettings(),
              canAdjustSubtitle: true,
              onSubtitleSettingsChanged: (_) {},
              onSubtitleSelected: (guid) => selectedGuid = guid,
              onOpenSubtitleSearch: () {},
              onOpenAddNasSubtitle: () {},
              onOpenAddLocalSubtitle: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);

    await mouse.addPointer(location: const Offset(0, 0));
    await mouse.moveTo(tester.getCenter(find.byType(SvgPicture)));
    await tester.pumpAndSettle();

    expect(find.text('字幕'), findsOneWidget);
    expect(find.text('英语'), findsOneWidget);

    await tester.tap(find.text('德语'));
    await tester.pumpAndSettle();

    expect(selectedGuid, 'ger-subtitle');
    expect(find.text('字幕'), findsOneWidget);
    expect(find.text('德语'), findsOneWidget);
    expect(find.text('英语'), findsOneWidget);
  });
}

SubtitleStream _buildSubtitleStream({
  required String guid,
  required String language,
  required String title,
  required String format,
  required int index,
}) {
  return SubtitleStream(
    mediaGuid: 'media-guid',
    title: title,
    guid: guid,
    codecName: format,
    codecType: 'subtitle',
    language: language,
    forced: 0,
    index: index,
    isDefault: 0,
    isExternal: 0,
    format: format,
    trimId: '',
    sourceId: '',
    source: '',
    createTime: 0,
    updateTime: 0,
    extraFile: 0,
    isBitmap: 0,
    fileSize: 0,
  );
}
