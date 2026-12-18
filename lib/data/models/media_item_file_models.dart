import 'package:json_annotation/json_annotation.dart';

part 'media_item_file_models.g.dart';

/// A media file attached to an item.
@JsonSerializable()
class MediaItemFile {
  @JsonKey(name: 'media_guid')
  final String mediaGuid;
  @JsonKey(name: 'item_guid')
  final String itemGuid;
  final String filename;
  @JsonKey(name: 'file_path')
  final String filePath;
  final num duration;
  @JsonKey(name: 'create_time')
  final int createTime;
  @JsonKey(name: 'season_number')
  final int? seasonNumber;
  @JsonKey(name: 'episode_number')
  final int? episodeNumber;
  @JsonKey(name: 'media_stream')
  final MediaItemFileStream? mediaStream;

  const MediaItemFile({
    required this.mediaGuid,
    required this.itemGuid,
    required this.filename,
    required this.filePath,
    required this.duration,
    required this.createTime,
    this.seasonNumber,
    this.episodeNumber,
    this.mediaStream,
  });

  factory MediaItemFile.fromJson(Map<String, dynamic> json) =>
      _$MediaItemFileFromJson(json);

  Map<String, dynamic> toJson() => _$MediaItemFileToJson(this);
}

/// Stream metadata returned by the item-file endpoint.
@JsonSerializable()
class MediaItemFileStream {
  final List<String> resolutions;
  @JsonKey(name: 'audio_type')
  final List<String> audioType;
  @JsonKey(name: 'color_range_type')
  final List<String> colorRangeType;

  const MediaItemFileStream({
    this.resolutions = const [],
    this.audioType = const [],
    this.colorRangeType = const [],
  });

  factory MediaItemFileStream.fromJson(Map<String, dynamic> json) =>
      _$MediaItemFileStreamFromJson(json);

  Map<String, dynamic> toJson() => _$MediaItemFileStreamToJson(this);
}
