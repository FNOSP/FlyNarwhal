import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/window_manager.dart' hide DragToMoveArea;

import '../../../core/window/player_shutdown.dart';
import '../../../core/utils/log/app_talker.dart';
import '../../../core/window/desktop_display_service.dart';
import '../../../core/window/main_window_persistence_guard.dart';
import '../../../core/window/window_geometry.dart';
import '../../../core/network/ssl/player_ssl_trust.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../data/models/media_request_models.dart';
import '../../../data/models/movie_detail_models.dart';
import '../../../providers/providers.dart';
import '../../../services/watch_time_tracker.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../shared/toast.dart';
import '../../shared/window_caption.dart';
import 'controllers/desktop_pseudo_fullscreen_controller.dart';
import 'controllers/live_playback_error_policy.dart';
import 'controllers/pip_window_mode_controller.dart';
import 'controllers/player_overlay_controller.dart';
import 'controllers/player_session_coordinator.dart';
import 'controllers/player_window_aspect_ratio_controller.dart';
import 'controllers/strm_playback.dart';
import 'services/player_instance_context_service.dart';
import 'services/player_service.dart';
import 'utils/player_volume_helper.dart';
import 'widgets/channel_select_flyout.dart';
import 'widgets/fullscreen_control.dart';
import 'widgets/playback_debug_overlay.dart';
import 'widgets/player_action_button.dart';
import 'widgets/volume_control.dart';
import 'package:fly_narwhal/ui/shared/app_button.dart';
import '../../shared/g2_corner.dart';

/// IPTV live-channel player, mirroring the web live player: top bar with
/// back button, title and a "直播中" badge; bottom bar with play/pause on the
/// left and channel-line selection, volume, PiP and fullscreen on the right.
/// No progress bar / seek controls — live streams are not seekable.
class LivePlayerScreen extends ConsumerStatefulWidget {
  final String guid;
  final Player? Function()? playerFactory;
  final Widget Function(VideoController? controller, BoxFit fit)?
      videoViewBuilder;

  const LivePlayerScreen({
    super.key,
    required this.guid,
    @visibleForTesting this.playerFactory,
    @visibleForTesting this.videoViewBuilder,
  });

  @override
  ConsumerState<LivePlayerScreen> createState() => _LivePlayerScreenState();
}

class _LivePlayerScreenState extends ConsumerState<LivePlayerScreen>
    with WindowListener {
  AppLocalizations get _l10n => AppLocalizations.of(context);

  static const Duration _sessionRequestTimeout = Duration(seconds: 15);
  static const Duration _nonFatalErrorGraceTimeout = Duration(seconds: 5);
  static const double _trailingControlSpacing = 12;
  static const Duration _pipIdleHideDuration = Duration(seconds: 3);

  final FocusNode _playerFocusNode = FocusNode(debugLabel: 'live-player');
  Player? _player;
  VideoController? _videoController;

  bool _isLoading = true;
  bool _isInitialized = false;
  bool _isPlaying = false;
  bool _hasVideoOutput = false;
  // Cached at init so dispose() can flush the watch session without touching
  // `ref` — Riverpod forbids ref access once unmount has started.
  late final WatchTimeTracker _watchTimeTracker;
  bool _isBuffering = false;
  bool _isFullscreen = false;
  bool _isPipMode = false;
  bool _isPipHovered = false;
  bool _isDebugOverlayVisible = false;
  String? _errorMessage;

  PlayInfoResponse? _playInfo;
  List<LiveChannelSource> _channels = const [];
  int _selectedChannelIndex = 0;
  double _volume = 1.0;

  int _loadToken = 0;
  int? _activeChannelToken;
  Timer? _playRecordTimer;
  Timer? _pendingErrorTimer;
  Timer? _pipIdleTimer;
  Timer? _pipBoundsSaveTimer;
  Timer? _playerWindowSizeSaveTimer;

  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<bool>? _bufferingSubscription;
  StreamSubscription<bool>? _completedSubscription;
  StreamSubscription<String>? _errorSubscription;
  StreamSubscription<VideoParams>? _videoParamsSubscription;

  final DesktopPseudoFullscreenController _fullscreenController =
      DesktopPseudoFullscreenController();
  final PipWindowModeController _pipController = PipWindowModeController();
  final PlayerWindowAspectRatioController _windowAspectRatioController =
      PlayerWindowAspectRatioController();
  String _windowAspectRatio = PlayerWindowAspectRatioController.autoSetting;
  // Window session separation: the player route keeps its own geometry and
  // must not leak resizes into the app window state used by other routes.
  Rect? _prePlayerWindowBounds;
  bool _prePlayerWasMaximized = false;
  bool _prePlayerWasFullScreen = false;
  // The app window was fullscreen when this player opened. Kept for the whole
  // lifetime of the route: the leave-time restore clears the snapshot above,
  // but dispose() still needs to know the window must stay fullscreen.
  bool _appWasFullscreenOnEnter = false;
  // True while the player runs inside a fullscreen Space that belongs to the
  // app: fullscreen is the user's window form here, not the player's, so it
  // must not be remembered as the player form or toggled on leave.
  bool _playerUsesAppFullscreen = false;
  bool _windowPersistenceSuspended = false;
  bool _windowSessionCaptured = false;
  // True while this screen is programmatically restoring window geometry
  // (player entry / route leave). Window-state events fired by our own
  // maximize/unmaximize calls must not overwrite the persisted player window
  // form, otherwise the exit-time unmaximize wipes the user's maximized
  // preference and the next video opens floating.
  bool _isRestoringWindowSession = false;
  // Monotonic id pairing every player screen with the window session it
  // captured, so a disposed screen never restores the app window over a newer
  // player screen that has already taken over (e.g. direct video switches).
  static int _windowSessionGeneration = 0;
  int _windowSessionId = 0;

  bool get _isMacOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
  bool get _isDesktop => !kIsWeb;

  PlayerOverlayController get _overlayController =>
      ref.read(playerOverlayControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _watchTimeTracker = ref.read(watchTimeTrackerProvider);
    // Watch time is scoped by the logged-in user's guid; a player opened from
    // a deep link never mounts the home page that normally loads it.
    // Deferred: loadUserInfo flips provider state, which must not happen
    // during initState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(userInfoProvider.notifier).loadUserInfo());
    });
    if (_isDesktop) {
      windowManager.addListener(this);
      unawaited(_syncFullscreenState());
      unawaited(_captureWindowSession());
    }
    _volume = ref.read(playerSettingsManagerProvider).getVolume();
    _windowAspectRatio =
        ref.read(playerSettingsManagerProvider).getWindowAspectRatio();
    _initializePlayer();
  }

  @override
  void dispose() {
    _watchTimeTracker.stopSession();
    _playRecordTimer?.cancel();
    _pendingErrorTimer?.cancel();
    _pipIdleTimer?.cancel();
    _pipBoundsSaveTimer?.cancel();
    _playerWindowSizeSaveTimer?.cancel();
    _playingSubscription?.cancel();
    _bufferingSubscription?.cancel();
    _completedSubscription?.cancel();
    _errorSubscription?.cancel();
    _videoParamsSubscription?.cancel();
    if (_isDesktop) {
      windowManager.removeListener(this);
      unawaited(_windowAspectRatioController.release());
      unawaited(
        _fullscreenController.exitForRouteLeave(
          keepFullscreen: _appWasFullscreenOnEnter,
        ),
      );
      // Ensure the window is restored to its normal form when leaving while in
      // PiP mode so the next route is not stuck in a tiny borderless window,
      // then hand the window back to the app routes at its pre-player size.
      unawaited(_tearDownWindowSession());
    }
    unawaited(PlayerShutdown.release(_player));
    super.dispose();
  }

  bool get _isCurrentChannelReady =>
      _isInitialized &&
      !_isLoading &&
      _activeChannelToken != null &&
      _activeChannelToken == _loadToken;

  void _handlePlayerError(String error) {
    if (!mounted || error.isEmpty) return;
    AppTalker.warning('LivePlayer', 'mpv error: $error');
    if (!_isCurrentChannelReady) return;
    final token = _activeChannelToken!;

    final kind = classifyLivePlaybackError(error);
    if (kind == LivePlaybackErrorKind.fatal) {
      _pendingErrorTimer?.cancel();
      setState(() => _errorMessage = _l10n.playerPlayErrorRetrySwitch);
      return;
    }

    // Non-fatal decoder/codec errors (e.g. `Could not open codec.` on an
    // auxiliary IPTV elementary stream or during hwdec fallback) must not
    // cover an already-decoding stream. If video output has not appeared yet,
    // wait briefly before surfacing an error so genuine codec failures still
    // notify the user.
    if (_hasVideoOutput) {
      return;
    }
    if (_pendingErrorTimer?.isActive == true) {
      return;
    }
    _pendingErrorTimer = Timer(_nonFatalErrorGraceTimeout, () {
      if (!mounted ||
          token != _loadToken ||
          token != _activeChannelToken ||
          _hasVideoOutput ||
          _isLoading) {
        return;
      }
      setState(() => _errorMessage = _l10n.playerPlayErrorRetrySwitch);
    });
  }

  Future<String> _resolveDecodeMode() async {
    final savedDecodeMode =
        ref.read(playerSettingsManagerProvider).getDecodeMode();
    try {
      final supportedApis = await ref
          .read(playerInstanceContextServiceProvider)
          .loadSupportedHwdecApis();
      return sanitizePlayerDecodeMode(savedDecodeMode, supportedApis);
    } catch (_) {
      return sanitizePlayerDecodeMode(savedDecodeMode, const []);
    }
  }

  Future<void> _initializePlayer() async {
    final decodeMode = await _resolveDecodeMode();
    if (!mounted) return;
    final player = widget.playerFactory != null
        ? widget.playerFactory!()
        : PlayerShutdown.create(const PlayerConfiguration(libass: true));
    if (player == null) return;
    _player = player;
    final platform = player.platform;
    if (platform is NativePlayer) {
      await platform.setProperty('hwdec', decodeMode);
    }
    if (!mounted || !identical(_player, player)) return;
    if (widget.videoViewBuilder == null) {
      _videoController = VideoController(
        player,
        configuration: VideoControllerConfiguration(hwdec: decodeMode),
      );
    }

    _playingSubscription = player.stream.playing.listen((isPlaying) {
      _watchTimeTracker.onPlaybackChanged(
        isPlaying,
        userGuid: ref.read(currentUserGuidProvider),
      );
      if (!mounted) return;
      setState(() => _isPlaying = isPlaying);
      // Keep the overlay pinned while paused, resume idle hiding on play.
      if (_isPipMode) {
        if (isPlaying) {
          _restartPipIdleTimer();
        } else {
          _showPipControls();
        }
      }
      _showUi();
    });
    _bufferingSubscription = player.stream.buffering.listen((buffering) {
      if (!mounted) return;
      setState(() => _isBuffering = buffering);
    });
    _completedSubscription = player.stream.completed.listen((completed) {
      if (!mounted ||
          !completed ||
          !_isCurrentChannelReady ||
          _hasVideoOutput) {
        return;
      }
      _pendingErrorTimer?.cancel();
      setState(() => _errorMessage = _l10n.playerPlayErrorRetrySwitch);
    });
    _errorSubscription = player.stream.error.listen(_handlePlayerError);
    // Tracks live decode-size changes so the AUTO window ratio keeps the
    // window locked to the actual video aspect ratio, the same way PiP mode
    // keeps its window matched to the video.
    _videoParamsSubscription = player.stream.videoParams.listen((params) {
      if (!mounted || !_isCurrentChannelReady) return;
      final width = params.w ?? 0;
      final height = params.h ?? 0;
      if (width <= 0 || height <= 0) return;
      _hasVideoOutput = true;
      _pendingErrorTimer?.cancel();
      if (_errorMessage != null) {
        setState(() => _errorMessage = null);
      }
      if (_windowAspectRatio != PlayerWindowAspectRatioController.autoSetting) {
        return;
      }
      unawaited(_applyWindowAspectRatio());
    });

    await player.setVolume(uiVolumeToMpvVolume(_volume));
    unawaited(_loadPlayInfo());
    if (mounted) {
      _playerFocusNode.requestFocus();
    }
  }

  Future<void> _loadPlayInfo() async {
    final token = ++_loadToken;
    _activeChannelToken = null;
    _pendingErrorTimer?.cancel();
    _hasVideoOutput = false;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final playInfo = await ref
          .read(playerServiceProvider)
          .getPlayInfo(widget.guid)
          .timeout(_sessionRequestTimeout);
      if (!mounted || token != _loadToken) return;

      final channels = (playInfo.liveChannels ?? const <LiveChannelSource>[])
          .where((channel) => channel.path.isNotEmpty)
          .toList()
        ..sort((a, b) => a.sortNum.compareTo(b.sortNum));
      if (channels.isEmpty) {
        setState(() {
          _isLoading = false;
          _errorMessage = _l10n.playerNoPlayableLine;
        });
        return;
      }

      _playInfo = playInfo;
      _channels = channels;
      await _openChannel(0);
    } catch (e, st) {
      AppTalker.error(
        'LivePlayer',
        error: e,
        stackTrace: st,
        message: 'load play info failed',
      );
      if (!mounted || token != _loadToken) return;
      setState(() {
        _isLoading = false;
        _errorMessage = _l10n.playerLoadFailedBackRetry;
      });
    }
  }

  Future<void> _openChannel(int index) async {
    if (index < 0 || index >= _channels.length) return;
    final token = ++_loadToken;
    final channel = _channels[index];
    _activeChannelToken = null;
    _pendingErrorTimer?.cancel();
    _hasVideoOutput = false;
    setState(() {
      _selectedChannelIndex = index;
      _isLoading = true;
      _errorMessage = null;
    });

    final player = _player;
    if (player == null) return;

    try {
      // Only resolve master playlists through the NAS Dio client when the URL
      // is served by the NAS itself; direct external IPTV streams must not be
      // prefetched with NAS credentials (Cookie / Authorization / Authx).
      String playUri = channel.path;
      if (_isNasHostedUrl(channel.path)) {
        try {
          final prepared = await ref
              .read(playerSessionCoordinatorProvider)
              .preparePlaySourceForMediaKit(
                playUri: channel.path,
                currentSubtitleStream: null,
              );
          playUri = prepared.playUri;
        } catch (_) {
          playUri = channel.path;
        }
      }
      if (!mounted || token != _loadToken) return;

      final headers = _buildPlaybackHttpHeaders(playUri);
      await applySslTrustToPlayer(player, Uri.parse(playUri));
      await player.open(
        Media(playUri, httpHeaders: headers.isEmpty ? null : headers),
      );
      if (!mounted || token != _loadToken) return;

      _activeChannelToken = token;
      setState(() {
        _isLoading = false;
        _isInitialized = true;
      });
      // Resize/lock the window per the window aspect ratio setting now that
      // the new stream is known.
      unawaited(_applyWindowAspectRatio());
      _startPlayRecordTimer();
      _queueLivePlayRecord();
      _showUi();
    } catch (e, st) {
      AppTalker.error(
        'LivePlayer',
        error: e,
        stackTrace: st,
        message: 'open channel failed: ${channel.fileName}',
      );
      if (!mounted || token != _loadToken) return;
      setState(() {
        _isLoading = false;
        _errorMessage = _l10n.playerPlayFailedSwitchLine;
      });
    }
  }

  /// Builds the HTTP headers for opening a live channel. NAS credentials
  /// (Cookie / Authorization) are only attached when the URL shares the NAS
  /// origin (`scheme + host + port`); external IPTV URLs must not receive NAS
  /// credentials even if their path resembles a NAS API endpoint.
  Map<String, String> _buildPlaybackHttpHeaders(String playUri) {
    return buildLivePlaybackHttpHeaders(
      baseUrl: ref.read(preferencesManagerProvider).getBaseUrl(),
      playUri: playUri,
      buildNasHeaders:
          ref.read(playerSessionCoordinatorProvider).buildPlayerHeaders,
    );
  }

  /// Whether [playUri] is served by the NAS itself and therefore needs NAS
  /// auth. Reuses [isNasPlaybackOrigin] so scheme, host, and port matching
  /// stays consistent with [PlayerScreen] and [PlayerSessionCoordinator].
  bool _isNasHostedUrl(String playUri) {
    final baseUrl = ref.read(preferencesManagerProvider).getBaseUrl();
    return isNasPlaybackOrigin(baseUrl, playUri);
  }

  // ---------------------------------------------------------------- records

  void _startPlayRecordTimer() {
    _playRecordTimer?.cancel();
    _playRecordTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _queueLivePlayRecord();
    });
  }

  /// Mirrors the web live player: play/record for LiveChannel only carries
  /// {item_guid, media_guid, ts: 0}.
  void _queueLivePlayRecord() {
    if (_channels.isEmpty) return;
    final channel = _channels[_selectedChannelIndex];
    unawaited(() async {
      try {
        await ref.read(playerServiceProvider).updateLivePlayRecord(
              LivePlayRecordRequest(
                itemGuid: widget.guid,
                mediaGuid: channel.guid,
                ts: 0,
              ),
            );
      } catch (_) {
        // Record failures must never affect playback.
      }
    }());
  }

  // ---------------------------------------------------------------- actions

  void _togglePlayPause() {
    final player = _player;
    if (player == null || !_isInitialized) return;
    if (player.state.playing) {
      unawaited(player.pause());
    } else {
      unawaited(player.play());
    }
  }

  void _setVolume(double volume) {
    setState(() => _volume = volume);
    _player?.setVolume(uiVolumeToMpvVolume(volume));
    ref.read(playerSettingsManagerProvider).setVolume(volume);
  }

  Future<void> _toggleFullscreen() async {
    if (!_isDesktop) return;
    if (_isPipMode) {
      await _exitPipMode();
    }
    try {
      final isFullscreen = await _fullscreenController.toggle();
      if (mounted) {
        setState(() {
          _isFullscreen = isFullscreen;
        });
      }
      _syncWindowAspectRatioWithFullscreen(isFullscreen);
    } catch (e, st) {
      AppTalker.error(
        'LivePlayer',
        error: e,
        stackTrace: st,
        message: 'toggle fullscreen failed',
      );
    }
  }

  Future<void> _syncFullscreenState() async {
    final isFullscreen = await _fullscreenController.syncState();
    if (mounted) {
      setState(() {
        _isFullscreen = isFullscreen;
      });
    }
  }

  Future<void> _enterPipMode() async {
    if (!_isDesktop || _player == null || !_isInitialized) return;
    try {
      setState(() {
        _isPipMode = true;
        _isPipHovered = true;
      });
      _overlayController.dismissTransientUi();
      // PiP manages its own aspect ratio lock; hand the window over cleanly.
      await _windowAspectRatioController.release();
      await _pipController.enter(videoAspectRatio: _resolveVideoAspectRatio());
      _restartPipIdleTimer();
    } catch (e, st) {
      AppTalker.error(
        'LivePlayer',
        error: e,
        stackTrace: st,
        message: 'enter PiP failed',
      );
      try {
        await _pipController.exit();
      } catch (_) {}
      if (mounted) {
        setState(() => _isPipMode = false);
        // PiP exit cleared the ratio lock; restore the player's setting.
        unawaited(_applyWindowAspectRatio());
        ref.read(toastManagerProvider.notifier).showToast(
              _l10n.playerEnterPipFailed('$e'),
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
            );
      }
    }
  }

  Future<void> _exitPipMode() async {
    if (!_isPipMode) return;
    _pipIdleTimer?.cancel();
    try {
      await _pipController.persistCurrentBounds();
      await _pipController.exit();
      if (mounted) {
        setState(() {
          _isPipMode = false;
          _isPipHovered = false;
        });
        _scheduleMacOSWindowButtonsSync(
          visible: ref.read(playerOverlayControllerProvider).isUiVisible,
          force: true,
        );
        // PiP cleared the aspect ratio lock; restore the player's setting.
        unawaited(_applyWindowAspectRatio());
      }
    } catch (e, st) {
      AppTalker.error(
        'LivePlayer',
        error: e,
        stackTrace: st,
        message: 'exit PiP failed',
      );
    }
  }

  double? _resolveVideoAspectRatio() {
    final state = _player?.state;
    final width = state?.width;
    final height = state?.height;
    if (width == null || height == null || width <= 0 || height <= 0) {
      return null;
    }
    return width / height;
  }

  void _showPipControls() {
    if (!_isPipMode) return;
    if (!_isPipHovered) {
      setState(() => _isPipHovered = true);
    }
    _restartPipIdleTimer();
  }

  void _restartPipIdleTimer() {
    _pipIdleTimer?.cancel();
    if (!_isPlaying) return;
    _pipIdleTimer = Timer(_pipIdleHideDuration, () {
      if (!_isPlaying) return;
      if (mounted && _isPipHovered) {
        setState(() => _isPipHovered = false);
      }
    });
  }

  Future<void> _handleBack() async {
    _playRecordTimer?.cancel();
    _overlayController.dismissTransientUi();
    if (_isPipMode) {
      await _exitPipMode();
    }
    if (!mounted) return;
    await _restoreWindowModeBeforeLeave();
    if (!mounted) return;
    if (context.canPop()) {
      // Normal entries push the player on top of the shell, so popping
      // restores the source page with its state (incl. scroll position).
      final stack = ref.read(navigationStackProvider.notifier);
      stack.playerSourcePath = null;
      context.pop();
    } else {
      // Fallback for deep links that land on the player directly: return
      // to the page the player was entered from (or home).
      final stack = ref.read(navigationStackProvider.notifier);
      final sourcePath = stack.playerSourcePath;
      stack.playerSourcePath = null;
      context.go(sourcePath ?? '/home');
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.f3) {
      if (ref.read(settingsProvider).videoDebugEnabled) {
        _toggleDebugOverlay();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.space) {
      _togglePlayPause();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      unawaited(_handleBack());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------- overlay

  void _toggleDebugOverlay() {
    if (!ref.read(settingsProvider).videoDebugEnabled) return;
    setState(() => _isDebugOverlayVisible = !_isDebugOverlayVisible);
  }

  void _showUi() {
    _overlayController.showUi(isPlaying: _isPlaying);
  }

  bool _lastMacOSWindowButtonsVisibility = true;
  void _scheduleMacOSWindowButtonsSync({
    required bool visible,
    bool force = false,
  }) {
    if (!_isMacOS) return;
    final effectiveVisibility = _isPipMode ? false : visible;
    if (!force && _lastMacOSWindowButtonsVisibility == effectiveVisibility) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await windowManager.setTitleBarStyle(
          TitleBarStyle.hidden,
          windowButtonVisibility: effectiveVisibility,
        );
        _lastMacOSWindowButtonsVisibility = effectiveVisibility;
      } catch (error) {
        AppTalker.warning(
          'LivePlayer',
          'sync macOS window buttons failed: $error',
        );
      }
    });
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final overlayState = ref.watch(playerOverlayControllerProvider);
    final isVideoDebugEnabled = ref.watch(
      settingsProvider.select((s) => s.videoDebugEnabled),
    );
    _scheduleMacOSWindowButtonsSync(visible: overlayState.isUiVisible);
    final playerCursor =
        _isInitialized && !_isPipMode && !overlayState.isUiVisible
            ? SystemMouseCursors.none
            : SystemMouseCursors.click;

    return Focus(
      focusNode: _playerFocusNode,
      onKeyEvent: _handleKeyEvent,
      child: MouseRegion(
        cursor: playerCursor,
        onHover: (_) => _showUi(),
        child: Stack(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _playerFocusNode.requestFocus();
                _togglePlayPause();
              },
              onDoubleTap: () {
                _playerFocusNode.requestFocus();
                if (!_isPipMode) {
                  unawaited(_toggleFullscreen());
                }
              },
              child: Container(
                key: const ValueKey('live-video'),
                color: Colors.black,
                child: _isInitialized &&
                        (widget.videoViewBuilder != null ||
                            _videoController != null)
                    ? (widget.videoViewBuilder != null
                        ? widget.videoViewBuilder!(
                            _videoController,
                            _isPipMode ? BoxFit.cover : BoxFit.contain,
                          )
                        : Video(
                            controller: _videoController!,
                            controls: NoVideoControls,
                            fit: _isPipMode ? BoxFit.cover : BoxFit.contain,
                          ))
                    : const SizedBox.expand(),
              ),
            ),
            if ((_isLoading || (_isInitialized && _isBuffering)) &&
                _errorMessage == null)
              const Center(
                key: ValueKey('live-loading'),
                child: AppLoadingProgressRing(),
              ),
            if (!_isLoading && _errorMessage != null)
              Center(
                child: Container(
                  key: const ValueKey('live-error'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 16,
                  ),
                  decoration: g2Decoration(
                    color: const Color(0xCC000000),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _errorMessage!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 12),
                      AppButton(
                        onPressed: () {
                          if (_channels.isEmpty) {
                            unawaited(_loadPlayInfo());
                          } else {
                            unawaited(_openChannel(_selectedChannelIndex));
                          }
                        },
                        child: Align(
                          alignment: Alignment.center,
                          widthFactor: 1.0,
                          child: Text(_l10n.loadFailedRetry),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (!_isInitialized && !_isPipMode)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _buildTopBar(showLiveMeta: false),
              ),
            if (_isInitialized && !_isPipMode)
              Positioned.fill(
                child: AnimatedOpacity(
                  opacity: overlayState.isUiVisible ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: IgnorePointer(
                    ignoring: !overlayState.isUiVisible,
                    child: Stack(
                      children: [
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: Container(
                            height: 112,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.black.withValues(alpha: 0.7),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: _buildTopBar(
                            isVideoDebugEnabled: isVideoDebugEnabled,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: Container(
                            height: 96,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: 0.7),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: MouseRegion(
                            onEnter: (_) {
                              _overlayController.setHovered(
                                PlayerHoverZone.bottomControls,
                                true,
                              );
                              _showUi();
                            },
                            onExit: (_) => _overlayController.setHovered(
                              PlayerHoverZone.bottomControls,
                              false,
                            ),
                            child: SafeArea(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  16,
                                ),
                                child: _buildBottomBar(overlayState),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (isVideoDebugEnabled &&
                _isInitialized &&
                !_isPipMode &&
                _isDebugOverlayVisible)
              Positioned(
                top: 64,
                left: 16,
                child: PlaybackDebugOverlay(
                  player: _player,
                  videoController: _videoController,
                  visible: _isDebugOverlayVisible,
                  requestedDecodeMode:
                      ref.read(playerSettingsManagerProvider).getDecodeMode(),
                ),
              ),
            if (_isInitialized && _isPipMode) _buildPipOverlay(),
          ],
        ),
      ),
    );
  }

  /// The native traffic lights stay pinned to the window's own corner and
  /// never move with SafeArea, so this follows [_isFullscreen] alone:
  /// deferring it to a flag driven only by the enter/leave-full-screen
  /// callbacks left the back button indented as if still windowed whenever
  /// that callback was missed (e.g. the player opened while the app window
  /// was already fullscreen).
  bool get _needsTrafficLightInset => _isMacOS && !_isFullscreen;

  Widget _buildTopBar({
    bool showLiveMeta = true,
    bool isVideoDebugEnabled = false,
  }) {
    final isWindowsStyle = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux);
    return LivePlayerTopBar(
      title: _playInfo?.item.title ?? '',
      liveBadgeText: _l10n.playerLive,
      showLiveMeta: showLiveMeta,
      isMacOS: _isMacOS,
      needsTrafficLightInset: _needsTrafficLightInset,
      backButton: _buildBackButton(),
      debugButton: showLiveMeta && isVideoDebugEnabled
          ? PlayerActionButton.icon(
              key: const ValueKey('live-debug-overlay-button'),
              iconData: FluentIcons.bug,
              onPressed: _toggleDebugOverlay,
              tooltip: _l10n.playerDebugOverlayTooltip,
              size: _isMacOS ? 30 : 34,
              iconSize: isWindowsStyle || _isMacOS ? 16 : 18,
              color: _isDebugOverlayVisible
                  ? const Color(0xFF4ADE80)
                  : Colors.white,
              borderRadius: playerTopBarActionBorderRadius,
            )
          : null,
    );
  }

  Widget _buildBackButton() {
    return PlayerActionButton.icon(
      key: const ValueKey('live-back-button'),
      iconData: FluentIcons.back,
      onPressed: () => unawaited(_handleBack()),
      tooltip: _l10n.playerBack,
      size: _isMacOS ? 30 : 34,
      iconSize: _isMacOS ? 15 : 18,
      borderRadius: BorderRadius.circular(_isMacOS ? 15 : 17),
    );
  }

  Widget _buildBottomBar(PlayerOverlayState overlayState) {
    final currentChannel =
        _channels.isEmpty ? null : _channels[_selectedChannelIndex];
    return Row(
      children: [
        PlayerActionButton.svg(
          key: const ValueKey('live-play-pause'),
          svgAssetPath:
              _isPlaying ? 'assets/images/pause.svg' : 'assets/images/play.svg',
          onPressed: _togglePlayPause,
          tooltip: _isPlaying ? _l10n.playerPause : _l10n.playerPlay,
          size: 34,
          iconSize: 24,
        ),
        const Spacer(),
        if (currentChannel != null) ...[
          _buildChannelSelector(overlayState),
          const SizedBox(width: _trailingControlSpacing),
        ],
        VolumeControl(
          key: const ValueKey('live-volume-control'),
          volume: _volume,
          isActiveControl:
              overlayState.activeFlyout != PlayerFlyoutType.liveChannel,
          onHoverStateChanged: (hovered) {
            if (hovered) _dismissChannelFlyout();
            _overlayController.setHovered(
              PlayerHoverZone.volumeControl,
              hovered,
            );
          },
          onVolumeChange: _setVolume,
        ),
        const SizedBox(width: _trailingControlSpacing),
        MouseRegion(
          onEnter: (_) {
            _dismissChannelFlyout();
            _overlayController.setHovered(PlayerHoverZone.pipControl, true);
          },
          onExit: (_) =>
              _overlayController.setHovered(PlayerHoverZone.pipControl, false),
          child: PlayerActionButton.lottie(
            key: const ValueKey('live-enter-pip'),
            lottieAssetPath: 'assets/lottie/to_pip.json',
            onPressed: () => unawaited(_enterPipMode()),
            tooltip: _l10n.playerPip,
            size: 30,
            iconSize: 22,
          ),
        ),
        const SizedBox(width: _trailingControlSpacing),
        MouseRegion(
          onEnter: (_) => _dismissChannelFlyout(),
          child: FullScreenControl(
            key: const ValueKey('live-fullscreen'),
            isFullScreen: _isFullscreen,
            onClick: () => unawaited(_toggleFullscreen()),
          ),
        ),
      ],
    );
  }

  Widget _buildChannelSelector(
    PlayerOverlayState overlayState,
  ) {
    return ChannelSelectFlyout(
      key: const ValueKey('live-channel-button'),
      channels: _channels,
      selectedIndex: _selectedChannelIndex,
      isActiveControl:
          overlayState.activeFlyout == PlayerFlyoutType.liveChannel,
      onHoverStateChanged: (hovered) => _handleFlyoutHoverStateChanged(
        PlayerFlyoutType.liveChannel,
        hovered,
      ),
      onChannelSelected: (index) => unawaited(_openChannel(index)),
    );
  }

  void _handleFlyoutHoverStateChanged(PlayerFlyoutType type, bool hovered) {
    _overlayController.setFlyoutHovered(type, hovered);
    if (hovered) {
      _showUi();
    }
  }

  /// Synchronously closes the channel flyout by clearing its active state in
  /// the overlay controller. When the cursor moves onto a non-menu trailing
  /// control (volume / PiP / fullscreen), this flips the flyout's
  /// `isActiveControl` to false, which triggers its `didUpdateWidget` and
  /// `_forceCloseFlyout` — the same cross-menu sync-close used elsewhere.
  void _dismissChannelFlyout() {
    _overlayController.setFlyoutHovered(PlayerFlyoutType.liveChannel, false);
  }

  Widget _buildPipOverlay() {
    return MouseRegion(
      onHover: (_) => _showPipControls(),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.24),
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.38),
                    ],
                  ),
                ),
              ),
            ),
          ),
          AnimatedOpacity(
            opacity: _isPipHovered ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: IgnorePointer(
              ignoring: !_isPipHovered,
              child: Stack(
                children: [
                  Positioned(
                    top: 8,
                    right: 8,
                    child: PlayerActionButton.icon(
                      key: const ValueKey('live-pip-close'),
                      iconData: FluentIcons.chrome_close,
                      tooltip: _l10n.playerClose,
                      onPressed: () => unawaited(_handleBack()),
                      size: 28,
                      iconSize: 14,
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  Positioned.fill(
                    child: Center(
                      child: PlayerActionButton.svg(
                        key: const ValueKey('live-pip-play-pause'),
                        svgAssetPath: _isPlaying
                            ? 'assets/images/pause.svg'
                            : 'assets/images/play.svg',
                        tooltip: _l10n.playerPlayPause,
                        onPressed: _togglePlayPause,
                        size: 52,
                        iconSize: 34,
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 8,
                    bottom: 6,
                    child: VolumeControl(
                      volume: _volume,
                      popupBottomOffset: 36,
                      onVolumeChange: _setVolume,
                    ),
                  ),
                  Positioned(
                    right: 10,
                    bottom: 8,
                    child: PlayerActionButton.lottie(
                      key: const ValueKey('live-pip-exit'),
                      lottieAssetPath: 'assets/lottie/quit_pip.json',
                      tooltip: _l10n.playerExitPip,
                      onPressed: () => unawaited(_exitPipMode()),
                      size: 30,
                      iconSize: 22,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------- window session / ratio

  /// Applies the current window aspect ratio setting to the main window,
  /// mirroring the VOD player: AUTO mode locks the window to the video's own
  /// ratio so the video frame and the window stay perfectly matched.
  Future<void> _applyWindowAspectRatio() async {
    if (!_isDesktop) return;
    if (!_windowSessionCaptured) return;
    if (_isPipMode || _pipController.isPipMode) return;
    if (_isFullscreen || !_isInitialized) return;
    // A pseudo-fullscreen transition owns the window shape while in flight;
    // a ratio resize landing mid-transition (or right after it) would undo
    // the fullscreen frame.
    if (_fullscreenController.isTransitioning) return;
    // A maximized player window owns its shape. The persisted flag is checked
    // in addition to the controller's own isMaximized() probe because macOS
    // can transiently report a zoomed window as not maximized; the flag keeps
    // the maximized window intact in that window of instability.
    if (ref.read(playerSettingsManagerProvider).getPlayerWindowMaximized()) {
      // The maximized window will be restored by the OS on un-maximize; keep
      // the small ratio-aware minimum so that restore is not clamped.
      unawaited(
        _windowAspectRatioController.release(restoreNormalMinimumSize: false),
      );
      return;
    }

    // Delay slightly so the window state has settled, matching the VOD
    // player's behavior right after window creation or state transitions.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    if (_isPipMode || _pipController.isPipMode) return;
    if (_isFullscreen) return;
    // Re-check after the delay: a transition may have started while waiting,
    // and a ratio resize landing after its setBounds would undo the
    // fullscreen frame.
    if (_fullscreenController.isTransitioning) return;
    if (ref.read(playerSettingsManagerProvider).getPlayerWindowMaximized()) {
      unawaited(
        _windowAspectRatioController.release(restoreNormalMinimumSize: false),
      );
      return;
    }

    await _windowAspectRatioController.apply(
      setting: _windowAspectRatio,
      videoAspectRatio: _resolveVideoAspectRatio(),
      shouldAbort: () =>
          !mounted ||
          _isFullscreen ||
          _isPipMode ||
          _pipController.isPipMode ||
          _fullscreenController.isTransitioning,
    );
  }

  /// Fullscreen owns the window shape: release the ratio lock while in it,
  /// re-apply the setting once back in windowed mode.
  void _syncWindowAspectRatioWithFullscreen(bool isFullscreen) {
    if (!_isDesktop) return;
    if (_isPipMode || _pipController.isPipMode) return;
    if (isFullscreen) {
      // Keep the ratio-aware (small) window minimum in place while
      // fullscreen: the OS restores the pre-fullscreen frame on exit, and a
      // raised minimum would clamp that restore, shifting small windows.
      unawaited(
        _windowAspectRatioController.release(restoreNormalMinimumSize: false),
      );
    } else {
      unawaited(_applyWindowAspectRatio());
    }
  }

  Future<void> _restoreWindowModeBeforeLeave() async {
    if (!_isDesktop) {
      return;
    }

    // Window-state events fired by the restore sequence below are our own,
    // not user gestures; keep them from overwriting the persisted form.
    _isRestoringWindowSession = true;
    try {
      // The player route owns the window ratio lock; release it so other
      // routes can resize the window freely again.
      await _windowAspectRatioController.release();
      // A player running inside the app's fullscreen Space hands the window
      // back still fullscreen; otherwise native fullscreen is left here.
      final isFullscreen = await _fullscreenController.exitForRouteLeave(
        keepFullscreen: _prePlayerWasFullScreen,
      );
      await _restoreAppWindowSession();
      if (!mounted || _isFullscreen == isFullscreen) {
        return;
      }

      setState(() {
        _isFullscreen = isFullscreen;
      });
    } finally {
      _isRestoringWindowSession = false;
    }
  }

  /// The player route keeps its own window geometry, separate from the rest
  /// of the app (the KMP player window stores its size independently too).
  /// While the player is open, main-window persistence is suspended and
  /// player resizes are recorded into the player-geometry store instead, so
  /// leaving the player no longer drags the other routes along.
  Future<void> _captureWindowSession() async {
    if (!_isDesktop) {
      return;
    }
    // Claim the window session synchronously before any await so a disposed
    // predecessor can see the takeover and skip its own window restore.
    _windowSessionId = ++_windowSessionGeneration;
    _playerUsesAppFullscreen = false;
    Rect? bounds;
    var wasMaximized = false;
    var wasFullScreen = false;
    try {
      bounds = await windowManager.getBounds();
      wasMaximized = await windowManager.isMaximized();
      // Entering the player from a fullscreen app window: leaving it must
      // leave that fullscreen Space untouched instead of exiting and
      // re-entering it (which strands the app's frozen frame in a second
      // window on another Space).
      wasFullScreen = await windowManager.isFullScreen();
    } catch (error, stackTrace) {
      AppTalker.error(
        'LivePlayer',
        error: error,
        stackTrace: stackTrace,
        message: 'capture window session failed',
      );
    }
    if (!mounted) {
      return;
    }
    _prePlayerWindowBounds = bounds;
    _prePlayerWasMaximized = wasMaximized;
    _prePlayerWasFullScreen = wasFullScreen;
    _appWasFullscreenOnEnter = wasFullScreen;
    _windowSessionCaptured = true;
    AppTalker.info(
      'WindowSession',
      'captured app bounds=$bounds maximized=$wasMaximized',
    );
    MainWindowPersistenceGuard.suspend();
    _windowPersistenceSuspended = true;
    unawaited(_restorePlayerWindowBounds());
  }

  /// Restores the player window's own remembered geometry (position and
  /// size), mirroring the KMP player window restoring its saved position and
  /// size on open.
  Future<void> _restorePlayerWindowBounds() async {
    _isRestoringWindowSession = true;
    try {
      if (await windowManager.isFullScreen()) {
        // The window is in the app's fullscreen Space (the video was opened
        // from a fullscreen app window). Keep it there: leaving fullscreen
        // here would move it to another Space and back, which strands the
        // previous route's frozen frame behind a second window.
        _playerUsesAppFullscreen = _prePlayerWasFullScreen;
        return;
      }
      _playerUsesAppFullscreen = false;
      // The player remembers fullscreen as its own window form, like the
      // maximized one: leaving the player while fullscreen exits native
      // fullscreen (the next route cannot be fullscreen), so the remembered
      // form is what brings the next video back to fullscreen.
      final settingsManager = ref.read(playerSettingsManagerProvider);
      if (settingsManager.getPlayerWindowFullscreen()) {
        if (!await windowManager.isFullScreen()) {
          await windowManager.setFullScreen(true);
        }
        return;
      }
      // The player keeps its own window form: if it was last left maximized,
      // re-enter maximize for this (possibly different) video instead of
      // restoring the floating geometry. The pre-player maximized state seeds
      // the player form too, so entering the player from a maximized app
      // window keeps the window maximized across video switches.
      final playerWindowMaximized =
          settingsManager.getPlayerWindowMaximized() || _prePlayerWasMaximized;
      if (playerWindowMaximized) {
        if (!settingsManager.getPlayerWindowMaximized()) {
          unawaited(settingsManager.setPlayerWindowMaximized(true));
        }
        if (!await windowManager.isMaximized()) {
          await windowManager.maximize();
        }
        return;
      }
      final savedBounds = settingsManager.getPlayerWindowBounds();
      if (savedBounds == null) {
        return;
      }
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
      final displays = await _tryGetDisplays();
      // The player follows the main window's display when they diverge
      // (e.g. the app moved to another screen since the player last ran);
      // on the same display it keeps its own remembered position.
      final restored = WindowGeometry.normalizePlayerBounds(
        savedBounds,
        displays: displays,
        anchorBounds: _prePlayerWindowBounds,
        minimumSize: const Size(640, 360),
      );
      await windowManager.setBounds(restored);
    } catch (error, stackTrace) {
      AppTalker.error(
        'LivePlayer',
        error: error,
        stackTrace: stackTrace,
        message: 'restore player window bounds failed',
      );
    } finally {
      _isRestoringWindowSession = false;
    }
  }

  void _schedulePlayerWindowBoundsSave() {
    if (!_isDesktop) return;
    if (_isPipMode || _pipController.isPipMode) return;
    _playerWindowSizeSaveTimer?.cancel();
    _playerWindowSizeSaveTimer =
        Timer(const Duration(milliseconds: 500), () async {
      if (!mounted) return;
      if (_isPipMode || _pipController.isPipMode) return;
      try {
        if (await windowManager.isMaximized() ||
            await windowManager.isFullScreen()) {
          return;
        }
        // isMaximized() can transiently report false for a maximized window on
        // macOS (e.g. right after the ratio lock is released); the persisted
        // maximized flag is the authoritative source, so never record the
        // zoomed geometry as the player's floating bounds while it is set.
        if (ref
            .read(playerSettingsManagerProvider)
            .getPlayerWindowMaximized()) {
          return;
        }
        final bounds = await windowManager.getBounds();
        if (!mounted) return;
        // User resizes under the ratio lock update the window-ratio
        // baseline; programmatic setBounds echoes are ignored there.
        _windowAspectRatioController.observeSettledBounds(bounds);
        await ref
            .read(playerSettingsManagerProvider)
            .setPlayerWindowBounds(bounds);
      } catch (_) {
        // Persistence is best-effort; never fail a window event on it.
      }
    });
  }

  /// Restores the app window to its pre-player geometry and re-enables
  /// main-window persistence, so player-driven resizes never leak into the
  /// other routes.
  Future<void> _restoreAppWindowSession() async {
    if (!_windowPersistenceSuspended) {
      return;
    }
    _windowPersistenceSuspended = false;

    if (!_isDesktop) {
      MainWindowPersistenceGuard.resume();
      return;
    }

    // A newer player screen (direct video switch) has already captured the
    // window session: hand over without restoring app geometry over it.
    final superseded = _windowSessionId != _windowSessionGeneration;
    if (superseded) {
      MainWindowPersistenceGuard.resume();
      return;
    }

    _isRestoringWindowSession = true;

    // Remember the player's final floating geometry for the next session.
    if (!_isPipMode && !_pipController.isPipMode) {
      try {
        // The persisted maximized flag guards against isMaximized() briefly
        // reporting false for a zoomed window; a zoomed geometry must never
        // be recorded as the floating bounds.
        if (!await windowManager.isMaximized() &&
            !await windowManager.isFullScreen() &&
            !ref
                .read(playerSettingsManagerProvider)
                .getPlayerWindowMaximized()) {
          final bounds = await windowManager.getBounds();
          await ref
              .read(playerSettingsManagerProvider)
              .setPlayerWindowBounds(bounds);
        }
      } catch (_) {
        // Best-effort, same as the debounced saves.
      }
    }

    final appBounds = _prePlayerWindowBounds;
    final wasMaximized = _prePlayerWasMaximized;
    final wasFullScreen = _prePlayerWasFullScreen;
    _prePlayerWindowBounds = null;
    _prePlayerWasFullScreen = false;

    try {
      // When the app window was fullscreen before the player opened, the
      // player shares that Space: leaving it must keep fullscreen instead of
      // animating the window out of the Space and back in.
      await _fullscreenController.exitForRouteLeave(
        keepFullscreen: wasFullScreen,
      );
      // Native fullscreen exits animate; wait for the window to settle
      // before restoring the captured bounds.
      if (!wasFullScreen) {
        for (var attempt = 0;
            attempt < 15 && await windowManager.isFullScreen();
            attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
      if (!wasFullScreen &&
          appBounds != null &&
          !await windowManager.isFullScreen()) {
        if (await windowManager.isMaximized()) {
          await windowManager.unmaximize();
          await Future<void>.delayed(const Duration(milliseconds: 16));
        }
        final displays = await _tryGetDisplays();
        final restored = WindowGeometry.normalizeMainWindowBounds(
          appBounds,
          displays,
          fallbackSize: appBounds.size,
          minimumSize: const Size(640, 360),
        );
        await windowManager.setBounds(restored);
        if (wasMaximized) {
          await Future<void>.delayed(const Duration(milliseconds: 16));
          await windowManager.maximize();
        }
      }
    } catch (error, stackTrace) {
      AppTalker.error(
        'LivePlayer',
        error: error,
        stackTrace: stackTrace,
        message: 'restore app window session failed',
      );
    } finally {
      _isRestoringWindowSession = false;
      MainWindowPersistenceGuard.resume();
    }
  }

  Future<void> _tearDownWindowSession() async {
    if (_pipController.isPipMode) {
      await _pipController.exit();
    }
    await _restoreAppWindowSession();
  }

  Future<List<DesktopDisplayGeometry>> _tryGetDisplays() async {
    try {
      return await const DesktopDisplayService().getDisplays();
    } catch (_) {
      return const [];
    }
  }

  void _schedulePipBoundsSave() {
    if (!_isPipMode) {
      return;
    }
    _pipBoundsSaveTimer?.cancel();
    _pipBoundsSaveTimer = Timer(
      const Duration(milliseconds: 400),
      () => unawaited(_pipController.persistCurrentBounds()),
    );
  }

  // ------------------------------------------------------- window listener

  @override
  void onWindowEnterFullScreen() {
    if (!mounted) {
      return;
    }

    if (_persistsWindowForm) {
      // Fullscreen owns the window shape; drop the ratio lock so the player
      // stays fullscreen without the ratio controller fighting the frame.
      unawaited(
        _windowAspectRatioController.release(restoreNormalMinimumSize: false),
      );
      unawaited(
        ref
            .read(playerSettingsManagerProvider)
            .setPlayerWindowFullscreen(true),
      );
    }
    setState(() {
      _isFullscreen = true;
    });
    _syncWindowAspectRatioWithFullscreen(true);
  }

  @override
  void onWindowLeaveFullScreen() {
    if (!mounted) {
      return;
    }

    if (_persistsWindowForm) {
      // The user left fullscreen by hand; the player's form is floating again
      // (re-applied below through the ratio lock).
      unawaited(
        ref
            .read(playerSettingsManagerProvider)
            .setPlayerWindowFullscreen(false),
      );
    }
    setState(() {
      _isFullscreen = false;
    });
    _syncWindowAspectRatioWithFullscreen(false);
  }

  /// Whether window-shape events in this screen describe a user gesture that
  /// should be remembered as the player's window form. Restore-driven events
  /// and PiP transitions are our own, not the user's.
  bool get _persistsWindowForm =>
      _isDesktop &&
      !_isPipMode &&
      !_pipController.isPipMode &&
      !_isRestoringWindowSession &&
      !_playerUsesAppFullscreen;

  @override
  void onWindowMoved() {
    _schedulePipBoundsSave();
    _schedulePlayerWindowBoundsSave();
  }

  @override
  void onWindowResized() {
    _schedulePipBoundsSave();
    _schedulePlayerWindowBoundsSave();
  }

  @override
  void onWindowMaximize() {
    if (!mounted || !_isDesktop) return;
    if (_isPipMode || _pipController.isPipMode) return;
    if (_isRestoringWindowSession) return;
    if (_isFullscreen) return;
    // macOS reports a window that is entering (or sitting in) native
    // fullscreen as zoomed, so a fullscreen form must never be recorded as
    // the maximized one — that would restore the next video maximized
    // instead of fullscreen.
    unawaited(() async {
      final fullscreen =
          ref.read(playerSettingsManagerProvider).getPlayerWindowFullscreen();
      if (fullscreen || await windowManager.isFullScreen()) {
        return;
      }
      await ref
          .read(playerSettingsManagerProvider)
          .setPlayerWindowMaximized(true);
    }());
    // Keep the ratio-aware (small) window minimum while maximized: un-
    // maximizing restores the pre-maximize frame, and a raised minimum
    // would clamp that restore, shifting small windows.
    unawaited(
      _windowAspectRatioController.release(restoreNormalMinimumSize: false),
    );
  }

  @override
  void onWindowUnmaximize() {
    if (!mounted || !_isDesktop) return;
    if (_isPipMode || _pipController.isPipMode) return;
    if (_isRestoringWindowSession) return;
    // The pseudo-fullscreen transition un-maximizes the window itself when
    // entering from a maximized window; that event is not a user gesture —
    // persisting a floating form or re-applying the ratio lock here would
    // resize the window back and break the fullscreen transition.
    if (_fullscreenController.isTransitioning) return;
    // The user returned to a floating window; persist that and re-apply the
    // ratio lock.
    unawaited(
      ref.read(playerSettingsManagerProvider).setPlayerWindowMaximized(false),
    );
    unawaited(_applyWindowAspectRatio());
  }
}

/// Builds HTTP headers for opening a live channel URL.
///
/// Only attaches NAS credentials when [playUri] matches the configured NAS
/// [baseUrl] origin (`scheme + host + port`) via [isNasPlaybackOrigin].
@visibleForTesting
Map<String, String> buildLivePlaybackHttpHeaders({
  required String? baseUrl,
  required String playUri,
  required Map<String, String> Function() buildNasHeaders,
}) {
  if (isNasPlaybackOrigin(baseUrl, playUri)) {
    return buildNasHeaders();
  }
  return const <String, String>{};
}

/// Top overlay bar for [LivePlayerScreen], keeping the back button, title, and
/// live badge on the left while anchoring pin and window caption controls
/// (minimize / maximize / close) to the top-right corner.
@visibleForTesting
class LivePlayerTopBar extends StatelessWidget {
  final String title;
  final String liveBadgeText;
  final bool showLiveMeta;
  final bool isMacOS;
  final bool needsTrafficLightInset;
  final Widget backButton;
  final Widget? debugButton;

  const LivePlayerTopBar({
    super.key,
    required this.title,
    required this.liveBadgeText,
    required this.showLiveMeta,
    required this.isMacOS,
    required this.needsTrafficLightInset,
    required this.backButton,
    this.debugButton,
  });

  @override
  Widget build(BuildContext context) {
    final leftInset = needsTrafficLightInset ? 72.0 : 0.0;
    final topPadding = needsTrafficLightInset ? 12.0 : 6.0;
    final topBarContentHeight = isMacOS ? 30.0 : 36.0;
    // Size the strip for the taller windowed layout so the back button is
    // never clipped while [needsTrafficLightInset] swaps.
    final topBarDragHeight = (isMacOS ? 12.0 : 6.0) + topBarContentHeight;
    final isWindowsStyle = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux);

    return SafeArea(
      child: SizedBox(
        height: topBarDragHeight,
        child: Stack(
          children: [
            const Positioned.fill(
              child: DragToMoveArea(child: SizedBox.expand()),
            ),
            Positioned(
              top: topPadding,
              left: 16,
              right: 16,
              height: topBarContentHeight,
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        SizedBox(width: leftInset),
                        backButton,
                        if (showLiveMeta) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            key: const ValueKey('live-status-badge'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: g2Decoration(
                              color: const Color(0xFF3B82F6),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              liveBadgeText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  WindowCaptionPinButton(
                    key: const ValueKey('live-window-caption-pin-button'),
                    brightness: Brightness.dark,
                    compact: isWindowsStyle,
                    buttonSize: isMacOS ? 30 : 34,
                    iconSize: isWindowsStyle || isMacOS ? 16 : 18,
                    borderRadius: playerTopBarActionBorderRadius,
                  ),
                  if (debugButton != null) ...[
                    const SizedBox(width: 4),
                    debugButton!,
                  ],
                  const SizedBox(width: 8),
                  const PlayerWindowCaptionControls(
                    keyPrefix: 'live-window',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
