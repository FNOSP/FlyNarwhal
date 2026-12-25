import 'dart:async';
import 'dart:typed_data';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../domain/entities/media_type.dart';
import '../../../data/models/home_models.dart';
import '../../../data/models/media_library_cover.dart';
import '../../../data/models/media_request_models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/providers.dart';
import '../../settings/app_language.dart';

part 'home_view_model.g.dart';

@riverpod
class MediaDbListNotifier extends _$MediaDbListNotifier {
  /// How many extra attempts are made after the first failure. The library row
  /// is the first thing on the home page, and the server has been observed
  /// rejecting it transiently (nginx 403) while sibling requests succeed, so a
  /// short retry usually recovers without the user noticing.
  static const int _maxRetries = 2;

  static const Duration _retryDelay = Duration(milliseconds: 800);

  /// Persists the cover and immediately updates the current library list.
  Future<void> saveCover({
    required String guid,
    required bool isCustom,
    required String poster,
    Uint8List? png,
  }) async {
    final remote = ref.read(mediaRemoteDataSourceProvider);
    final newPoster = isCustom && png != null
        ? (await remote.uploadLibraryCover(png)).getOrThrow()
        : poster;
    (await remote.setLibraryCover(
      guid: guid,
      isCustom: isCustom,
      poster: newPoster,
    )).getOrThrow();
    final current = state.valueOrNull;
    if (current == null) {
      ref.invalidateSelf();
      return;
    }
    state = AsyncData([
      for (final item in current)
        if (item.guid == guid)
          MediaDbListResponse(
            guid: item.guid,
            title: item.title,
            posters: item.posters,
            category: item.category,
            viewType: item.viewType,
            poster: newPoster,
            posterType: isCustom ? 1 : 0,
          )
        else
          item,
    ]);
    ref.invalidateSelf();
  }

  @override
  FutureOr<List<MediaDbListResponse>> build() async {
    final remote = ref.read(mediaRemoteDataSourceProvider);
    for (var attempt = 0; ; attempt++) {
      try {
        return (await remote.getMediaDbList()).getOrThrow();
      } catch (error) {
        // Only retry once the retries are exhausted does the failure surface,
        // so the caller shows a single toast for the whole attempt sequence.
        if (attempt >= _maxRetries) rethrow;
        await Future<void>.delayed(_retryDelay);
      }
    }
  }
}

/// Loads the server's current cover settings when the editor opens.
final libraryCoverProvider = FutureProvider.autoDispose
    .family<MediaLibraryCover, String>((ref, guid) async {
      final remote = ref.watch(mediaRemoteDataSourceProvider);
      return (await remote.getLibraryCover(guid)).getOrThrow();
    });

@riverpod
class MediaSumNotifier extends _$MediaSumNotifier {
  @override
  FutureOr<Map<String, int>> build() async {
    final remote = ref.read(mediaRemoteDataSourceProvider);
    return (await remote.getMediaSum()).getOrThrow();
  }
}

@riverpod
class PlayListNotifier extends _$PlayListNotifier {
  @override
  FutureOr<List<PlayDetailResponse>> build() async {
    final remote = ref.read(mediaRemoteDataSourceProvider);
    return (await remote.getPlayList()).getOrThrow();
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

@riverpod
class ItemListNotifier extends _$ItemListNotifier {
  /// Update a gallery in place while retaining the horizontal scroll position.
  void applyMetadata(ItemMetadataUpdate update) {
    final current = state.valueOrNull;
    if (current == null) return;
    final items = update.apply(current.list);
    if (identical(items, current.list)) return;
    state = AsyncData(ItemListQueryResponse(
      list: items,
      total: current.total,
      mdbName: current.mdbName,
      jumpList: current.jumpList,
    ));
  }

  @override
  FutureOr<ItemListQueryResponse> build(String guid) async {
    final request = ItemListQueryRequest(
      ancestorGuid: guid,
      tags: Tags(type: MediaType.libraryBrowseValues),
    );
    final remote = ref.read(mediaRemoteDataSourceProvider);
    try {
      final result = (await remote.getItemList(request)).getOrThrow();
      ref.keepAlive();
      return result;
    } catch (_) {
      rethrow;
    }
  }
}

// Favorite action result
class FavoriteActionResult {
  final String guid;
  final bool isFavorite;
  final bool success;
  final String message;
  final bool previousState;

  const FavoriteActionResult({
    required this.guid,
    required this.isFavorite,
    required this.success,
    required this.message,
    required this.previousState,
  });
}

// Watched action result
class WatchedActionResult {
  final String guid;
  final bool isWatched;
  final bool success;
  final String message;
  final bool previousState;

  const WatchedActionResult({
    required this.guid,
    required this.isWatched,
    required this.success,
    required this.message,
    required this.previousState,
  });
}

@riverpod
class FavoriteNotifier extends _$FavoriteNotifier {
  @override
  FavoriteActionResult? build() => null;

  Future<FavoriteActionResult> toggleFavorite(
    String guid,
    bool currentFavoriteState,
  ) async {
    final l10n = lookupAppLocalizations(
      AppLanguage.localeFromValue(ref.read(settingsProvider).language),
    );
    try {
      final remote = ref.read(mediaRemoteDataSourceProvider);
      final response = await remote.toggleFavorite(
        ItemGuidRequest(itemGuid: guid),
        isFavorite: currentFavoriteState,
      );
      final isSuccess = response.getOrElse(false);

      final result = FavoriteActionResult(
        guid: guid,
        isFavorite: !currentFavoriteState,
        success: isSuccess,
        message: isSuccess
            ? (currentFavoriteState
                  ? l10n.homeFavoriteRemoved
                  : l10n.homeFavorited)
            : (response.failureOrNull?.displayMessage ?? l10n.homeActionFailed),
        previousState: currentFavoriteState,
      );

      state = result;
      return result;
    } catch (e) {
      final result = FavoriteActionResult(
        guid: guid,
        isFavorite: currentFavoriteState,
        success: false,
        message: l10n.homeActionFailedWithError('$e'),
        previousState: currentFavoriteState,
      );
      state = result;
      return result;
    }
  }

  void clear() {
    state = null;
  }
}

@riverpod
class WatchedNotifier extends _$WatchedNotifier {
  @override
  WatchedActionResult? build() => null;

  Future<WatchedActionResult> toggleWatched(
    String guid,
    bool currentWatchedState,
  ) async {
    final l10n = lookupAppLocalizations(
      AppLanguage.localeFromValue(ref.read(settingsProvider).language),
    );
    try {
      final remote = ref.read(mediaRemoteDataSourceProvider);
      final response = await remote.toggleWatched(
        ItemGuidRequest(itemGuid: guid),
        isWatched: currentWatchedState,
      );
      final isSuccess = response.getOrElse(false);
      final result = WatchedActionResult(
        guid: guid,
        isWatched: !currentWatchedState,
        success: isSuccess,
        message: isSuccess
            ? (currentWatchedState
                  ? l10n.homeMarkedUnwatched
                  : l10n.homeMarkedWatched)
            : (response.failureOrNull?.displayMessage ?? l10n.homeActionFailed),
        previousState: currentWatchedState,
      );

      state = result;
      return result;
    } catch (e) {
      final result = WatchedActionResult(
        guid: guid,
        isWatched: currentWatchedState,
        success: false,
        message: l10n.homeActionFailedWithError('$e'),
        previousState: currentWatchedState,
      );
      state = result;
      return result;
    }
  }

  void clear() {
    state = null;
  }
}
