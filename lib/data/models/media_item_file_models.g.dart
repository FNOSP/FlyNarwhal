// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'media_item_file_models.dart';

MediaItemFile _$MediaItemFileFromJson(Map<String, dynamic> json) =>
    MediaItemFile(
      mediaGuid: json['media_guid'] as String,
      itemGuid: json['item_guid'] as String,
      filename: json['filename'] as String,
      filePath: json['file_path'] as String,
      duration: json['duration'] as num,
      createTime: (json['create_time'] as num).toInt(),
      seasonNumber: (json['season_number'] as num?)?.toInt(),
      episodeNumber: (json['episode_number'] as num?)?.toInt(),
      mediaStream: json['media_stream'] == null
          ? null
          : MediaItemFileStream.fromJson(
              json['media_stream'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$MediaItemFileToJson(MediaItemFile instance) =>
    <String, dynamic>{
      'media_guid': instance.mediaGuid,
      'item_guid': instance.itemGuid,
      'filename': instance.filename,
      'file_path': instance.filePath,
      'duration': instance.duration,
      'create_time': instance.createTime,
      'season_number': instance.seasonNumber,
      'episode_number': instance.episodeNumber,
      'media_stream': instance.mediaStream,
    };

MediaItemFileStream _$MediaItemFileStreamFromJson(Map<String, dynamic> json) =>
    MediaItemFileStream(
      resolutions:
          (json['resolutions'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      audioType:
          (json['audio_type'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      colorRangeType:
          (json['color_range_type'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
    );

Map<String, dynamic> _$MediaItemFileStreamToJson(
  MediaItemFileStream instance,
) => <String, dynamic>{
  'resolutions': instance.resolutions,
  'audio_type': instance.audioType,
  'color_range_type': instance.colorRangeType,
};
