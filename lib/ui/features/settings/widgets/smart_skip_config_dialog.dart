import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/models/fly_narwhal/index.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/providers.dart';
import '../../../../providers/smart_skip_config_controller.dart';
import '../../../shared/dialogs/app_dialog.dart';
import '../../../shared/hover_tip.dart';
import '../../../shared/toast.dart';

/// Server-side smart skip analysis configuration dialog (per-user, stored on
/// the fly-narwhal server). Opened from the 「服务器」 section of the settings
/// page; the server is the single source of truth for these values.
class SmartSkipConfigDialog extends ConsumerStatefulWidget {
  const SmartSkipConfigDialog({super.key});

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
    notifier.loadHardwareAcceleration();
  }

  void _update(SmartSkipConfig config) {
    ref.read(smartSkipConfigControllerProvider.notifier).update(config);
  }

  Future<void> _saveAndClose() async {
    final l10n = AppLocalizations.of(context);
    final userGuid = ref.read(currentUserGuidProvider);
    if (userGuid == null || userGuid.isEmpty) return;
    final ok = await ref
        .read(smartSkipConfigControllerProvider.notifier)
        .save(userGuid);
    if (!mounted) return;
    final saveError = ref.read(smartSkipConfigControllerProvider).saveError;
    ref.read(toastManagerProvider.notifier).showToast(
          ok ? l10n.smartSkipSaved : (saveError ?? l10n.smartSkipSaveFailed),
          type: ok ? ToastType.success : ToastType.failed,
          category: 'smart-skip-config-save',
        );
    if (ok) {
      Navigator.of(context).pop();
    }
  }

  void _resetToDefaults() {
    _update(const SmartSkipConfig());
  }

  void _cancel() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final userGuid = ref.watch(currentUserGuidProvider);
    final state = ref.watch(smartSkipConfigControllerProvider);
    final config = state.config.valueOrNull ?? const SmartSkipConfig();
    final loggedIn = userGuid != null && userGuid.isNotEmpty;
    final editable = loggedIn && state.loadError == null;

    return AppDialog(
      title: l10n.smartSkipConfigTitle,
      constraints: const BoxConstraints(
        minWidth: 520,
        maxWidth: 560,
        maxHeight: 520,
      ),
      primaryButtonText: loggedIn ? l10n.commonConfirm : null,
      onPrimaryPressed: loggedIn ? _saveAndClose : null,
      secondaryButtonText: l10n.commonCancel,
      onSecondaryPressed: _cancel,
      tertiaryButtonText: loggedIn ? l10n.smartSkipRestoreDefaults : null,
      onTertiaryPressed: loggedIn ? _resetToDefaults : null,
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
                _toggleRow(
                  l10n.smartSkipDetectIntro,
                  checked: config.scanIntroduction,
                  editable: editable,
                  onChanged: (value) =>
                      _update(config.copyWith(scanIntroduction: value)),
                ),
                _toggleRow(
                  l10n.smartSkipDetectOutro,
                  checked: config.scanCredits,
                  editable: editable,
                  onChanged: (value) =>
                      _update(config.copyWith(scanCredits: value)),
                ),
                _toggleRow(
                  l10n.smartSkipDetectRecap,
                  checked: config.scanRecap,
                  editable: editable,
                  onChanged: (value) =>
                      _update(config.copyWith(scanRecap: value)),
                ),
                _toggleRow(
                  l10n.smartSkipDetectPreview,
                  checked: config.scanPreview,
                  editable: editable,
                  onChanged: (value) =>
                      _update(config.copyWith(scanPreview: value)),
                ),
                _toggleRow(
                  l10n.smartSkipDetectCommercial,
                  checked: config.scanCommercial,
                  editable: editable,
                  onChanged: (value) =>
                      _update(config.copyWith(scanCommercial: value)),
                ),
                const SizedBox(height: 4),
                const Divider(),
                const SizedBox(height: 8),
                _sectionLabel(l10n.smartSkipDurationLimit),
                _numberRow(
                  l10n.smartSkipIntroMinDuration,
                  config.minimumIntroDuration,
                  editable: editable,
                  onChanged: (value) =>
                      _update(config.copyWith(minimumIntroDuration: value)),
                ),
                _numberRow(
                  l10n.smartSkipIntroMaxDuration,
                  config.maximumIntroDuration,
                  editable: editable,
                  onChanged: (value) =>
                      _update(config.copyWith(maximumIntroDuration: value)),
                ),
                _numberRow(
                  l10n.smartSkipOutroMinDuration,
                  config.minimumCreditsDuration,
                  editable: editable,
                  onChanged: (value) =>
                      _update(config.copyWith(minimumCreditsDuration: value)),
                ),
                _numberRow(
                  l10n.smartSkipOutroMaxDuration,
                  config.maximumCreditsDuration,
                  editable: editable,
                  onChanged: (value) =>
                      _update(config.copyWith(maximumCreditsDuration: value)),
                ),
                const SizedBox(height: 4),
                const Divider(),
                const SizedBox(height: 8),
                _sectionLabel(l10n.smartSkipBoundaryOffset),
                _numberRow(
                  l10n.smartSkipIntroStartOffset,
                  config.introStartOffset,
                  editable: editable,
                  step: 1,
                  min: -60,
                  max: 60,
                  onChanged: (value) =>
                      _update(config.copyWith(introStartOffset: value)),
                ),
                _numberRow(
                  l10n.smartSkipIntroEndOffset,
                  config.introEndOffset,
                  editable: editable,
                  step: 1,
                  min: -60,
                  max: 60,
                  onChanged: (value) =>
                      _update(config.copyWith(introEndOffset: value)),
                ),
                _numberRow(
                  l10n.smartSkipOutroEndOffset,
                  config.creditsEndOffset,
                  editable: editable,
                  step: 1,
                  min: -60,
                  max: 60,
                  onChanged: (value) =>
                      _update(config.copyWith(creditsEndOffset: value)),
                ),
                const SizedBox(height: 4),
                const Divider(),
                const SizedBox(height: 8),
                _sectionLabel(l10n.smartSkipAdvanced),
                _toggleRow(
                  l10n.smartSkipPreferChromaprint,
                  tipText: l10n.smartSkipPreferChromaprintHelp,
                  checked: config.preferChromaprint,
                  editable: editable,
                  onChanged: (value) =>
                      _update(config.copyWith(preferChromaprint: value)),
                ),
                _toggleRow(
                  l10n.smartSkipAlternativeBlackFrame,
                  tipText: l10n.smartSkipAlternativeBlackFrameHelp,
                  checked: config.useAlternativeBlackFrameAnalyzer,
                  editable: editable,
                  onChanged: (value) => _update(
                    config.copyWith(useAlternativeBlackFrameAnalyzer: value),
                  ),
                ),
                _toggleRow(
                  l10n.smartSkipAnimeMode,
                  tipText: l10n.smartSkipAnimeModeHelp,
                  checked: config.animeDetection,
                  editable: editable,
                  onChanged: (value) =>
                      _update(config.copyWith(animeDetection: value)),
                ),
                const SizedBox(height: 8),
                const Divider(),
                const SizedBox(height: 8),
                _gpuAccelerationSection(
                  config: config,
                  editable: editable,
                  state: state,
                  l10n: l10n,
                ),
                if (state.saveError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      state.saveError!,
                      style: const TextStyle(
                        color: Color(0xFFE0484D),
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _gpuAccelerationSection({
    required SmartSkipConfig config,
    required bool editable,
    required SmartSkipConfigState state,
    required AppLocalizations l10n,
  }) {
    final theme = FluentTheme.of(context);
    final asyncInfo = state.hardwareAcceleration;
    final info = asyncInfo.valueOrNull;
    final devices = info?.devices ?? const <HardwareAccelerationDevice>[];
    final ids = devices.map((device) => device.id).toList();
    final preferred = ids.contains(config.hwAccel)
        ? config.hwAccel
        : (ids.contains(info?.resolvedGpu) ? info!.resolvedGpu : null);
    final selected = preferred ?? (ids.isEmpty ? '' : ids.first);
    final selectedDevice = _deviceById(info, selected);
    final secondary = theme.typography.caption?.copyWith(
      color: theme.resources.textFillColorSecondary,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(child: Text(l10n.smartSkipGpuAcceleration)),
              ToggleSwitch(
                checked: config.hwAccelEnabled,
                onChanged: editable
                    ? (value) => _update(config.copyWith(hwAccelEnabled: value))
                    : null,
              ),
            ],
          ),
        ),
        if (config.hwAccelEnabled && devices.isNotEmpty) ...[
          Container(
            margin: const EdgeInsets.only(top: 2, bottom: 6),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: theme.resources.cardBackgroundFillColorDefault,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: theme.resources.cardStrokeColorDefault),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.smartSkipPreferredGpu,
                    style: theme.typography.bodyStrong),
                const SizedBox(height: 6),
                IgnorePointer(
                  ignoring: !editable,
                  child: Opacity(
                    opacity: editable ? 1 : 0.6,
                    child: ComboBox<String>(
                      value: selected,
                      isExpanded: true,
                      items: [
                        for (final id in ids)
                          ComboBoxItem(
                            value: id,
                            child: Text(_gpuLabel(l10n, info, id)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          _update(config.copyWith(hwAccel: value));
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.smartSkipGpuCpuFallback,
                        style: theme.typography.body,
                      ),
                    ),
                    ToggleSwitch(
                      checked: config.hwAccelCpuFallback,
                      onChanged: editable
                          ? (value) => _update(
                              config.copyWith(hwAccelCpuFallback: value))
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(l10n.smartSkipGpuCpuFallbackHelp, style: secondary),
              ],
            ),
          ),
          if (asyncInfo.isLoading)
            Text(l10n.smartSkipHardwareDetecting, style: secondary)
          else if (asyncInfo.hasError || info == null)
            Text(l10n.smartSkipHardwareUnavailable, style: secondary)
          else if (devices.isEmpty)
            Text(l10n.smartSkipGpuNoneDetected, style: secondary)
          else if (selectedDevice != null && !selectedDevice.available) ...[
            Text(l10n.smartSkipGpuUnavailableSelected, style: secondary),
            if (selectedDevice.reason.isNotEmpty)
              Text(selectedDevice.reason, style: secondary),
          ] else if (devices.every((device) => !device.available))
            Text(l10n.smartSkipGpuNoneDetected, style: secondary),
        ],
      ],
    );
  }

  String _gpuLabel(
      AppLocalizations l10n, HardwareAccelerationInfo? info, String id) {
    final devices = info?.devices ?? const <HardwareAccelerationDevice>[];
    for (var index = 0; index < devices.length; index++) {
      final device = devices[index];
      if (device.id == id) {
        final suffix =
            device.available ? '' : l10n.smartSkipGpuUnavailableSuffix;
        return 'GPU${index + 1} ${device.name}$suffix';
      }
    }
    return id;
  }

  HardwareAccelerationDevice? _deviceById(
      HardwareAccelerationInfo? info, String id) {
    for (final device in info?.devices ?? const <HardwareAccelerationDevice>[]) {
      if (device.id == id) {
        return device;
      }
    }
    return null;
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
          ToggleSwitch(
            checked: checked,
            onChanged: editable ? onChanged : null,
          ),
        ],
      ),
    );
  }

  Widget _numberRow(
    String label,
    int value, {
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
            icon: FluentIcons.add,
            enabled: editable && value < max,
            onTap: () => onChanged((value + step).clamp(min, max)),
          ),
        ],
      ),
    );
  }

  Widget _stepButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final theme = FluentTheme.of(context);
    return MouseRegion(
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
