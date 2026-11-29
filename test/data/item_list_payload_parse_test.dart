import 'dart:convert';
import 'dart:io';

import 'package:fly_narwhal/data/models/home_models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Payloads captured from a real fnOS `item/list` response (the "热门电影"
/// media library). The outer `{code, msg, data}` envelope is already unwrapped.
void main() {
  for (final name in const ['payload0.json', 'payload1.json', 'payload2.json']) {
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
