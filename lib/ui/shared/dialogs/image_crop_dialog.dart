import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../app_button.dart';
import 'app_dialog.dart';

/// Drag to position a cover within the selected aspect ratio.
class ImageCropDialog extends StatefulWidget {
  /// Defaults to the media library's 960 × 540 cover size.
  const ImageCropDialog({
    super.key,
    required this.image,
    this.outputs = const {'16:9': Size(960, 540)},
  });

  /// Available ratio labels and output sizes.
  final Map<String, Size> outputs;

  /// Source pixels, owned by the caller.
  final ui.Image image;

  @override
  State<ImageCropDialog> createState() => _ImageCropDialogState();
}

class _ImageCropDialogState extends State<ImageCropDialog> {
  late final ui.Image _image;
  late String _ratio = widget.outputs.keys.first;
  Size get _output => widget.outputs[_ratio]!;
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
    final output = _output;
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
      final cropped = await picture.toImage(
        output.width.round(),
        output.height.round(),
      );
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
            if (widget.outputs.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Clickable(
                  enabled: !_saving,
                  child: ComboBox<String>(
                    value: _ratio,
                    items: [
                      for (final label in widget.outputs.keys)
                        ComboBoxItem(value: label, child: Text(label)),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() {
                                _ratio = value;
                                _alignment = Alignment.center;
                              });
                            }
                          },
                  ),
                ),
              ),
            Flexible(
              child: AspectRatio(
                aspectRatio: _output.aspectRatio,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return MouseRegion(
                      cursor: _saving
                          ? MouseCursor.defer
                          : SystemMouseCursors.move,
                      child: GestureDetector(
                        onPanUpdate: _saving
                            ? null
                            : (details) => _moveCrop(
                                details,
                                constraints.biggest,
                                _image,
                              ),
                        child: RawImage(
                          image: _image,
                          fit: BoxFit.cover,
                          alignment: _alignment,
                        ),
                      ),
                    );
                  },
                ),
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
