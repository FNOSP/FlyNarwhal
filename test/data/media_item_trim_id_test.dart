import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/models/home_models.dart';

void main() {
  test('MediaItem preserves trim_id through JSON', () {
    final item = MediaItem.fromJson({
      'guid': 'movie-guid',
      'title': 'Movie title',
      'type': 'Movie',
      'trim_id': 'metadata-id',
    });

    expect(item.guid, 'movie-guid');
    expect(item.title, 'Movie title');
    expect(item.trimId, 'metadata-id');
    expect(item.toJson()['trim_id'], 'metadata-id');
  });

  test('MediaItem accepts absent and null trim_id', () {
    for (final json in [
      <String, dynamic>{'guid': '1', 'title': 'One'},
      <String, dynamic>{'guid': '2', 'title': 'Two', 'trim_id': null},
      <String, dynamic>{'guid': '3', 'title': 'Three', 'trim_id': ''},
    ]) {
      final item = MediaItem.fromJson(json);
      expect(item.trimId, json['trim_id']);
      expect(item.toJson()['trim_id'], json['trim_id']);
    }
  });
}
