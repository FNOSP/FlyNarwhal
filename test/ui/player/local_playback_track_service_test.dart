import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/player/services/local_playback_track_service.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;

void main() {
  const service = LocalPlaybackTrackService();

  group('LocalPlaybackTrackService audio tracks', () {
    test('maps embedded audio tracks and skips pseudo/uri tracks', () {
      final tracks = <AudioTrack>[
        AudioTrack.auto(),
        AudioTrack(
          '1',
          'Japanese',
          'jpn',
          codec: 'ac3',
          decoder: 'ac3',
          channelscount: 6,
          channels: '5.1(side)',
          samplerate: 48000,
          bitrate: 640000,
          isDefault: true,
        ),
        const AudioTrack('no', null, null),
        AudioTrack.uri('file:///extra.ac3'),
      ];

      final result = service.audioStreamsFromTracks(tracks);

      expect(result, hasLength(1));
      final audio = result.single;
      expect(audio.guid, '${LocalPlaybackTrackService.embeddedAudioGuidPrefix}1');
      expect(audio.title, 'Japanese');
      expect(audio.language, 'jpn');
      expect(audio.codecName, 'ac3');
      expect(audio.channelLayout, '5.1(side)');
      expect(audio.channels, 6);
      expect(audio.isDefault, 1);
      expect(audio.index, 1);
      expect(service.isLocalEmbeddedAudio(audio), isTrue);
      expect(service.isAutoAudio(audio), isFalse);
      expect(service.embeddedAudioTrackId(audio), '1');
    });

    test('normalizes media_kit unknown channel layout from channel count', () {
      final tracks = <AudioTrack>[
        const AudioTrack(
          '1',
          null,
          'jpn',
          codec: 'ac3',
          channelscount: 6,
          channels: 'unknown6',
        ),
      ];

      final result = service.audioStreamsFromTracks(tracks);
      expect(result.single.channelLayout, '5.1');
    });

    test('auto stream has a stable guid and is detected as auto', () {
      final auto = service.autoAudioStream();
      expect(auto.guid, LocalPlaybackTrackService.audioAutoGuid);
      expect(service.isAutoAudio(auto), isTrue);
      expect(service.isAutoAudio(null), isFalse);
    });
  });

  group('LocalPlaybackTrackService subtitle tracks', () {
    test('maps embedded subtitle formats and bitmap flags', () {
      final tracks = <SubtitleTrack>[
        SubtitleTrack.auto(),
        const SubtitleTrack(
          '1',
          'English',
          'eng',
          codec: 'subrip',
          isDefault: true,
        ),
        const SubtitleTrack('2', 'Chinese', 'chi', codec: 'ass'),
        const SubtitleTrack(
          '3',
          'PGS',
          'eng',
          codec: 'hdmv_pgs_subtitle',
        ),
        const SubtitleTrack('no', null, null),
        SubtitleTrack.data('1\n00:00:00,000 --> 00:00:01,000\nhi\n', title: 'x'),
      ];

      final result = service.subtitleStreamsFromTracks(tracks);

      expect(result, hasLength(3));
      expect(result[0].guid,
          '${LocalPlaybackTrackService.embeddedSubtitleGuidPrefix}1');
      expect(result[0].format, 'srt');
      expect(result[0].isExternal, 0);
      expect(result[0].isDefault, 1);
      expect(result[0].isBitmap, 0);
      expect(result[1].format, 'ass');
      expect(result[2].format, 'pgs');
      expect(result[2].isBitmap, 1);
      expect(service.isLocalEmbeddedSubtitle(result[0]), isTrue);
    });
  });

  group('LocalPlaybackTrackService sidecar subtitles', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('local_track_test_');
      await File(p.join(tempDir.path, 'Movie.mkv')).writeAsBytes(const []);
      await File(p.join(tempDir.path, 'Movie.srt')).writeAsString('');
      await File(p.join(tempDir.path, 'Movie.zh.ass')).writeAsString('');
      await File(p.join(tempDir.path, 'Movie.en.vtt')).writeAsString('');
      await File(p.join(tempDir.path, 'Other.srt')).writeAsString('');
      await File(p.join(tempDir.path, 'Movie.txt')).writeAsString('');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('finds only sidecars matching the video stem', () async {
      final result = await service.sidecarSubtitlesForVideo(
        p.join(tempDir.path, 'Movie.mkv'),
      );

      expect(result.map((item) => item.title), [
        'Movie.en.vtt',
        'Movie.srt',
        'Movie.zh.ass',
      ]);
      final byTitle = {for (final item in result) item.title: item};
      expect(byTitle['Movie.srt']!.language, '');
      expect(byTitle['Movie.srt']!.format, 'srt');
      expect(byTitle['Movie.zh.ass']!.language, 'zh');
      expect(byTitle['Movie.zh.ass']!.format, 'ass');
      expect(byTitle['Movie.en.vtt']!.language, 'en');
      expect(byTitle['Movie.en.vtt']!.format, 'vtt');
      for (final item in result) {
        expect(item.isExternal, 1);
        expect(
          item.guid,
          '${LocalPlaybackTrackService.sidecarSubtitleGuidPrefix}'
          '${p.join(tempDir.path, item.title)}',
        );
        expect(service.isLocalSidecarSubtitle(item), isTrue);
      }
    });
  });

  group('LocalPlaybackTrackService danmaku file', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('local_danmaku_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('reads valid entries and rejects malformed/empty files', () async {
      final validFile = File(p.join(tempDir.path, 'danmaku.json'));
      await validFile.writeAsString(jsonEncode([
        {'text': 'hello', 'time': 1.5, 'color': '#FFFFFF', 'mode': 1},
      ]));
      final entries = await service.readDanmakuFile(validFile.path);
      expect(entries, isNotNull);
      expect(entries!.single.text, 'hello');
      expect(entries.single.time, 1.5);

      final emptyFile = File(p.join(tempDir.path, 'empty.json'));
      await emptyFile.writeAsString('[]');
      expect(await service.readDanmakuFile(emptyFile.path), isNull);

      final brokenFile = File(p.join(tempDir.path, 'broken.json'));
      await brokenFile.writeAsString('{not json');
      expect(await service.readDanmakuFile(brokenFile.path), isNull);

      expect(
        await service.readDanmakuFile(p.join(tempDir.path, 'missing.json')),
        isNull,
      );
    });
  });
}
