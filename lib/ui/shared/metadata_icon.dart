import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Semi glyphs shared by metadata image actions, fields and cast cards.
class MetadataIcon extends StatelessWidget {
  /// Creates a themed action icon, e.g. `MetadataIcon(FluentIcons.edit)`.
  const MetadataIcon(this.icon, {super.key, this.size = 16, this.color});

  /// Action identifier, with a Fluent fallback for unmapped actions.
  final IconData icon;

  /// Logical size of the glyph.
  final double size;

  /// Overrides the secondary foreground for locked fields and image overlays.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final asset = switch (icon) {
      FluentIcons.delete => 'trash',
      FluentIcons.search => 'search',
      FluentIcons.upload => 'upload',
      FluentIcons.edit => 'edit',
      FluentIcons.lock => 'lock',
      FluentIcons.unlock => 'unlock',
      _ => null,
    };
    if (asset == null) return Icon(icon, size: size, color: color);
    return SvgPicture.asset(
      'assets/icons/semi/metadata_$asset.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(
        color ?? FluentTheme.of(context).resources.textFillColorSecondary,
        BlendMode.srcIn,
      ),
    );
  }
}
