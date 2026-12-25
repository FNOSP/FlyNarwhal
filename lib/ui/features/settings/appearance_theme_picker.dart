import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../core/config/appearance_theme.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/providers.dart';
import '../../shared/app_button.dart';
import '../../shared/dialogs/app_dialog.dart';
import '../../shared/glass_dropdown_button.dart';
import '../../shared/overlay_glass.dart';
import '../../shared/painting_glass.dart';
import '../layout/appearance_background.dart';
import '../layout/animated_painting.dart';
import 'widgets/card_expander_item.dart';
import 'widgets/segmented_slider.dart';
import 'widgets/settings_glass_controls.dart';
import '../../shared/g2_corner.dart';

class AppearanceThemePicker extends StatefulWidget {
  const AppearanceThemePicker({
    super.key,
    required this.settings,
    required this.enabled,
    required this.onThemeChanged,
    required this.onModeChanged,
    required this.onAddImages,
    required this.onSelectImage,
    required this.onDeleteImage,
    required this.onGlassChanged,
    required this.onAccentChanged,
    required this.onBlurChanged,
    required this.onOpacityChanged,
    required this.onLiquidGlassTintChanged,
  });

  final SettingsState settings;
  final bool enabled;
  final ValueChanged<AppearanceTheme> onThemeChanged;
  final ValueChanged<AppearanceMode> onModeChanged;
  final Future<void> Function(List<XFile>) onAddImages;
  final ValueChanged<String> onSelectImage;

  /// Removes the custom background identified by its import ID.
  final ValueChanged<String> onDeleteImage;

  /// Updates the selected background's glass preference.
  final ValueChanged<bool> onGlassChanged;

  /// Applies a confirmed accent to the selected background.
  final ValueChanged<Color> onAccentChanged;
  final ValueChanged<double> onBlurChanged;
  final ValueChanged<double> onOpacityChanged;
  final ValueChanged<double> onLiquidGlassTintChanged;

  @override
  State<AppearanceThemePicker> createState() => _AppearanceThemePickerState();
}

class _AppearanceThemePickerState extends State<AppearanceThemePicker> {
  int page = 0;
  int customPage = 0;
  String? importError;

  @override
  void didUpdateWidget(covariant AppearanceThemePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.appearanceTheme != widget.settings.appearanceTheme) {
      final themes = AppearanceTheme.available(macOS: supportsFrostedGlass)
          .toList();
      final index = themes.indexOf(widget.settings.appearanceTheme);
      if (index >= 0) page = index ~/ 15;
    }
    if (oldWidget.settings.selectedCustomId !=
            widget.settings.selectedCustomId ||
        oldWidget.settings.appearanceTheme != widget.settings.appearanceTheme) {
      if (widget.settings.appearanceTheme == AppearanceTheme.custom) {
        final index = widget.settings.customThemes.indexWhere(
          (x) => x.id == widget.settings.selectedCustomId,
        );
        if (index >= 0) customPage = index ~/ 15;
      }
    }
    final customPages = (widget.settings.customThemes.length / 15).ceil();
    if (customPage >= customPages) {
      customPage = customPages > 0 ? customPages - 1 : 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final enabled = widget.enabled;
    final onThemeChanged = widget.onThemeChanged;
    final onModeChanged = widget.onModeChanged;
    final themes = AppearanceTheme.available(macOS: supportsFrostedGlass)
        .toList();
    final pages = (themes.length / 15).ceil();
    final l10n = AppLocalizations.of(context);
    final ui = FluentTheme.of(context);
    final platform = MediaQuery.platformBrightnessOf(context);
    final chosen = settings.appearanceTheme;
    String modeName(AppearanceMode mode) => switch (mode) {
      AppearanceMode.light => l10n.settingsAppearanceLight,
      AppearanceMode.dark => l10n.settingsAppearanceDark,
      AppearanceMode.system => l10n.settingsAppearanceFollowSystem,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.settingsGroupTheme,
                style: ui.typography.caption,
              ),
            ),
            Text(
              chosen.supportsMode
                  ? modeName(settings.appearanceMode)
                  : chosen.isFixedLight ||
                        PaintingScene.forTheme(chosen) != null
                  ? l10n.settingsThemeFixed
                  : l10n.settingsThemeDarkOnly,
              style: ui.typography.caption,
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 8.0;
            final columns = ((constraints.maxWidth + gap) / 132).floor().clamp(
              1,
              5,
            );
            final width =
                (constraints.maxWidth - (columns - 1) * gap) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final theme in themes.skip(page * 15).take(15))
                  SizedBox(
                    width: width,
                    child: _ThemeCard(
                      theme: theme,
                      dark: settings.modeFor(theme).isDark(platform),
                      selected: chosen == theme,
                      onPressed: enabled ? () => onThemeChanged(theme) : null,
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AppButton(
              key: const ValueKey('settings-theme-page-previous'),
              onPressed: page > 0 ? () => setState(() => page--) : null,
              child: Text(l10n.settingsThemePagePrevious),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text('${page + 1} / $pages'),
            ),
            AppButton(
              key: const ValueKey('settings-theme-page-next'),
              onPressed: page + 1 < pages ? () => setState(() => page++) : null,
              child: Text(l10n.settingsThemePageNext),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Text(l10n.settingsCustomThemes, style: ui.typography.caption),
        const SizedBox(height: 8),
        Text(
          importError ?? l10n.settingsCustomThemesCaption,
          style: ui.typography.caption,
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 8.0;
            final columns = ((constraints.maxWidth + gap) / 132).floor().clamp(
              1,
              5,
            );
            final width =
                (constraints.maxWidth - (columns - 1) * gap) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                SizedBox(
                  width: width,
                  child: AppButton(
                    key: const ValueKey('settings-custom-add'),
                    onPressed: enabled
                        ? () async {
                            try {
                              const group = XTypeGroup(
                                label: 'Images',
                                extensions: [
                                  'jpg',
                                  'jpeg',
                                  'png',
                                  'webp',
                                  'gif',
                                  'bmp',
                                ],
                              );
                              final files = await openFiles(
                                acceptedTypeGroups: [group],
                              );
                              if (files.isNotEmpty) {
                                await widget.onAddImages(files);
                              }
                              if (mounted) setState(() => importError = null);
                            } catch (_) {
                              if (mounted) {
                                setState(
                                  () => importError =
                                      l10n.settingsCustomImportError,
                                );
                              }
                            }
                          }
                        : null,
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(EdgeInsets.all(5)),
                      shape: WidgetStatePropertyAll(
                        RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(9),
                          side: BorderSide(
                            color: ui.inactiveColor.withValues(alpha: .28),
                          ),
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: DecoratedBox(
                            decoration: g2Decoration(
                              color: ui.inactiveColor.withValues(alpha: .04),
                              borderRadius: BorderRadius.circular(5),
                              side: BorderSide(
                                color: ui.inactiveColor.withValues(alpha: .28),
                              ),
                            ),
                            child: const Center(
                              child: Icon(FluentIcons.add, size: 28),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          l10n.settingsCustomAdd,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: ui.typography.bodyStrong,
                        ),
                      ],
                    ),
                  ),
                ),
                for (final image
                    in settings.customThemes.skip(customPage * 15).take(15))
                  SizedBox(
                    width: width,
                    key: ValueKey(image.id),
                    child: _CustomThemeCard(
                      id: image.id,
                      onDelete: enabled
                          ? () => widget.onDeleteImage(image.id)
                          : null,
                      child: Semantics(
                        selected:
                            chosen == AppearanceTheme.custom &&
                            settings.selectedCustomId == image.id,
                        child: AppButton(
                          key: ValueKey('settings-custom-image-${image.id}'),
                          onPressed: enabled
                              ? () => widget.onSelectImage(image.id)
                              : null,
                          style: ButtonStyle(
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.all(5),
                            ),
                            shape: WidgetStatePropertyAll(
                              RoundedSuperellipseBorder(
                                borderRadius: BorderRadius.circular(9),
                                side: BorderSide(
                                  color:
                                      chosen == AppearanceTheme.custom &&
                                          settings.selectedCustomId == image.id
                                      ? ui.accentColor
                                      : ui.inactiveColor.withValues(alpha: .28),
                                  width:
                                      chosen == AppearanceTheme.custom &&
                                          settings.selectedCustomId == image.id
                                      ? 2
                                      : 1,
                                ),
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              G2ClipRRect(
                                borderRadius: BorderRadius.circular(5),
                                child: AspectRatio(
                                  aspectRatio: 16 / 9,
                                  child: Image.file(
                                    File(image.path),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const Center(
                                      child: Icon(FluentIcons.warning),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                image.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: ui.typography.bodyStrong,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (settings.customThemes.length > 15)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AppButton(
                key: const ValueKey('settings-custom-prev'),
                onPressed: customPage > 0
                    ? () => setState(() => customPage--)
                    : null,
                child: Text(l10n.settingsThemePagePrevious),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  '${customPage + 1} / ${(settings.customThemes.length / 15).ceil()}',
                ),
              ),
              AppButton(
                key: const ValueKey('settings-custom-next'),
                onPressed: (customPage + 1) * 15 < settings.customThemes.length
                    ? () => setState(() => customPage++)
                    : null,
                child: Text(l10n.settingsThemePageNext),
              ),
            ],
          ),
        if (chosen.supportsMode) ...[
          const SizedBox(height: 12),
          GroupedSettingsRows(
            children: [
              CardExpanderItem(
                key: const ValueKey('settings-appearance-mode'),
                icon: const Icon(FluentIcons.color),
                heading: Text(l10n.settingsAppearanceThemeMode),
                caption: Text(l10n.settingsAppearanceThemeModeCaption),
                trailing: SegmentedSlider<AppearanceMode>(
                  key: const ValueKey('settings-appearance-mode-slider'),
                  values: AppearanceMode.values,
                  selected: settings.appearanceMode,
                  labelBuilder: modeName,
                  onChanged: enabled ? onModeChanged : null,
                ),
              ),
            ],
          ),
        ],
        if (PaintingGlass.forTheme(chosen) != null ||
            (chosen == AppearanceTheme.custom &&
                settings.selectedCustom?.useGlass == true)) ...[
          const SizedBox(height: 12),
          GroupedSettingsRows(
            title: l10n.settingsAppearanceLiquidGlass,
            children: [
              CardExpanderItem(
                key: const ValueKey('settings-liquid-glass-tint-row'),
                icon: const _TintContrastIcon(),
                heading: Text(l10n.settingsAppearanceLiquidGlassTint),
                caption: Text(l10n.settingsAppearanceLiquidGlassTintCaption),
                trailing: _LiquidGlassTintSlider(
                  value: settings.liquidGlassTint,
                  onChanged: enabled ? widget.onLiquidGlassTintChanged : null,
                ),
              ),
            ],
          ),
        ],
        if (chosen == AppearanceTheme.custom &&
            settings.selectedCustom != null) ...[
          const SizedBox(height: 12),
          GroupedSettingsRows(
            children: [
              CardExpanderItem(
                icon: const Icon(FluentIcons.blur),
                heading: Text(l10n.settingsCustomGlass),
                trailing: Clickable(
                  enabled: enabled,
                  child: SettingsGlassSwitch(
                    key: const ValueKey('settings-custom-glass'),
                    semanticLabel: l10n.settingsCustomGlass,
                    value: settings.selectedCustom!.useGlass,
                    onChanged: enabled ? widget.onGlassChanged : null,
                  ),
                ),
              ),
              CardExpanderItem(
                icon: const _AccentHighlightIcon(),
                heading: Text(l10n.settingsCustomAccent),
                trailing: _AccentButton(
                  color: settings.selectedCustom!.accent ?? Colors.blue.normal,
                  onChanged: enabled ? widget.onAccentChanged : null,
                ),
              ),
              CardExpanderItem(
                key: const ValueKey('settings-custom-blur-row'),
                icon: const Icon(FluentIcons.blur),
                heading: Text(l10n.settingsCustomBlur),
                caption: Text(l10n.settingsCustomBlurCaption),
                trailing: SizedBox(
                  width: 220,
                  child: Row(
                    children: [
                      Expanded(
                        child: Clickable(
                          enabled: enabled,
                          child: SettingsGlassSlider(
                            key: const ValueKey('settings-custom-blur'),
                            semanticLabel: l10n.settingsCustomBlur,
                            semanticFormatterCallback: (value) =>
                                '${value.round()}%',
                            value: settings.selectedCustom!.blur,
                            onChanged: enabled ? widget.onBlurChanged : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text('${settings.selectedCustom!.blur.round()}%'),
                    ],
                  ),
                ),
              ),
              CardExpanderItem(
                key: const ValueKey('settings-custom-opacity-row'),
                icon: const _TransparencyIcon(),
                heading: Text(l10n.settingsCustomOpacity),
                caption: Text(l10n.settingsCustomOpacityCaption),
                trailing: SizedBox(
                  width: 220,
                  child: Row(
                    children: [
                      Expanded(
                        child: Clickable(
                          enabled: enabled,
                          child: SettingsGlassSlider(
                            key: const ValueKey('settings-custom-opacity'),
                            semanticLabel: l10n.settingsCustomOpacity,
                            semanticFormatterCallback: (value) =>
                                '${value.round()}%',
                            value: 100 - settings.selectedCustom!.opacity,
                            onChanged: enabled
                                ? (value) =>
                                      widget.onOpacityChanged(100 - value)
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${(100 - settings.selectedCustom!.opacity).round()}%',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Slider flanked by clear and tinted glass glyphs, mirroring macOS.
class _LiquidGlassTintSlider extends StatelessWidget {
  const _LiquidGlassTintSlider({required this.value, required this.onChanged});

  final double value;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final tint = LiquidGlassTint.clamp(value);
    final muted = theme.resources.textFillColorSecondary;
    Widget glyph(String asset) => SvgPicture.asset(
      asset,
      width: 16,
      height: 13,
      excludeFromSemantics: true,
      colorFilter: ColorFilter.mode(muted, BlendMode.srcIn),
    );
    return SizedBox(
      width: 260,
      child: Row(
        children: [
          Tooltip(
            message: l10n.settingsAppearanceLiquidGlassClear,
            child: glyph('assets/images/liquid_glass_clear.svg'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Clickable(
              enabled: onChanged != null,
              child: SettingsGlassSlider(
                key: const ValueKey('settings-liquid-glass-tint'),
                semanticLabel: l10n.settingsAppearanceLiquidGlassTint,
                semanticFormatterCallback: (value) =>
                    '${(value * 100).round()}%',
                min: LiquidGlassTint.clear,
                max: LiquidGlassTint.tinted,
                value: tint,
                onChanged: onChanged,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: l10n.settingsAppearanceLiquidGlassTinted,
            child: glyph('assets/images/liquid_glass_tinted.svg'),
          ),
        ],
      ),
    );
  }
}

class _AccentButton extends StatelessWidget {
  const _AccentButton({required this.color, required this.onChanged});

  final Color color;
  final ValueChanged<Color>? onChanged;

  Future<void> _choose(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    var draft = color;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          final key = event.logicalKey;
          if (key == LogicalKeyboardKey.escape) {
            Navigator.pop(context, false);
          } else if (key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter) {
            Navigator.pop(context, true);
          } else {
            return KeyEventResult.ignored;
          }
          return KeyEventResult.handled;
        },
        child: AppDialog<bool>(
          title: l10n.settingsCustomAccent,
          constraints: const BoxConstraints(maxWidth: 360, maxHeight: 720),
          primaryKey: const ValueKey('settings-accent-confirm'),
          primaryButtonText: l10n.commonConfirm,
          primaryResult: true,
          secondaryButtonText: l10n.commonCancel,
          secondaryResult: false,
          content: SingleChildScrollView(
            child: _AccentPicker(
              initial: color,
              onChanged: (value) => draft = value,
            ),
          ),
        ),
      ),
    );
    if (context.mounted && confirmed == true && draft != color) {
      onChanged?.call(draft);
    }
  }

  @override
  Widget build(BuildContext context) => AppButton(
    key: const ValueKey('settings-custom-accent'),
    onPressed: onChanged == null ? null : () => _choose(context),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: FluentTheme.of(context)
                  .resources
                  .controlStrokeColorDefault,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
        ),
      ],
    ),
  );
}

class _AccentPicker extends StatefulWidget {
  const _AccentPicker({required this.initial, required this.onChanged});

  final Color initial;
  final ValueChanged<Color> onChanged;

  @override
  State<_AccentPicker> createState() => _AccentPickerState();
}

class _AccentPickerState extends State<_AccentPicker> {
  late Color color = widget.initial;
  late HSVColor hsv = HSVColor.fromColor(color);
  bool sliders = false;
  bool useHsv = false;

  void _change(Color value, {HSVColor? source}) {
    setState(() {
      color = value;
      // RGB cannot represent the chosen hue at zero saturation.
      hsv = source ?? HSVColor.fromColor(value);
    });
    widget.onChanged(value);
  }

  void _edit(int index, String text) {
    if (index == 3) {
      final hex = text.replaceFirst('#', '');
      if (hex.length == 6)
        _change(Color(0xff000000 | int.parse(hex, radix: 16)));
      return;
    }
    final value = int.tryParse(text);
    if (value == null || value > (useHsv ? (index == 0 ? 359 : 100) : 255))
      return;
    if (useHsv) {
      final next = switch (index) {
        0 => hsv.withHue(value.toDouble()),
        1 => hsv.withSaturation(value / 100),
        _ => hsv.withValue(value / 100),
      };
      _change(next.toColor(), source: next);
    } else {
      final shift = (2 - index) * 8;
      _change(Color((color.toARGB32() & ~(255 << shift)) | (value << shift)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final strings = FluentLocalizations.of(context);
    final channels = useHsv
        ? [
            hsv.hue.round() % 360,
            (hsv.saturation * 100).round(),
            (hsv.value * 100).round(),
          ]
        : [
            (color.r * 255).round(),
            (color.g * 255).round(),
            (color.b * 255).round(),
          ];
    final labels = useHsv
        ? [strings.hueLabel, strings.saturationLabel, strings.valueLabel]
        : [strings.redLabel, strings.greenLabel, strings.blueLabel];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Clickable(
          child: SegmentedSlider<bool>(
            key: const ValueKey('settings-accent-tabs'),
            values: const [false, true],
            selected: sliders,
            labelBuilder: (value) =>
                value ? l10n.settingsAccentSliders : l10n.settingsAccentWheel,
            onChanged: (value) => setState(() => sliders = value),
          ),
        ),
        const SizedBox(height: 16),
        IndexedStack(
          index: sliders ? 1 : 0,
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 240,
              child: Clickable(
                child: ColorPicker(
                  color: color,
                  isColorPreviewVisible: false,
                  isAlphaEnabled: false,
                  isAlphaSliderVisible: false,
                  isAlphaTextInputVisible: false,
                  isMoreButtonVisible: false,
                  isColorChannelTextInputVisible: false,
                  isHexInputVisible: false,
                  onChanged: _change,
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SizedBox(
                    width: kFlyoutMinConstraints.minWidth,
                    child: GlassDropDownButton(
                      key: const ValueKey('settings-accent-mode'),
                      matchTriggerWidth: true,
                      placement: FlyoutPlacementMode.bottomLeft,
                      title: Expanded(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 2),
                          child: Text(
                            useHsv ? 'HSV' : 'RGB',
                            textAlign: TextAlign.start,
                          ),
                        ),
                      ),
                      items: [
                        for (final mode in [false, true])
                          MenuFlyoutItem(
                            text: Text(mode ? 'HSV' : 'RGB'),
                            onPressed: () => setState(() => useHsv = mode),
                          ),
                      ],
                    ),
                  ),
                ),
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: Row(
                      children: [
                        SizedBox(
                          width: kFlyoutMinConstraints.minWidth,
                          child: _AccentField(
                            key: ValueKey((useHsv, i)),
                            index: i,
                            label: labels[i],
                            value: '${channels[i]}',
                            onChanged: _edit,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(labels[i], style: theme.typography.caption),
                              _ChannelSlider(
                                index: i,
                                value: channels[i],
                                maximum: useHsv ? (i == 0 ? 359 : 100) : 255,
                                label: labels[i],
                                onChanged: _edit,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Container(
                height: 32,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: theme.resources.controlStrokeColorDefault,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Text('HEX', style: theme.typography.caption),
            const SizedBox(width: 8),
            SizedBox(
              width: 124,
              child: _AccentField(
                index: 3,
                label: 'HEX',
                value:
                    '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                onChanged: _edit,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ChannelSlider extends StatelessWidget {
  const _ChannelSlider({
    required this.index,
    required this.label,
    required this.value,
    required this.maximum,
    required this.onChanged,
  });
  final int index, value, maximum;
  final String label;
  final void Function(int, String) onChanged;

  @override
  Widget build(BuildContext context) {
    void change(double next) => onChanged(index, next.round().toString());
    return Clickable(
      key: ValueKey('settings-accent-slider-$index'),
      child: OverlayGlass.of(context)
          ? SettingsGlassSlider(
              semanticLabel: label,
              value: value.toDouble(),
              max: maximum.toDouble(),
              onChanged: change,
            )
          : Semantics(
              label: label,
              child: Slider(
                value: value.toDouble(),
                max: maximum.toDouble(),
                onChanged: change,
              ),
            ),
    );
  }
}

class _AccentField extends StatefulWidget {
  const _AccentField({
    super.key,
    required this.index,
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final int index;
  final String label;
  final String value;
  final void Function(int, String) onChanged;

  @override
  State<_AccentField> createState() => _AccentFieldState();
}

class _AccentFieldState extends State<_AccentField> {
  late final controller = TextEditingController(text: widget.value);
  final focus = FocusNode();

  @override
  void initState() {
    super.initState();
    focus.addListener(_sync);
  }

  void _sync() {
    if (!focus.hasFocus && controller.text != widget.value)
      controller.text = widget.value;
  }

  @override
  void didUpdateWidget(_AccentField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    focus.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final key = ValueKey('settings-accent-field-${widget.index}');
    final padding = widget.index == 3
        ? kTextBoxPadding
        : kTextBoxPadding.copyWith(start: 14);
    final formatters = <TextInputFormatter>[
      if (widget.index == 3)
        TextInputFormatter.withFunction(
          (old, next) =>
              RegExp(r'^#?[0-9a-fA-F]{0,6}$').hasMatch(next.text) ? next : old,
        )
      else ...[
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(3),
      ],
    ];
    void change(String text) => widget.onChanged(widget.index, text);
    return Semantics(
      label: widget.label,
      child: OverlayGlass.of(context)
          ? SettingsGlassTextBox(
              inputKey: key,
              padding: padding,
              controller: controller,
              focusNode: focus,
              onTapOutside: (_) => focus.unfocus(),
              onChanged: change,
              inputFormatters: formatters,
            )
          : TextBox(
              key: key,
              padding: padding,
              controller: controller,
              focusNode: focus,
              onTapOutside: (_) => focus.unfocus(),
              onChanged: change,
              inputFormatters: formatters,
            ),
    );
  }
}

class _CustomThemeCard extends StatefulWidget {
  const _CustomThemeCard({
    required this.id,
    required this.onDelete,
    required this.child,
  });

  final String id;
  final VoidCallback? onDelete;
  final Widget child;

  @override
  State<_CustomThemeCard> createState() => _CustomThemeCardState();
}

class _CustomThemeCardState extends State<_CustomThemeCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        if (_hovered && widget.onDelete != null)
          Positioned(
            top: 9,
            right: 9,
            child: Tooltip(
              message: AppLocalizations.of(context).commonDelete,
              child: SettingsGlassTheme(
                child: GlassButton.custom(
                  key: ValueKey('settings-custom-delete-${widget.id}'),
                  onTap: widget.onDelete!,
                  useOwnLayer: true,
                  quality: GlassQuality.standard,
                  height: 28,
                  shape: const LiquidRoundedSuperellipse(borderRadius: 7),
                  child: Builder(
                    builder: (context) {
                      final dark =
                          FluentTheme.of(context).brightness == Brightness.dark;
                      return Container(
                        width: 28,
                        height: 28,
                        decoration: g2Decoration(
                          color: (dark ? Colors.black : Colors.white)
                              .withValues(alpha: .56),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Icon(
                          FluentIcons.delete,
                          size: 15,
                          color: dark ? Colors.white : Colors.black,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.theme,
    required this.dark,
    required this.selected,
    this.onPressed,
  });
  final AppearanceTheme theme;
  final bool dark, selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ui = FluentTheme.of(context);
    final scene = PaintingScene.forTheme(theme);
    // A/B measured on @2x needs ~400 px for a crisp preview; the full-size
    // painting is still used for the active page background.
    final swatchDecodeWidth = (200 * MediaQuery.devicePixelRatioOf(context))
        .round();
    final label = switch (theme) {
      AppearanceTheme.custom => l10n.settingsCustomThemes,
      AppearanceTheme.carbon => l10n.settingsThemeDefault,
      AppearanceTheme.frostedGlass => l10n.settingsThemeGlass,
      AppearanceTheme.veryPeri => l10n.settingsThemeVeryPeri,
      AppearanceTheme.rhone => l10n.settingsThemeRhone,
      AppearanceTheme.waterLilies => l10n.settingsThemeWaterLilies,
      AppearanceTheme.almondBlossom => l10n.settingsThemeAlmondBlossom,
      AppearanceTheme.starryNight => l10n.settingsThemeStarryNight,
      AppearanceTheme.impressionSunrise => l10n.settingsThemeImpressionSunrise,
      AppearanceTheme.morandiRose => l10n.settingsThemeMorandiRose,
      AppearanceTheme.morandiBlue => l10n.settingsThemeMorandiBlue,
      AppearanceTheme.morandiSage => l10n.settingsThemeMorandiSage,
      AppearanceTheme.morandiMauve => l10n.settingsThemeMorandiMauve,
      AppearanceTheme.morandiCream => l10n.settingsThemeMorandiCream,
      AppearanceTheme.morandiClay => l10n.settingsThemeMorandiClay,
      AppearanceTheme.morandiTeal => l10n.settingsThemeMorandiTeal,
      AppearanceTheme.morandiTaupe => l10n.settingsThemeMorandiTaupe,
      AppearanceTheme.orientalTianqing => l10n.settingsThemeOrientalTianqing,
      AppearanceTheme.orientalRouge => l10n.settingsThemeOrientalRouge,
      AppearanceTheme.orientalBamboo => l10n.settingsThemeOrientalBamboo,
      AppearanceTheme.orientalApricot => l10n.settingsThemeOrientalApricot,
      AppearanceTheme.orientalIndigo => l10n.settingsThemeOrientalIndigo,
      AppearanceTheme.orientalLotus => l10n.settingsThemeOrientalLotus,
      AppearanceTheme.pantoneRoseSerenity =>
        l10n.settingsThemePantoneRoseSerenity,
      AppearanceTheme.pantonePeach => l10n.settingsThemePantonePeach,
      AppearanceTheme.pantonePeri => l10n.settingsThemePantonePeri,
      AppearanceTheme.pantoneMocha => l10n.settingsThemePantoneMocha,
      AppearanceTheme.pantoneAqua => l10n.settingsThemePantoneAqua,
      AppearanceTheme.candySolidMint => l10n.settingsThemeCandySolidMint,
      AppearanceTheme.candySolidLime => l10n.settingsThemeCandySolidLime,
      AppearanceTheme.candySolidCream => l10n.settingsThemeCandySolidCream,
      AppearanceTheme.candySolidCoral => l10n.settingsThemeCandySolidCoral,
      AppearanceTheme.candySolidTaro => l10n.settingsThemeCandySolidTaro,
      AppearanceTheme.candyGradMint => l10n.settingsThemeCandyGradMint,
      AppearanceTheme.candyGradLime => l10n.settingsThemeCandyGradLime,
      AppearanceTheme.candyGradCream => l10n.settingsThemeCandyGradCream,
      AppearanceTheme.candyGradCoral => l10n.settingsThemeCandyGradCoral,
      AppearanceTheme.candyGradTaro => l10n.settingsThemeCandyGradTaro,
      AppearanceTheme.amber => l10n.settingsThemeAmber,
      AppearanceTheme.ice => l10n.settingsThemeIce,
      AppearanceTheme.jade => l10n.settingsThemeJade,
      AppearanceTheme.velvet => l10n.settingsThemeVelvet,
      AppearanceTheme.prism => l10n.settingsThemePrism,
      AppearanceTheme.foil => l10n.settingsThemeFoil,
      AppearanceTheme.aurora => l10n.settingsThemeAurora,
      AppearanceTheme.amethyst => l10n.settingsThemeAmethyst,
    };
    final badge = switch (theme) {
      _ when scene != null => l10n.settingsThemeDynamic,
      AppearanceTheme.carbon => l10n.settingsThemeFlexible,
      AppearanceTheme.frostedGlass => l10n.settingsThemeFlexible,
      _ when theme.supportsMode => l10n.settingsThemeFlexible,
      _ when theme.isFixedLight => l10n.settingsThemeFixed,
      _ => l10n.settingsThemeDarkOnly,
    };
    return Semantics(
      selected: selected,
      child: AppButton(
        key: ValueKey('settings-appearance-theme-${theme.name}'),
        onPressed: onPressed,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(EdgeInsets.all(5)),
          shape: WidgetStatePropertyAll(
            RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(9),
              side: BorderSide(
                color: selected
                    ? ui.accentColor
                    : ui.inactiveColor.withValues(alpha: .28),
                width: selected ? 2 : 1,
              ),
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: G2ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: scene != null
                      ? Image.asset(
                          scene.asset,
                          fit: BoxFit.cover,
                          cacheWidth: swatchDecodeWidth,
                          alignment: scene != PaintingScene.starry
                              ? Alignment.center
                              : Alignment.topCenter,
                        )
                      : AppearanceBackground(
                          theme: theme,
                          dark: dark,
                          child: LayoutBuilder(
                            builder: (context, size) => Stack(
                              children: [
                                Positioned(
                                  left: size.maxWidth * .25,
                                  top: size.maxHeight * .18,
                                  right: 0,
                                  bottom: 0,
                                  child: G2ClipRRect(
                                    borderRadius: const BorderRadius.only(
                                      topLeft: Radius.circular(5),
                                    ),
                                    child: AppearanceBackground(
                                      theme: theme,
                                      dark: dark,
                                      content: true,
                                      child: FractionallySizedBox(
                                        widthFactor: .83,
                                        heightFactor: .52,
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceEvenly,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            for (var i = 0; i < 4; i++)
                                              SizedBox(
                                                height: size.maxHeight * .043,
                                                child: const ColoredBox(
                                                  color: Color(0x589098a7),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  left: size.maxWidth * .07,
                                  top: size.maxHeight * .25,
                                  width: size.maxWidth * .11,
                                  height: size.maxHeight * .07,
                                  child: DecoratedBox(
                                    decoration: g2Decoration(
                                      color: ui.accentColor,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            LayoutBuilder(
              builder: (context, box) {
                final name = Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                  style: ui.typography.bodyStrong,
                );
                final detail = Text(
                  badge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ui.typography.caption,
                );
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: name),
                    const SizedBox(width: 4),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                      child: detail,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AccentHighlightIcon extends StatelessWidget {
  const _AccentHighlightIcon();

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final color =
        iconTheme.color ??
        FluentTheme.of(context).resources.textFillColorPrimary;
    final size = iconTheme.size ?? 16;
    return SvgPicture.asset(
      'assets/icons/fluent/accent_highlight.svg',
      width: size,
      height: size,
      excludeFromSemantics: true,
      colorFilter: ColorFilter.mode(
        color.withValues(alpha: color.a * (iconTheme.opacity ?? 1)),
        BlendMode.srcIn,
      ),
    );
  }
}

class _TransparencyIcon extends StatelessWidget {
  const _TransparencyIcon();

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final color =
        iconTheme.color ??
        FluentTheme.of(context).resources.textFillColorPrimary;
    final size = iconTheme.size ?? 16;
    return SvgPicture.asset(
      'assets/icons/fluent/transparency.svg',
      width: size,
      height: size,
      excludeFromSemantics: true,
      colorFilter: ColorFilter.mode(
        color.withValues(alpha: color.a * (iconTheme.opacity ?? 1)),
        BlendMode.srcIn,
      ),
    );
  }
}

/// Contrast glyph used by the liquid-glass tint row.
class _TintContrastIcon extends StatelessWidget {
  const _TintContrastIcon();

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final color =
        iconTheme.color ??
        FluentTheme.of(context).resources.textFillColorPrimary;
    final size = iconTheme.size ?? 16;
    return SvgPicture.asset(
      'assets/icons/fluent/tint_contrast.svg',
      width: size,
      height: size,
      excludeFromSemantics: true,
      colorFilter: ColorFilter.mode(
        color.withValues(alpha: color.a * (iconTheme.opacity ?? 1)),
        BlendMode.srcIn,
      ),
    );
  }
}
