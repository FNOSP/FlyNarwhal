import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    as cache_manager;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/models/home_models.dart';
import '../../../../data/models/media_library_cover.dart';
import '../../../../domain/entities/media_type.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/providers.dart';
import '../../../shared/common/img_loading_progress_ring.dart';
import '../../../shared/common/media_poster_placeholder.dart';
import '../../../shared/common/scroll_row.dart';
import '../../../shared/dialogs/app_dialog.dart';
import '../../../shared/dialogs/image_crop_dialog.dart';
import '../../../shared/glass_menu_flyout.dart';
import '../../settings/widgets/settings_glass_controls.dart';
import '../home_view_model.dart';
import '../../../shared/g2_corner.dart';

part 'media_library_cover_editor.dart';

const _coverHeight = 174.0;
const _titleHeight = 35.0;

final _titleBelowProvider = Provider.family<bool, String>((ref, key) {
  return ref.watch(sharedPreferencesProvider).getBool(key) ?? false;
});

class MediaLibCardRow extends ConsumerWidget {
  final List<MediaDbListResponse> items;
  final ValueChanged<MediaDbListResponse> onItemClick;

  const MediaLibCardRow({
    super.key,
    required this.items,
    required this.onItemClick,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (items.isEmpty) return const SizedBox.shrink();
    final scaleFactor = resolveWindowScaleFactor(context);
    final prefs = ref.watch(preferencesManagerProvider);
    final baseUrl = prefs.getBaseUrl();
    final token = prefs.getToken();
    final cookie = prefs.getCookie();
    final httpHeaders = token != null || (cookie != null && cookie.isNotEmpty)
        ? {
            'Authorization': ?token,
            if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
          }
        : null;
    final canEdit = ref.watch(userInfoProvider).valueOrNull?.isAdmin == 1;
    final userGuid = ref.watch(currentUserGuidProvider);
    String preferenceKey(String guid) => 'libraryTitleBelow::$guid::$userGuid';
    final titlesBelow = {
      if (userGuid != null)
        for (final item in items)
          if (ref.watch(_titleBelowProvider(preferenceKey(item.guid))))
            item.guid,
    };
    final itemHeight = _coverHeight * scaleFactor;
    final extraHeight = titlesBelow.isEmpty ? 0.0 : _titleHeight * scaleFactor;
    final cacheManager = ref.watch(imageCacheManagerProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 32, bottom: 12),
          child: Text(
            AppLocalizations.of(context).homeMediaLibrary,
            style: FluentTheme.of(context).typography.subtitle
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        ScrollRow(
          height: itemHeight + extraHeight,
          padding: const EdgeInsets.symmetric(horizontal: 32),
          itemSpacing: 16 * scaleFactor,
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            final below = titlesBelow.contains(item.guid);
            Widget card({
              bool? titleBelow,
              bool hovered = false,
              List<String>? posters,
              String? customPoster,
              Widget? customPreview,
              double? scale,
            }) {
              return MediaLibraryCard(
                title: item.title,
                titleBelow: titleBelow ?? below,
                posters: posters ?? item.posters,
                customPoster: customPoster,
                customPreview: customPreview,
                category: item.category,
                baseUrl: baseUrl,
                httpHeaders: httpHeaders,
                scaleFactor: scale ?? scaleFactor,
                isHovered: hovered,
                cacheManager: cacheManager,
              );
            }

            return _LibraryCardHover(
              builder: (context, showMenu) => Stack(
                children: [
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: HoverButton(
                      key: ValueKey('media-lib-card-${item.title}'),
                      onPressed: () => onItemClick(item),
                      builder: (context, states) => card(
                        hovered: states.isHovered,
                        customPoster: item.posterType == 1 ? item.poster : null,
                      ),
                    ),
                  ),
                  if (canEdit && userGuid != null)
                    PositionedDirectional(
                      end: 8,
                      bottom: extraHeight + itemHeight * .21 + 5,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 160),
                        opacity: showMenu ? 1 : 0,
                        child: _LibraryCoverMenu(
                          guid: item.guid,
                          onEdit: () => showDialog<void>(
                            context: context,
                            barrierDismissible: false,
                            builder: (_) => _LibraryCoverEditor(
                              guid: item.guid,
                              preferenceKey: preferenceKey(item.guid),
                              preview: (posters, poster, image, titleBelow) =>
                                  card(
                                    titleBelow: titleBelow,
                                    posters: posters,
                                    customPoster: poster,
                                    customPreview: image,
                                    scale: 1,
                                  ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class MediaLibraryCard extends StatelessWidget {
  /// Whether the name appears outside the framed image.
  final bool titleBelow;
  final String title;
  final List<String> posters;
  final String? customPoster;
  final Widget? customPreview;
  final String category;
  final String? baseUrl;
  final Map<String, String>? httpHeaders;
  final double scaleFactor;
  final bool isHovered;
  final cache_manager.CacheManager cacheManager;

  const MediaLibraryCard({
    super.key,
    required this.title,
    this.titleBelow = false,
    required this.posters,
    this.customPoster,
    this.customPreview,
    required this.category,
    required this.baseUrl,
    required this.httpHeaders,
    required this.scaleFactor,
    required this.isHovered,
    required this.cacheManager,
  });

  @override
  Widget build(BuildContext context) {
    // 与 Web 首页媒体库卡片一致：IPTV 库无封面时显示直播占位图，
    // 其余库显示通用"无封面"占位图。
    final placeholderType = category == 'IPTV'
        ? MediaType.liveChannel
        : MediaType.video;
    final visiblePosters = posters
        .where((p) => p.trim().isNotEmpty)
        .toSet()
        .take(3)
        .toList();
    final poster = customPoster;
    final custom =
        customPreview ??
        (poster == null || poster.trim().isEmpty
            ? null
            : _PosterImage(
                key: const ValueKey('media-library-custom-cover'),
                poster: poster,
                placeholderType: placeholderType,
                baseUrl: baseUrl,
                httpHeaders: httpHeaders,
                cacheManager: cacheManager,
              ));
    final borderRadius = 12 * scaleFactor;
    final innerRadius = (borderRadius - 2).clamp(0.0, double.infinity);
    final width = 240 * scaleFactor;

    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 240 / _coverHeight,
            child: Container(
              decoration: g2Decoration(
                borderRadius: BorderRadius.circular(borderRadius),
                side: BorderSide(
                  color: Colors.grey[120].withValues(alpha: 0.6),
                ),
                color: Colors.transparent,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.all(4 * scaleFactor),
                    child: Container(
                      decoration: g2Decoration(
                        borderRadius: BorderRadius.circular(innerRadius),
                        color: Colors.grey[20].withValues(alpha: 0.12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          if (titleBelow)
                            SizedBox.expand(
                              child:
                                  custom ??
                                  _PosterRow(
                                    posters: visiblePosters,
                                    placeholderType: placeholderType,
                                    baseUrl: baseUrl,
                                    httpHeaders: httpHeaders,
                                    cacheManager: cacheManager,
                                  ),
                            )
                          else if (custom != null)
                            Column(
                              children: [
                                Expanded(
                                  flex: 79,
                                  child: SizedBox.expand(child: custom),
                                ),
                                Expanded(
                                  flex: 21,
                                  child:
                                      poster == null ||
                                          poster.trim().isEmpty ||
                                          customPreview != null
                                      ? const SizedBox.expand()
                                      : Opacity(
                                          opacity: .12,
                                          child: Transform.flip(
                                            flipY: true,
                                            child: SizedBox.expand(
                                              child: _PosterImage(
                                                poster: poster,
                                                placeholderType:
                                                    placeholderType,
                                                baseUrl: baseUrl,
                                                httpHeaders: httpHeaders,
                                                cacheManager: cacheManager,
                                              ),
                                            ),
                                          ),
                                        ),
                                ),
                              ],
                            )
                          else
                            Column(
                              children: [
                                Expanded(
                                  flex: 7,
                                  child: _PosterRow(
                                    posters: visiblePosters,
                                    placeholderType: placeholderType,
                                    baseUrl: baseUrl,
                                    httpHeaders: httpHeaders,
                                    cacheManager: cacheManager,
                                  ),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Transform(
                                    alignment: Alignment.center,
                                    transform: Matrix4.identity()
                                      ..scaleByDouble(1.0, -1.0, 1.0, 1.0),
                                    child: _PosterRow(
                                      posters: visiblePosters,
                                      placeholderType: placeholderType,
                                      baseUrl: baseUrl,
                                      httpHeaders: httpHeaders,
                                      cacheManager: cacheManager,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          if (!titleBelow)
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                widthFactor: 1,
                                heightFactor: custom == null ? 0.3 : 0.21,
                                child: Container(
                                  color: custom == null
                                      ? const Color(0xE61C1C1C)
                                      : null,
                                  alignment: Alignment.center,
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: FluentTheme.of(context)
                                        .typography
                                        .caption
                                        ?.copyWith(
                                          fontWeight: FontWeight.normal,
                                          fontSize: 14 * scaleFactor,
                                          color: Colors.white,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      opacity: isHovered ? 1 : 0,
                      child: Container(
                        color: const Color(0xFF1C1C1C).withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (titleBelow)
            SizedBox(
              height: _titleHeight * scaleFactor,
              child: Center(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FluentTheme.of(context).typography.body
                      ?.copyWith(fontSize: 14 * scaleFactor),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PosterRow extends StatelessWidget {
  final List<String> posters;
  final MediaType placeholderType;
  final String? baseUrl;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;

  const _PosterRow({
    required this.posters,
    required this.placeholderType,
    required this.baseUrl,
    required this.httpHeaders,
    required this.cacheManager,
  });

  @override
  Widget build(BuildContext context) {
    if (posters.isEmpty) {
      return Container(
        color: Colors.grey[140].withValues(alpha: 0.2),
        alignment: Alignment.center,
        child: MediaPosterPlaceholder(type: placeholderType),
      );
    }

    final widthFactor = (posters.length / 3).clamp(0.0, 1.0);
    return Align(
      alignment: Alignment.center,
      child: FractionallySizedBox(
        widthFactor: widthFactor,
        child: SizedBox.expand(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: posters.map((poster) {
              return Expanded(
                child: _PosterImage(
                  poster: poster,
                  placeholderType: placeholderType,
                  baseUrl: baseUrl,
                  httpHeaders: httpHeaders,
                  cacheManager: cacheManager,
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

class _PosterImage extends StatelessWidget {
  final String poster;
  final MediaType placeholderType;
  final String? baseUrl;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;

  const _PosterImage({
    super.key,
    required this.poster,
    required this.placeholderType,
    required this.baseUrl,
    required this.httpHeaders,
    required this.cacheManager,
  });

  @override
  Widget build(BuildContext context) {
    final imageUrl = _buildPosterUrl(baseUrl, poster);
    if (imageUrl == null) {
      return Container(
        color: Colors.grey[140].withValues(alpha: 0.2),
        alignment: Alignment.center,
        child: MediaPosterPlaceholder(type: placeholderType),
      );
    }

    return CachedNetworkImage(
      imageUrl: imageUrl,
      // Match the ResizeImage key used by FnCachedImage for the same poster.
      memCacheWidth: imageUrl.endsWith('?w=400') ? 400 : null,
      httpHeaders: httpHeaders,
      cacheManager: cacheManager,
      fit: BoxFit.cover,
      fadeOutDuration: const Duration(milliseconds: 120),
      errorWidget: (context, url, error) =>
          const Center(child: Icon(FluentIcons.error)),
      placeholder: (context, url) => const ImgLoadingProgressRing(),
    );
  }
}

String? _buildPosterUrl(String? baseUrl, String poster) {
  final trimmed = poster.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  if (baseUrl == null) return null;
  final suffix = trimmed.contains('?') ? '' : '?w=400';
  final path = trimmed.startsWith('/') ? trimmed : '/$trimmed';
  return '$baseUrl/v/api/v1/sys/img$path$suffix';
}

double resolveWindowScaleFactor(BuildContext context) {
  final windowWidth = MediaQuery.of(context).size.width;
  final windowScaleFactor = windowWidth / 1280.0;
  if (windowScaleFactor == 1) {
    return 1;
  }
  final scaled = 1 + (windowScaleFactor - 1) * 0.3;
  return scaled.clamp(1.0, 1.3);
}
