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
              builder: (flyoutContext) => GlassMenuFlyout(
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
  bool titleBelow,
);

class _LibraryCoverEditor extends ConsumerWidget {
  const _LibraryCoverEditor({
    required this.preferenceKey,
    required this.guid,
    required this.preview,
  });

  final String preferenceKey;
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
        titleBelow: ref.watch(_titleBelowProvider(preferenceKey)),
        save: (custom, png, below) async {
          final prefs = ref.read(sharedPreferencesProvider);
          if (custom != initial.isCustom || png != null) {
            await ref
                .read(mediaDbListNotifierProvider.notifier)
                .saveCover(
                  guid: guid,
                  isCustom: custom,
                  poster: initial.poster,
                  png: png,
                );
          }
          if ((prefs.getBool(preferenceKey) ?? false) != below) {
            if (!await prefs.setBool(preferenceKey, below)) {
              throw StateError('Cannot save library title position');
            }
            if (context.mounted)
              ref.invalidate(_titleBelowProvider(preferenceKey));
          }
        },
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
    required this.titleBelow,
    required this.initial,
    required this.preview,
    required this.save,
  });

  final bool titleBelow;
  final MediaLibraryCover initial;
  final _CoverPreviewBuilder preview;
  final Future<void> Function(bool custom, Uint8List? png, bool below) save;

  @override
  State<_LibraryCoverForm> createState() => _LibraryCoverFormState();
}

class _LibraryCoverFormState extends State<_LibraryCoverForm> {
  static const _maxBytes = 5 * 1024 * 1024;
  late bool _below = widget.titleBelow;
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
            builder: (_) => ImageCropDialog(image: source),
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
      await widget.save(_custom, _custom ? _png : null, _below);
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
                        widget.preview(
                          widget.initial.posters,
                          null,
                          null,
                          _below,
                        ),
                        SizedBox(height: _below ? 12 : 12 + _titleHeight),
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
                          _below,
                        ),
                        SizedBox(height: _below ? 12 : 12 + _titleHeight),
                        MouseRegion(
                          cursor: _busy
                              ? MouseCursor.defer
                              : SystemMouseCursors.click,
                          child: RadioButton<bool>(
                            key: const ValueKey('library-cover-custom'),
                            value: true,
                            enabled: !_busy,
                            content: Text(l10n.libraryCoverCustom),
                          ),
                        ),
                        if (_hasCustom) ...[
                          const SizedBox(height: 8),
                          MouseRegion(
                            cursor: _busy
                                ? MouseCursor.defer
                                : SystemMouseCursors.click,
                            child: Button(
                              key: const ValueKey('library-cover-upload'),
                              onPressed: _busy ? null : _pick,
                              child: Text(l10n.libraryCoverUpload),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.libraryCoverTitleBelow,
                    style: FluentTheme.of(context).typography.bodyStrong,
                  ),
                ),
                SettingsGlassSwitch(
                  key: const ValueKey('library-cover-title-below'),
                  value: _below,
                  semanticLabel: l10n.libraryCoverTitleBelow,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _below = value),
                ),
              ],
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
    return MouseRegion(
      cursor: onPressed == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: HoverButton(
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
                      style: theme.typography.body?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
