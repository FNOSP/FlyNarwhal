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
import 'metadata_icon.dart';
import 'app_button.dart';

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
    this.preferredCardWidth,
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

  /// Optional fixed card width used by narrow editors such as the person
  /// metadata dialog (Web renders the profile card at 150 px).
  final double? preferredCardWidth;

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
    'profile_path' => AppLocalizations.of(context).metadataProfile,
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
    widget.onChanged('${field}_locked', true);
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
              if (field == 'profile_path') '2:3': fit(2 / 3),
              if (field == 'posters' && widget.type != 'Episode')
                '2:3': fit(2 / 3),
              if (field != 'profile_path') '16:9': fit(16 / 9),
            },
          ),
        );
      } finally {
        source.dispose();
      }
      if (!mounted || widget.disabled || png == null) return;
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
        photoType: field == 'profile_path'
            ? 'profiles'
            : field == 'posters' && widget.type.toLowerCase() == 'episode'
            ? 'stills'
            : field,
        selected: widget.values[field]?.toString() ?? '',
      ),
    );
    if (result != null && mounted && !widget.disabled) {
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
      widget.onChanged('${field}_locked', true);
      return;
    }
    setState(() => _busy = true);
    try {
      final image =
          (await ref
                  .read(metadataImageRemoteDataSourceProvider)
                  .screenshot(widget.guid))
              .getOrThrow();
      if (mounted && !widget.disabled) {
        _change(field, image.hashPath, preview: image);
      }
    } catch (error) {
      if (mounted) await _error(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
        final available = constraints.maxWidth;
        final columns = available >= 480 ? 3 : (available >= 272 ? 2 : 1);
        final preferred = widget.preferredCardWidth;
        final width = preferred != null
            ? (preferred < available ? preferred : available)
            : (available - 16 * (columns - 1)) / columns;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final field in widget.fields)
              SizedBox(
                key: ValueKey('metadata-image-$field'),
                width: width,
                child: _ImageCard(
                  disabled: widget.disabled,
                  busy: _busy,
                  image: _image(field),
                  label: _label(field),
                  aspectRatio: field == 'profile_path' ? 2 / 3 : 16 / 9,
                  guide: _uploadGuide(field),
                  lock: _action(
                    'metadata-lock-$field',
                    widget.values['${field}_locked'] == true
                        ? FluentIcons.lock
                        : FluentIcons.unlock,
                    _text('Toggle lock', '切换锁定', '切換鎖定'),
                    widget.disabled || _busy
                        ? null
                        : () => widget.onChanged(
                            '${field}_locked',
                            widget.values['${field}_locked'] != true,
                          ),
                    color: widget.values['${field}_locked'] == true
                        ? appDialogPrimaryColor
                        : null,
                  ),
                  actions: [
                    _action(
                      'metadata-delete-$field',
                      FluentIcons.delete,
                      AppLocalizations.of(context).metadataClear,
                      widget.disabled || _busy || !_hasImage(field)
                          ? null
                          : () {
                              if (_isFolder && field == 'posters') {
                                widget.onChanged('poster_list', <dynamic>[]);
                                widget.onChanged('poster_type', 1);
                              }
                              _change(field, '');
                            },
                      overlay: true,
                    ),
                    if (canSearch)
                      _action(
                        'metadata-search-$field',
                        FluentIcons.search,
                        _text('Search', '搜索', '搜尋'),
                        widget.disabled || _busy || !official
                            ? null
                            : () => _search(field),
                        overlay: true,
                      ),
                    _action(
                      'metadata-upload-$field',
                      FluentIcons.upload,
                      _text('Upload from computer', '从电脑上传', '從電腦上傳'),
                      widget.disabled || _busy ? null : () => _pick(field),
                      overlay: true,
                    ),
                    if (field == 'posters' &&
                        (_isVideo ||
                            (_isFolder && _initialPosterList.isNotEmpty)))
                      _action(
                        'metadata-refresh-$field',
                        FluentIcons.refresh,
                        _text('Reset', '重置'),
                        widget.disabled || _busy || _isDefaultImage(field)
                            ? null
                            : () => _reset(field),
                        overlay: true,
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  String _uploadGuide(String field) {
    final ratio = switch (field) {
      'logos' => _text('16:9 / unrestricted', '16:9 / 不限制', '16:9 / 不限制'),
      'profile_path' => '2:3',
      'posters' when widget.type.toLowerCase() != 'episode' => '2:3 / 16:9',
      _ => '16:9',
    };
    return _text(
      'JPG, JPEG, PNG, WEBP\nUp to 5 MB\nAspect ratio $ratio',
      '支持 JPG、JPEG、PNG、\nWEBP 格式，大小 ≤ 5MB，\n宽高比 $ratio',
      '支援 JPG、JPEG、PNG、\nWEBP 格式，大小 ≤ 5MB，\n寬高比 $ratio',
    );
  }

  bool _hasImage(String field) =>
      _pending.containsKey(field) ||
      (widget.values[field]?.toString().isNotEmpty ?? false) ||
      (_isFolder &&
          field == 'posters' &&
          widget.values['poster_type'] == 0 &&
          (widget.values['poster_list'] is List) &&
          (widget.values['poster_list'] as List).isNotEmpty);

  bool _isDefaultImage(String field) {
    if (_pending.containsKey(field)) return false;
    if (_isFolder && field == 'posters') {
      final list = widget.values['poster_list'];
      return widget.values['poster_type'] == 0 &&
          list is List &&
          list.length == _initialPosterList.length &&
          List.generate(
            list.length,
            (index) => list[index] == _initialPosterList[index],
          ).every((equal) => equal);
    }
    final value = widget.values[field]?.toString() ?? '';
    return value.contains('/poster-');
  }

  Widget _action(
    String id,
    IconData icon,
    String tooltip,
    VoidCallback? onPressed, {
    Color? color,
    bool overlay = false,
  }) {
    final action = Clickable(
      enabled: onPressed != null,
      child: IconButton(
        key: ValueKey(id),
        icon: MetadataIcon(
          icon,
          color: overlay
              ? Colors.white.withValues(alpha: onPressed == null ? 0.3 : 1)
              : color,
        ),
        onPressed: onPressed,
      ),
    );
    return overlay
        ? Tooltip(
            message: tooltip,
            child: SizedBox(width: 32, height: 36, child: action),
          )
        : Semantics(label: tooltip, child: action);
  }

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
    final posterList = widget.values['poster_list'];
    if (_isFolder &&
        field == 'posters' &&
        widget.values['poster_type'] == 0 &&
        posterList is List &&
        posterList.isNotEmpty) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final path in posterList.whereType<String>().take(3))
            Expanded(
              child: FnCachedImage(
                posterPath: path,
                requestWidth: metadataPreviewRequestWidth(path),
              ),
            ),
        ],
      );
    }
    if (value.isEmpty) {
      return const Center(child: Icon(FluentIcons.file_image, size: 32));
    }
    return FnCachedImage(
      posterPath: value,
      fit: BoxFit.contain,
      requestWidth: metadataPreviewRequestWidth(value),
    );
  }
}

class _ImageCard extends StatefulWidget {
  const _ImageCard({
    required this.disabled,
    required this.busy,
    required this.image,
    required this.label,
    required this.guide,
    required this.lock,
    required this.actions,
    this.aspectRatio = 16 / 9,
  });

  final double aspectRatio;

  final bool disabled;
  final bool busy;
  final Widget image;
  final String label;
  final String guide;
  final Widget lock;
  final List<Widget> actions;

  @override
  State<_ImageCard> createState() => _ImageCardState();
}

class _ImageCardState extends State<_ImageCard> {
  bool _hovering = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final visible = !widget.disabled && (_hovering || _focused || widget.busy);
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        color: FluentTheme.of(context).resources.cardBackgroundFillColorDefault,
        child: Column(
          children: [
            MouseRegion(
              onEnter: (_) => setState(() => _hovering = true),
              onExit: (_) => setState(() => _hovering = false),
              child: Focus(
                canRequestFocus: false,
                onFocusChange: (focused) => setState(() => _focused = focused),
                child: AspectRatio(
                  aspectRatio: widget.aspectRatio,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      widget.image,
                      IgnorePointer(
                        ignoring: !visible || widget.busy,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 200),
                          opacity: visible ? 1 : 0,
                          child: ColoredBox(
                            color: Colors.black.withValues(alpha: 0.55),
                            child: widget.busy
                                ? const Center(child: ProgressRing())
                                : Stack(
                                    children: [
                                      Positioned(
                                        top: 8,
                                        bottom: 46,
                                        left: 10,
                                        right: 10,
                                        child: Center(
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              widget.guide,
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                height: 1.3,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Align(
                                        alignment: Alignment.bottomCenter,
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 8,
                                            left: 4,
                                            right: 4,
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(
                                                  alpha: 0.55,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.1),
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: widget.actions,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                children: [
                  Expanded(child: Text(widget.label)),
                  widget.lock,
                ],
              ),
            ),
          ],
        ),
      ),
    );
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
                child: AppButton(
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
                  cursor: SystemMouseCursors.click,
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
                      child: image.filename.isEmpty
                          ? const Center(child: Icon(FluentIcons.file_image))
                          : Image.network(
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

/// Only raw persistent metadata paths use the web preview's 400px variant.
/// Fully resolved, temporary and query-bearing addresses retain their contract.
int? metadataPreviewRequestWidth(String path) {
  final uri = Uri.tryParse(path.trim());
  if (uri == null ||
      path.trim().isEmpty ||
      uri.hasScheme ||
      uri.hasAuthority ||
      uri.hasQuery ||
      uri.path.startsWith('/v/') ||
      uri.path.startsWith('v/')) {
    return null;
  }
  return 400;
}
