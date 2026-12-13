import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/models/fly_narwhal/index.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/providers.dart';
import '../../../shared/dialogs/app_dialog.dart';
import '../../../shared/hover_tip.dart';
import '../../../shared/toast.dart';
import 'settings_form_section.dart';
import 'settings_glass_controls.dart';

/// Server-side smart skip analysis configuration dialog (per-user, stored on
/// the fly-narwhal server). Opened from the 「服务器」 section of the settings
/// page; the server is the single source of truth for these values.
class SmartSkipConfigDialog extends ConsumerStatefulWidget {
  const SmartSkipConfigDialog({super.key, this.inline = false});

  final bool inline;

  @override
  ConsumerState<SmartSkipConfigDialog> createState() =>
      _SmartSkipConfigDialogState();
}

class _SmartSkipConfigDialogState extends ConsumerState<SmartSkipConfigDialog> {
  @override
  void initState() {
    super.initState();
    // load() assigns provider state synchronously before its first await, so
    // calling it from initState trips Riverpod's "modify a provider while the
    // widget tree was building" assertion. Wait for the first frame instead.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadIfNeeded();
    });
  }

  void _loadIfNeeded() {
    final userGuid = ref.read(currentUserGuidProvider);
    if (userGuid == null || userGuid.isEmpty) return;
    final notifier = ref.read(smartSkipConfigControllerProvider.notifier);
    notifier.load(userGuid);
  }

  Future<void> _pendingSave = Future<void>.value();

  void _update(SmartSkipConfig Function(SmartSkipConfig) change) {
    final userGuid = ref.read(currentUserGuidProvider);
    if (userGuid == null || userGuid.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final controller = ref.read(smartSkipConfigControllerProvider.notifier);
    _pendingSave = _pendingSave.then((_) async {
      if (!identical(
            controller,
            container.read(smartSkipConfigControllerProvider.notifier),
          ) ||
          container.read(currentUserGuidProvider) != userGuid) {
        return;
      }
      final current = container
          .read(smartSkipConfigControllerProvider)
          .config
          .valueOrNull;
      if (current == null) return;
      final ok = await controller.save(userGuid, config: change(current));
      if (!mounted) return;
      final saveError = ref.read(smartSkipConfigControllerProvider).saveError;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            ok ? l10n.smartSkipSaved : (saveError ?? l10n.smartSkipSaveFailed),
            type: ok ? ToastType.success : ToastType.failed,
            category: 'smart-skip-config-save',
          );
    });
  }

  void _resetToDefaults() {
    _update((_) => const SmartSkipConfig());
  }

  void _cancel() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    ref.listen(currentUserGuidProvider, (_, _) => _loadIfNeeded());
    final userGuid = ref.watch(currentUserGuidProvider);
    final state = ref.watch(smartSkipConfigControllerProvider);
    final config = state.config.valueOrNull ?? const SmartSkipConfig();
    final loggedIn = userGuid != null && userGuid.isNotEmpty;
    final editable =
        loggedIn && state.config.hasValue && state.loadError == null;

    final section0 = <Widget>[
      _toggleRow(
        l10n.smartSkipDetectIntro,
        id: 'detect-intro',
        checked: config.scanIntroduction,
        editable: editable,
        onChanged: (value) =>
            _update((current) => current.copyWith(scanIntroduction: value)),
      ),
      _toggleRow(
        l10n.smartSkipDetectOutro,
        id: 'detect-outro',
        checked: config.scanCredits,
        editable: editable,
        onChanged: (value) =>
            _update((current) => current.copyWith(scanCredits: value)),
      ),
      _toggleRow(
        l10n.smartSkipDetectRecap,
        id: 'detect-recap',
        checked: config.scanRecap,
        editable: editable,
        onChanged: (value) =>
            _update((current) => current.copyWith(scanRecap: value)),
      ),
      _toggleRow(
        l10n.smartSkipDetectPreview,
        id: 'detect-preview',
        checked: config.scanPreview,
        editable: editable,
        onChanged: (value) =>
            _update((current) => current.copyWith(scanPreview: value)),
      ),
      _toggleRow(
        l10n.smartSkipDetectCommercial,
        id: 'detect-commercial',
        checked: config.scanCommercial,
        editable: editable,
        onChanged: (value) =>
            _update((current) => current.copyWith(scanCommercial: value)),
      ),
    ];
    final section1 = <Widget>[
      _numberRow(
        l10n.smartSkipIntroMinDuration,
        id: 'intro-min-duration',
        config.minimumIntroDuration,
        editable: editable,
        onChanged: (value) => _update(
          (current) => current.copyWith(
            minimumIntroDuration:
                current.minimumIntroDuration +
                (value - config.minimumIntroDuration),
          ),
        ),
      ),
      _numberRow(
        l10n.smartSkipIntroMaxDuration,
        id: 'intro-max-duration',
        config.maximumIntroDuration,
        editable: editable,
        onChanged: (value) => _update(
          (current) => current.copyWith(
            maximumIntroDuration:
                current.maximumIntroDuration +
                (value - config.maximumIntroDuration),
          ),
        ),
      ),
      _numberRow(
        l10n.smartSkipOutroMinDuration,
        id: 'outro-min-duration',
        config.minimumCreditsDuration,
        editable: editable,
        onChanged: (value) => _update(
          (current) => current.copyWith(
            minimumCreditsDuration:
                current.minimumCreditsDuration +
                (value - config.minimumCreditsDuration),
          ),
        ),
      ),
      _numberRow(
        l10n.smartSkipOutroMaxDuration,
        id: 'outro-max-duration',
        config.maximumCreditsDuration,
        editable: editable,
        onChanged: (value) => _update(
          (current) => current.copyWith(
            maximumCreditsDuration:
                current.maximumCreditsDuration +
                (value - config.maximumCreditsDuration),
          ),
        ),
      ),
    ];
    final section2 = <Widget>[
      _numberRow(
        l10n.smartSkipIntroStartOffset,
        id: 'intro-start-offset',
        config.introStartOffset,
        editable: editable,
        step: 1,
        min: -60,
        max: 60,
        onChanged: (value) => _update(
          (current) => current.copyWith(
            introStartOffset:
                current.introStartOffset + (value - config.introStartOffset),
          ),
        ),
      ),
      _numberRow(
        l10n.smartSkipIntroEndOffset,
        id: 'intro-end-offset',
        config.introEndOffset,
        editable: editable,
        step: 1,
        min: -60,
        max: 60,
        onChanged: (value) => _update(
          (current) => current.copyWith(
            introEndOffset:
                current.introEndOffset + (value - config.introEndOffset),
          ),
        ),
      ),
      _numberRow(
        l10n.smartSkipOutroEndOffset,
        id: 'outro-end-offset',
        config.creditsEndOffset,
        editable: editable,
        step: 1,
        min: -60,
        max: 60,
        onChanged: (value) => _update(
          (current) => current.copyWith(
            creditsEndOffset:
                current.creditsEndOffset + (value - config.creditsEndOffset),
          ),
        ),
      ),
    ];
    final section3 = <Widget>[
      _toggleRow(
        l10n.smartSkipPreferChromaprint,
        id: 'prefer-chromaprint',
        tipText: l10n.smartSkipPreferChromaprintHelp,
        checked: config.preferChromaprint,
        editable: editable,
        onChanged: (value) =>
            _update((current) => current.copyWith(preferChromaprint: value)),
      ),
      _toggleRow(
        l10n.smartSkipAlternativeBlackFrame,
        id: 'alternative-black-frame',
        tipText: l10n.smartSkipAlternativeBlackFrameHelp,
        checked: config.useAlternativeBlackFrameAnalyzer,
        editable: editable,
        onChanged: (value) => _update(
          (current) =>
              current.copyWith(useAlternativeBlackFrameAnalyzer: value),
        ),
      ),
      _toggleRow(
        l10n.smartSkipAnimeMode,
        id: 'anime-mode',
        tipText: l10n.smartSkipAnimeModeHelp,
        checked: config.animeDetection,
        editable: editable,
        onChanged: (value) =>
            _update((current) => current.copyWith(animeDetection: value)),
      ),
      if (state.saveError != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            state.saveError!,
            style: const TextStyle(color: Color(0xFFE0484D), fontSize: 12),
          ),
        ),
    ];
    if (widget.inline) {
      if (state.config.isLoading && !state.config.hasValue) {
        return const Center(child: ProgressRing());
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!loggedIn || state.loadError != null)
            InfoBar(
              title: Text(
                !loggedIn
                    ? l10n.smartSkipLoginRequired
                    : l10n.smartSkipLoadFailed,
              ),
              severity: InfoBarSeverity.warning,
            ),
          SettingsFormSection(
            title: l10n.smartSkipDetectMode,
            children: section0,
          ),
          SettingsFormSection(
            title: l10n.smartSkipDurationLimit,
            children: section1,
          ),
          SettingsFormSection(
            title: l10n.smartSkipBoundaryOffset,
            children: section2,
          ),
          SettingsFormSection(
            title: l10n.smartSkipAdvanced,
            children: section3,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Button(
              key: const ValueKey('smart-skip-restore-defaults'),
              onPressed: editable ? _resetToDefaults : null,
              child: Text(l10n.smartSkipRestoreDefaults),
            ),
          ),
        ],
      );
    }
    return AppDialog(
      title: l10n.smartSkipConfigTitle,
      constraints: const BoxConstraints(
        minWidth: 520,
        maxWidth: 560,
        maxHeight: 520,
      ),
      secondaryButtonText: l10n.updateActionClose,
      onSecondaryPressed: _cancel,
      tertiaryButtonText: loggedIn ? l10n.smartSkipRestoreDefaults : null,
      onTertiaryPressed: editable ? _resetToDefaults : null,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 4),
          if (!loggedIn)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(l10n.smartSkipLoginRequired),
            )
          else if (state.loadError != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(l10n.smartSkipLoadFailed),
            ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(right: 12),
              children: [
                _sectionLabel(l10n.smartSkipDetectMode),
                ...section0,
                const Divider(),
                _sectionLabel(l10n.smartSkipDurationLimit),
                ...section1,
                const Divider(),
                _sectionLabel(l10n.smartSkipBoundaryOffset),
                ...section2,
                const Divider(),
                _sectionLabel(l10n.smartSkipAdvanced),
                ...section3,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    final theme = FluentTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(text, style: theme.typography.bodyStrong),
    );
  }

  Widget _toggleRow(
    String title, {
    required String id,
    String? tipText,
    required bool checked,
    required bool editable,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(child: Text(title)),
                if (tipText != null) ...[
                  const SizedBox(width: 6),
                  HoverTip(tipText: tipText),
                ],
              ],
            ),
          ),
          SettingsGlassSwitch(
            key: ValueKey('smart-skip-$id'),
            semanticLabel: title,
            value: checked,
            onChanged: editable ? onChanged : null,
          ),
        ],
      ),
    );
  }

  Widget _numberRow(
    String label,
    int value, {
    required String id,
    required bool editable,
    required ValueChanged<int> onChanged,
    int step = 5,
    int min = 0,
    int max = 3600,
  }) {
    final theme = FluentTheme.of(context);
    final textColor = editable
        ? theme.resources.textFillColorPrimary
        : theme.resources.textFillColorDisabled;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.typography.body?.copyWith(color: textColor),
            ),
          ),
          _stepButton(
            key: ValueKey('smart-skip-$id-decrease'),
            icon: FluentIcons.remove,
            enabled: editable && value > min,
            onTap: () => onChanged((value - step).clamp(min, max)),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 40,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: theme.typography.body?.copyWith(color: textColor),
            ),
          ),
          const SizedBox(width: 8),
          _stepButton(
            key: ValueKey('smart-skip-$id-increase'),
            icon: FluentIcons.add,
            enabled: editable && value < max,
            onTap: () => onChanged((value + step).clamp(min, max)),
          ),
        ],
      ),
    );
  }

  Widget _stepButton({
    required Key key,
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final theme = FluentTheme.of(context);
    return MouseRegion(
      key: key,
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: enabled
                ? theme.resources.controlFillColorDefault
                : theme.resources.controlFillColorDisabled,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: theme.resources.controlStrokeColorDefault,
            ),
          ),
          child: Icon(
            icon,
            size: 12,
            color: enabled
                ? theme.resources.textFillColorPrimary
                : theme.resources.textFillColorDisabled,
          ),
        ),
      ),
    );
  }
}
