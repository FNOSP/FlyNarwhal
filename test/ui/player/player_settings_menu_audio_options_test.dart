import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/data/models/movie_detail_models.dart';
import 'package:fly_narwhal/data/models/player_models.dart';
import 'package:fly_narwhal/ui/features/player/widgets/player_settings_menu.dart';

const _iso6391Map = <String, String>{'en': '英语', 'de': '德语'};

const _iso6392Map = <String, String>{'eng': '英语', 'ger': '德语'};

const _selectedTextColor = Color(0xFF2073DF);
const _defaultTextColor = Color(0xC8FFFFFF);

void main() {
  test('Given audio stream, When building display texts, Then returns summary and detail texts', () {
    final audio = _buildAudioStream(
      guid: 'audio-guid',
      language: 'ger',
      codecName: 'ac3',
      channelLayout: '5.1(side)',
      title: 'German (Dolby Digital 5.1)',
      isDefault: 1,
    );

    final displayTexts = buildPlayerAudioDisplayTexts(
      audio,
      _iso6391Map,
      _iso6392Map,
      defaultSuffixTemplate: '{language} - 默认',
    );

    expect(displayTexts.summaryText, '德语 ac3 5.1(side)');
    expect(displayTexts.primaryText, '德语 - 默认');
    expect(displayTexts.secondaryLeadingText, 'ac3 5.1(side)');
    expect(displayTexts.secondaryTrailingText, 'German (Dolby Digital 5.1)');
  });

  testWidgets(
    'Given current audio with guid, When selecting another audio track, Then selected style updates immediately and flyout stays open',
    (WidgetTester tester) async {
      AudioStream? selectedAudio;
      final cache = PlayingInfoCache(
        currentAudioStream: _buildAudioStream(
          guid: 'selected-guid',
          language: 'ger',
          codecName: 'ac3',
          channelLayout: '5.1(side)',
          title: 'German (Dolby Digital 5.1)',
          isDefault: 1,
          index: 4,
        ),
        currentAudioStreamList: [
          _buildAudioStream(
            guid: 'default-guid',
            language: 'eng',
            codecName: 'dts',
            channelLayout: '5.1(side)',
            title: 'English (DTS-HDMA 5.1)',
            profile: 'DTS-HD MA',
            isDefault: 1,
            index: 1,
          ),
          _buildAudioStream(
            guid: 'selected-guid',
            language: 'ger',
            codecName: 'ac3',
            channelLayout: '5.1(side)',
            title: 'German (Dolby Digital 5.1)',
            isDefault: 1,
            index: 4,
          ),
        ],
      );

      await _pumpPlayerSettingsMenu(
        tester,
        cache,
        onAudioSelected: (audio) => selectedAudio = audio,
      );
      await _openSettingsFlyout(tester);

      expect(
        find.byKey(const ValueKey('player-settings-audio')),
        findsOneWidget,
      );
      expect(find.text('德语 ac3 5.1(side)'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('player-settings-audio')));
      await tester.pumpAndSettle();

      expect(find.text('英语 - 默认'), findsOneWidget);
      expect(find.text('German (Dolby Digital 5.1)'), findsOneWidget);
      expect(find.text('ac3 5.1(side)'), findsWidgets);
      expect(find.byIcon(FluentIcons.check_mark), findsNothing);
      expect(
        find.byKey(const ValueKey('player-audio-option-selected-guid')),
        findsOneWidget,
      );
      expect(
        _findAudioPrimaryText(
          tester,
          const ValueKey('player-audio-option-selected-guid'),
          '德语 - 默认',
        ).style?.color,
        _selectedTextColor,
      );
      expect(
        _findAudioPrimaryText(
          tester,
          const ValueKey('player-audio-option-default-guid'),
          '英语 - 默认',
        ).style?.color,
        _defaultTextColor,
      );

      await tester.tap(
        find.byKey(const ValueKey('player-audio-option-default-guid')),
      );
      await tester.pump();

      expect(selectedAudio?.guid, 'default-guid');
      expect(find.text('音频'), findsOneWidget);
      expect(find.text('英语 - 默认'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('player-audio-option-default-guid')),
        findsOneWidget,
      );
      expect(
        _findAudioPrimaryText(
          tester,
          const ValueKey('player-audio-option-default-guid'),
          '英语 - 默认',
        ).style?.color,
        _selectedTextColor,
      );
      expect(
        _findAudioPrimaryText(
          tester,
          const ValueKey('player-audio-option-selected-guid'),
          '德语 - 默认',
        ).style?.color,
        _defaultTextColor,
      );
    },
  );

  testWidgets(
    'Given current audio without guid, When opening audio settings, Then falls back to index matching',
    (WidgetTester tester) async {
      final selectedAudio = _buildAudioStream(
        guid: '',
        language: 'ger',
        codecName: 'ac3',
        channelLayout: '5.1(side)',
        title: 'German (Dolby Digital 5.1)',
        isDefault: 1,
        index: 4,
      );
      final cache = PlayingInfoCache(
        currentAudioStream: selectedAudio,
        currentAudioStreamList: [
          _buildAudioStream(
            guid: 'other-guid',
            language: 'eng',
            codecName: 'dts',
            channelLayout: '5.1(side)',
            title: 'English (DTS-HDMA 5.1)',
            profile: 'DTS-HD MA',
            isDefault: 1,
            index: 1,
          ),
          selectedAudio,
        ],
      );

      await _pumpPlayerSettingsMenu(tester, cache);
      await _openSettingsFlyout(tester);
      await tester.tap(find.byKey(const ValueKey('player-settings-audio')));
      await tester.pumpAndSettle();

      final selectedOption = find.byKey(
        const ValueKey('player-audio-option-index-4'),
      );

      expect(selectedOption, findsOneWidget);
      expect(find.text('德语 - 默认'), findsOneWidget);
    },
  );
}

Future<void> _pumpPlayerSettingsMenu(
  WidgetTester tester,
  PlayingInfoCache cache, {
  void Function(AudioStream audio)? onAudioSelected,
}) async {
  await tester.binding.setSurfaceSize(const Size(1280, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    FluentApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: NavigationView(
        content: Center(
          child: PlayerSettingsMenu(
            playingInfoCache: cache,
            iso6391Map: _iso6391Map,
            iso6392Map: _iso6392Map,
            currentPositionMillis: 0,
            totalDurationMillis: 0,
            onAudioSelected: onAudioSelected ?? (_) {},
            onWindowAspectRatioChanged: (_) {},
            onVideoFillModeChanged: (_) {},
            onDecodeModeChanged: (_) {},
            onSkipConfigChanged: (_, _) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openSettingsFlyout(WidgetTester tester) async {
  final settingsButton = find.byKey(const ValueKey('player-settings-menu'));
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(mouse.removePointer);

  await mouse.addPointer(location: const Offset(0, 0));
  await mouse.moveTo(tester.getCenter(settingsButton));
  await tester.pumpAndSettle();
}

AudioStream _buildAudioStream({
  required String guid,
  required String language,
  required String codecName,
  required String channelLayout,
  required String title,
  int isDefault = 0,
  int index = 0,
  String profile = '',
}) {
  return AudioStream(
    mediaGuid: 'media-guid',
    title: title,
    guid: guid,
    audioType: codecName == 'ac3' ? 'DolbySurround' : 'DTS',
    codecName: codecName,
    codecType: 'audio',
    language: language,
    channels: 6,
    profile: profile,
    sampleRate: '48000',
    isDefault: isDefault,
    channelLayout: channelLayout,
    duration: 10065,
    index: index,
    bitsPerRawSample: '24',
    bps: 3508273,
    createTime: 0,
    updateTime: 0,
    isFake: false,
  );
}

Text _findAudioPrimaryText(
  WidgetTester tester,
  ValueKey<String> optionKey,
  String text,
) {
  return tester.widget<Text>(
    find.descendant(of: find.byKey(optionKey), matching: find.text(text)),
  );
}
