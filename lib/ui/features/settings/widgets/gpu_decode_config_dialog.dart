import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'card_expander_item.dart';

import '../../../../data/models/fly_narwhal/index.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/gpu_decode_config_controller.dart';
import '../../../../providers/providers.dart';
import '../../../shared/dialogs/app_dialog.dart';
import '../../../shared/hover_tip.dart';
import '../../../shared/overlay_glass.dart';
import '../../../shared/painting_glass.dart';
import '../../../shared/toast.dart';
import 'settings_glass_controls.dart';
import '../../../shared/g2_corner.dart';

const String _noneValue = 'none';

/// GPU ids offered in the picker: every detected device, plus the stored
/// `none` (CPU only) when that is what the server has.
List<String> _gpuOptionValues(HardwareAccelerationInfo? info, String stored) {
  final devices = info?.devices ?? const <HardwareAccelerationDevice>[];
  return [
    for (final device in devices) device.id,
    if (stored == _noneValue) _noneValue,
  ];
}

/// The stored selection when it is offered, else the server's default GPU,
/// else CPU-only, else the first detected device.
String _selectedGpuId(GpuDecodeConfig config, HardwareAccelerationInfo? info) {
  final values = _gpuOptionValues(info, config.hwAccel);
  if (values.contains(config.hwAccel)) return config.hwAccel;
  if (values.contains(config.resolvedGpu)) return config.resolvedGpu;
  if (values.contains(_noneValue)) return _noneValue;
  return values.isEmpty ? _noneValue : values.first;
}

HardwareAccelerationDevice? _deviceById(
  HardwareAccelerationInfo? info,
  String id,
) {
  for (final device in info?.devices ?? const <HardwareAccelerationDevice>[]) {
    if (device.id == id) return device;
  }
  return null;
}

/// Server-wide GPU hardware decode settings (server >= 2.1.0). One switch
/// governs every server ffmpeg use — smart skip analysis and thumbnail
/// generation — so it lives on the settings page, not in a per-user dialog.
class GpuDecodeConfigDialog extends ConsumerStatefulWidget {
  const GpuDecodeConfigDialog({super.key, this.inline = false});

  final bool inline;

  @override
  ConsumerState<GpuDecodeConfigDialog> createState() =>
      _GpuDecodeConfigDialogState();
}

class _GpuDecodeConfigDialogState extends ConsumerState<GpuDecodeConfigDialog> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controller.clearActionError();
      final state = ref.read(gpuDecodeConfigControllerProvider);
      if (!state.config.isLoading && !state.isSaving) _controller.load();
      ref
          .read(smartSkipConfigControllerProvider.notifier)
          .loadHardwareAcceleration();
    });
  }

  GpuDecodeConfigController get _controller =>
      ref.read(gpuDecodeConfigControllerProvider.notifier);

  Future<void> _pendingSave = Future<void>.value();

  void _update(GpuDecodeConfig Function(GpuDecodeConfig) change) {
    final l10n = AppLocalizations.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final controller = ref.read(gpuDecodeConfigControllerProvider.notifier);
    _pendingSave = _pendingSave.then((_) async {
      if (!identical(
        controller,
        container.read(gpuDecodeConfigControllerProvider.notifier),
      )) {
        return;
      }
      final current = container
          .read(gpuDecodeConfigControllerProvider)
          .config
          .valueOrNull;
      if (current == null) return;
      final ok = await controller.save(change(current));
      if (!mounted) return;
      final error = ref.read(gpuDecodeConfigControllerProvider).actionError;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            ok
                ? l10n.settingsGpuDecodeSaved
                : (error ?? l10n.settingsGpuDecodeSaveFailed),
            type: ok ? ToastType.success : ToastType.failed,
            category: 'gpu-decode-config-save',
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final state = ref.watch(gpuDecodeConfigControllerProvider);
    final config = state.config.valueOrNull ?? const GpuDecodeConfig();
    final asyncInfo = ref
        .watch(smartSkipConfigControllerProvider)
        .hardwareAcceleration;
    final info = asyncInfo.valueOrNull;
    final devices = info?.devices ?? const <HardwareAccelerationDevice>[];
    final editable =
        state.loadError == null &&
        state.config.hasValue &&
        !state.config.isLoading;
    final secondary = theme.typography.caption?.copyWith(
      color: theme.resources.textFillColorSecondary,
    );
    final selectedId = _selectedGpuId(config, info);
    final selectedDevice = _deviceById(info, selectedId);

    final selector = _GpuSelector(
      selectedId: selectedId,
      expanded: !widget.inline,
      labels: {
        for (final id in _gpuOptionValues(info, config.hwAccel))
          id: _gpuLabel(l10n, info, id),
      },
      onChanged: editable
          ? (id) => _update((current) => current.copyWith(hwAccel: id))
          : null,
    );

    if (widget.inline) {
      if (state.config.isLoading && !state.config.hasValue) {
        return const Center(child: ProgressRing());
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.loadError case final error?)
            InfoBar(title: Text(error), severity: InfoBarSeverity.error),
          GroupedSettingsRows(
            children: [
              CardExpanderItem(
                icon: const Icon(FluentIcons.video),
                heading: Text(l10n.settingsGpuDecodeEnable),
                caption: Text(l10n.settingsGpuDecodeHelp),
                trailing: SettingsGlassSwitch(
                  key: const ValueKey('settings-gpu-decode-enabled'),
                  semanticLabel: l10n.settingsGpuDecodeEnable,
                  value: config.hwAccelEnabled,
                  onChanged: editable
                      ? (value) => _update(
                          (current) => current.copyWith(hwAccelEnabled: value),
                        )
                      : null,
                ),
              ),
              if (config.hwAccelEnabled) ...[
                CardExpanderItem(
                  icon: const Icon(FluentIcons.devices3),
                  heading: Text(l10n.settingsGpuDecodePreferred),
                  trailing: selector,
                ),
                CardExpanderItem(
                  icon: const Icon(FluentIcons.switch_widget),
                  heading: Text(l10n.settingsGpuDecodeCpuFallback),
                  trailing: SettingsGlassSwitch(
                    key: const ValueKey('settings-gpu-decode-cpu-fallback'),
                    semanticLabel: l10n.settingsGpuDecodeCpuFallback,
                    value: config.hwAccelCpuFallback,
                    onChanged: editable
                        ? (value) => _update(
                            (current) =>
                                current.copyWith(hwAccelCpuFallback: value),
                          )
                        : null,
                  ),
                ),
              ],
            ],
          ),
        ],
      );
    }
    return AppDialog(
      title: l10n.settingsGpuDecodeTitle,
      constraints: const BoxConstraints(
        minWidth: 520,
        maxWidth: 560,
        maxHeight: 520,
      ),
      secondaryButtonText: l10n.updateActionClose,
      onSecondaryPressed: () => Navigator.of(context).pop(),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(child: Text(l10n.settingsGpuDecodeEnable)),
                      const SizedBox(width: 6),
                      HoverTip(tipText: l10n.settingsGpuDecodeHelp),
                    ],
                  ),
                ),
                SettingsGlassSwitch(
                  key: const ValueKey('settings-gpu-decode-enabled'),
                  semanticLabel: l10n.settingsGpuDecodeEnable,
                  value: config.hwAccelEnabled,
                  onChanged: editable
                      ? (value) => _update(
                          (current) => current.copyWith(hwAccelEnabled: value),
                        )
                      : null,
                ),
              ],
            ),
          ),
          if (config.hwAccelEnabled) ...[
            Container(
              margin: const EdgeInsets.only(top: 2, bottom: 6),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: g2Decoration(
                color: theme.resources.cardBackgroundFillColorDefault,
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                  color: theme.resources.cardStrokeColorDefault,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.settingsGpuDecodePreferred,
                    style: theme.typography.bodyStrong,
                  ),
                  const SizedBox(height: 6),
                  selector,
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.settingsGpuDecodeCpuFallback,
                          style: theme.typography.body,
                        ),
                      ),
                      SettingsGlassSwitch(
                        key: const ValueKey('settings-gpu-decode-cpu-fallback'),
                        semanticLabel: l10n.settingsGpuDecodeCpuFallback,
                        value: config.hwAccelCpuFallback,
                        onChanged: editable
                            ? (value) => _update(
                                (current) =>
                                    current.copyWith(hwAccelCpuFallback: value),
                              )
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(l10n.settingsGpuDecodeCpuFallbackHelp, style: secondary),
                ],
              ),
            ),
            if (asyncInfo.isLoading)
              Text(l10n.settingsGpuDecodeDetecting, style: secondary)
            else if (asyncInfo.hasError || info == null)
              Text(l10n.settingsGpuDecodeUnavailable, style: secondary)
            else if (devices.isEmpty)
              Text(l10n.settingsGpuDecodeNoneDetected, style: secondary)
            else if (selectedDevice != null && !selectedDevice.available) ...[
              Text(l10n.settingsGpuDecodeSelectedUnavailable, style: secondary),
              if (selectedDevice.reason.isNotEmpty)
                Text(selectedDevice.reason, style: secondary),
            ],
          ],
          if (state.loadError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(l10n.settingsGpuDecodeUnavailable, style: secondary),
            ),
          if (state.actionError != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                state.actionError!,
                style: const TextStyle(color: Color(0xFFE0484D), fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  String _gpuLabel(
    AppLocalizations l10n,
    HardwareAccelerationInfo? info,
    String id,
  ) {
    if (id == _noneValue) return l10n.settingsGpuDecodeNone;
    final device = _deviceById(info, id);
    if (device == null) return id;
    final kind = device.discrete
        ? l10n.settingsGpuDecodeDiscrete
        : l10n.settingsGpuDecodeIntegrated;
    final suffix = device.available
        ? ''
        : l10n.settingsGpuDecodeUnavailableSuffix;
    return '${device.name} · $kind$suffix';
  }
}

class _GpuSelector extends StatefulWidget {
  const _GpuSelector({
    required this.selectedId,
    required this.labels,
    required this.expanded,
    required this.onChanged,
  });

  final String selectedId;
  final Map<String, String> labels;
  final bool expanded;
  final ValueChanged<String>? onChanged;

  @override
  State<_GpuSelector> createState() => _GpuSelectorState();
}

class _GpuSelectorState extends State<_GpuSelector> {
  final _flyout = FlyoutController();

  @override
  void dispose() {
    _flyout.dispose();
    super.dispose();
  }

  void _open(PaintingGlass palette) {
    _flyout.showFlyout(
      placementMode: FlyoutPlacementMode.bottomRight,
      builder: (context) => PaintingCardGlass(
        palette: palette,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(4),
          child: IntrinsicWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry in widget.labels.entries)
                  Semantics(
                    selected: entry.key == widget.selectedId,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Button(
                        key: ValueKey(
                          'settings-gpu-decode-option-${entry.key}',
                        ),
                        style: _style,
                        onPressed: () {
                          Navigator.of(context).pop();
                          if (mounted &&
                              widget.labels.containsKey(entry.key) &&
                              entry.key != widget.selectedId) {
                            widget.onChanged?.call(entry.key);
                          }
                        },
                        child: Row(
                          children: [
                            Expanded(child: Text(entry.value)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static final _style = ButtonStyle(
    backgroundColor: WidgetStateProperty.resolveWith(
      (states) =>
          states.isHovered || states.isPressed ? null : Colors.transparent,
    ),
    shape: WidgetStatePropertyAll(
      RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(6)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    const key = ValueKey('settings-gpu-decode-selector');
    final palette = OverlayGlass.paletteOf(context);
    if (palette == null) {
      return ComboBox<String>(
        key: key,
        value: widget.selectedId,
        isExpanded: widget.expanded,
        items: [
          for (final entry in widget.labels.entries)
            ComboBoxItem(
              key: ValueKey('settings-gpu-decode-option-${entry.key}'),
              value: entry.key,
              child: Text(entry.value),
            ),
        ],
        onChanged: widget.onChanged == null
            ? null
            : (value) {
                if (value != null) widget.onChanged?.call(value);
              },
      );
    }
    final enabled = widget.onChanged != null && widget.labels.isNotEmpty;
    return FlyoutTarget(
      controller: _flyout,
      child: PaintingCardGlass(
        palette: palette,
        child: MouseRegion(
          cursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          child: Button(
            key: key,
            style: _style,
            onPressed: enabled ? () => _open(palette) : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    widget.labels[widget.selectedId] ?? '',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 12),
                const Icon(FluentIcons.chevron_down, size: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
