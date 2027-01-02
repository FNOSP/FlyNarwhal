import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import '../controllers/low_bandwidth_suggestion_policy.dart';

/// Content body of the low-bandwidth suggestion toast.
///
/// Shows one concise sentence with a single blue, clickable resolution label
/// that switches quality on tap. It never switches automatically.
class LowBandwidthQualityToastContent extends StatefulWidget {
  const LowBandwidthQualityToastContent({
    super.key,
    required this.suggestion,
    required this.onDismiss,
    required this.onSelect,
  });

  static const Key actionKey = Key('low-bandwidth-quality-toast-action');

  /// Bright blue link color that stays legible on dark liquid-glass surfaces.
  static const Color linkColor = Color(0xFF409EFF);

  final LowBandwidthQualitySuggestion suggestion;

  /// Closes the toast immediately once the user taps the resolution link.
  final VoidCallback onDismiss;

  /// Performs the quality switch after [onDismiss] has closed the toast.
  final Future<void> Function() onSelect;

  @override
  State<LowBandwidthQualityToastContent> createState() =>
      _LowBandwidthQualityToastContentState();
}

class _LowBandwidthQualityToastContentState
    extends State<LowBandwidthQualityToastContent> {
  bool _hovered = false;
  bool _switching = false;

  Future<void> _handleTap() async {
    if (_switching) return;
    setState(() => _switching = true);
    widget.onDismiss();
    try {
      await widget.onSelect();
    } catch (_) {
      // The quality-switch flow surfaces its own failure toast; swallow here
      // so an async callback never produces an unhandled error.
    } finally {
      if (mounted) {
        setState(() => _switching = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final suggestion = widget.suggestion;
    final resolutionLabel = formatQualityResolutionLabel(
      suggestion.quality.resolution,
    );

    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(text: '与 NAS 的连接网速较慢，建议切换至\u2060'),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Semantics(
              button: true,
              label: '切换到 $resolutionLabel',
              child: MouseRegion(
                cursor: _switching
                    ? SystemMouseCursors.basic
                    : SystemMouseCursors.click,
                onEnter: (_) {
                  if (!_hovered) setState(() => _hovered = true);
                },
                onExit: (_) {
                  if (_hovered) setState(() => _hovered = false);
                },
                child: GestureDetector(
                  key: LowBandwidthQualityToastContent.actionKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: _switching ? null : () => unawaited(_handleTap()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      resolutionLabel,
                      style: TextStyle(
                        color: LowBandwidthQualityToastContent.linkColor,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        decoration: _hovered
                            ? TextDecoration.underline
                            : TextDecoration.none,
                        decorationColor:
                            LowBandwidthQualityToastContent.linkColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const TextSpan(text: '\u2060清晰度'),
        ],
      ),
    );
  }
}
