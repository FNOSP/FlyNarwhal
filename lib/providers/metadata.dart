import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/entities/media_type.dart';
import 'metadata_image_providers.dart';
import 'providers.dart';

/// A detached draft: only confirmed edits should reach list and detail caches.
class MetadataDraft {
  /// Creates a draft for the fields supported by [type].
  MetadataDraft(MediaType type, Map<String, dynamic> source)
    : values = {...source},
      fields = [
        'posters',
        if (type != MediaType.season && type != MediaType.episode) ...[
          if (type != MediaType.directory) 'backdrops',
          'logos',
        ],
        if (type != MediaType.directory) ...[
          'title',
          'overview',
          if (type != MediaType.episode) 'rating',
          if (type == MediaType.tv) ...[
            'first_air_date',
            'last_air_date',
          ] else
            'air_date',
          if (type != MediaType.episode && type != MediaType.season) ...[
            'production_countries',
            'genres',
            'content_rating',
          ],
          if (type != MediaType.episode && type != MediaType.tv) 'credits',
        ],
      ] {
    values['credits'] = [
      for (final person in source['credits'] ?? const [])
        Map<String, dynamic>.from(person as Map),
    ];
    final rating = double.tryParse('${values['rating']}') ?? 0;
    values['rating'] = rating == 0 ? '' : rating.toStringAsFixed(1);
  }

  /// Original options and current form values, keyed as in getEditDetail.
  final Map<String, dynamic> values;

  /// Fields affected by the master lock for this resource type.
  final List<String> fields;

  /// Whether all editable fields are locked against a future refresh.
  bool get locked => fields.every((key) => values['${key}_locked'] == true);

  /// Changes lock flags without changing field contents.
  void lockAll(bool value) {
    for (final field in fields) {
      values['${field}_locked'] = value;
    }
  }

  /// A manual change protects that field, but an explicit unlock takes priority.
  void change(String key, Object? value) {
    values[key] = value;
    if (fields.contains(key)) values['${key}_locked'] = true;
  }

  /// Empty ratings clear the score; a literal zero is not a valid new rating.
  bool get valid {
    final title = values['title']?.toString().trim() ?? '';
    final rating = '${values['rating']}'.trim();
    final number = double.tryParse(rating);
    return (!fields.contains('title') ||
            (title.isNotEmpty && title.length <= 2000)) &&
        (!fields.contains('rating') ||
            rating.isEmpty ||
            (number != null &&
                number >= .1 &&
                number <= 10 &&
                RegExp(r'^\d+(\.\d)?$').hasMatch(rating)));
  }

  /// ISO dates must be calendar dates and TV dates must be chronological.
  bool get validDates {
    final now = DateTime.now();
    for (final key in fields.where((key) => key.endsWith('_date'))) {
      final date = values[key]?.toString() ?? '';
      if (date.isNotEmpty &&
          (DateTime.tryParse(date)?.toIso8601String().split('T').first !=
                  date ||
              DateTime.parse(date).isAfter(now))) {
        return false;
      }
    }
    final first = values['first_air_date']?.toString() ?? '';
    final last = values['last_air_date']?.toString() ?? '';
    return !fields.contains('first_air_date') ||
        last.isEmpty ||
        first.compareTo(last) <= 0;
  }

  static const _text = [
    'title',
    'overview',
    'posters',
    'backdrops',
    'logos',
    'air_date',
    'first_air_date',
    'last_air_date',
    'content_rating',
  ];
  static const _lists = ['genres', 'credits', 'production_countries'];

  /// The web editor submits a full document, not a patch or raw query result.
  Map<String, dynamic> payload() => {
    for (final field in _text) field: values[field]?.toString().trim() ?? '',
    for (final field in [
      ..._lists,
      'poster_list',
      'job_types_opts',
      'content_rating_opts',
    ])
      field: values[field] ?? const [],
    for (final field in [..._text, ..._lists, 'rating'])
      '${field}_locked': values['${field}_locked'] == true,
    'is_official': values['is_official'] == true,
    'trim_id': values['trim_id'] ?? '',
    'poster_type': values['poster_type'] ?? 0,
    'rating': double.tryParse('${values['rating']}') ?? 0,
  };
}

/// Tag labels for the metadata editor, keyed by the original API identifiers.
final metadataTagsProvider = FutureProvider.autoDispose
    .family<Map<Object, String>, String>((ref, field) async {
      final tags = ref.watch(iTagRepositoryProvider);
      if (field == 'genres') {
        return {
          for (final genre in (await tags.getGenres()).getOrThrow())
            genre.id: genre.name,
        };
      }
      return (await tags.getTag('iso3166')).getOrThrow();
    });

/// People available for selection in the item editor.
final metadataPeopleProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, keyword) async {
      final source = ref.watch(mediaRemoteDataSourceProvider);
      return (await source.searchCredit(keyword)).getOrThrow();
    });

/// Resolves draft-only names once so retries after an upload do not recreate them.
final prepareMetadataProvider = Provider(
  (ref) => (MetadataDraft draft) async {
    final source = ref.read(mediaRemoteDataSourceProvider);
    final genres = List<Object>.from(draft.values['genres'] ?? const []);
    final custom = genres.whereType<String>().toList();
    if (custom.isNotEmpty) {
      final ids =
          (await ref.read(tagRemoteDataSourceProvider).createGenres(custom))
              .getOrThrow();
      draft.values['genres'] = {...genres.whereType<int>(), ...ids}.toList();
      ref.invalidate(metadataTagsProvider('genres'));
    }
    for (final person in draft.values['credits'] as List) {
      if (person['_pendingAvatar'] case final Uint8List bytes) {
        final image =
            (await ref
                    .read(metadataImageRemoteDataSourceProvider)
                    .upload(
                      bytes: bytes,
                      filename: 'profile.png',
                      imageType: 'poster',
                    ))
                .getOrThrow();
        person['profile_path'] = image.hashPath;
        person.remove('_pendingAvatar');
      }
      if (person['person_guid'] == '') {
        person['person_guid'] = (await source.createCredit(
          person['name'] as String,
          profilePath: person['profile_path'] as String?,
        )).getOrThrow();
      }
    }
  },
);
