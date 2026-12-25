import 'dart:convert';
import 'dart:io';

import 'package:fly_narwhal/data/models/home_models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Payloads captured from a real fnOS `item/list` response (the "热门电影"
/// media library). The outer `{code, msg, data}` envelope is already unwrapped.
void main() {
  test('MediaStream.fromJson normalizes mixed field shapes', () {
    final fromLists = MediaStream.fromJson({
      'resolutions': ['1080p', 720],
      'audio_type': ['Stereo', 'AAC'],
      'color_range_type': ['SDR'],
    });
    expect(fromLists.resolutions, ['1080p', '720']);
    expect(fromLists.audioType, 'Stereo');
    expect(fromLists.colorRangeType, 'SDR');

    final fromStrings = MediaStream.fromJson({
      'resolutions': '4K',
      'audio_type': 'DTS',
      'color_range_type': 'HDR',
    });
    expect(fromStrings.resolutions, ['4K']);
    expect(fromStrings.audioType, 'DTS');
    expect(fromStrings.colorRangeType, 'HDR');

    final fromInvalidValues = MediaStream.fromJson({
      'resolutions': {'value': '1080p'},
      'audio_type': {'value': 'Stereo'},
      'color_range_type': 1,
    });
    expect(fromInvalidValues.resolutions, isNull);
    expect(fromInvalidValues.audioType, isNull);
    expect(fromInvalidValues.colorRangeType, isNull);
  });

  test('media list models tolerate non-object media_stream values', () {
    final item = MediaItem.fromJson({
      'guid': 'item-1',
      'title': 'Item',
      'media_stream': 'unknown',
    });
    final playItem = PlayDetailResponse.fromJson({
      'guid': 'play-1',
      'title': 'Play item',
      'media_stream': 'unknown',
    });

    expect(item.mediaStream, isNull);
    expect(playItem.mediaStream, isNull);
  });

  for (final name in const [
    'payload0.json',
    'payload1.json',
    'payload2.json',
  ]) {
    test('ItemListQueryResponse.fromJson parses $name', () {
      final file = File('test/data/$name');
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final response = ItemListQueryResponse.fromJson(
        json['data'] as Map<String, dynamic>,
      );
      expect(response.list, isNotEmpty);
      expect(response.list.length, response.list.length);
    });
  }
}
