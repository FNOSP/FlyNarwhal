import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../providers/providers.dart';
import 'img_loading_progress_ring.dart';

/// 统一网络图片组件——所有页面通过此组件加载远程图片，共享同一个缓存管理器。
class FnCachedImage extends ConsumerStatefulWidget {
  final String posterPath;
  final BoxFit fit;
  final double? placeholderSize;
  final double? width;

  /// Server-side resize hint, independent of the legacy memory decode width.
  final int? requestWidth;
  final Widget? errorWidget;
  final Widget? placeholder;

  /// Custom builder for the loaded image, receiving its [ImageProvider].
  final ImageWidgetBuilder? imageBuilder;
  final Duration fadeOutDuration;

  const FnCachedImage({
    super.key,
    required this.posterPath,
    this.fit = BoxFit.cover,
    this.placeholderSize,
    this.width,
    this.requestWidth,
    this.errorWidget,
    this.placeholder,
    this.imageBuilder,
    this.fadeOutDuration = const Duration(milliseconds: 120),
  });

  @override
  ConsumerState<FnCachedImage> createState() => _FnCachedImageState();
}

class _FnCachedImageState extends ConsumerState<FnCachedImage> {
  Timer? _retryTimer;
  int _attempt = 0;
  static const _retryDelays = [
    Duration(milliseconds: 500),
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
  ];

  @override
  void didUpdateWidget(covariant FnCachedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.posterPath != widget.posterPath) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _attempt = 0;
    }
  }

  void _retryGeneratedPoster() {
    if (!widget.posterPath.contains('/poster-') ||
        _attempt >= _retryDelays.length ||
        _retryTimer != null) {
      return;
    }
    // The unmatch response can precede generation of the new video's still.
    // Retry only generated stills; a failed request must not require a page refresh.
    _retryTimer = Timer(_retryDelays[_attempt], () {
      _retryTimer = null;
      if (mounted) setState(() => _attempt++);
    });
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesManagerProvider);
    final baseUrl = prefs.getBaseUrl();
    final token = prefs.getToken();
    final cookie = prefs.getCookie();
    final cacheManager = ref.watch(imageCacheManagerProvider);

    final resolvedPath = widget.posterPath.trim();
    final imageUrl = baseUrl != null && resolvedPath.isNotEmpty
        ? _buildUrl(baseUrl, resolvedPath)
        : null;

    final httpHeaders = token != null || (cookie != null && cookie.isNotEmpty)
        ? {
            'Authorization': ?token,
            if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
          }
        : null;

    if (imageUrl == null) {
      return widget.errorWidget ??
          const Center(child: Icon(FluentIcons.file_image));
    }

    return CachedNetworkImage(
      imageUrl: generatedPosterRetryUrl(imageUrl, _attempt),
      // Some origins ignore the requested pixel width or supply a signed URL.
      memCacheWidth: switch (widget.width) {
        final pixels? when pixels.isFinite && pixels >= 1 => pixels.round(),
        _ => null,
      },
      httpHeaders: httpHeaders,
      cacheManager: cacheManager,
      fit: widget.fit,
      imageBuilder: widget.imageBuilder,
      fadeOutDuration: widget.fadeOutDuration,
      errorWidget: (context, url, error) {
        _retryGeneratedPoster();
        return widget.errorWidget ??
            const Center(child: Icon(FluentIcons.error));
      },
      placeholder: (context, url) =>
          widget.placeholder ??
          ImgLoadingProgressRing(size: widget.placeholderSize ?? 32.0),
    );
  }

  String _buildUrl(String baseUrl, String path) {
    final lowerPath = path.toLowerCase();
    final normalizedBaseUrl = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    if (lowerPath.startsWith('http://') || lowerPath.startsWith('https://')) {
      return path;
    }
    final suffix = path.contains('?')
        ? ''
        : (widget.requestWidth != null
              ? '?w=${widget.requestWidth}'
              : widget.width != null
              ? '?w=${widget.width!.round()}'
              : '');
    if (path.startsWith('/v/api/v1/sys/img') ||
        path.startsWith(ApiEndpoints.scrapPosterPrefix)) {
      return '$normalizedBaseUrl$path$suffix';
    }
    if (path.startsWith('v/api/v1/sys/img')) {
      return '$normalizedBaseUrl/$path$suffix';
    }
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return '$normalizedBaseUrl/v/api/v1/sys/img$normalizedPath$suffix';
  }
}

/// 返回 backdrop 使用的 [CachedNetworkImageProvider]，供 [Image] 组件使用。
CachedNetworkImageProvider fnCachedImageProvider(
  WidgetRef ref,
  String posterPath, {
  double? width,
}) {
  final prefs = ref.read(preferencesManagerProvider);
  final baseUrl = prefs.getBaseUrl();
  final token = prefs.getToken();
  final cookie = prefs.getCookie();
  final cacheManager = ref.read(imageCacheManagerProvider);

  final resolvedPath = posterPath.trim();
  final lowerPath = resolvedPath.toLowerCase();
  final normalizedBaseUrl = baseUrl?.endsWith('/') == true
      ? baseUrl!.substring(0, baseUrl.length - 1)
      : baseUrl;
  final suffix = resolvedPath.contains('?')
      ? ''
      : (width != null ? '?w=${width.round()}' : '');
  String imageUrl;
  if (baseUrl != null && resolvedPath.isNotEmpty) {
    if (lowerPath.startsWith('http://') || lowerPath.startsWith('https://')) {
      imageUrl = resolvedPath;
    } else if (resolvedPath.startsWith('/v/api/v1/sys/img')) {
      imageUrl = '$normalizedBaseUrl$resolvedPath$suffix';
    } else if (resolvedPath.startsWith('v/api/v1/sys/img')) {
      imageUrl = '$normalizedBaseUrl/$resolvedPath$suffix';
    } else {
      final normalizedPath = resolvedPath.startsWith('/')
          ? resolvedPath
          : '/$resolvedPath';
      imageUrl = '$normalizedBaseUrl/v/api/v1/sys/img$normalizedPath$suffix';
    }
  } else {
    imageUrl = resolvedPath;
  }

  final httpHeaders = token != null || (cookie != null && cookie.isNotEmpty)
      ? <String, String>{
          'Authorization': ?token,
          if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
        }
      : null;

  return CachedNetworkImageProvider(
    imageUrl,
    headers: httpHeaders,
    cacheManager: cacheManager,
  );
}

/// Gives a newly generated still a fresh cache key after a transient failure.
/// Existing queries (including requested pixel width) remain unchanged.
String generatedPosterRetryUrl(String url, int attempt) {
  if (attempt == 0) return url;
  final uri = Uri.parse(url);
  return uri
      .replace(
        queryParameters: {...uri.queryParameters, 'poster_retry': '$attempt'},
      )
      .toString();
}
