/// The default collage and saved custom image for one media library.
class MediaLibraryCover {
  /// Creates the cover state returned by the media library API.
  const MediaLibraryCover({
    this.posters = const [],
    this.poster = '',
    this.isCustom = false,
  });

  /// Posters used for the default collage.
  final List<String> posters;

  /// Server image path, retained even when the collage is selected.
  final String poster;

  /// Whether the library currently displays its custom image.
  final bool isCustom;

  /// Decodes the server's poster settings.
  factory MediaLibraryCover.fromJson(Map<String, dynamic> json) {
    return MediaLibraryCover(
      posters: (json['posters'] as List?)?.whereType<String>().toList() ?? [],
      poster: json['poster'] as String? ?? '',
      isCustom: json['poster_type'] == 1,
    );
  }
}
