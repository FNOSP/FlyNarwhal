import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../providers/providers.dart';

enum PlayerFlyoutType {
  nextEpisode,
  speed,
  episode,
  quality,
  subtitle,
  danmaku,
  settingsMenu,
  liveChannel,
  cloudPlayMode,
  strmDirectPlay,
}

enum PlayerHoverZone {
  progressBar,
  bottomControls,
  speedControl,
  volumeControl,
  qualityControl,
  settingsMenu,
  subtitleControl,
  episodeControl,
  nextEpisode,
  danmakuControl,
  danmakuSettings,
  pipControl,
  playbackDetails,
  liveChannelControl,
  cloudPlayModeControl,
  strmDirectPlayControl,
}

class PlayerOverlayState {
  final bool isUiVisible;
  final Set<PlayerHoverZone> hoveredZones;
  final PlayerFlyoutType? activeFlyout;
  final bool isAutoPlayEnabled;

  const PlayerOverlayState({
    this.isUiVisible = true,
    this.hoveredZones = const <PlayerHoverZone>{},
    this.activeFlyout,
    this.isAutoPlayEnabled = true,
  });

  PlayerOverlayState copyWith({
    bool? isUiVisible,
    Set<PlayerHoverZone>? hoveredZones,
    Object? activeFlyout = _unset,
    bool? isAutoPlayEnabled,
  }) {
    return PlayerOverlayState(
      isUiVisible: isUiVisible ?? this.isUiVisible,
      hoveredZones: hoveredZones ?? this.hoveredZones,
      activeFlyout: identical(activeFlyout, _unset)
          ? this.activeFlyout
          : activeFlyout as PlayerFlyoutType?,
      isAutoPlayEnabled: isAutoPlayEnabled ?? this.isAutoPlayEnabled,
    );
  }

  static const Object _unset = Object();
}

class PlayerOverlayController extends StateNotifier<PlayerOverlayState> {
  PlayerOverlayController({
    this._autoHideDuration = const Duration(seconds: 3),
    bool initialAutoPlayEnabled = true,
  })  : super(PlayerOverlayState(isAutoPlayEnabled: initialAutoPlayEnabled));

  final Duration _autoHideDuration;
  Timer? _hideUiTimer;
  final _idle = Stopwatch();

  void showUi({required bool isPlaying}) {
    if (!state.isUiVisible) {
      state = state.copyWith(isUiVisible: true);
    }
    if (!isPlaying) {
      _cancelHide();
      return;
    }
    _idle
      ..reset()
      ..start();
    _hideUiTimer ??= Timer(_autoHideDuration, _checkIdle);
  }

  void _checkIdle() {
    final remaining = _autoHideDuration - _idle.elapsed;
    if (remaining > Duration.zero) {
      _hideUiTimer = Timer(remaining, _checkIdle);
      return;
    }
    _hideUiTimer = null;
    _idle.stop();
    if (!_shouldKeepUiVisible(isPlaying: true)) {
      state = state.copyWith(isUiVisible: false);
    }
  }

  void _cancelHide() {
    _hideUiTimer?.cancel();
    _hideUiTimer = null;
    _idle.stop();
  }

  void setHovered(PlayerHoverZone zone, bool hovered) {
    final alreadyHovered = state.hoveredZones.contains(zone);
    if (alreadyHovered == hovered) return;
    final nextHoveredZones = {...state.hoveredZones};
    if (hovered) {
      nextHoveredZones.add(zone);
    } else {
      nextHoveredZones.remove(zone);
    }
    state = state.copyWith(hoveredZones: nextHoveredZones);
  }

  void setFlyoutHovered(PlayerFlyoutType type, bool hovered) {
    final zone = _hoverZoneForFlyout(type);
    final alreadyHovered = state.hoveredZones.contains(zone);
    final nextActiveFlyout = hovered
        ? type
        : (state.activeFlyout == type ? null : state.activeFlyout);
    final nextHoveredZones = <PlayerHoverZone>{...state.hoveredZones};
    if (hovered) {
      nextHoveredZones.add(zone);
    } else {
      nextHoveredZones.remove(zone);
    }
    final flyoutChanged = state.activeFlyout != nextActiveFlyout;
    if (!flyoutChanged && alreadyHovered == hovered) return;
    // Publish the zone and flyout transition atomically so listeners rebuild
    // at most once per hover change.
    state = state.copyWith(
      hoveredZones: nextHoveredZones,
      activeFlyout: nextActiveFlyout,
    );
  }

  void setAutoPlayEnabled(bool value) {
    if (state.isAutoPlayEnabled == value) return;
    state = state.copyWith(isAutoPlayEnabled: value);
  }

  void dismissTransientUi() {
    _cancelHide();
    if (state.hoveredZones.isEmpty && state.activeFlyout == null) return;
    state = state.copyWith(
      hoveredZones: const <PlayerHoverZone>{},
      activeFlyout: null,
    );
  }

  bool shouldKeepUiVisible({required bool isPlaying}) {
    return _shouldKeepUiVisible(isPlaying: isPlaying);
  }

  PlayerHoverZone _hoverZoneForFlyout(PlayerFlyoutType type) {
    switch (type) {
      case PlayerFlyoutType.nextEpisode:
        return PlayerHoverZone.nextEpisode;
      case PlayerFlyoutType.speed:
        return PlayerHoverZone.speedControl;
      case PlayerFlyoutType.episode:
        return PlayerHoverZone.episodeControl;
      case PlayerFlyoutType.quality:
        return PlayerHoverZone.qualityControl;
      case PlayerFlyoutType.subtitle:
        return PlayerHoverZone.subtitleControl;
      case PlayerFlyoutType.danmaku:
        return PlayerHoverZone.danmakuSettings;
      case PlayerFlyoutType.settingsMenu:
        return PlayerHoverZone.settingsMenu;
      case PlayerFlyoutType.liveChannel:
        return PlayerHoverZone.liveChannelControl;
      case PlayerFlyoutType.cloudPlayMode:
        return PlayerHoverZone.cloudPlayModeControl;
      case PlayerFlyoutType.strmDirectPlay:
        return PlayerHoverZone.strmDirectPlayControl;
    }
  }

  bool _shouldKeepUiVisible({required bool isPlaying}) {
    return !isPlaying || state.hoveredZones.isNotEmpty;
  }

  @override
  void dispose() {
    _cancelHide();
    super.dispose();
  }
}

final playerOverlayControllerProvider = StateNotifierProvider.autoDispose<
    PlayerOverlayController, PlayerOverlayState>((ref) {
  final settingsManager = ref.watch(playerSettingsManagerProvider);
  final initialAutoPlayEnabled = settingsManager.getAutoPlay();
  return PlayerOverlayController(
    initialAutoPlayEnabled: initialAutoPlayEnabled,
  );
});
