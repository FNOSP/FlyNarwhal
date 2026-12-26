import 'package:flutter/widgets.dart';

import '../g2_corner.dart';

/// Corner radius shared by the shell's content area and full-bleed detail
/// pages so their top-left corners align.
const Radius kContentAreaTopLeftRadius = Radius.circular(14);

/// Clips [child] to the content area's rounded top-left corner.
///
/// The shell already clips its content area, but pages that paint composited
/// layers (for example the backdrop `ShaderMask`) can escape that distant
/// clip; repeating the clip at the page root keeps the corner consistent.
class ContentAreaClip extends StatelessWidget {
  /// Creates a top-left rounded clip matching the shell content area.
  const ContentAreaClip({
    super.key,
    required this.child,
    this.clipBehavior = Clip.antiAlias,
  });

  /// How to clip the page to the continuous corner.
  final Clip clipBehavior;

  /// The page content to clip.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return G2ClipRRect(
      borderRadius: const BorderRadius.only(topLeft: kContentAreaTopLeftRadius),
      clipBehavior: clipBehavior,
      child: child,
    );
  }
}
