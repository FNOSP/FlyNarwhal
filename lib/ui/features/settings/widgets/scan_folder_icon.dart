import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The folder glyph used by the scan directory settings.
class ScanFolderIcon extends StatelessWidget {
  /// Creates a folder icon that inherits the surrounding icon theme.
  const ScanFolderIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final color =
        iconTheme.color ??
        FluentTheme.of(context).resources.textFillColorPrimary;
    return SvgPicture.asset(
      'assets/icons/fluent/scan_folder.svg',
      width: iconTheme.size ?? 24,
      height: iconTheme.size ?? 24,
      excludeFromSemantics: true,
      colorFilter: ColorFilter.mode(
        color.withValues(alpha: color.a * (iconTheme.opacity ?? 1)),
        BlendMode.srcIn,
      ),
    );
  }
}
