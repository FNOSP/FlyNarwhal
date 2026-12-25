import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart' as material;

import '../../../../domain/discovery/nas_discovery_result.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/lan_nas_discovery_controller.dart';
import '../../../shared/common/app_loading_progress_ring.dart';
import '../../../shared/g2_corner.dart';
import 'login_glass.dart';

const Color _titleColor = Color(0xFFE6E8EC);
const Color _hintColor = Color(0xFF9BA0A6);
const Color _primaryBlue = Color(0xFF3A7BFF);

/// Liquid-glass modal that continuously scans the LAN for fnOS NAS devices
/// over DNS-SD and lists them live. Selecting a device reports it through
/// [onSelect]; dismissing stops the scan.
class LanDeviceDiscoveryDialog extends ConsumerStatefulWidget {
  const LanDeviceDiscoveryDialog({
    super.key,
    required this.onSelect,
    required this.onDismiss,
  });

  final ValueChanged<NasDiscoveryResult> onSelect;
  final VoidCallback onDismiss;

  @override
  ConsumerState<LanDeviceDiscoveryDialog> createState() =>
      _LanDeviceDiscoveryDialogState();
}

class _LanDeviceDiscoveryDialogState
    extends ConsumerState<LanDeviceDiscoveryDialog> {
  @override
  void initState() {
    super.initState();
    // Start the continuous listening session once the dialog is mounted so
    // the progress ring is visible from the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(lanNasDiscoveryControllerProvider.notifier).start());
    });
  }

  void _close() {
    unawaited(ref.read(lanNasDiscoveryControllerProvider.notifier).stop());
    widget.onDismiss();
  }

  void _retry() {
    unawaited(ref.read(lanNasDiscoveryControllerProvider.notifier).start());
  }

  void _select(NasDiscoveryResult device) {
    unawaited(ref.read(lanNasDiscoveryControllerProvider.notifier).stop());
    widget.onSelect(device);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(lanNasDiscoveryControllerProvider);
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _close,
            child: const ColoredBox(color: Color(0x73000000)),
          ),
        ),
        Positioned.fill(
          child: Center(
            child: AdaptiveLiquidGlassLayer(
              settings: loginCardGlassSettings,
              quality: GlassQuality.premium,
              child: Stack(
                children: [
                  GlassContainer(
                    key: const ValueKey('lan-discovery-dialog'),
                    width: 460,
                    padding: EdgeInsets.zero,
                    shape: const LiquidRoundedSuperellipse(borderRadius: 20),
                    child: DecoratedBox(
                      decoration: g2Decoration(
                        radius: 20,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          stops: const [0, 0.42, 1],
                          colors: [
                            Colors.white.withValues(alpha: 0.1),
                            Colors.white.withValues(alpha: 0.012),
                            Colors.white.withValues(alpha: 0.05),
                          ],
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(26, 20, 26, 22),
                        child: material.Theme(
                          data: material.ThemeData(
                            useMaterial3: true,
                            brightness: material.Brightness.dark,
                            colorScheme: material.ColorScheme.fromSeed(
                              seedColor: _primaryBlue,
                              brightness: material.Brightness.dark,
                            ),
                          ),
                          child: material.Material(
                            type: material.MaterialType.transparency,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildHeader(l10n),
                                const SizedBox(height: 8),
                                _buildBody(l10n, state),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: LoginGlassRim.card(radius: 20),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(AppLocalizations l10n) {
    return Row(
      children: [
        const Icon(FluentIcons.wifi, size: 18, color: _primaryBlue),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            l10n.lanDiscoveryTitle,
            style: const TextStyle(
              color: _titleColor,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        _DialogIconButton(
          key: const ValueKey('lan-discovery-close'),
          icon: FluentIcons.chrome_close,
          onTap: _close,
        ),
      ],
    );
  }

  Widget _buildBody(AppLocalizations l10n, LanNasDiscoveryState state) {
    switch (state.status) {
      case LanNasDiscoveryStatus.idle:
      case LanNasDiscoveryStatus.scanning:
        return _buildListening(l10n, state.devices);
      case LanNasDiscoveryStatus.error:
        return _buildError(l10n);
    }
  }

  /// Continuous listening layout: optional device list on top, with the
  /// indeterminate ring pinned below it (centered) for the whole time the
  /// dialog is open.
  Widget _buildListening(
    AppLocalizations l10n,
    List<NasDiscoveryResult> devices,
  ) {
    return Column(
      key: const ValueKey('lan-discovery-listening'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (devices.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            l10n.lanDiscoverySelectHint,
            style: const TextStyle(color: _hintColor, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240),
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: devices.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final device = devices[index];
                return _DiscoveryDeviceTile(
                  key: ValueKey('lan-discovery-device-${device.id}'),
                  device: device,
                  onTap: () => _select(device),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
        ] else ...[
          const SizedBox(height: 18),
        ],
        Center(
          child: FluentTheme(
            data: FluentTheme.of(context).copyWith(brightness: Brightness.dark),
            child: const AppLoadingProgressRing(
              key: ValueKey('lan-discovery-progress'),
              size: 36,
              strokeWidth: 3,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          l10n.lanDiscoveryScanning,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _titleColor, fontSize: 14),
        ),
        if (devices.isEmpty) ...[
          const SizedBox(height: 6),
          Text(
            l10n.lanDiscoveryScanningHint,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _hintColor, fontSize: 12.5),
          ),
        ],
        const SizedBox(height: 16),
        _buildActions(
          l10n,
          primaryLabel: l10n.lanDiscoveryClose,
          onPrimary: _close,
          secondaryLabel: l10n.lanDiscoveryRetry,
          onSecondary: _retry,
          secondaryKey: const ValueKey('lan-discovery-retry'),
        ),
      ],
    );
  }

  Widget _buildError(AppLocalizations l10n) {
    return Column(
      key: const ValueKey('lan-discovery-error'),
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 18),
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.07),
          ),
          child: const Icon(
            FluentIcons.error_badge,
            size: 28,
            color: _hintColor,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          l10n.lanDiscoveryErrorTitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _titleColor, fontSize: 15),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.lanDiscoveryErrorHint,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _hintColor, fontSize: 12.5),
        ),
        const SizedBox(height: 20),
        _buildActions(
          l10n,
          primaryLabel: l10n.lanDiscoveryRetry,
          onPrimary: _retry,
          secondaryLabel: l10n.lanDiscoveryClose,
          onSecondary: _close,
          primaryKey: const ValueKey('lan-discovery-retry'),
        ),
      ],
    );
  }

  Widget _buildActions(
    AppLocalizations l10n, {
    required String primaryLabel,
    required VoidCallback onPrimary,
    required String secondaryLabel,
    required VoidCallback onSecondary,
    Key? primaryKey,
    Key? secondaryKey,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        _GlassDialogButton(
          key: secondaryKey,
          label: secondaryLabel,
          onTap: onSecondary,
          primary: false,
        ),
        const SizedBox(width: 10),
        _GlassDialogButton(
          key: primaryKey,
          label: primaryLabel,
          onTap: onPrimary,
          primary: true,
        ),
      ],
    );
  }
}

class _GlassDialogButton extends StatelessWidget {
  const _GlassDialogButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.primary,
  });

  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GlassButton.custom(
        onTap: onTap,
        height: 38,
        width: 104,
        shape: const LiquidRoundedSuperellipse(borderRadius: 12),
        useOwnLayer: true,
        quality: GlassQuality.premium,
        settings:
            primary ? loginButtonGlassSettings : loginSidebarGlassSettings,
        child: Text(
          label,
          style: const TextStyle(color: _titleColor, fontSize: 13.5),
        ),
      ),
    );
  }
}

class _DialogIconButton extends StatefulWidget {
  const _DialogIconButton({super.key, required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  State<_DialogIconButton> createState() => _DialogIconButtonState();
}

class _DialogIconButtonState extends State<_DialogIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: _hovered ? 0.16 : 0.08),
          ),
          child: Icon(widget.icon, size: 13, color: _titleColor),
        ),
      ),
    );
  }
}

class _DiscoveryDeviceTile extends StatefulWidget {
  const _DiscoveryDeviceTile({
    super.key,
    required this.device,
    required this.onTap,
  });

  final NasDiscoveryResult device;
  final VoidCallback onTap;

  @override
  State<_DiscoveryDeviceTile> createState() => _DiscoveryDeviceTileState();
}

class _DiscoveryDeviceTileState extends State<_DiscoveryDeviceTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final device = widget.device;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: Colors.white.withValues(alpha: _hovered ? 0.14 : 0.07),
            border: Border.all(
              color: Colors.white.withValues(
                alpha: _hovered ? 0.28 : 0.14,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  color: _primaryBlue.withValues(alpha: 0.22),
                ),
                child: const Icon(
                  FluentIcons.wifi,
                  size: 18,
                  color: _primaryBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      device.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _titleColor,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      device.endpointLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _hintColor,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                FluentIcons.chevron_right,
                size: 14,
                color: _hintColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
