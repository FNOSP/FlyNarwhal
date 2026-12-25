import 'dart:convert';
import 'dart:io';

import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;

import '../../../../data/models/fly_narwhal/danmaku.dart';
import '../../../../data/models/movie_detail_models.dart';

/// Builds the track/stream models shown by the shared player panels in local
/// (downloaded-file) playback mode. Embedded tracks come from the local file
/// via media_kit; sidecar subtitle files sit next to the video file.
class LocalPlaybackTrackService {
  const LocalPlaybackTrackService();

  static const String audioAutoGuid = 'local-audio-auto';
  static const String embeddedAudioGuidPrefix = 'local-audio-';
  static const String embeddedSubtitleGuidPrefix = 'local-subtitle-';
  static const String sidecarSubtitleGuidPrefix = 'local-sidecar:';
  static const Set<String> sidecarSubtitleExtensions = {
    '.srt',
    '.ass',
    '.ssa',
    '.vtt',
  };

  static const Map<String, String> _sidecarLanguageAliases = {
    'zh': 'zh',
    'zh-cn': 'zh',
    'zh-hans': 'zh',
    'zh-sg': 'zh',
    'chs': 'zh',
    'sc': 'zh',
    'chi': 'zh',
    'zho': 'zh',
    'zh-tw': 'zh',
    'zh-hant': 'zh',
    'zh-hk': 'zh',
    'cht': 'zh',
    'tc': 'zh',
    'en': 'en',
    'eng': 'en',
    'en-us': 'en',
    'en-gb': 'en',
    'english': 'en',
    'ja': 'ja',
    'jp': 'ja',
    'jpn': 'ja',
    'japanese': 'ja',
    'ko': 'ko',
    'kor': 'ko',
    'korean': 'ko',
    'fr': 'fr',
    'fre': 'fr',
    'fra': 'fr',
    'french': 'fr',
    'de': 'de',
    'ger': 'de',
    'deu': 'de',
    'german': 'de',
    'es': 'es',
    'spa': 'es',
    'spanish': 'es',
  };

  AudioStream autoAudioStream() {
    return AudioStream(
      mediaGuid: '',
      title: '',
      guid: audioAutoGuid,
      audioType: '',
      codecName: '',
      codecType: 'audio',
      language: '',
      channels: 0,
      profile: '',
      sampleRate: '',
      isDefault: 0,
      channelLayout: '',
      duration: 0,
      index: -1,
      bitsPerRawSample: '',
      bps: 0,
      createTime: 0,
      updateTime: 0,
      isFake: false,
    );
  }

  bool isAutoAudio(AudioStream? audio) => audio?.guid == audioAutoGuid;

  bool isLocalEmbeddedAudio(AudioStream? audio) =>
      audio != null && audio.guid.startsWith(embeddedAudioGuidPrefix);

  bool isLocalEmbeddedSubtitle(SubtitleStream? subtitle) =>
      subtitle != null && subtitle.guid.startsWith(embeddedSubtitleGuidPrefix);

  bool isLocalSidecarSubtitle(SubtitleStream? subtitle) =>
      subtitle != null && subtitle.guid.startsWith(sidecarSubtitleGuidPrefix);

  String embeddedAudioTrackId(AudioStream audio) => audio.guid.substring(
        embeddedAudioGuidPrefix.length,
      );

  String embeddedSubtitleTrackId(SubtitleStream subtitle) =>
      subtitle.guid.substring(embeddedSubtitleGuidPrefix.length);

  String sidecarFilePath(SubtitleStream subtitle) =>
      subtitle.guid.substring(sidecarSubtitleGuidPrefix.length);

  /// Maps the real embedded audio tracks of the opened local file to the
  /// shared audio-panel model.
  List<AudioStream> audioStreamsFromTracks(List<AudioTrack> tracks) {
    final result = <AudioStream>[];
    for (var i = 0; i < tracks.length; i++) {
      final track = tracks[i];
      if (track.id == 'auto' || track.id == 'no' || track.uri) continue;
      final index = int.tryParse(track.id) ?? i;
      final rawChannelLayout = track.channels?.trim() ?? '';
      final channelLayout =
          rawChannelLayout.isNotEmpty &&
                  !rawChannelLayout.toLowerCase().startsWith('unknown')
              ? rawChannelLayout
              : _channelLayoutFromCount(track.channelscount);
      result.add(
        AudioStream(
          mediaGuid: '',
          title: track.title?.trim() ?? '',
          guid: '$embeddedAudioGuidPrefix${track.id}',
          audioType: track.codec ?? '',
          codecName: track.codec ?? '',
          codecType: 'audio',
          language: track.language?.trim() ?? '',
          channels: track.channelscount ?? 0,
          profile: track.decoder ?? '',
          sampleRate: track.samplerate?.toString() ?? '',
          isDefault: track.isDefault == true ? 1 : 0,
          channelLayout: channelLayout,
          duration: 0,
          index: index,
          bitsPerRawSample: '',
          bps: track.bitrate ?? 0,
          createTime: 0,
          updateTime: 0,
          isFake: false,
        ),
      );
    }
    return result;
  }

  /// Maps the real embedded subtitle tracks of the opened local file to the
  /// shared subtitle-panel model.
  List<SubtitleStream> subtitleStreamsFromTracks(List<SubtitleTrack> tracks) {
    final result = <SubtitleStream>[];
    for (var i = 0; i < tracks.length; i++) {
      final track = tracks[i];
      if (track.id == 'auto' || track.id == 'no' || track.uri || track.data) {
        continue;
      }
      final codec = track.codec?.trim() ?? '';
      final format = _subtitleFormatFromCodec(codec);
      final index = int.tryParse(track.id) ?? i;
      result.add(
        SubtitleStream(
          mediaGuid: '',
          title: track.title?.trim() ?? '',
          guid: '$embeddedSubtitleGuidPrefix${track.id}',
          codecName: codec,
          codecType: 'subtitle',
          language: track.language?.trim() ?? '',
          forced: 0,
          index: index,
          isDefault: track.isDefault == true ? 1 : 0,
          isExternal: 0,
          format: format,
          trimId: '',
          sourceId: '',
          source: '',
          createTime: 0,
          updateTime: 0,
          extraFile: 0,
          isBitmap: _isBitmapSubtitle(codec) ? 1 : 0,
          fileSize: 0,
        ),
      );
    }
    return result;
  }

  /// Scans the video's directory for sidecar subtitle files that belong to the
  /// video (e.g. `movie.srt`, `movie.zh.ass`, `movie.en.vtt`).
  Future<List<SubtitleStream>> sidecarSubtitlesForVideo(
      String videoPath) async {
    if (videoPath.isEmpty) return const [];
    final videoFile = File(videoPath);
    final dir = videoFile.parent;
    if (!await dir.exists()) return const [];
    final videoBase = p.basenameWithoutExtension(videoPath).toLowerCase();
    if (videoBase.isEmpty) return const [];

    final result = <SubtitleStream>[];
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final extension = p.extension(entity.path).toLowerCase();
        if (!sidecarSubtitleExtensions.contains(extension)) continue;
        final fileName = p.basename(entity.path);
        final stem = p.basenameWithoutExtension(fileName).toLowerCase();
        if (!_matchesVideoStem(videoBase, stem)) continue;

        final suffix = stem.substring(videoBase.length);
        final language = _languageFromSidecarSuffix(suffix);
        final format = extension.substring(1);
        result.add(
          SubtitleStream(
            mediaGuid: '',
            title: fileName,
            guid: '$sidecarSubtitleGuidPrefix${entity.path}',
            codecName: format,
            codecType: 'subtitle',
            language: language,
            forced: 0,
            index: result.length,
            isDefault: 0,
            isExternal: 1,
            format: format,
            trimId: '',
            sourceId: '',
            source: '',
            createTime: 0,
            updateTime: 0,
            extraFile: 0,
            isBitmap: 0,
            fileSize: 0,
          ),
        );
      }
    } catch (_) {
      return result;
    }
    result.sort((left, right) => left.title.compareTo(right.title));
    return result;
  }

  /// Reads a downloaded danmaku JSON snapshot. Returns null when the file is
  /// missing, malformed, or contains no entries.
  Future<List<Danmaku>?> readDanmakuFile(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return null;
      final list = decoded
          .whereType<Map>()
          .map((item) => Danmaku.fromJson(Map<String, dynamic>.from(item)))
          .toList();
      return list.isEmpty ? null : list;
    } catch (_) {
      return null;
    }
  }

  static String _channelLayoutFromCount(int? count) {
    switch (count) {
      case 1:
        return 'mono';
      case 2:
        return 'stereo';
      case 3:
        return '2.1';
      case 4:
        return 'quad';
      case 5:
        return '4.1';
      case 6:
        return '5.1';
      case 7:
        return '6.1';
      case 8:
        return '7.1';
      default:
        return '';
    }
  }

  static bool _matchesVideoStem(String videoBase, String subtitleStem) {
    if (subtitleStem == videoBase) return true;
    for (final separator in const ['.', '_', '-', ' ']) {
      if (subtitleStem.startsWith('$videoBase$separator')) return true;
    }
    return false;
  }

  static String _languageFromSidecarSuffix(String suffix) {
    final cleaned = suffix.replaceAll(RegExp(r'^[._\- ]+'), '').trim();
    if (cleaned.isEmpty) return '';
    final parts = cleaned.split(RegExp(r'[._\- ]+'));
    for (final part in parts) {
      if (part.isEmpty) continue;
      final mapped = _sidecarLanguageAliases[part.toLowerCase()];
      if (mapped != null) return mapped;
    }
    final first = parts.first;
    if (RegExp(r'^[a-zA-Z]{2,3}$').hasMatch(first)) {
      return _sidecarLanguageAliases[first.toLowerCase()] ?? first.toLowerCase();
    }
    return '';
  }

  static String _subtitleFormatFromCodec(String codec) {
    final normalized = codec.toLowerCase();
    if (normalized.isEmpty) return '';
    if (normalized == 'subrip' || normalized == 'srt') return 'srt';
    if (normalized == 'ass' || normalized == 'ssa') return normalized;
    if (normalized == 'webvtt' || normalized == 'vtt') return 'vtt';
    if (normalized.contains('pgs')) return 'pgs';
    if (normalized.contains('dvd_subtitle') || normalized == 'vobsub') {
      return 'vobsub';
    }
    if (normalized.contains('dvb_subtitle')) return 'dvb';
    return normalized;
  }

  static bool _isBitmapSubtitle(String codec) {
    final normalized = codec.toLowerCase();
    return normalized.contains('pgs') ||
        normalized.contains('dvd_subtitle') ||
        normalized.contains('dvb_subtitle') ||
        normalized.contains('xsub') ||
        normalized == 'vobsub';
  }
}
