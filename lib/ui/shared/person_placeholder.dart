import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';

/// Default avatar shown when a person has no profile image.
///
/// Mirrors the Web client placeholder: a subtle tinted surface with a centered
/// person silhouette. Light mode uses Semi's `grey-1` (`#E5E6E6`) so the
/// avatar surface stays distinguishable on light page backgrounds, with a
/// light-grey silhouette; dark mode keeps the translucent dark surface with a
/// dark-grey silhouette.
class PersonPlaceholder extends StatelessWidget {
  /// Size of the centered silhouette, in logical pixels.
  final double iconSize;

  /// Creates a themed person placeholder with the given [iconSize].
  const PersonPlaceholder({super.key, required this.iconSize});

  @override
  Widget build(BuildContext context) {
    final isDark = FluentTheme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: personPlaceholderBackgroundColor(context),
      child: Center(
        child: Image.asset(
          isDark
              ? 'assets/images/person_placeholder_dark.png'
              : 'assets/images/person_placeholder_light.png',
          width: iconSize,
          height: iconSize,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

const _personPlaceholderLightBackground = Color(0xFFE5E6E6);
const _personPlaceholderDarkBackground = Color(0xCC202021);

/// Background color shared by all person avatar frames.
///
/// Light mode uses Semi's `grey-1` so avatar frames stay visible on light
/// page surfaces; dark mode uses Web's translucent dark surface.
Color personPlaceholderBackgroundColor(BuildContext context) {
  final isDark = FluentTheme.of(context).brightness == Brightness.dark;
  return isDark
      ? _personPlaceholderDarkBackground
      : _personPlaceholderLightBackground;
}

/// Person avatar image that keeps the server's default mask artwork but
/// matches the gray surface used by [PersonPlaceholder].
///
/// The server's default person image is an opaque `#F7F7F7` card, which would
/// otherwise blend into light page surfaces. In light mode, that detected
/// placeholder is shifted down to the shared `#E5E6E6` surface; real profile
/// images and dark mode render untouched.
class PersonAvatarImage extends StatefulWidget {
  /// Provider of the person profile image.
  final ImageProvider imageProvider;

  /// Size of the centered silhouette when [PersonPlaceholder] is shown.
  final double iconSize;

  /// How the profile image should be fitted.
  final BoxFit fit;

  /// Creates a person avatar image.
  const PersonAvatarImage({
    super.key,
    required this.imageProvider,
    required this.iconSize,
    this.fit = BoxFit.cover,
  });

  @override
  State<PersonAvatarImage> createState() => _PersonAvatarImageState();
}

class _PersonAvatarImageState extends State<PersonAvatarImage> {
  bool _isServerPlaceholder = false;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  bool _resolved = false;

  // Placeholder detection reads pixels back from the GPU. Full-size images are
  // never the flat server avatar, so only inspect small decoded images and
  // reuse the result across rebuilds/scrolling.
  static const int _maxInspectPixels = 1024 * 1024;
  static const int _maxCachedInspections = 256;
  static final Map<Object, bool> _placeholderCache = <Object, bool>{};

  static const _placeholderShift = ColorFilter.matrix(<double>[
    1,
    0,
    0,
    0,
    -18,
    0,
    1,
    0,
    0,
    -18,
    0,
    0,
    1,
    0,
    -18,
    0,
    0,
    0,
    1,
    0,
  ]);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_resolved) {
      _resolved = true;
      _resolve();
    }
  }

  @override
  void didUpdateWidget(covariant PersonAvatarImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageProvider != widget.imageProvider) {
      _detach();
      _isServerPlaceholder = false;
      _resolve();
    }
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  void _resolve() {
    final stream = widget.imageProvider.resolve(
      createLocalImageConfiguration(context),
    );
    final listener = ImageStreamListener(
      (info, _) => _inspect(widget.imageProvider, info.image),
      onError: (_, _) {},
    );
    _stream = stream;
    _listener = listener;
    stream.addListener(listener);
  }

  void _detach() {
    final stream = _stream;
    final listener = _listener;
    if (stream != null && listener != null) {
      stream.removeListener(listener);
    }
    _stream = null;
    _listener = null;
  }

  Future<void> _inspect(ImageProvider provider, ui.Image image) async {
    final cached = _placeholderCache[provider];
    if (cached != null) {
      if (mounted && provider == widget.imageProvider &&
          cached != _isServerPlaceholder) {
        setState(() => _isServerPlaceholder = cached);
      }
      return;
    }
    if (image.width * image.height > _maxInspectPixels) return;
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bytes == null) return;
    final isPlaceholder = _looksLikeServerPlaceholder(image, bytes);
    if (_placeholderCache.length >= _maxCachedInspections) {
      _placeholderCache.clear();
    }
    _placeholderCache[provider] = isPlaceholder;
    if (!mounted || provider != widget.imageProvider ||
        isPlaceholder == _isServerPlaceholder) {
      return;
    }
    setState(() => _isServerPlaceholder = isPlaceholder);
  }

  /// The server placeholder is a flat `#F7F7F7` surface with a centered icon.
  static bool _looksLikeServerPlaceholder(ui.Image image, ByteData bytes) {
    final width = image.width;
    final height = image.height;
    if (width < 4 || height < 4) return false;
    final points = <(int, int)>[
      (0, 0),
      (width - 1, 0),
      (0, height - 1),
      (width - 1, height - 1),
      (width ~/ 4, height ~/ 4),
      (width * 3 ~/ 4, height ~/ 4),
    ];
    for (final (x, y) in points) {
      final offset = (y * width + x) * 4;
      final r = bytes.getUint8(offset);
      final g = bytes.getUint8(offset + 1);
      final b = bytes.getUint8(offset + 2);
      final a = bytes.getUint8(offset + 3);
      const background = 247;
      if (a != 255 ||
          (r - background).abs() > 1 ||
          (g - background).abs() > 1 ||
          (b - background).abs() > 1) {
        return false;
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final image = Image(
      image: widget.imageProvider,
      fit: widget.fit,
      width: double.infinity,
      height: double.infinity,
    );
    final isDark = FluentTheme.of(context).brightness == Brightness.dark;
    if (_isServerPlaceholder && !isDark) {
      return ColorFiltered(colorFilter: _placeholderShift, child: image);
    }
    return image;
  }
}
