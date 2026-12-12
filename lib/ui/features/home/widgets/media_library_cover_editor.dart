part of 'media_lib_card_row.dart';

class _LibraryCardHover extends StatefulWidget {
  const _LibraryCardHover({required this.builder});

  final Widget Function(BuildContext, bool) builder;

  @override
  State<_LibraryCardHover> createState() => _LibraryCardHoverState();
}

class _LibraryCardHoverState extends State<_LibraryCardHover> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: widget.builder(context, _hovered || _focused),
      ),
    );
  }
}

class _LibraryCoverMenu extends StatefulWidget {
  const _LibraryCoverMenu({required this.guid, required this.onEdit});

  final String guid;
  final VoidCallback onEdit;

  @override
  State<_LibraryCoverMenu> createState() => _LibraryCoverMenuState();
}

class _LibraryCoverMenuState extends State<_LibraryCoverMenu> {
  final _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FlyoutTarget(
      controller: _controller,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Tooltip(
          message: l10n.actionMore2,
          child: IconButton(
            key: ValueKey('library-cover-menu-${widget.guid}'),
            icon: const Icon(FluentIcons.more, color: Colors.white),
            style: ButtonStyle(
              backgroundColor: WidgetStatePropertyAll(
                Colors.black.withValues(alpha: .55),
              ),
            ),
            onPressed: () => _controller.showFlyout<void>(
              placementMode: FlyoutPlacementMode.bottomRight,
              builder: (flyoutContext) => MenuFlyout(
                items: [
                  MenuFlyoutItemBuilder(
                    key: const ValueKey('library-cover-edit'),
                    builder: (context) => MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: MenuFlyoutItem(
                        leading: const Icon(FluentIcons.edit),
                        text: Text(l10n.libraryCoverEdit),
                        onPressed: () {
                          Flyout.of(flyoutContext).close();
                          widget.onEdit();
                        },
                      ).build(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

typedef _CoverPreviewBuilder = Widget Function(
  List<String> posters,
  String? poster,
  Widget? image,
);

class _LibraryCoverEditor extends ConsumerWidget {
  const _LibraryCoverEditor({required this.guid, required this.preview});

  final String guid;
  final _CoverPreviewBuilder preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final cover = ref.watch(libraryCoverProvider(guid));
    return cover.when(
      data: (initial) => _LibraryCoverForm(
        initial: initial,
        preview: preview,
        save: (custom, png) => ref
            .read(mediaDbListNotifierProvider.notifier)
            .saveCover(
              guid: guid,
              isCustom: custom,
              poster: initial.poster,
              png: png,
            ),
      ),
      loading: () => AppDialog<void>(
        title: l10n.libraryCoverTitle,
        content: const Center(child: ProgressRing()),
        onClose: () => Navigator.of(context).pop(),
      ),
      error: (_, _) => AppDialog<void>(
        title: l10n.libraryCoverTitle,
        content: Text(l10n.libraryCoverLoadFailed),
        primaryButtonText: l10n.libraryCoverRetry,
        onPrimaryPressed: () => ref.invalidate(libraryCoverProvider(guid)),
        onClose: () => Navigator.of(context).pop(),
      ),
    );
  }
}

class _LibraryCoverForm extends StatefulWidget {
  const _LibraryCoverForm({
    required this.initial,
    required this.preview,
    required this.save,
  });

  final MediaLibraryCover initial;
  final _CoverPreviewBuilder preview;
  final Future<void> Function(bool custom, Uint8List? png) save;

  @override
  State<_LibraryCoverForm> createState() => _LibraryCoverFormState();
}

class _LibraryCoverFormState extends State<_LibraryCoverForm> {
  static const _maxBytes = 5 * 1024 * 1024;
  late bool _custom = widget.initial.isCustom;
  bool _picking = false;
  bool _saving = false;
  ui.Image? _image;
  Uint8List? _png;
  String? _error;

  bool get _busy => _picking || _saving;
  bool get _hasCustom => _image != null || widget.initial.poster.isNotEmpty;

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Images',
            extensions: ['jpg', 'jpeg', 'png', 'webp'],
            uniformTypeIdentifiers: [
              'public.jpeg',
              'public.png',
              'org.webmproject.webp',
            ],
          ),
        ],
      );
      if (file == null || !mounted) return;
      if (await file.length() > _maxBytes) {
        throw const FormatException('Image exceeds the upload limit');
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxBytes) {
        throw const FormatException('Image exceeds the upload limit');
      }
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 1600,
        allowUpscaling: false,
      );
      try {
        final frame = await codec.getNextFrame();
        if (!mounted) {
          frame.image.dispose();
          return;
        }
        final source = frame.image;
        try {
          final png = await showDialog<Uint8List>(
            context: context,
            barrierDismissible: false,
            builder: (_) => _LibraryCoverCropDialog(image: source),
          );
          if (!mounted || png == null) return;
          final croppedCodec = await ui.instantiateImageCodec(png);
          try {
            final cropped = (await croppedCodec.getNextFrame()).image;
            if (!mounted) {
              cropped.dispose();
              return;
            }
            final previous = _image;
            setState(() {
              _image = cropped;
              _png = png;
              _custom = true;
            });
            previous?.dispose();
          } finally {
            croppedCodec.dispose();
          }
        } finally {
          source.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (_) {
      if (mounted) setState(() => _error = l10n.libraryCoverInvalidImage);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _save() async {
    if (_busy || (_custom && !_hasCustom)) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(_custom, _custom ? _png : null);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _error = l10n.libraryCoverSaveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context);
    final image = _image;
    final Widget? customPreview;
    if (image != null) {
      customPreview = RawImage(image: image, fit: BoxFit.cover);
    } else if (widget.initial.poster.isEmpty) {
      customPreview = _CoverUploadSurface(onPressed: _busy ? null : _pick);
    } else {
      customPreview = null;
    }

    return PopScope(
      canPop: !_busy,
      child: AppDialog<void>(
        key: const ValueKey('library-cover-dialog'),
        title: l10n.libraryCoverTitle,
        constraints: const BoxConstraints(maxWidth: 596, maxHeight: 600),
        onClose: _busy ? null : navigator.pop,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioGroup<bool>(
              groupValue: _custom,
              onChanged: (value) {
                if (!_busy && value != null) setState(() => _custom = value);
              },
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        widget.preview(widget.initial.posters, null, null),
                        const SizedBox(height: 12),
                        RadioButton<bool>(
                          key: const ValueKey('library-cover-default'),
                          value: false,
                          enabled: !_busy,
                          content: Text(l10n.libraryCoverDefault),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        widget.preview(
                          const [],
                          widget.initial.poster,
                          customPreview,
                        ),
                        const SizedBox(height: 12),
                        RadioButton<bool>(
                          key: const ValueKey('library-cover-custom'),
                          value: true,
                          enabled: !_busy,
                          content: Text(l10n.libraryCoverCustom),
                        ),
                        if (_hasCustom) ...[
                          const SizedBox(height: 8),
                          Button(
                            key: const ValueKey('library-cover-upload'),
                            onPressed: _busy ? null : _pick,
                            child: Text(l10n.libraryCoverUpload),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_error case final message?) ...[
              const SizedBox(height: 12),
              InfoBar(title: Text(message), severity: InfoBarSeverity.error),
            ],
          ],
        ),
        primaryButtonText: l10n.commonConfirm,
        secondaryButtonText: l10n.commonCancel,
        primaryEnabled: !_busy && (!_custom || _hasCustom),
        secondaryEnabled: !_busy,
        onPrimaryPressed: _save,
        onSecondaryPressed: navigator.pop,
      ),
    );
  }
}

class _CoverUploadSurface extends StatelessWidget {
  const _CoverUploadSurface({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    return HoverButton(
      key: const ValueKey('library-cover-upload'),
      onPressed: onPressed,
      builder: (context, states) {
        final showHint = states.isHovered || states.isFocused;
        return Container(
          color: theme.resources.controlFillColorSecondary,
          alignment: Alignment.center,
          child: Stack(
            alignment: Alignment.center,
            fit: StackFit.expand,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    FluentIcons.photo2_add,
                    size: 24,
                    color: theme.resources.textFillColorSecondary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n.libraryCoverUpload,
                    style: theme.typography.body?.copyWith(
                      color: theme.resources.textFillColorSecondary,
                    ),
                  ),
                ],
              ),
              if (showHint)
                Container(
                  color: Colors.black.withValues(alpha: 0.72),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    l10n.libraryCoverUploadHint,
                    textAlign: TextAlign.center,
                    style: theme.typography.body?.copyWith(color: Colors.white),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _LibraryCoverCropDialog extends StatefulWidget {
  const _LibraryCoverCropDialog({required this.image});

  final ui.Image image;

  @override
  State<_LibraryCoverCropDialog> createState() =>
      _LibraryCoverCropDialogState();
}

class _LibraryCoverCropDialogState extends State<_LibraryCoverCropDialog> {
  late final ui.Image _image;
  Alignment _alignment = Alignment.center;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _image = widget.image.clone();
  }

  @override
  void dispose() {
    _image.dispose();
    super.dispose();
  }

  Future<Uint8List> _crop(ui.Image image) async {
    const output = Size(960, 540);
    final input = Size(image.width.toDouble(), image.height.toDouble());
    final fitted = applyBoxFit(BoxFit.cover, input, output);
    final source = _alignment.inscribe(fitted.source, Offset.zero & input);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      source,
      Offset.zero & output,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    try {
      final cropped = await picture.toImage(960, 540);
      try {
        final data = await cropped.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('Could not encode the cover');
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } finally {
        cropped.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  void _moveCrop(DragUpdateDetails details, Size viewport, ui.Image image) {
    final input = Size(image.width.toDouble(), image.height.toDouble());
    final fitted = applyBoxFit(BoxFit.cover, input, viewport);
    final scale = fitted.destination.width / fitted.source.width;
    final x = (input.width - fitted.source.width) * scale;
    final y = (input.height - fitted.source.height) * scale;
    setState(() {
      _alignment = Alignment(
        x > 0 ? (_alignment.x - 2 * details.delta.dx / x).clamp(-1.0, 1.0) : 0,
        y > 0 ? (_alignment.y - 2 * details.delta.dy / y).clamp(-1.0, 1.0) : 0,
      );
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final png = await _crop(_image);
      if (mounted) Navigator.of(context).pop(png);
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: !_saving,
      child: AppDialog<Uint8List>(
        key: const ValueKey('library-cover-crop-dialog'),
        title: l10n.libraryCoverCropTitle,
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 620),
        onClose: _saving ? null : () => Navigator.of(context).pop(),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return GestureDetector(
                    onPanUpdate: _saving
                        ? null
                        : (details) =>
                              _moveCrop(details, constraints.biggest, _image),
                    child: RawImage(
                      image: _image,
                      fit: BoxFit.cover,
                      alignment: _alignment,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Text(l10n.libraryCoverCropHint),
            if (_failed) Text(l10n.libraryCoverInvalidImage),
          ],
        ),
        primaryButtonText: l10n.libraryCoverCropSave,
        secondaryButtonText: l10n.commonCancel,
        primaryEnabled: !_saving,
        secondaryEnabled: !_saving,
        onPrimaryPressed: _save,
        onSecondaryPressed: () => Navigator.of(context).pop(),
      ),
    );
  }
}
