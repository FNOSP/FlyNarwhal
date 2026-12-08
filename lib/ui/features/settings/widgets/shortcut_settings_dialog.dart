import 'dart:io' show Platform;

import 'settings_form_section.dart';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/storage/shortcut_settings_store.dart';
import '../../../settings/shortcut_action_localization.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/providers.dart';
import '../../../shared/dialogs/app_dialog.dart';

class ShortcutSettingsDialog extends ConsumerStatefulWidget {
  const ShortcutSettingsDialog({super.key, this.inline = false});

  final bool inline;

  @override
  ConsumerState<ShortcutSettingsDialog> createState() =>
      _ShortcutSettingsDialogState();
}

class _ShortcutCaptureTarget {
  final ShortcutActionId actionId;

  const _ShortcutCaptureTarget(this.actionId);
}

class _ShortcutSettingsDialogState
    extends ConsumerState<ShortcutSettingsDialog> {
  static const double _shortcutColumnWidth = 220;

  /// How far the scrollbar is pushed to the right of the scrollable area,
  /// into the dialog's right padding, so it does not overlap the shortcut
  /// input boxes. A larger value moves the scrollbar further right.
  static const double _scrollbarOffset = 24;

  Map<ShortcutActionId, ShortcutBinding> _bindings = const {};
  _ShortcutCaptureTarget? _captureTarget;

  @override
  void initState() {
    super.initState();
    _reloadBindings();
  }

  void _reloadBindings() {
    _bindings = ref.read(shortcutSettingsStoreProvider).getAllBindings();
  }

  Future<void> _resetToDefaults() async {
    await ref.read(shortcutSettingsStoreProvider).resetToDefaults();
    if (!mounted) return;
    setState(() {
      _reloadBindings();
      _captureTarget = null;
    });
  }

  KeyEventResult _handleCaptureKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final target = _captureTarget;
    if (target == null) return KeyEventResult.ignored;

    final shortcutKey = ShortcutKeyBinding.fromKeyEvent(event);
    if (shortcutKey == null) return KeyEventResult.handled;

    final currentBinding =
        _bindings[target.actionId] ??
        ref.read(shortcutSettingsStoreProvider).getBinding(target.actionId);
    final updatedBinding = ShortcutBinding(
      primary: shortcutKey,
      secondary: currentBinding.secondary,
    );
    ref
        .read(shortcutSettingsStoreProvider)
        .setBinding(target.actionId, updatedBinding);
    setState(() {
      _bindings = Map<ShortcutActionId, ShortcutBinding>.from(_bindings)
        ..[target.actionId] = updatedBinding;
      _captureTarget = null;
    });
    return KeyEventResult.handled;
  }

  void _onConfirm() {
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  void _onCancel() {
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (widget.inline) {
      return Focus(
        autofocus: true,
        onKeyEvent: _handleCaptureKeyEvent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsFormSection(
              children: [
                Text(l10n.shortcutsTabHelp),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Button(
                    onPressed: _resetToDefaults,
                    child: Text(l10n.shortcutsRestoreDefaults),
                  ),
                ),
              ],
            ),
            SettingsFormSection(
              children: [_buildCategorySection(ShortcutCategory.search)],
            ),
            SettingsFormSection(
              children: [_buildCategorySection(ShortcutCategory.playback)],
            ),
          ],
        ),
      );
    }
    return AppDialog(
      title: l10n.shortcutsTitle,
      constraints: const BoxConstraints(
        minWidth: 520,
        maxWidth: 560,
        maxHeight: 480,
      ),
      primaryButtonText: l10n.commonConfirm,
      onPrimaryPressed: _onConfirm,
      secondaryButtonText: l10n.commonCancel,
      onSecondaryPressed: _onCancel,
      tertiaryButtonText: l10n.shortcutsRestoreDefaults,
      onTertiaryPressed: _resetToDefaults,
      content: Focus(
        autofocus: true,
        onKeyEvent: _handleCaptureKeyEvent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(l10n.shortcutsTabHelp)),
                SizedBox(
                  width: _shortcutColumnWidth,
                  child: Text(l10n.shortcutsTabKeyboard),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ScrollbarTheme.merge(
                data: const ScrollbarThemeData(
                  crossAxisMargin: -_scrollbarOffset,
                  hoveringCrossAxisMargin: -_scrollbarOffset,
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(right: 12),
                  children: [
                    _buildCategorySection(ShortcutCategory.search),
                    const SizedBox(height: 12),
                    _buildCategorySection(ShortcutCategory.playback),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategorySection(ShortcutCategory category) {
    final l10n = AppLocalizations.of(context);
    final definitions = ShortcutSettingsStore.definitions
        .where((definition) => definition.category == category)
        .toList();
    final title = switch (category) {
      ShortcutCategory.search => l10n.shortcutsSearch,
      ShortcutCategory.playback => l10n.shortcutsTabPlayback,
    };
    final theme = FluentTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: theme.typography.bodyStrong),
        const SizedBox(height: 8),
        for (final definition in definitions) _buildShortcutRow(definition),
      ],
    );
  }

  Widget _buildShortcutRow(ShortcutActionDefinition definition) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final binding = _bindings[definition.id] ?? definition.defaultBinding;
    final isCapturing = _captureTarget?.actionId == definition.id;
    final borderColor = isCapturing
        ? theme.accentColor
        : theme.resources.controlStrokeColorDefault;
    final text = isCapturing
        ? l10n.shortcutsPrompt
        : binding.primary.format(isMac: Platform.isMacOS);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(definition.id.localizedTitle(l10n))),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() {
                  _captureTarget = _ShortcutCaptureTarget(definition.id);
                });
              },
              child: Container(
                key: ValueKey('shortcut-binding-${definition.id.name}'),
                width: _shortcutColumnWidth,
                height: 34,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: theme.resources.controlFillColorDefault,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: borderColor, width: 1),
                ),
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typography.body?.copyWith(
                    color: isCapturing
                        ? theme.resources.textFillColorSecondary
                        : theme.resources.textFillColorPrimary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
