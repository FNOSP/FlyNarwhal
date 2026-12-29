import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/scheduler.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/danmaku_controller.dart';
import 'player_action_button.dart';
import 'player_settings_components.dart';
import '../../../shared/g2_corner.dart';

enum DanmakuSettingsPage { main, advanced }

const Color _flyoutBackgroundColor = Color(0xCC000000);
const Color _flyoutBorderColor = Color(0x33FFFFFF);
const int _hideDelayMs = 200;
const int _animationDurationMs = 200;
const double _flyoutWidth = 340;
const double _flyoutHeight = 350;
const double _flyoutBridgeOffset = 40;
const double _flyoutMinBridgeWidth = 48;
const double _flyoutBridgeHorizontalPadding = 12;

class DanmakuSettingsFlyout extends StatefulWidget {
  final DanmakuSettings settings;
  final DanmakuLoadStatus loadStatus;
  final bool isVisible;
  final double popupBottomOffset;
  final bool isActiveControl;
  final ValueChanged<double> onAreaChanged;
  final ValueChanged<double> onOpacityChanged;
  final ValueChanged<double> onFontSizeScaleChanged;
  final ValueChanged<double> onSpeedChanged;
  final ValueChanged<bool> onSyncPlaybackSpeedChanged;
  final ValueChanged<bool> onDebugEnabledChanged;
  final ValueChanged<bool>? onHoverStateChanged;

  const DanmakuSettingsFlyout({
    super.key,
    required this.settings,
    required this.loadStatus,
    this.isVisible = true,
    required this.popupBottomOffset,
    this.isActiveControl = false,
    required this.onAreaChanged,
    required this.onOpacityChanged,
    required this.onFontSizeScaleChanged,
    required this.onSpeedChanged,
    required this.onSyncPlaybackSpeedChanged,
    required this.onDebugEnabledChanged,
    this.onHoverStateChanged,
  });

  @override
  State<DanmakuSettingsFlyout> createState() => _DanmakuSettingsFlyoutState();
}

class _DanmakuSettingsFlyoutState extends State<DanmakuSettingsFlyout>
    with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  bool _isButtonHovered = false;
  bool _popupHovered = false;
  final GlobalKey _buttonKey = GlobalKey();
  final GlobalKey _flyoutKey = GlobalKey();
  bool _overlayRebuildScheduled = false;
  OverlayEntry? _overlayEntry;
  Size? _flyoutSize;
  Timer? _hideTimer;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: _animationDurationMs),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );
    _scaleAnimation = Tween<double>(begin: 0.4, end: 1).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );
  }

  @override
  void didUpdateWidget(DanmakuSettingsFlyout oldWidget) {
    super.didUpdateWidget(oldWidget);
    final settingsChanged = oldWidget.settings != widget.settings;
    if (settingsChanged && _overlayEntry != null) {
      // Keep overlay controls synchronized with the latest provider state.
      _requestOverlayRebuild();
    }
    if (oldWidget.isActiveControl && !widget.isActiveControl) {
      _forceCloseFlyout();
    }
    if (!widget.isVisible && _isExpanded) {
      _forceCloseFlyout();
    }
    if (widget.loadStatus == DanmakuLoadStatus.empty && _isExpanded) {
      _forceCloseFlyout();
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _hideOverlay();
    _animationController.dispose();
    super.dispose();
  }

  void _requestOverlayRebuild() {
    if (_overlayRebuildScheduled || _overlayEntry == null) return;
    _overlayRebuildScheduled = true;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _overlayRebuildScheduled = false;
      if (!mounted) return;
      final overlayEntry = _overlayEntry;
      final buttonRenderObject = _buttonKey.currentContext?.findRenderObject();
      final canRebuild =
          overlayEntry != null &&
          buttonRenderObject is RenderBox &&
          buttonRenderObject.attached &&
          buttonRenderObject.hasSize;
      if (canRebuild) {
        overlayEntry.markNeedsBuild();
      }
    });
  }

  void _setPopupHovered(bool value) {
    if (_popupHovered == value || !mounted) return;
    setState(() => _popupHovered = value);
  }

  void _updateFlyoutSizeAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final flyoutContext = _flyoutKey.currentContext;
      if (flyoutContext == null) return;
      final renderObject = flyoutContext.findRenderObject();
      if (renderObject is! RenderBox ||
          !renderObject.attached ||
          !renderObject.hasSize) {
        return;
      }
      final nextSize = renderObject.size;
      if (nextSize == _flyoutSize) return;
      _flyoutSize = nextSize;
      _requestOverlayRebuild();
    });
  }

  double _calculateBridgeWidth(Size buttonSize) {
    final preferredWidth =
        buttonSize.width + (_flyoutBridgeHorizontalPadding * 2);
    return preferredWidth.clamp(_flyoutMinBridgeWidth, _flyoutWidth);
  }

  OverlayEntry _buildOverlayEntry() {
    return OverlayEntry(
      builder: (overlayContext) {
        final buttonContext = _buttonKey.currentContext;
        if (buttonContext == null) {
          return const SizedBox.shrink();
        }

        final renderObject = buttonContext.findRenderObject();
        final anchorAttached =
            renderObject is RenderBox && renderObject.attached;
        if (!anchorAttached || !renderObject.hasSize) {
          return const SizedBox.shrink();
        }

        final overlaySize = MediaQuery.of(overlayContext).size;
        final buttonOffset = renderObject.localToGlobal(Offset.zero);
        final buttonSize = renderObject.size;
        final flyoutHeight = _flyoutSize?.height ?? _flyoutHeight;
        final bridgeHeight = widget.popupBottomOffset + _flyoutBridgeOffset;
        final top =
            (buttonOffset.dy + buttonSize.height - bridgeHeight - flyoutHeight)
                .clamp(8.0, overlaySize.height - flyoutHeight - bridgeHeight);
        final left = (buttonOffset.dx + (buttonSize.width - _flyoutWidth) / 2)
            .clamp(8.0, overlaySize.width - _flyoutWidth - 8.0);
        final bridgeWidth = _calculateBridgeWidth(buttonSize);
        final buttonCenterX = buttonOffset.dx + (buttonSize.width / 2) - left;
        final bridgeLeft = (buttonCenterX - bridgeWidth / 2).clamp(
          0.0,
          _flyoutWidth - bridgeWidth,
        );

        _updateFlyoutSizeAfterFrame();

        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                child: SizedBox(
                  width: _flyoutWidth,
                  height: flyoutHeight + bridgeHeight,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        top: 0,
                        child: MouseRegion(
                          opaque: false,
                          cursor: SystemMouseCursors.click,
                          onEnter: (_) {
                            _setPopupHovered(true);
                            _hideTimer?.cancel();
                          },
                          onHover: (_) {
                            if (!_popupHovered) {
                              _setPopupHovered(true);
                            }
                          },
                          onExit: (_) {
                            _setPopupHovered(false);
                            _hideFlyoutWithDelay();
                          },
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: KeyedSubtree(
                              key: _flyoutKey,
                              child: _buildAnimatedFlyout(),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: bridgeLeft,
                        top: flyoutHeight,
                        child: MouseRegion(
                          opaque: false,
                          cursor: SystemMouseCursors.click,
                          onEnter: (_) {
                            _setPopupHovered(true);
                            _hideTimer?.cancel();
                          },
                          onExit: (_) {
                            _setPopupHovered(false);
                            _hideFlyoutWithDelay();
                          },
                          child: SizedBox(
                            width: bridgeWidth,
                            height: bridgeHeight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showOverlay() {
    if (_overlayEntry != null) {
      _requestOverlayRebuild();
      return;
    }
    _overlayEntry = _buildOverlayEntry();
    Overlay.of(context, rootOverlay: true).insert(_overlayEntry!);
  }

  void _hideOverlay() {
    _overlayRebuildScheduled = false;
    _overlayEntry?.remove();
    _overlayEntry = null;
    _flyoutSize = null;
  }

  void _showFlyout() {
    _hideTimer?.cancel();
    if (_isExpanded) {
      if (_animationController.status == AnimationStatus.reverse) {
        _animationController.forward();
      }
      _requestOverlayRebuild();
      return;
    }

    setState(() => _isExpanded = true);
    _showOverlay();
    _animationController.forward(from: 0);
    widget.onHoverStateChanged?.call(true);
  }

  void _hideFlyoutWithDelay() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: _hideDelayMs), () {
      if (!_isButtonHovered && !_popupHovered && mounted) {
        _closeFlyout();
      }
    });
  }

  Future<void> _closeFlyout() async {
    _hideTimer?.cancel();
    if (!_isExpanded) return;

    if (_animationController.status != AnimationStatus.dismissed) {
      await _animationController.reverse();
    }

    if (!mounted) return;
    if (_isButtonHovered || _popupHovered) {
      _animationController.forward();
      return;
    }

    _hideOverlay();
    setState(() => _isExpanded = false);
    widget.onHoverStateChanged?.call(false);
  }

  void _forceCloseFlyout() {
    _hideTimer?.cancel();
    if (!_isExpanded) return;

    _isButtonHovered = false;
    _popupHovered = false;

    // Runs from didUpdateWidget, i.e. during the build phase: only stop the
    // ticker without notifying listeners. Resetting the controller value here
    // would setState the flyout's AnimatedBuilder (mounted in the root
    // overlay, outside the current build scope) and throw mid-build. The
    // value is reset by forward(from: 0) the next time the flyout opens.
    _animationController.stop();
    _hideOverlay();
    setState(() => _isExpanded = false);
    _notifyHoveredAfterFrame(false);
  }

  /// Delivers a hover-state change after the current frame, so consumers can
  /// safely modify providers (force-close runs during the build phase).
  void _notifyHoveredAfterFrame(bool hovered) {
    final callback = widget.onHoverStateChanged;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isExpanded) return;
      callback(hovered);
    });
  }

  bool get _isDanmakuSettingsDisabled {
    return !widget.isVisible || widget.loadStatus == DanmakuLoadStatus.empty;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MouseRegion(
      cursor: _isDanmakuSettingsDisabled
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      opaque: true,
      hitTestBehavior: HitTestBehavior.opaque,
      onEnter: (_) {
        if (_isDanmakuSettingsDisabled) return;
        setState(() => _isButtonHovered = true);
        _showFlyout();
      },
      onExit: (_) {
        if (_isDanmakuSettingsDisabled) return;
        setState(() => _isButtonHovered = false);
        _hideFlyoutWithDelay();
      },
      child: KeyedSubtree(
        key: _buttonKey,
        child: MouseRegion(
          cursor: _isDanmakuSettingsDisabled
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          opaque: true,
          child: PlayerActionButton.svg(
            key: const ValueKey('player-danmaku-settings'),
            svgAssetPath: 'assets/images/danmu_setting.svg',
            onPressed: _isDanmakuSettingsDisabled ? null : _toggleFlyout,
            tooltip: l10n.playerDanmakuSettingsTooltip,
            size: 34,
            iconSize: 24,
            color: _isDanmakuSettingsDisabled
                ? const Color(0x66FFFFFF)
                : Colors.white,
          ),
        ),
      ),
    );
  }

  void _toggleFlyout() {
    if (_isExpanded) {
      _closeFlyout();
      return;
    }
    _showFlyout();
  }

  Widget _buildAnimatedFlyout() {
    return AnimatedBuilder(
      animation: _animationController,
      builder: (context, child) {
        return FadeTransition(
          opacity: _fadeAnimation,
          child: Transform.scale(
            scale: _scaleAnimation.value,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        );
      },
      child: _DanmakuSettingsFlyoutContent(
        settings: widget.settings,
        loadStatus: widget.loadStatus,
        onPageChanged: (_) => _requestOverlayRebuild(),
        onAreaChanged: widget.onAreaChanged,
        onOpacityChanged: widget.onOpacityChanged,
        onFontSizeScaleChanged: widget.onFontSizeScaleChanged,
        onSpeedChanged: widget.onSpeedChanged,
        onSyncPlaybackSpeedChanged: widget.onSyncPlaybackSpeedChanged,
        onDebugEnabledChanged: widget.onDebugEnabledChanged,
      ),
    );
  }
}

class _DanmakuSettingsFlyoutContent extends StatefulWidget {
  final DanmakuSettings settings;
  final DanmakuLoadStatus loadStatus;
  final ValueChanged<DanmakuSettingsPage> onPageChanged;
  final ValueChanged<double> onAreaChanged;
  final ValueChanged<double> onOpacityChanged;
  final ValueChanged<double> onFontSizeScaleChanged;
  final ValueChanged<double> onSpeedChanged;
  final ValueChanged<bool> onSyncPlaybackSpeedChanged;
  final ValueChanged<bool> onDebugEnabledChanged;

  const _DanmakuSettingsFlyoutContent({
    required this.settings,
    required this.loadStatus,
    required this.onPageChanged,
    required this.onAreaChanged,
    required this.onOpacityChanged,
    required this.onFontSizeScaleChanged,
    required this.onSpeedChanged,
    required this.onSyncPlaybackSpeedChanged,
    required this.onDebugEnabledChanged,
  });

  @override
  State<_DanmakuSettingsFlyoutContent> createState() =>
      _DanmakuSettingsFlyoutContentState();
}

class _DanmakuSettingsFlyoutContentState
    extends State<_DanmakuSettingsFlyoutContent> {
  static const List<double> _areaSteps = [0.1, 0.25, 0.5, 0.75, 1.0];
  static const List<double> _speedSteps = [0.5, 0.75, 1.0, 1.5, 2.0];

  DanmakuSettingsPage _page = DanmakuSettingsPage.main;
  late double _area;
  late double _opacity;
  late double _fontSizeScale;
  late double _speed;
  late bool _syncPlaybackSpeed;
  late bool _debugEnabled;

  @override
  void initState() {
    super.initState();
    _synchronizeLocalSettings();
  }

  void _synchronizeLocalSettings() {
    _area = widget.settings.area;
    _opacity = widget.settings.opacity;
    _fontSizeScale = widget.settings.fontSizeScale;
    _speed = widget.settings.speed;
    _syncPlaybackSpeed = widget.settings.syncPlaybackSpeed;
    _debugEnabled = widget.settings.debugEnabled;
  }

  @override
  void didUpdateWidget(_DanmakuSettingsFlyoutContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    final settingsChanged = oldWidget.settings != widget.settings;
    if (settingsChanged) {
      _synchronizeLocalSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      key: const ValueKey('player-danmaku-settings-flyout'),
      width: _flyoutWidth,
      height: _flyoutHeight,
      padding: const EdgeInsets.only(top: 10, bottom: 18),
      decoration: g2Decoration(
        color: _flyoutBackgroundColor,
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: _flyoutBorderColor),
      ),
      child: _page == DanmakuSettingsPage.main
          ? _buildMainPage(l10n)
          : _buildAdvancedPage(l10n),
    );
  }

  Widget _buildMainPage(AppLocalizations l10n) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PlayerSettingsHeader(
          title: l10n.playerDanmakuSettingsTitle,
          actionLabel: l10n.playerDanmakuAdvancedSettings,
          onAction: () {
            setState(() => _page = DanmakuSettingsPage.advanced);
            widget.onPageChanged(DanmakuSettingsPage.advanced);
          },
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSlider(
                key: const ValueKey('player-danmaku-area-control'),
                label: l10n.playerDanmakuDisplayArea(
                  '${(_area * 100).round()}',
                ),
                value: _area,
                minimum: DanmakuSettings.minimumArea,
                maximum: DanmakuSettings.maximumArea,
                divisions: _areaSteps.length - 1,
                onChanged: (value) {
                  final nearestArea = _areaSteps.reduce((current, candidate) {
                    return (candidate - value).abs() < (current - value).abs()
                        ? candidate
                        : current;
                  });
                  setState(() => _area = nearestArea);
                  widget.onAreaChanged(nearestArea);
                },
              ),
              _buildSlider(
                key: const ValueKey('player-danmaku-opacity-slider'),
                label: l10n.playerDanmakuOpacity('${(_opacity * 100).round()}'),
                value: _opacity,
                minimum: 0,
                maximum: 1,
                onChanged: (value) {
                  setState(() => _opacity = value);
                  widget.onOpacityChanged(value);
                },
              ),
              _buildSlider(
                key: const ValueKey('player-danmaku-font-size-slider'),
                label: l10n.playerDanmakuFontSize(
                  '${(_fontSizeScale * 100).round()}',
                ),
                value: _fontSizeScale,
                minimum: 0.5,
                maximum: 1.7,
                onChanged: (value) {
                  setState(() => _fontSizeScale = value);
                  widget.onFontSizeScaleChanged(value);
                },
              ),
              _buildSlider(
                key: const ValueKey('player-danmaku-speed-slider'),
                label: l10n.playerDanmakuSpeed(_speedLabel(l10n, _speed)),
                value: _nearestSpeedIndex(_speed).toDouble(),
                minimum: 0,
                maximum: (_speedSteps.length - 1).toDouble(),
                divisions: _speedSteps.length - 1,
                onChanged: (value) {
                  final speedIndex = value.round().clamp(
                    0,
                    _speedSteps.length - 1,
                  );
                  final selectedSpeed = _speedSteps[speedIndex];
                  setState(() => _speed = selectedSpeed);
                  widget.onSpeedChanged(selectedSpeed);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _buildAdvancedPage(AppLocalizations l10n) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PlayerSettingsHeader(
          title: l10n.playerDanmakuAdvancedSettings,
          onBack: () {
            setState(() => _page = DanmakuSettingsPage.main);
            widget.onPageChanged(DanmakuSettingsPage.main);
          },
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PlayerSettingsToggleRow(
                key: const ValueKey('player-danmaku-sync-speed-switch'),
                checked: _syncPlaybackSpeed,
                onChanged: (value) {
                  setState(() => _syncPlaybackSpeed = value);
                  widget.onSyncPlaybackSpeedChanged(value);
                },
                title: l10n.playerDanmakuSyncPlaybackSpeed,
                padding: EdgeInsets.zero,
              ),
              const SizedBox(height: 8),
              PlayerSettingsToggleRow(
                key: const ValueKey('player-danmaku-debug-switch'),
                checked: _debugEnabled,
                onChanged: (value) {
                  setState(() => _debugEnabled = value);
                  widget.onDebugEnabledChanged(value);
                },
                title: l10n.playerDanmakuShowDebugInfo,
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSlider({
    required Key key,
    required String label,
    required double value,
    required double minimum,
    required double maximum,
    int? divisions,
    required ValueChanged<double> onChanged,
  }) {
    return PlayerSettingsSlider(
      key: key,
      label: label,
      value: value,
      minimum: minimum,
      maximum: maximum,
      divisions: divisions,
      onChanged: onChanged,
    );
  }

  int _nearestSpeedIndex(double speed) {
    var nearestIndex = 0;
    for (var speedIndex = 1; speedIndex < _speedSteps.length; speedIndex++) {
      final candidateDistance = (_speedSteps[speedIndex] - speed).abs();
      final nearestDistance = (_speedSteps[nearestIndex] - speed).abs();
      if (candidateDistance < nearestDistance) {
        nearestIndex = speedIndex;
      }
    }
    return nearestIndex;
  }

  String _speedLabel(AppLocalizations l10n, double speed) {
    switch (_nearestSpeedIndex(speed)) {
      case 0:
        return l10n.playerDanmakuSpeedVerySlow;
      case 1:
        return l10n.playerDanmakuSpeedSlow;
      case 2:
        return l10n.playerDanmakuSpeedNormal;
      case 3:
        return l10n.playerDanmakuSpeedFast;
      default:
        return l10n.playerDanmakuSpeedVeryFast;
    }
  }
}
