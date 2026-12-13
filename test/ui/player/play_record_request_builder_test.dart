import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/data/models/movie_detail_models.dart';
import 'package:fly_narwhal/data/models/player_models.dart';
import 'package:fly_narwhal/ui/features/player/services/play_record_request_builder.dart';

void main() {
  group('buildPlayRecordRequest', () {
    test(
      'Given direct-link cache, When request is built, Then it uses playRecordLink',
      () {
        // Given
        final cache = _buildPlayingInfoCache(
          isUseDirectLink: true,
          playLink: null,
          playRecordLink: 'direct-record-link',
        );

        // When
        final request = buildPlayRecordRequest(
          positionSeconds: 42,
          fallbackItemGuid: 'fallback-item-guid',
          deviceId: 'device-id',
          deviceName: 'device-name',
          cache: cache,
        );

        // Then
        expect(request, isNotNull);
        expect(request!.itemGuid, equals('item-guid'));
        expect(request.playLink, equals('direct-record-link'));
        expect(request.mediaGuid, equals('file-guid'));
        expect(request.videoGuid, equals('video-guid'));
        expect(request.audioGuid, equals('audio-guid'));
        expect(request.subtitleGuid, equals('subtitle-guid'));
        expect(request.deviceId, equals('device-id'));
        expect(request.deviceName, equals('device-name'));
        expect(request.lan, equals('zh-CN'));
        expect(request.directLinkAudioIndex, equals(-1));
      },
    );

    test(
      'Given HLS cache, When request is built, Then it uses media control playLink',
      () {
        // Given
        final cache = _buildPlayingInfoCache(
          isUseDirectLink: false,
          playLink: 'hls-play-link',
          playRecordLink: 'stale-direct-record-link',
        );

        // When
        final request = buildPlayRecordRequest(
          positionSeconds: 42,
          fallbackItemGuid: 'fallback-item-guid',
          deviceId: 'device-id',
          deviceName: 'device-name',
          cache: cache,
        );

        // Then
        expect(request, isNotNull);
        expect(request!.playLink, equals('hls-play-link'));
      },
    );

    test(
      'Given cache without item guid, When request is built, Then it falls back to the current route item guid',
      () {
        // Given
        final cache = _buildPlayingInfoCache(
          itemGuid: null,
          isUseDirectLink: true,
          playLink: null,
          playRecordLink: 'direct-record-link',
        );

        // When
        final request = buildPlayRecordRequest(
          positionSeconds: 42,
          fallbackItemGuid: 'fallback-item-guid',
          deviceId: 'device-id',
          deviceName: 'device-name',
          cache: cache,
        );

        // Then
        expect(request, isNotNull);
        expect(request!.itemGuid, equals('fallback-item-guid'));
      },
    );

    test(
      'Given cache without file stream, When request is built, Then it returns null',
      () {
        // Given
        final cache = _buildPlayingInfoCache(
          fileStream: null,
        );

        // When
        final request = buildPlayRecordRequest(
          positionSeconds: 42,
          fallbackItemGuid: 'fallback-item-guid',
          deviceId: 'device-id',
          deviceName: 'device-name',
          cache: cache,
        );

        // Then
        expect(request, isNull);
      },
    );

    test(
      'Given cache without video stream, When request is built, Then it returns null',
      () {
        // Given
        final cache = _buildPlayingInfoCache(
          videoStream: null,
        );

        // When
        final request = buildPlayRecordRequest(
          positionSeconds: 42,
          fallbackItemGuid: 'fallback-item-guid',
          deviceId: 'device-id',
          deviceName: 'device-name',
          cache: cache,
        );

        // Then
        expect(request, isNull);
      },
    );
  });
}

const _unset = Object();

PlayingInfoCache _buildPlayingInfoCache({
  String? itemGuid = 'item-guid',
  Object? fileStream = _unset,
  Object? videoStream = _unset,
  bool isUseDirectLink = true,
  String? playLink,
  String? playRecordLink,
}) {
  return PlayingInfoCache(
    itemGuid: itemGuid,
    currentFileStream: identical(fileStream, _unset)
        ? _buildFileInfo()
        : fileStream as FileInfo?,
    currentVideoStream: identical(videoStream, _unset)
        ? _buildVideoStream()
        : videoStream as VideoStream?,
    currentAudioStream: _buildAudioStream(),
    currentSubtitleStream: _buildSubtitleStream(),
    currentQuality: QualityResponse(
      bitrate: 24000000,
      resolution: '4k',
    ),
    playLink: playLink,
    playRecordLink: playRecordLink,
    isUseDirectLink: isUseDirectLink,
  );
}

FileInfo _buildFileInfo() {
  return FileInfo(
    guid: 'file-guid',
    path: '/movie.mkv',
    fileName: 'movie.mkv',
    size: 1,
    timestamp: 0,
    type: 0,
    canPlay: 1,
    playError: '',
    createTime: 0,
    updateTime: 0,
    fileBirthTime: 0,
    progressThumbHashDir: '',
  );
}

VideoStream _buildVideoStream() {
  return VideoStream(
    mediaGuid: 'media-guid',
    title: 'Main Video',
    guid: 'video-guid',
    resolutionType: '4k',
    colorRangeType: 'hdr',
    codecName: 'hevc',
    codecType: 'video',
    colorRange: 'tv',
    profile: 'main10',
    index: 0,
    width: 3840,
    height: 2160,
    codedWidth: 3840,
    codedHeight: 2160,
    displayAspectRatio: '16:9',
    pixFmt: 'yuv420p10le',
    level: '5.1',
    colorSpace: 'bt2020nc',
    colorTransfer: 'smpte2084',
    colorPrimaries: 'bt2020',
    duration: 7200,
    dvProfile: 0,
    refs: 1,
    rFrameRate: '24/1',
    avgFrameRate: '24/1',
    bitsPerRawSample: '10',
    bps: 24000000,
    progressive: 1,
    bitDepth: 10,
    wrapper: 'mkv',
    createTime: 0,
    updateTime: 0,
    rotation: 0,
    ext1: 0,
    isBluray: false,
  );
}

AudioStream _buildAudioStream() {
  return AudioStream(
    mediaGuid: 'media-guid',
    title: 'Main Audio',
    guid: 'audio-guid',
    audioType: 'default',
    codecName: 'aac',
    codecType: 'audio',
    language: 'chi',
    channels: 2,
    profile: 'lc',
    sampleRate: '48000',
    isDefault: 1,
    channelLayout: 'stereo',
    duration: 7200,
    index: 1,
    bitsPerRawSample: '16',
    bps: 192000,
    createTime: 0,
    updateTime: 0,
    isFake: false,
  );
}

SubtitleStream _buildSubtitleStream() {
  return SubtitleStream(
    mediaGuid: 'media-guid',
    title: 'Chinese',
    guid: 'subtitle-guid',
    codecName: 'vtt',
    codecType: 'subtitle',
    language: 'chi',
    forced: 0,
    index: 2,
    isDefault: 0,
    isExternal: 0,
    format: 'vtt',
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
