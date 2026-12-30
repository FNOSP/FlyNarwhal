import 'package:fluent_ui/fluent_ui.dart';

import '../../../shared/g2_corner.dart';

// Soft blue for toggle default checked state
const Color playerSettingsAccentColor = Color(0xFF3D84E0);
// Lighter blue for toggle hover state
const Color playerSettingsAccentHoverColor = Color(0xFF5CA0FF);
const Color playerSettingsTextColor = Color(0xE6FFFFFF);
const Color playerSettingsHoverColor = Color(0x1AFFFFFF);
const Color playerSettingsDividerColor = Color(0x33FFFFFF);

class PlayerSettingsHeader extends StatelessWidget {
  static const double _lineHeight = 22;
  static const double _horizontalInset = 12;
  static const double _headerHeight = 28;
  static const double _dividerGap = 4;

  const PlayerSettingsHeader({
    super.key,
    required this.title,
    this.onBack,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  final String title;
  final VoidCallback? onBack;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final Widget? trailingContent =
        trailing ??
        (actionLabel != null
            ? _HeaderAction(label: actionLabel!, onPressed: onAction)
            : null);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: _headerHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: _horizontalInset),
            child: Row(
              children: [
                if (onBack != null) ...[
                  _BackButton(onPressed: onBack!),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: playerSettingsTextColor,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      height: _lineHeight / 15,
                    ),
                  ),
                ),
                ?trailingContent,
              ],
            ),
          ),
        ),
        const SizedBox(height: _dividerGap),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _horizontalInset),
          child: Divider(
            key: const ValueKey('player-settings-header-divider'),
            style: DividerThemeData(
              decoration: const BoxDecoration(
                color: playerSettingsDividerColor,
              ),
              horizontalMargin: EdgeInsets.zero,
              verticalMargin: EdgeInsets.zero,
            ),
          ),
        ),
      ],
    );
  }
}

class _HeaderAction extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _HeaderAction({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: const ValueKey('player-settings-header-action'),
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: playerSettingsTextColor,
                fontSize: 14,
                height: 22 / 14,
              ),
            ),
            const Icon(
              FluentIcons.chevron_right,
              size: 12,
              color: playerSettingsTextColor,
            ),
          ],
        ),
      ),
    );
  }
}

class _BackButton extends StatefulWidget {
  final VoidCallback onPressed;

  const _BackButton({required this.onPressed});

  @override
  State<_BackButton> createState() => _BackButtonState();
}

class _BackButtonState extends State<_BackButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        key: const ValueKey('player-settings-header-back'),
        onTap: widget.onPressed,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 18,
          height: 22,
          child: DecoratedBox(
            decoration: g2Decoration(
              color: _isHovered ? playerSettingsHoverColor : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Icon(
              FluentIcons.chevron_left,
              size: 12,
              color: playerSettingsTextColor,
            ),
          ),
        ),
      ),
    );
  }
}

class PlayerSettingsSlider extends StatelessWidget {
  final String label;
  final double value;
  final double minimum;
  final double maximum;
  final int? divisions;
  final ValueChanged<double> onChanged;

  const PlayerSettingsSlider({
    super.key,
    required this.label,
    required this.value,
    required this.minimum,
    required this.maximum,
    this.divisions,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: playerSettingsTextColor)),
          const SizedBox(height: 6),
          Slider(
            value: value,
            min: minimum,
            max: maximum,
            divisions: divisions,
            style: const SliderThemeData(
              activeColor: WidgetStatePropertyAll(playerSettingsAccentColor),
              thumbColor: WidgetStatePropertyAll(playerSettingsAccentColor),
            ),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class PlayerSettingsToggleRow extends StatefulWidget {
  final String title;
  final String? description;
  final bool checked;
  final ValueChanged<bool>? onChanged;
  final EdgeInsetsGeometry padding;
  // Shown as a tooltip over the switch when the row is disabled.
  final String? disabledReason;

  const PlayerSettingsToggleRow({
    super.key,
    required this.title,
    this.description,
    required this.checked,
    required this.onChanged,
    this.padding = const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
    this.disabledReason,
  });

  @override
  State<PlayerSettingsToggleRow> createState() =>
      _PlayerSettingsToggleRowState();
}

class _PlayerSettingsToggleRowState extends State<PlayerSettingsToggleRow> {
  bool _isHovered = false;

  ToggleSwitchThemeData get _toggleStyle => ToggleSwitchThemeData(
    // White knob for all states
    checkedKnobDecoration: WidgetStateProperty.resolveWith((states) {
      final knobColor = states.isDisabled
          ? Colors.white.withValues(alpha: 0.6)
          : Colors.white;
      return g2Decoration(
        color: knobColor,
        borderRadius: BorderRadius.circular(100),
      );
    }),
    checkedDecoration: WidgetStateProperty.resolveWith((states) {
      // Use dimmed color when disabled
      if (states.isDisabled) {
        final color = playerSettingsAccentColor.withValues(alpha: 0.45);
        return g2Decoration(
          color: color,
          side: BorderSide(color: color),
          borderRadius: BorderRadius.circular(100),
        );
      }
      // Use lighter blue when hovered
      final color = states.isHovered
          ? playerSettingsAccentHoverColor
          : playerSettingsAccentColor;
      return g2Decoration(
        color: color,
        side: BorderSide(color: color),
        borderRadius: BorderRadius.circular(100),
      );
    }),
  );

  void _changeValue(bool value) => widget.onChanged?.call(value);

  @override
  Widget build(BuildContext context) {
    final isEnabled = widget.onChanged != null;
    Widget toggle = ToggleSwitch(
      checked: widget.checked,
      style: _toggleStyle,
      onChanged: widget.onChanged,
    );
    if (!isEnabled && widget.disabledReason != null) {
      toggle = Tooltip(message: widget.disabledReason!, child: toggle);
    }
    return MouseRegion(
      cursor: isEnabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isEnabled ? () => _changeValue(!widget.checked) : null,
        child: Container(
          padding: widget.padding,
          margin: const EdgeInsets.only(bottom: 4),
          decoration: g2Decoration(
            color: _isHovered && isEnabled
                ? playerSettingsHoverColor
                : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        color: isEnabled
                            ? playerSettingsTextColor
                            : playerSettingsTextColor.withValues(alpha: 0.45),
                        fontSize: 14,
                      ),
                    ),
                    if (widget.description != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          widget.description!,
                          style: TextStyle(
                            color: playerSettingsTextColor.withValues(
                              alpha: 0.55,
                            ),
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              toggle,
            ],
          ),
        ),
      ),
    );
  }
}
