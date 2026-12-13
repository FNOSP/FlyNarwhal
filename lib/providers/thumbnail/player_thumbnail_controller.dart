import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/remote/fly_narwhal_remote_data_source.dart';
import '../../data/models/fly_narwhal/index.dart';
import '../../data/storage/fly_narwhal_settings.dart';
import '../../data/storage/thumbnail_sprite_cache.dart';

/// A hover preview: the decoded sheet plus the crop rect of the hovered frame.
class SpritePreview {
  /// An independent handle to the cached pixels, owned by the progress bar.
  final ui.Image image;
  final ui.Rect srcRect;

  /// thumbWidth / thumbHeight, so the widget can keep the frame aspect.
  final double aspectRatio;

  const SpritePreview({
    required this.image,
    required this.srcRect,
    required this.aspectRatio,
  });
}

/// Player-side sprite previews for one media guid (family provider).
///
/// Fetches the task metadata once per playback session; when the task is
/// COMPLETED on an unchanged file, `previewAt` lazily resolves the hovered
/// frame through the decoded cache → disk cache → network, fetching only the
/// single sheet that covers the hover position. Any failure (404, decode,
/// network) resolves to null: the progress bar simply shows no preview.
class PlayerThumbnailController extends StateNotifier<ThumbnailMetadata?> {
  final FlyNarwhalRemoteDataSource _remoteDataSource;
  final FlyNarwhalSettings _settings;
  final ThumbnailSpriteCache _spriteCache;
  final ThumbnailDecodedSheetCache _decodedCache;
  final String _mediaGuid;

  final Set<int> _failedSheets = <int>{};

  /// `guid#generation#sheet` → the in-flight load of that sheet, so the main
  /// hover path and the prefetcher share one fetch and one decode.
  final Map<String, Future<void>> _inFlightDecodes = {};
  int _cacheEpoch = 0;
  int _metadataEpoch = 0;
  int? _hoveredSheet;
  int _requestToken = 0;
  bool _initialized = false;

  PlayerThumbnailController(
    this._remoteDataSource,
    this._settings,
    this._spriteCache,
    this._decodedCache,
    this._mediaGuid,
  ) : super(null);

  /// Fetch metadata once; only a ready task enables previews. Pass [filePath]
  /// (the local NAS path being played) when known: a server >= 2.1.0 then
  /// adopts sprites its scheduled scan generated for the same file, so a video
  /// the user never manually triggered still gets hover previews.
  Future<void> init({String? filePath}) async {
    if (_initialized) return;
    _initialized = true;
    final epoch = _metadataEpoch;
    if (!_settings.enabled || _mediaGuid.isEmpty) return;
    try {
      final result = await _remoteDataSource.getThumbnailStatus(
        _mediaGuid,
        filePath: filePath,
      );
      if (!mounted || epoch != _metadataEpoch) return;
      final metadata = result.getOrThrow().data;
      if (metadata != null && metadata.isReady) {
        state = metadata;
      }
    } catch (_) {
      // Unavailable server or old route: stay without previews.
    }
  }

  bool get hasPreviews => state?.isReady ?? false;

  Future<SpritePreview?> previewAt(Duration hoverTime) async {
    if (!mounted) return null;
    final metadata = state;
    if (metadata == null || !metadata.isReady) return null;
    final frame = metadata.frameAt(hoverTime);
    if (frame == null) return null;

    final sheet = frame.sheetIndex;
    if (_failedSheets.contains(sheet)) return null;

    final token = ++_requestToken;
    final changed = _hoveredSheet != sheet;
    _hoveredSheet = sheet;
    var image = _decodedCache.get(_mediaGuid, metadata.generation, sheet);
    final missed = image == null;
    if (missed) {
      await _loadSheet(metadata, sheet, token);
      if (!mounted || token != _requestToken) return null;
      image = _decodedCache.get(_mediaGuid, metadata.generation, sheet);
      if (image == null) return null;
    }
    if ((changed || missed) && _decodedCache.canPrefetch(image)) {
      unawaited(_prefetchAdjacent(metadata, sheet, _cacheEpoch));
    }
    return _preview(image, frame, metadata);
  }

  // Reserve capacity for an interactive request by prefetching one neighbor
  // at a time. Obsolete hover requests never start another queued decode.
  Future<void> _loadSheet(
    ThumbnailMetadata metadata,
    int sheet,
    int token,
  ) async {
    final generation = metadata.generation;
    final key = '$_mediaGuid#$generation#$sheet';
    final epoch = _cacheEpoch;
    while (mounted && epoch == _cacheEpoch && token == _requestToken) {
      if (_decodedCache.contains(_mediaGuid, generation, sheet)) return;
      final pending = _inFlightDecodes[key];
      if (pending != null) {
        await pending;
        return;
      }
      if (_inFlightDecodes.length >= 2) {
        await Future.any(_inFlightDecodes.values);
        continue;
      }
      final future = _resolveSheet(metadata, sheet, epoch);
      _inFlightDecodes[key] = future;
      try {
        await future;
      } finally {
        if (identical(_inFlightDecodes[key], future)) {
          _inFlightDecodes.remove(key);
        }
      }
      return;
    }
  }

  Future<void> _resolveSheet(
    ThumbnailMetadata metadata,
    int sheet,
    int epoch,
  ) async {
    final generation = metadata.generation;
    bool current() => mounted && epoch == _cacheEpoch;
    try {
      var bytes = await _spriteCache.readBytes(_mediaGuid, generation, sheet);
      if (!current()) return;
      if (bytes == null) {
        final fetched = await _remoteDataSource.fetchSpriteBytes(
          guid: _mediaGuid,
          index: sheet,
          generation: generation,
        );
        if (!current()) return;
        final data = fetched.dataOrNull;
        if (data == null || data.isEmpty) {
          _failedSheets.add(sheet);
          return;
        }
        bytes = data;
        await _spriteCache.writeBytes(_mediaGuid, generation, sheet, data);
        if (!current()) return;
      }
      final decoding = _decode(bytes);
      final image = await decoding.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          decoding.then((lateImage) => lateImage.dispose()).ignore();
          throw TimeoutException('Thumbnail decode timed out');
        },
      );
      if (!current()) {
        image.dispose();
        return;
      }
      _decodedCache.put(_mediaGuid, generation, sheet, image);
    } catch (_) {
      if (current()) _failedSheets.add(sheet);
    }
  }

  Future<void> _prefetchAdjacent(
    ThumbnailMetadata metadata,
    int sheet,
    int epoch,
  ) async {
    for (final adjacent in [sheet - 1, sheet + 1]) {
      if (!mounted || epoch != _cacheEpoch || sheet != _hoveredSheet) return;
      if (adjacent < 0 || adjacent >= metadata.sheetCount) continue;
      if (_failedSheets.contains(adjacent)) continue;
      await _loadSheet(metadata, adjacent, _requestToken);
    }
  }

  /// Prevent pending reads and decodes from repopulating the cleared cache.
  void dropDecodedSheets() {
    _cacheEpoch++;
    _requestToken++;
    _hoveredSheet = null;
    _inFlightDecodes.clear();
    _decodedCache.clear();
  }

  /// Invalidate everything (e.g. the detail page regenerated the sprites).
  void invalidate() {
    _metadataEpoch++;
    _initialized = false;
    _failedSheets.clear();
    state = null;
    dropDecodedSheets();
  }

  SpritePreview _preview(
    ui.Image image,
    SpriteFrameRef frame,
    ThumbnailMetadata metadata,
  ) {
    return SpritePreview(
      image: image.clone(),
      srcRect: frame.srcRect,
      aspectRatio: metadata.thumbHeight > 0
          ? metadata.thumbWidth / metadata.thumbHeight
          : 16 / 9,
    );
  }

  Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  @override
  void dispose() {
    dropDecodedSheets();
    super.dispose();
  }
}
