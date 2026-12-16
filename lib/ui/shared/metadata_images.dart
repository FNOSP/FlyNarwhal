import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/network/api_result.dart';
import '../../l10n/generated/app_localizations.dart';
import 'dialogs/app_dialog.dart';
import 'dialogs/image_crop_dialog.dart';
import '../../data/datasources/remote/metadata_image_remote_data_source.dart';
import '../../providers/metadata_image_providers.dart';
import '../../providers/providers.dart';
import 'common/fn_cached_image.dart';

/// Metadata image fields. Keep a [GlobalKey] to call [MetadataImagesState.uploadPending]
/// before saving the enclosing metadata form.
class MetadataImages extends ConsumerStatefulWidget {
  /// Creates editable image fields identified by their web metadata keys.
  const MetadataImages({
    super.key,
    required this.values,
    required this.fields,
    required this.onChanged,
    required this.disabled,
    required this.guid,
    required this.type,
  });

  /// Current form values, including image lock and static option values.
  final Map<String, dynamic> values;

  /// Web image field names, such as `posters`, `backdrops`, and `logos`.
  final List<String> fields;

  /// Reports field and lock changes to the enclosing form.
  final void Function(String field, Object? value) onChanged;

  /// Whether editing is disabled.
  final bool disabled;

  /// Metadata item identifier.
  final String guid;

  /// Web resource type, such as `Movie` or `Directory`.
  final String type;

  @override
  MetadataImagesState createState() => MetadataImagesState();
}

class _PendingImage {
  const _PendingImage(this.bytes, this.filename);
  final Uint8List bytes;
  final String filename;
}

/// State used to upload locally selected images before saving metadata.
class MetadataImagesState extends ConsumerState<MetadataImages> {
  final _pending = <String, _PendingImage>{};
  final _previews = <String, MetadataImageResult>{};
  late List<dynamic> _initialPosterList;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _initialPosterList = List<dynamic>.from(
      widget.values['poster_list'] is List
          ? widget.values['poster_list'] as List
          : const [],
    );
  }

  @override
  void didUpdateWidget(covariant MetadataImages oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.guid != widget.guid || oldWidget.type != widget.type) {
      _pending.clear();
      _previews.clear();
      _initialPosterList = List<dynamic>.from(
        widget.values['poster_list'] is List
            ? widget.values['poster_list'] as List
            : const [],
      );
    }
  }

  /// Uploads pending files and reports each resulting hash path through
  /// [MetadataImages.onChanged]. Throws on failure so the caller can stop saving.
  Future<void> uploadPending() async {
    if (_busy) throw StateError('Image operation already in progress');
    setState(() => _busy = true);
    try {
      for (final entry in _pending.entries.toList()) {
        final image = entry.value;
        final result =
            (await ref
                    .read(metadataImageRemoteDataSourceProvider)
                    .upload(
                      bytes: image.bytes,
                      filename: image.filename,
                      imageType: _uploadType(entry.key),
                    ))
                .getOrThrow();
        if (!mounted) throw StateError('Image editor was disposed');
        if (identical(_pending[entry.key], image)) {
          _pending.remove(entry.key);
          _previews[entry.key] = result;
          widget.onChanged(entry.key, result.hashPath);
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _uploadType(String field) => switch (field) {
    'backdrops' => 'backdrop',
    'logos' => 'logo',
    _ => 'poster',
  };
  bool get _isFolder => widget.type.toLowerCase() == 'directory';
  bool get _isVideo => widget.type.toLowerCase() == 'video';
  String _text(String en, String zh, [String? hant]) {
    final locale = Localizations.localeOf(context);
    if (locale.languageCode != 'zh') return en;
    return locale.scriptCode == 'Hant' ||
            locale.countryCode == 'TW' ||
            locale.countryCode == 'HK'
        ? hant ?? zh
        : zh;
  }

  String _label(String field) => switch (field) {
    'posters' => _text('Cover', '封面'),
    'backdrops' => _text('Background', '背景'),
    'logos' => 'Logo',
    _ => field,
  };

  void _change(String field, String value, {MetadataImageResult? preview}) {
    setState(() {
      _pending.remove(field);
      if (preview == null) {
        _previews.remove(field);
      } else {
        _previews[field] = preview;
      }
    });
    if (_isFolder && field == 'posters' && value.isNotEmpty) {
      widget.onChanged('poster_type', 1);
    }
    widget.onChanged(field, value);
  }

  Future<void> _pick(String field) async {
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: 'Images',
            extensions: ['jpg', 'jpeg', 'png', 'webp'],
          ),
        ],
      );
      if (file == null || !mounted) return;
      if (await file.length() > 5 * 1024 * 1024) {
        throw const FormatException('Maximum image size is 5 MB');
      }
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      late final ui.Image source;
      try {
        source = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      final Uint8List? png;
      try {
        if (!mounted || widget.disabled) return;
        final original = Size(
          source.width.toDouble(),
          source.height.toDouble(),
        );
        Size fit(double ratio) =>
            applyBoxFit(BoxFit.cover, original, Size(ratio, 1)).source;
        png = await showDialog<Uint8List>(
          context: context,
          barrierDismissible: false,
          builder: (context) => ImageCropDialog(
            image: source,
            outputs: {
              if (field == 'logos')
                '${source.width} × ${source.height}': original,
              if (field == 'posters' && widget.type != 'Episode')
                '2:3': fit(2 / 3),
              '16:9': fit(16 / 9),
            },
          ),
        );
      } finally {
        source.dispose();
      }
      if (!mounted || png == null) return;
      setState(() {
        _pending[field] = _PendingImage(png!, 'crop.png');
        _previews.remove(field);
      });
      if (_isFolder && field == 'posters') widget.onChanged('poster_type', 1);
      widget.onChanged('${field}_locked', true);
    } catch (error) {
      if (mounted) await _error(error);
    }
  }

  Future<void> _error(Object error) => showDialog<void>(
    context: context,
    builder: (context) => AppDialog<void>(
      title: _text('Image operation failed', '图片操作失败', '圖片操作失敗'),
      content: Text(error is FailureInfo ? error.displayMessage : '$error'),
      primaryButtonText: AppLocalizations.of(context).commonConfirm,
      onPrimaryPressed: () => Navigator.pop(context),
    ),
  );

  Future<void> _search(String field) async {
    final result = await showDialog<MetadataImageResult>(
      context: context,
      builder: (_) => _ImageSearchDialog(
        guid: widget.guid,
        category: widget.type.toLowerCase(),
        photoType: field == 'posters' && widget.type.toLowerCase() == 'episode'
            ? 'stills'
            : field,
        selected: widget.values[field]?.toString() ?? '',
      ),
    );
    if (result != null && mounted) {
      _change(field, result.hashPath, preview: result);
    }
  }

  Future<void> _reset(String field) async {
    if (_isFolder && field == 'posters') {
      setState(() {
        _pending.remove(field);
        _previews.remove(field);
      });
      widget.onChanged('poster_type', 0);
      widget.onChanged('poster_list', List<dynamic>.from(_initialPosterList));
      widget.onChanged(field, '');
      return;
    }
    setState(() => _busy = true);
    try {
      final image =
          (await ref
                  .read(metadataImageRemoteDataSourceProvider)
                  .screenshot(widget.guid))
              .getOrThrow();
      if (mounted) _change(field, image.hashPath, preview: image);
    } catch (error) {
      if (mounted) await _error(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final category = widget.type.toLowerCase();
    final canSearch = const {
      'movie',
      'tv',
      'season',
      'episode',
      'person',
    }.contains(category);
    final official =
        widget.values['is_official'] == true ||
        widget.values['is_official'] == 1;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 32) / 3;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final field in widget.fields)
              SizedBox(
                key: ValueKey('metadata-image-$field'),
                width: width > 120 ? width : constraints.maxWidth,
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        color: theme.resources.cardBackgroundFillColorDefault,
                        child: Column(
                          children: [
                            AspectRatio(
                              aspectRatio: 16 / 9,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  _image(field),
                                  Align(
                                    alignment: Alignment.bottomCenter,
                                    child: Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: Wrap(
                                        spacing: 3,
                                        children: [
                                          _action(
                                            'metadata-delete-$field',
                                            FluentIcons.delete,
                                            _text('Remove', '移除', '移除'),
                                            widget.disabled || _busy
                                                ? null
                                                : () {
                                                    if (_isFolder &&
                                                        field == 'posters') {
                                                      widget.onChanged(
                                                        'poster_list',
                                                        <dynamic>[],
                                                      );
                                                      widget.onChanged(
                                                        'poster_type',
                                                        1,
                                                      );
                                                    }
                                                    _change(field, '');
                                                  },
                                          ),
                                          if (canSearch)
                                            _action(
                                              'metadata-search-$field',
                                              FluentIcons.search,
                                              _text('Search', '搜索', '搜尋'),
                                              widget.disabled ||
                                                      _busy ||
                                                      !official
                                                  ? null
                                                  : () => _search(field),
                                            ),
                                          _action(
                                            'metadata-upload-$field',
                                            FluentIcons.upload,
                                            _text('Upload', '上传', '上傳'),
                                            widget.disabled || _busy
                                                ? null
                                                : () => _pick(field),
                                          ),
                                          if (field == 'posters' &&
                                              (_isVideo ||
                                                  (_isFolder &&
                                                      _initialPosterList
                                                          .isNotEmpty)))
                                            _action(
                                              'metadata-refresh-$field',
                                              FluentIcons.refresh,
                                              _text('Reset', '重置'),
                                              widget.disabled || _busy
                                                  ? null
                                                  : () => _reset(field),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: Text(_label(field))),
                                  _action(
                                    'metadata-lock-$field',
                                    widget.values['${field}_locked'] == true
                                        ? FluentIcons.lock
                                        : FluentIcons.unlock,
                                    _text('Toggle lock', '切换锁定', '切換鎖定'),
                                    widget.disabled || _busy
                                        ? null
                                        : () => widget.onChanged(
                                            '${field}_locked',
                                            widget.values['${field}_locked'] !=
                                                true,
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _action(
    String id,
    IconData icon,
    String tooltip,
    VoidCallback? onPressed,
  ) => Tooltip(
    message: tooltip,
    child: IconButton(
      key: ValueKey(id),
      icon: Icon(icon, size: 16),
      onPressed: onPressed,
    ),
  );

  Widget _image(String field) {
    final pending = _pending[field];
    if (pending != null) {
      return Image.memory(pending.bytes, fit: BoxFit.contain);
    }
    final preview = _previews[field];
    final value = widget.values[field]?.toString() ?? '';
    if (preview != null &&
        preview.hashPath == value &&
        preview.filename.isNotEmpty) {
      final prefs = ref.watch(preferencesManagerProvider);
      final base = prefs.getBaseUrl() ?? '';
      return Image.network(
        '$base${ApiEndpoints.metadataImagePreview(preview.filename)}',
        fit: BoxFit.contain,
        headers: {
          'Authorization': prefs.getToken() ?? '',
          if ((prefs.getCookie() ?? '').isNotEmpty)
            'Cookie': prefs.getCookie()!,
        },
        errorBuilder: (_, _, _) =>
            const Center(child: Icon(FluentIcons.file_image)),
      );
    }
    if (_isFolder &&
        field == 'posters' &&
        widget.values['poster_type'] == 0 &&
        _initialPosterList.isNotEmpty) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final path in _initialPosterList.whereType<String>().take(3))
            Expanded(child: FnCachedImage(posterPath: path)),
        ],
      );
    }
    if (value.isEmpty) {
      return const Center(child: Icon(FluentIcons.file_image, size: 32));
    }
    return FnCachedImage(posterPath: value, fit: BoxFit.contain);
  }
}

class _ImageSearchDialog extends ConsumerStatefulWidget {
  const _ImageSearchDialog({
    required this.guid,
    required this.category,
    required this.photoType,
    required this.selected,
  });
  final String guid, category, photoType, selected;
  @override
  ConsumerState<_ImageSearchDialog> createState() => _ImageSearchDialogState();
}

class _ImageSearchDialogState extends ConsumerState<_ImageSearchDialog> {
  late Future<List<MetadataImageResult>> _future;
  MetadataImageResult? _selected;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = ref
        .read(metadataImageRemoteDataSourceProvider)
        .search(
          guid: widget.guid,
          category: widget.category,
          photoType: widget.photoType,
        )
        .then((value) {
          final images = value.getOrThrow();
          for (final image in images) {
            if (image.hashPath == widget.selected) {
              _selected = image;
              break;
            }
          }
          return images;
        });
  }

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final prefs = ref.watch(preferencesManagerProvider);
    final l = AppLocalizations.of(context);
    return AppDialog<MetadataImageResult>(
      constraints: const BoxConstraints(maxWidth: 680, maxHeight: 640),
      title: zh ? '搜索图片' : 'Search images',
      onClose: () => Navigator.pop(context),
      content: SizedBox(
        width: 630,
        height: 460,
        child: FutureBuilder<List<MetadataImageResult>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: ProgressRing());
            }
            if (snapshot.hasError) {
              return Center(
                child: Button(
                  onPressed: () => setState(_load),
                  child: Text(zh ? '重试' : 'Retry'),
                ),
              );
            }
            final images = snapshot.data ?? [];
            if (images.isEmpty) {
              return Center(child: Text(zh ? '没有搜索结果' : 'No images found'));
            }
            final columns =
                widget.photoType == 'posters' || widget.photoType == 'profiles'
                ? 4
                : 2;
            return GridView.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: columns == 4 ? 2 / 3 : 16 / 9,
              ),
              itemCount: images.length,
              itemBuilder: (context, index) {
                final image = images[index];
                final selected =
                    (_selected?.hashPath ?? widget.selected) == image.hashPath;
                return HoverButton(
                  key: ValueKey('metadata-choice-${widget.photoType}-$index'),
                  onPressed: () => setState(() => _selected = image),
                  builder: (context, states) => Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: selected
                            ? FluentTheme.of(context).accentColor
                            : FluentTheme.of(context)
                                  .resources
                                  .controlStrokeColorDefault,
                        width: selected ? 3 : 1,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: Image.network(
                        '${prefs.getBaseUrl() ?? ''}${ApiEndpoints.metadataImagePreview(image.filename)}',
                        fit: BoxFit.contain,
                        headers: {
                          'Authorization': prefs.getToken() ?? '',
                          if ((prefs.getCookie() ?? '').isNotEmpty)
                            'Cookie': prefs.getCookie()!,
                        },
                        errorBuilder: (_, _, _) =>
                            const Center(child: Icon(FluentIcons.error)),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
      primaryEnabled: _selected != null,
      primaryButtonText: l.commonConfirm,
      secondaryButtonText: l.commonCancel,
      onPrimaryPressed: () => Navigator.pop(context, _selected),
      onSecondaryPressed: () => Navigator.pop(context),
    );
  }
}
