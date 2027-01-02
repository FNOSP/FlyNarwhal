import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/entities/media_type.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../shared/dialogs/app_dialog.dart';

import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart' hide DragToMoveArea;

import '../../../core/window/player_shutdown.dart';
import '../../../core/config/native_composition_config.dart';
import '../../../core/network/api_result.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/window/desktop_display_service.dart';
import '../../../core/window/main_window_persistence_guard.dart';
import '../../../core/window/window_geometry.dart';
import '../../../data/models/episode_list_response.dart';
import '../../../data/models/cloud_storage_type.dart';
import '../../../data/models/media_request_models.dart';
import '../../../data/models/player_models.dart';
import '../../../data/models/movie_detail_models.dart';
import '../../../data/models/fly_narwhal/danmaku.dart';
import '../../../data/storage/shortcut_settings_store.dart';
import '../../../data/utils/fn_data_convertor.dart';
import '../../../core/utils/app_fonts.dart';
import '../../../core/utils/log/app_talker.dart';
import '../../../tooling/driver_test_mode.dart';
import '../../../core/network/ssl/player_ssl_trust.dart';
import '../../../providers/file_providers.dart';
import '../../../providers/danmaku_controller.dart';
import '../../../providers/episode_analysis_controller.dart';
import '../../../providers/fly_narwhal_server_capabilities.dart';
import '../../../providers/fly_narwhal_client_auth.dart';
import '../../../providers/providers.dart';
import '../../../providers/thumbnail/player_thumbnail_controller.dart';
import '../../../providers/quark_cdn_range_providers.dart';
import '../../../providers/smart_skip_settings_controller.dart';
import '../../../providers/skip_switches_controller.dart';
import '../../../services/watch_time_tracker.dart';
import 'controllers/intro_skip_controller.dart';
import 'controllers/intro_skip_state.dart';
import 'controllers/player_seek_executor.dart';
import 'models/player_seek_origin.dart';
import 'models/player_skip_action.dart';
import 'models/resolved_skip_segments.dart';
import 'services/skip_segment_resolver.dart';
import 'services/direct_link_audio_track_resolver.dart';
import 'services/direct_link_subtitle_track_resolver.dart';
import 'services/local_playback_track_service.dart';
import 'services/hls_subtitle_repository.dart';
import 'services/player_instance_context_service.dart';
import 'services/play_record_request_builder.dart';
import 'controllers/desktop_pseudo_fullscreen_controller.dart';
import 'controllers/pip_window_mode_controller.dart';
import 'controllers/player_window_aspect_ratio_controller.dart';
import 'controllers/player_manager.dart';
import 'viewmodels/media_playback_view_model.dart';
import 'controllers/player_overlay_controller.dart';
import 'controllers/player_session_coordinator.dart';
import 'controllers/playback_cache_budget.dart';
import 'controllers/low_bandwidth_suggestion_policy.dart';
import 'controllers/strm_playback.dart';
import 'controllers/playback_source_controller.dart';
import 'services/player_service.dart';
import 'services/native_composition_options.dart';
import 'services/playback_composition_session.dart';
import 'services/playback_overlay_bridge.dart';
import 'widgets/player_video_surface.dart';
import 'utils/player_volume_helper.dart';
import 'viewmodels/player_view_model.dart';
import 'widgets/episode_selection_flyout.dart';
import 'widgets/cloud_playback_widgets.dart';
import 'widgets/strm_play_tips_flyout.dart';
import 'widgets/player_danmaku_overlay.dart';
import 'widgets/danmaku_settings_flyout.dart';
import 'widgets/player_subtitle_overlay.dart';
import 'widgets/strm_stall_indicator.dart';
import 'widgets/video_player_progress_bar.dart';
import 'widgets/speed_control_flyout.dart';
import 'widgets/quality_control_flyout.dart';
import 'widgets/volume_control.dart';
import 'widgets/fullscreen_control.dart';
import 'widgets/next_episode_preview_flyout.dart';
import 'widgets/player_action_button.dart';
import 'widgets/player_settings_menu.dart';
import 'widgets/skip_intro_prompt.dart';
import 'widgets/skip_outro_prompt.dart';
import 'widgets/playback_end_overlay.dart';
import 'widgets/playback_debug_overlay.dart';
import 'widgets/low_bandwidth_quality_toast.dart';
import 'widgets/playback_details_morph.dart';
import 'widgets/playback_details_overlay.dart';
import 'widgets/playback_details_glass_warm_up.dart';
import 'widgets/frosted_playback_details.dart';
import 'widgets/native_blur_preview_backdrop.dart';
import 'widgets/native_underlay_background.dart';
import 'widgets/subtitle_control_flyout.dart';
import 'widgets/subtitle_search_dialog.dart';
import '../../shared/local_subtitle_upload.dart';
import '../../shared/nas/add_nas_subtitle_dialog.dart';
import '../../shared/toast.dart';
import '../../shared/window_caption.dart';

enum _PlaybackIndicatorType { play, pause }

class PlayerScreen extends ConsumerStatefulWidget {
  final String guid;
  final String? mediaGuid;
  final String? audioGuid;
  final String? subtitleGuid;
  final int? initialPositionMs;

  /// Local downloaded-file playback mode: opens [localPath] directly instead
  /// of negotiating an online playback session. Server-backed capabilities
  /// (skip points, progress, online subtitle search/download, danmaku
  /// fallback) stay available when the servers are reachable and the item
  /// metadata can be resolved.
  final String? localPath;
  final String? localDanmakuFile;
  final String? localDanmakuRequestJson;

  const PlayerScreen({
    super.key,
    required this.guid,
    this.mediaGuid,
    this.audioGuid,
    this.subtitleGuid,
    this.initialPositionMs,
    this.localPath,
    this.localDanmakuFile,
    this.localDanmakuRequestJson,
  });

  const PlayerScreen.local({
    super.key,
    required String path,
    String? itemGuid,
    this.mediaGuid,
    String? danmakuFile,
    String? danmakuRequestJson,
  }) : guid = itemGuid ?? 'local',
       audioGuid = null,
       subtitleGuid = null,
       initialPositionMs = null,
       localPath = path,
       localDanmakuFile = danmakuFile,
       localDanmakuRequestJson = danmakuRequestJson;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen>
    with TickerProviderStateMixin, WindowListener {
  AppLocalizations get _l10n => AppLocalizations.of(context);

  static const int _controlFlyoutOffset = 15;
  static const double _trailingControlSpacing = 12;
  static const Duration _playbackIndicatorVisibleDuration = Duration(
    milliseconds: 200,
  );
  static const Duration _playbackIndicatorExitDuration = Duration(
    milliseconds: 300,
  );
  static const Duration _hlsSubtitleInitTimeout = Duration(seconds: 5);
  static const Duration _directLinkEmbeddedSubtitleTracksTimeout = Duration(
    seconds: 3,
  );
  static const Duration _directLinkEmbeddedAudioTracksTimeout = Duration(
    seconds: 3,
  );
  static const String _defaultMpvSubtitleFontSize = '60';
  // Subtitles used to sit 22/720 of the screen height above the bottom edge
  // (mpv's default converted-subtitle margin). Margins are now cleared so the
  // position slider spans the full height, and this keeps the pre-adjustment
  // default placement for tracks the slider does not drive.
  static const double _defaultMpvSubtitleBottomFraction = 22 / 720;

  /// The slider used to map 0.02 to `sub-pos` 98 (mpv's default 100 minus a
  /// 2% line-position offset). Kept as the anchor for the default placement.
  static const double _legacyDefaultVerticalPosition = 0.02;

  /// Typical distance between a PGS/bitmap subtitle's bottom edge and the
  /// bottom of the video frame. mpv only sees the bitmap's authored position,
  /// so this anchors the bitmap slider mapping.
  static const double _bitmapSubtitleAssumedBottomMargin = 12 / 100;

  static const String _defaultMpvCachePauseWait = '1.0';
  static const String _directLinkMpvCachePauseWait = '0.1';
  static const String _defaultMpvCachePause = 'yes';
  static const String _directLinkMpvCachePause = 'no';
  static const String _defaultMpvReadAheadSeconds = '120';
  static const String _directLinkMpvReadAheadSeconds = '120';
  bool _isCachePauseActive = false;

  static const Duration _lowBandwidthSampleInterval = Duration(seconds: 2);
  static const Duration _lowBandwidthSuggestionToastDuration = Duration(
    seconds: 20,
  );
  static const String _lowBandwidthSuggestionToastCategory =
      'low-bandwidth-quality-suggestion';

  Timer? _lowBandwidthMonitorTimer;
  bool _lowBandwidthSampleInFlight = false;
  int _lowBandwidthSampleTickCount = 0;
  // Latched for the whole player page lifetime: once a suggestion has been
  // shown OR the user has switched quality, never suggest again.
  bool _lowBandwidthSuggestionConsumed = false;
  final Stopwatch _lowBandwidthMonitorClock = Stopwatch();
  final LowBandwidthSuggestionPolicy _lowBandwidthPolicy =
      LowBandwidthSuggestionPolicy();
  late final ToastManager _toastManager;

  /// True when playback verification failed because the link cannot keep up
  /// with the original bitrate while data is still arriving (no fatal mpv
  /// error). Callers must keep the direct source open and suggest a lower
  /// quality via toast rather than auto-switching to HLS transcode.
  bool _verifyKeepSourceOpenForLowBandwidth = false;
  bool _isSwitchingFromLowBandwidthToast = false;

  final FocusNode _playerFocusNode = FocusNode(debugLabel: 'player-shortcuts');
  Player? _player;
  Player? _hwdecProbePlayer;
  Future<void>? _hwdecProbeTask;
  int _hwdecProbeGeneration = 0;
  late final PlaybackSourceController _playbackSources =
      PlaybackSourceController(
        createProxy: ({onError}) =>
            ref.read(quarkCdnRangeServiceFactoryProvider)(onError: onError),
        onInvalidate: () => ++_hwdecProbeGeneration,
        releaseConsumers: _releaseHwdecProbe,
      );
  VideoController? _videoController;
  bool _isInitialized = false;
  bool _isLoading = true;
  bool _isPlaying = false;

  /// Plugin composition controller chosen for this session; null keeps the
  /// legacy texture path and never mounts a native host.
  NativeCompositionController? _compositionController;

  /// Media-generation / first-frame coordinator for the native host.
  PlaybackCompositionSession? _compositionSession;

  /// Subtitle and danmaku dispatcher for the native host.
  PlaybackOverlayBridge? _overlayBridge;

  /// Whether a valid first frame has been submitted for the current media
  /// generation. The placeholder covers the surface until this flips.
  bool _nativeFirstFrameReady = false;

  /// Latest color intent pushed to the host; compared to skip redundant
  /// native commands.
  ColorIntent? _lastPushedColorIntent;

  /// Latest danmaku options pushed to the host.
  CompositionOverlayOptions? _lastPushedOverlayOptions;

  /// When the last clock anchor was pushed; the position stream ticks much
  /// faster than the native overlay needs, so pushes are throttled to 250 ms
  /// (state changes and resets force an immediate push).
  DateTime? _lastNativeClockPushAt;
  NativeCompositionHost? _lastCompositionActiveHost;
  // Cached at init so dispose() can flush the watch session without touching
  // `ref` — Riverpod forbids ref access once unmount has started.
  late final WatchTimeTracker _watchTimeTracker;
  bool _isFullscreen = false;
  final _timeline = ValueNotifier((position: 0, buffered: 0));
  int get _currentPosition => _timeline.value.position;
  int get _bufferedPosition => _timeline.value.buffered;
  // The last position this app explicitly seeked to. mpv reports time-pos
  // optimistically (it echoes the requested target before any data is
  // decoded), so a burst of relative seeks that reads player.state.position
  // as its base compounds the optimistic echo and points every seek past
  // where mpv's real playhead is. Relative seeks must anchor on the last
  // commanded target instead.
  int _lastCommandedSeekTarget = 0;
  DateTime? _lastPositionTickAt;
  Timer? _keySeekDebounceTimer;
  int? _pendingKeySeekTarget;
  PlayerSeekOrigin? _pendingKeySeekOrigin;
  DateTime? _keySeekBurstStartedAt;
  static const Duration _keySeekQuietWindow = Duration(milliseconds: 220);
  static const Duration _keySeekReleaseDelay = Duration(milliseconds: 600);
  static const Duration _seekConvergenceCheckDelay = Duration(
    milliseconds: 700,
  );
  int _seekConvergenceToken = 0;
  int _duration = 0;
  double _volume = 1.0;
  double _lastVolumeBeforeMute = 0.0;
  double _speed = 1.0;
  List<QualityResponse> _qualities = [];
  QualityResponse? _currentQuality;
  String _currentResolution = '';
  int? _currentBitrate;
  PlayingInfoCache? _playingInfoCache;
  PlayInfoResponse? _playInfo;
  StreamResponse? _streamInfo;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration>? _bufferSubscription;
  StreamSubscription<Duration>? _durationSubscription;
  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<bool>? _bufferingSubscription;
  StreamSubscription<double>? _rateSubscription;
  StreamSubscription<bool>? _completedSubscription;
  StreamSubscription<Tracks>? _tracksSubscription;
  StreamSubscription<PlayerSkipAction>? _skipActionSubscription;
  StreamSubscription<VideoParams>? _videoParamsSubscription;
  StreamSubscription<List<AudioDevice>>? _audioDeviceSubscription;
  StreamSubscription<PlayerLog>? _audioPassthroughGuardSubscription;

  /// Latest decoded video size reported by the videoParams stream. Cloud
  /// direct-link streams can leave the player state's `width` null even after
  /// frames decode, so playback verification must consult this channel too.
  int _decodedVideoWidth = 0;
  int _decodedVideoHeight = 0;
  void Function()? _removeIntroSkipStateListener;
  late final IntroSkipController _introSkipController;
  IntroSkipState _introSkipState = IntroSkipState.initial();
  late final PlayerSeekExecutor _seekExecutor;
  final SkipSegmentResolver _skipSegmentResolver = const SkipSegmentResolver();
  ResolvedSkipSegments _resolvedSkipSegments = ResolvedSkipSegments.empty();
  NextEpisodeLoadPhase _nextEpisodeLoadPhase = NextEpisodeLoadPhase.idle;
  bool _isSavingSkipConfig = false;
  Timer? _playRecordTimer;
  Timer? _playbackIndicatorTimer;
  late final AnimationController _playbackIndicatorExitController;
  int _lastRecordedPosition = 0;
  bool _hasSetupProviderListeners = false;
  bool _suspendPlaybackTransitionFeedback = true;
  bool _isPlaybackIndicatorVisible = false;
  _PlaybackIndicatorType? _playbackIndicatorType;
  int _loadRequestToken = 0;
  int _hlsSessionToken = 0;
  late String _currentItemGuid;
  String? _currentMediaGuid;
  String? _requestedAudioGuid;
  String? _requestedSubtitleGuid;
  String? _selectedAudioGuid;
  String? _selectedSubtitleGuid;
  List<EpisodeListResponse> _episodeList = [];
  EpisodeListResponse? _currentEpisode;
  EpisodeListResponse? _nextEpisode;
  HlsSubtitleRepository? _hlsSubtitleRepository;
  VoidCallback? _hlsSubtitleTextsListener;
  final ValueNotifier<List<String>> _hlsSubtitleTexts =
      ValueNotifier<List<String>>(const []);
  final ValueNotifier<Duration> _danmakuPosition = ValueNotifier<Duration>(
    Duration.zero,
  );
  int _danmakuResetGeneration = 0;
  bool _useHlsSubtitleOverlay = false;
  // True when the active external subtitle uses absolute positioning
  // (\pos/\move on most events, e.g. danmaku), making sub-pos ineffective.
  bool _isPositionLockedSubtitle = false;
  Map<String, String> _iso6391Map = const {};
  Map<String, String> _iso6392Map = const {};
  bool _showSubtitleSearchDialog = false;
  bool _showAddNasSubtitleDialog = false;
  bool _isUploadingLocalSubtitle = false;
  bool _isSubtitleSwitching = false;
  bool _isDebugOverlayVisible = false;
  bool _isPlaybackDetailsVisible = false;
  MediaTranscodeResponse? _playbackDetailsTranscodeStatus;
  Timer? _playbackDetailsRefreshTimer;
  bool _isFetchingPlaybackDetails = false;
  final PlaybackDetailsMorphController _playbackDetailsMorphController =
      PlaybackDetailsMorphController();
  final GlobalKey _playbackDetailsButtonKey = GlobalKey();
  final GlobalKey _playerVideoSurfaceKey = GlobalKey();
  bool _playbackDetailsAnimClosing = false;
  int _playbackDetailsMorphGeneration = 0;
  List<AudioTrack> _embeddedAudioTracks = const <AudioTrack>[];
  int _audioSwitchToken = 0;
  final DirectLinkAudioTrackResolver _directLinkAudioTrackResolver =
      const DirectLinkAudioTrackResolver();
  List<SubtitleTrack> _embeddedSubtitleTracks = const <SubtitleTrack>[];
  String? _pendingEmbeddedSubtitleGuid;
  SubtitleStream? _pendingEmbeddedSubtitlePrevious;
  int _embeddedSubtitleSwitchToken = 0;
  final DirectLinkSubtitleTrackResolver _directLinkSubtitleTrackResolver =
      const DirectLinkSubtitleTrackResolver();
  final LocalPlaybackTrackService _localTrackService =
      const LocalPlaybackTrackService();
  Set<String>? _localEmbeddedAudioTrackIds;
  Set<String>? _localEmbeddedSubtitleTrackIds;
  bool _localTrackCaptureSealed = false;
  List<AudioTrack> _localCapturedAudioTracks = const <AudioTrack>[];
  List<SubtitleTrack> _localCapturedSubtitleTracks = const <SubtitleTrack>[];
  List<AudioStream> _localEmbeddedAudioStreams = const <AudioStream>[];
  List<SubtitleStream> _localEmbeddedSubtitleStreams = const <SubtitleStream>[];
  List<SubtitleStream> _localSidecarSubtitleStreams = const <SubtitleStream>[];
  List<SubtitleStream> _localServerExternalSubtitles = const <SubtitleStream>[];
  bool _localServerMetadataAvailable = false;
  bool _localDanmakuAvailable = false;
  bool _localDanmakuLoadedLocally = false;
  bool _localDanmakuServerLoading = false;
  bool _localUserSeeked = false;
  bool _localMetadataResumeApplied = false;
  final DesktopPseudoFullscreenController _fullscreenController =
      DesktopPseudoFullscreenController();
  final PipWindowModeController _pipController = PipWindowModeController();
  final PlayerWindowAspectRatioController _windowAspectRatioController =
      PlayerWindowAspectRatioController();
  String _windowAspectRatio = PlayerWindowAspectRatioController.autoSetting;
  // Web-style forced display aspect ratio ("default", "4:3", "16:9", "21:9").
  String _videoFillMode = 'default';
  bool _isForceH264 = false;
  bool _isForceSdrColor = false;
  // Quark direct-link transport: fetch the raw CDN link through the local range
  // proxy (分片直连) instead of letting mpv open the NAS /media/range link.
  bool _isDirectLinkCdnRange = true;
  // mpv hwdec decode mode: 'auto' | 'no' | 'auto-copy' | <concrete hwdec api>.
  String _decodeMode = 'auto';
  // Compressed audio passthrough (S/PDIF / HDMI): hand the original bitstream
  // (AC3/EAC3/DTS/DTS-HD/TrueHD) to an external receiver instead of decoding.
  bool _isAudioPassthrough = false;
  // Audio output devices enumerated by mpv, and the selected device name.
  List<AudioDevice> _audioDevices = const [];
  String _audioOutputDeviceName = 'auto';
  // Hardware decoders shown in the 指定硬件解码器 menu. Initialized with the
  // platform's known candidates so the menu is never empty, then refined by
  // the background probe once a file is loaded.
  late List<HwdecOption> _availableHwdec;
  bool _hwdecProbeDone = false;
  late final EpisodeAnalysisController _episodeAnalysisController;
  bool _isPipMode = false;
  bool _isPipHovered = false;
  bool _isPipTransitioning = false;
  Timer? _pipBoundsSaveTimer;
  Timer? _pipIdleTimer;
  // Cloud-storage (网盘) playback: error-guide dialog shown when direct-link
  // playback fails, offering quality / play-mode switches.
  bool _missingStrmLink = false;
  bool _cloudPlaybackErrorVisible = false;
  // Whether the currently visible cloud playback error dialog is for a NAS
  // proxy session (true) or a direct-link session (false). This determines the
  // available actions (retry, switch to 网盘直连播放, etc.).
  bool _cloudPlaybackErrorIsProxy = false;
  // Remote cloud containers (e.g. a 24 GB 4K MKV over the NAS proxy) can take
  // far longer to open than local files; verification gets a longer window.
  static const Duration _cloudDirectVerifyTimeout = Duration(seconds: 20);

  /// Opening a large local file directly (e.g. a 4K HEVC remux) can take well
  /// past a few seconds before mpv reports a duration, so the verification
  /// window is generous enough to avoid a needless HLS transcode fallback.
  static const Duration _localDirectVerifyTimeout = Duration(seconds: 30);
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
  Timer? _playerWindowSizeSaveTimer;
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
  bool? _lastMacOSWindowButtonsVisibility;
  bool? _pendingMacOSWindowButtonsVisibility;
  bool _pendingMacOSWindowButtonsForce = false;
  bool _macOSWindowButtonsSyncQueued = false;
  // Session-scoped temporary disable of the smart skip feature. Set when the
  // FlyNarwhal server is not fully configured, or when the intro/outro analysis
  // request fails; cleared as soon as a re-enable attempt succeeds. This is
  // deliberately NOT persisted (per user decision: temporary for this session).
  bool _sessionSmartSkipDisabled = false;
  static const Duration _pipIdleHideDuration = Duration(seconds: 3);

  PlayerOverlayController get _overlayController =>
      ref.read(playerOverlayControllerProvider.notifier);

  PlayerSessionCoordinator get _sessionCoordinator =>
      ref.read(playerSessionCoordinatorProvider);

  @override
  void initState() {
    super.initState();
    _watchTimeTracker = ref.read(watchTimeTrackerProvider);
    // Cache the notifier now so dispose-time cleanup never touches `ref`.
    _toastManager = ref.read(toastManagerProvider.notifier);
    // Watch time is scoped by the logged-in user's guid. The home page is the
    // usual place that loads it, but a player opened straight from a deep link
    // never mounts home, so make sure it resolves here before playback
    // reports any time (otherwise it would land in the logged-out scope).
    // Deferred: loadUserInfo flips provider state, which must not happen
    // during initState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(userInfoProvider.notifier).loadUserInfo());
    });
    // Start with an empty list until device-level hwdec support is resolved.
    _availableHwdec = const [];
    // Subtitle language labels are language-dependent; reload them on a switch.
    ref.listenManual(settingsProvider.select((s) => s.language), (
      previous,
      next,
    ) {
      if (previous != next) {
        unawaited(_ensureSubtitleLanguageMapsLoaded(force: true));
        // Re-push the mpv subtitle font so an open session picks up the new
        // script's font family instead of keeping the old one.
        unawaited(
          _applySubtitleSettingsToMpv(ref.read(subtitleSettingsProvider)),
        );
      }
    });
    _episodeAnalysisController = ref.read(
      episodeAnalysisControllerProvider.notifier,
    );
    _introSkipController = IntroSkipController();
    _removeIntroSkipStateListener = _introSkipController.addListener((state) {
      _introSkipState = state;
      if (mounted) setState(() {});
    });
    _skipActionSubscription = _introSkipController.actions.listen(
      _handleSkipAction,
    );
    _seekExecutor = _createSeekExecutor();
    if (_isDesktopPlatform()) {
      windowManager.addListener(this);
      unawaited(_syncFullscreenState());
      unawaited(_captureWindowSession());
    }
    _playbackIndicatorExitController =
        AnimationController(
          vsync: this,
          duration: _playbackIndicatorExitDuration,
        )..addStatusListener((status) {
          if (status != AnimationStatus.completed || !mounted) {
            return;
          }
          setState(() => _isPlaybackIndicatorVisible = false);
          _playbackIndicatorExitController.value = 0;
        });
    _syncPlaybackTargetsFromWidget();
    _restoreAutoPlaySetting();
    _windowAspectRatio = ref
        .read(playerSettingsManagerProvider)
        .getWindowAspectRatio();
    _videoFillMode = ref
        .read(playerSettingsManagerProvider)
        .getVideoFillMode(widget.guid);
    final settingsManager = ref.read(playerSettingsManagerProvider);
    _isForceH264 = settingsManager.getForceH264();
    _isForceSdrColor = settingsManager.getForceSdrColor();
    _isDirectLinkCdnRange = settingsManager.getDirectLinkCdnRange();
    _decodeMode = settingsManager.getDecodeMode();
    _isAudioPassthrough = settingsManager.getAudioPassthrough();
    _audioOutputDeviceName = settingsManager.getAudioOutputDevice();
    _sessionCoordinator.forceH264 = _isForceH264;
    _sessionCoordinator.forceSdrColor = _isForceSdrColor;
    unawaited(_ensureSubtitleLanguageMapsLoaded());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_initializePlayerSession());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isMacOS) {
        return;
      }
      final overlayVisible = ref
          .read(playerOverlayControllerProvider)
          .isUiVisible;
      _scheduleMacOSWindowButtonsSync(visible: overlayVisible, force: true);
    });
  }

  @override
  void didUpdateWidget(covariant PlayerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final routeArgsChanged =
        oldWidget.guid != widget.guid ||
        oldWidget.mediaGuid != widget.mediaGuid ||
        oldWidget.audioGuid != widget.audioGuid ||
        oldWidget.subtitleGuid != widget.subtitleGuid ||
        oldWidget.initialPositionMs != widget.initialPositionMs;
    if (!routeArgsChanged) return;

    final shouldReload =
        widget.guid != _currentItemGuid ||
        widget.mediaGuid != _currentMediaGuid ||
        widget.audioGuid != _requestedAudioGuid ||
        widget.subtitleGuid != _requestedSubtitleGuid;
    if (!shouldReload) return;

    unawaited(
      _switchPlaybackTarget(
        guid: widget.guid,
        mediaGuid: widget.mediaGuid,
        audioGuid: widget.audioGuid,
        subtitleGuid: widget.subtitleGuid,
      ),
    );
  }

  Future<void> _initializePlayer() async {
    if (!mounted) return;
    final player = PlayerShutdown.create(
      const PlayerConfiguration(libass: true),
    );
    if (player == null) return;
    _player = player;
    try {
      await _applyDefaultMpvSubtitleSettings(player);
    } catch (_) {
      // Disposal can finish while mpv is still initializing its properties.
      if (!mounted || !identical(_player, player)) return;
      rethrow;
    }
    if (!mounted || !identical(_player, player)) return;
    await _applyDecodeMode(player);
    if (!mounted || !identical(_player, player)) return;
    await _applyAudioOutputDevice(player);
    if (!mounted || !identical(_player, player)) return;
    // Let the composition controller create the only VideoController for this
    // Player. Constructing a plain VideoController first would schedule a
    // legacy TextureHW render context on the post-frame callback and race the
    // native composition host for the mpv core's single render context.
    _prepareNativeComposition(
      player,
      videoControllerConfiguration: VideoControllerConfiguration(
        hwdec: _decodeMode,
      ),
    );
    _videoController =
        _compositionController?.videoController ??
        VideoController(
          player,
          configuration: VideoControllerConfiguration(hwdec: _decodeMode),
        );
    if (useBlendedPlaybackDetailsGlass) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !identical(_player, player)) return;
        unawaited(PlaybackDetailsGlassWarmUp.warmUp());
      });
    }
    _setupPlayerPlaybackListener();
    _setupPlayerPositionListener();
    _setupPlayerBufferListener();
    _setupPlayerOverlaySyncListeners();
    if (kDriverTestMode) {
      driverProbeHandlers['nativeOverlay'] = _handleNativeOverlayProbe;
    }
    _setupPlayerDurationListener();
    _setupPlayerCompletedListener();
    _setupVideoParamsListener();
    _setupPlayerAudioDeviceListener();
    _setupProviderListeners();
    _setupAudioPassthroughGuard();

    await _loadAndPlayMedia();
    if (!mounted || !identical(_player, player)) return;
    // Enable passthrough only after the first open has succeeded. mpv aborts the
    // whole playback when a forced audio device rejects bitstream passthrough
    // while it sets up the audio output for the initial open, which left the
    // video frozen on its first frame. A change made after playback started is
    // applied without aborting the stream.
    await _applyAudioPassthrough(player);
    if (mounted && identical(_player, player)) {
      _playerFocusNode.requestFocus();
    }
  }

  // Resolve supported hwdec APIs before player startup so an old persisted
  // concrete decoder never gets applied on unsupported hardware.
  Future<void> _initializePlayerSession() async {
    await _restoreSupportedHwdecState();
    if (!mounted) return;
    await _initializePlayer();
  }

  /// Chooses the video output host for this player session.
  ///
  /// The decision is made once per player, before any media is opened and
  /// before the shared [VideoController] starts its texture output, so one
  /// Player never drives two renderers. Unsupported platforms and `off` leave
  /// the composition fields null and keep the existing texture path untouched.
  void _prepareNativeComposition(
    Player player, {
    required VideoControllerConfiguration videoControllerConfiguration,
  }) {
    final rawPref = ref
        .read(playerSettingsManagerProvider)
        .getNativeCompositionModeRaw();
    final runtimeMode = NativeCompositionMode.tryParse(rawPref);
    final mode = resolveNativeCompositionMode(runtimePreference: runtimeMode);
    if (mode == NativeCompositionMode.off) {
      // Texture path only: no composition controller, session, bridge, or
      // native host.
      return;
    }
    final NativeCompositionController controller;
    try {
      // Creates the single VideoController for this player and starts the
      // `prepare` handshake synchronously; the native host owns the only
      // video output.
      controller = NativeCompositionController.create(
        player,
        options: optionsForNativeCompositionMode(mode),
        videoControllerConfiguration: videoControllerConfiguration,
      );
    } catch (error, stackTrace) {
      AppTalker.warning(
        'Player',
        'native composition controller unavailable: $error',
      );
      AppTalker.instance.handle(error, stackTrace);
      return;
    }
    _compositionController = controller;
    final session = PlaybackCompositionSession(controller: controller);
    _compositionSession = session;
    _overlayBridge = PlaybackOverlayBridge(
      controller: controller,
      resetTimeline: (reason, {required int targetUs}) =>
          session.resetTimeline(reason, targetUs: targetUs),
    );
    // Release is registered before any media open so an exit while the host
    // is still preparing drains the native binding with the Player. Capture
    // the session instance: dispose() clears the field before the hook may
    // run, and the hook must still drain the same session.
    PlayerShutdown.addReleaseHook(player, session.dispose);
    session.events.listen(_onCompositionSessionEvent);
    _lastCompositionActiveHost = controller.activeHost;
    controller.status.addListener(_onNativeCompositionStatusChanged);
    _pushNativeColorIntent();
    AppTalker.info(
      'Player',
      'native composition enabled: mode=${mode.name} host=${controller.hostId}',
    );
  }

  void _onCompositionSessionEvent(PlaybackCompositionSessionEvent event) {
    if (!mounted) return;
    final status = event.status;
    if (status != null) {
      final requested = status.requestedRenderer ?? '-';
      final active = status.activeRenderer ?? '-';
      AppTalker.info(
        'Player',
        'native composition status=${status.state.name} '
            'native=${status.nativeReady} '
            'renderer=$requested->$active '
            'fallback=${status.fallbackReason ?? '-'}',
      );
      return;
    }
    final result = event.result;
    if (result == null) return;
    AppTalker.info(
      'Player',
      'native first frame: gen=${result.generation} '
          'outcome=${result.firstFrame.outcome.name} '
          'evidence=${result.firstFrame.evidence.name} '
          'current=${result.isCurrentGeneration}',
    );
  }

  /// Whether the native composition controller owns video output for this
  /// session.
  bool get _isNativeCompositionActive => _compositionController != null;

  /// Whether the native host currently owns overlay drawing (danmaku/subtitles).
  /// False when there is no composition controller or it fell back to texture,
  /// so the Flutter overlays must take over without double-drawing.
  bool get _isNativeOverlayActive =>
      _compositionController?.activeHost == NativeCompositionHost.native;

  void _onNativeCompositionStatusChanged() {
    final controller = _compositionController;
    if (controller == null || !mounted) return;
    final host = controller.activeHost;
    if (host == _lastCompositionActiveHost) return;
    final previous = _lastCompositionActiveHost;
    _lastCompositionActiveHost = host;
    setState(() => _danmakuResetGeneration++);
    _pushNativeSubtitleSnapshot();
    if (host == NativeCompositionHost.native) {
      _lastPushedOverlayOptions = null;
      final position = _currentClockPosition();
      _resetNativeTimeline(
        targetUs: position.inMicroseconds,
        reason: 'hostSwitch',
      );
      _pushNativeDanmakuProgress(position);
    } else if (previous == NativeCompositionHost.native) {
      // Clear the native danmaku queue so it never draws over/under texture.
      final bridge = _overlayBridge;
      if (bridge != null) {
        bridge.pushOptions(
          settings: ref.read(danmakuControllerProvider).settings,
          fontFamily: AppFonts.primaryFor(
            ref.read(settingsProvider.select((s) => s.language)),
          ),
          playbackRate: _speed,
          visible: false,
        );
      }
      _lastPushedOverlayOptions = null;
      _danmakuPosition.value = _currentClockPosition();
    }
  }

  Duration _currentClockPosition() =>
      _player?.state.position ?? _danmakuPosition.value;

  /// Starts a composition media generation for the media about to be loaded.
  ///
  /// No-op for the texture path: the legacy overlays and first-frame
  /// behavior stay exactly as they were.
  Future<void> _beginCompositionMedia({
    required int requestToken,
    bool openPaused = false,
  }) async {
    final session = _compositionSession;
    if (session == null || !_isNativeCompositionActive) return;
    final generation = session.beginMedia(
      PlaybackCompositionMediaRequest(
        requestToken: requestToken,
        openPaused: openPaused,
      ),
    );
    _nativeFirstFrameReady = false;
    _invalidateNativeDanmakuListCache();
    _lastPushedOverlayOptions = null;
    if (mounted) setState(() {});
    // A paused open can produce its only frame before the host attaches.
    final ready = await session.waitForReady();
    if (!mounted ||
        !identical(session, _compositionSession) ||
        !session.isCurrentGeneration(generation)) {
      throw const PlaybackSourceSuperseded();
    }
    if (!ready.isNativeReady) {
      setState(() => _nativeFirstFrameReady = true);
      return;
    }
    // Quality switches and reopens do not run the initial resume flow.
    unawaited(_revealNativeFirstFrame(session, generation));
  }

  Future<void> _revealNativeFirstFrame(
    PlaybackCompositionSession session,
    int generation,
  ) async {
    final result = await session.waitForFirstFrame(generation);
    if (!mounted || !identical(session, _compositionSession)) return;
    if (!session.isCurrentGeneration(generation)) return;
    if (!result.canRevealSurface) return;
    if (_nativeFirstFrameReady) return;
    setState(() => _nativeFirstFrameReady = true);
    _pushNativeSubtitleSnapshot();
  }

  /// Waits for one first frame of the current native media generation and
  /// reports non-submission separately from the surface watcher.
  ///
  /// Returns null when the host is not native-ready (texture fallback,
  /// unavailable, or a readiness timeout); the legacy texture path then runs
  /// unchanged and never waits on a native host that will not produce a frame.
  Future<PlaybackCompositionSessionResult?>
  _waitForNativeFirstFrameIfActive() async {
    final session = _compositionSession;
    if (session == null || !_isNativeCompositionActive) return null;
    final ready = await session.waitForReady();
    if (!mounted) return null;
    if (!ready.isNativeReady) {
      AppTalker.warning(
        'Player',
        'native composition not ready (${ready.outcome.name}): '
            '${ready.reason ?? 'unknown'}',
      );
      return null;
    }
    final generation = session.mediaGeneration;
    final result = await session.waitForFirstFrame(generation);
    if (!mounted || !session.isCurrentGeneration(generation)) return null;
    if (result.firstFrame.outcome !=
        NativeCompositionFirstFrameOutcome.submitted) {
      AppTalker.warning(
        'Player',
        'native first frame not submitted: '
            '${result.firstFrame.outcome.name} '
            '${result.firstFrame.reason ?? ''}',
      );
      return result;
    }
    _nativeFirstFrameReady = true;
    if (mounted) setState(() {});
    return result;
  }

  /// Pushes the current color intent (force SDR, PiP, display policy) to the
  /// host. PiP v1 always forces SDR.
  void _pushNativeColorIntent() {
    final controller = _compositionController;
    if (controller == null) return;
    final forceSdr = _isForceSdrColor || _isPipMode;
    final intent = ColorIntent(
      range: forceSdr
          ? NativeCompositionColorRange.forceSdr
          : NativeCompositionColorRange.auto,
      forceSdr: forceSdr,
    );
    if (intent == _lastPushedColorIntent) return;
    _lastPushedColorIntent = intent;
    controller.setColorIntent(intent);
  }

  /// Pushes a subtitle snapshot to the native text layer.
  ///
  /// Called from the existing subtitle consumers (HLS visibleTexts listener,
  /// subtitle settings change, media load) so the native overlay and the
  /// Flutter overlay never both draw the same lines.
  void _pushNativeSubtitleSnapshot() {
    final bridge = _overlayBridge;
    if (bridge == null || _compositionController == null) return;
    final subtitleSettings = ref.read(subtitleSettingsProvider);
    final fontFamily = AppFonts.primaryFor(
      ref.read(settingsProvider.select((s) => s.language)),
    );
    final screenHeight = mounted ? MediaQuery.sizeOf(context).height : 720.0;
    final owner = resolveNativeSubtitleOwner(
      useHlsSubtitleOverlay: _useHlsSubtitleOverlay,
      isNativeHost: _isNativeOverlayActive,
      visible: _isInitialized,
    );
    final lines = _hlsSubtitleTexts.value;
    bridge.pushSubtitle(
      owner: owner,
      lines: lines,
      settings: subtitleSettings,
      screenHeight: screenHeight,
      fontFamily: fontFamily,
    );
  }

  /// Pushes overlay options and the current danmaku window to the host.
  void _pushNativeDanmakuProgress(Duration position) {
    final bridge = _overlayBridge;
    if (!mounted || bridge == null || !_isNativeOverlayActive) return;
    final state = ref.read(danmakuControllerProvider);
    final fontFamily = AppFonts.primaryFor(
      ref.read(settingsProvider.select((s) => s.language)),
    );
    final overlayVisible = state.isVisible && _isInitialized;
    bridge.handleDanmakuVisibilityChanged(
      visible: overlayVisible,
      position: position,
    );
    _syncNativeDanmakuListIfChanged(bridge, state.danmakuList, position);
    final options = overlayOptionsForDanmakuSettings(
      settings: state.settings,
      fontFamily: fontFamily,
      playbackRate: _speed,
      visible: overlayVisible,
    );
    if (options != _lastPushedOverlayOptions) {
      _lastPushedOverlayOptions = options;
      bridge.pushOptionsForState(
        settings: state.settings,
        fontFamily: fontFamily,
        playbackRate: _speed,
        visible: overlayVisible,
      );
    }
    bridge.pushNextDanmakuBatch(position: position, visible: overlayVisible);
  }

  List<Danmaku>? _lastNativeDanmakuList;

  /// Feeds the danmaku list into the native window source whenever the
  /// controller publishes a new list (load, local file/cache, clear, switch).
  void _syncNativeDanmakuListIfChanged(
    PlaybackOverlayBridge bridge,
    List<Danmaku> list,
    Duration position,
  ) {
    if (identical(list, _lastNativeDanmakuList) &&
        list.length == bridge.danmakuSource.length) {
      return;
    }
    _lastNativeDanmakuList = list;
    bridge.setDanmakuList(list, positionUs: position.inMicroseconds);
    if (_isNativeOverlayActive) {
      // Unified timeline reset: clear on-screen/queued items and replay the
      // last 500 ms window, matching setDanmakuList on the Flutter path.
      _resetNativeTimeline(
        targetUs: position.inMicroseconds,
        reason: 'danmakuListChanged',
      );
    }
  }

  void _invalidateNativeDanmakuListCache() {
    _lastNativeDanmakuList = null;
  }

  /// Pushes the current clock anchor to the native overlay timeline.
  void _pushNativeClock(Duration position, {bool force = false}) {
    final bridge = _overlayBridge;
    if (bridge == null || _compositionController == null) return;
    final now = DateTime.now();
    if (!force &&
        _lastNativeClockPushAt != null &&
        now.difference(_lastNativeClockPushAt!) <
            const Duration(milliseconds: 250)) {
      return;
    }
    _lastNativeClockPushAt = now;
    final player = _player;
    bridge.pushClock(
      position: position,
      rate: _speed,
      playing:
          (player?.state.playing ?? _isPlaying) &&
          _isInitialized &&
          !_isLoading,
      buffering: player?.state.buffering ?? false,
    );
  }

  /// Resets the native subtitle/danmaku timeline after a seek or media switch.
  ///
  /// The native plugin drops stale scheduled cues and restarts its overlay
  /// timeline at [targetUs] (or the current position when null), without
  /// rebuilding the renderer. The danmaku list itself is NOT re-fed here.
  void _resetNativeTimeline({required int? targetUs, String reason = 'seek'}) {
    final bridge = _overlayBridge;
    if (bridge == null || !_isNativeOverlayActive) return;
    final target = targetUs ?? _currentClockPosition().inMicroseconds;
    bridge.onTimelineReset(targetUs: target, reason: reason);
    final position = Duration(microseconds: target);
    _pushNativeClock(position, force: true);
    _pushNativeDanmakuProgress(position);
  }

  void _setupPlayerOverlaySyncListeners() {
    _bufferingSubscription?.cancel();
    _rateSubscription?.cancel();
    final player = _player;
    if (player == null) return;
    _bufferingSubscription = player.stream.buffering.listen((buffering) {
      _pushNativeClock(_currentClockPosition(), force: true);
    });
    _rateSubscription = player.stream.rate.listen((rate) {
      if (!mounted || (_speed - rate).abs() < 0.0001) return;
      _handlePlaybackRateChanged(rate);
    });
  }

  void _handlePlaybackRateChanged(double rate) {
    if ((_speed - rate).abs() < 0.0001) return;
    if (mounted) {
      setState(() => _speed = rate);
    } else {
      _speed = rate;
    }
    _lastPushedOverlayOptions = null;
    final position = _currentClockPosition();
    _pushNativeClock(position, force: true);
    _pushNativeDanmakuProgress(position);
  }

  /// Test-only probe (`kDriverTestMode`) for overlay A/B and performance tests.
  Future<Object?> _handleNativeOverlayProbe(
    String command,
    Map<String, Object?> args,
  ) async {
    final controller = _compositionController;
    switch (command) {
      case 'diagnostics':
        final diag = await controller?.overlayDiagnostics(
          resetPerf: args['resetPerf'] == true,
        );
        final bridge = _overlayBridge;
        final state = ref.read(danmakuControllerProvider);
        final status = controller?.status.value;
        final windowsDiag = Platform.isWindows
            ? await WindowsOverlayBridge.instance.getDiagnostics(
                hostId: controller?.hostId,
              )
            : const <String, Object?>{};
        return <String, Object?>{
          'nativeOverlayActive': _isNativeOverlayActive,
          'nativeCompositionActive': _isNativeCompositionActive,
          'textureFallback': controller?.isTextureFallback ?? false,
          'activeHost': controller?.activeHost.name,
          'nativeFirstFrameReady': _nativeFirstFrameReady,
          'overlayUiVisible': ref
              .read(playerOverlayControllerProvider)
              .isUiVisible,
          'isPlaybackEndVisible': _introSkipState.isPlaybackEndVisible,
          'status': status == null
              ? null
              : <String, Object?>{
                  'state': status.state.name,
                  'nativeReady': status.nativeReady,
                  'activeRenderer': status.activeRenderer,
                  'requestedRenderer': status.requestedRenderer,
                  'activeHost': status.activeHost,
                  'graphics': status.graphics,
                  'surfaceFormat': status.surfaceFormat,
                  'outputTransfer': status.outputTransfer,
                  'inputTransfer': status.inputTransfer,
                  'primaries': status.primaries,
                  'colorRevision': status.colorRevision,
                  'overlayOwner': status.overlayOwner,
                  'fallbackReason': status.fallbackReason,
                  'mediaGen': status.mediaGen,
                  'timelineGen': status.timelineGen,
                  'outputEpoch': status.outputEpoch,
                  'lastEventSeq': status.lastEventSeq,
                  'capabilitiesGpuNext': status.capabilities.gpuNext,
                  'capabilitiesPq': status.capabilities.pq,
                  'capabilitiesEvidence': status.capabilities.evidence.name,
                },
          'windowsOverlay': windowsDiag,
          'positionUs': _currentClockPosition().inMicroseconds,
          'danmakuPositionUs': _danmakuPosition.value.inMicroseconds,
          'speed': _speed,
          'playing': _player?.state.playing ?? _isPlaying,
          'buffering': _player?.state.buffering ?? false,
          'isInitialized': _isInitialized,
          'isLoading': _isLoading,
          'danmakuListLength': state.danmakuList.length,
          'danmakuVisible': state.isVisible,
          'source': <String, Object?>{
            'scanIndex': bridge?.danmakuSource.debugScannedIndex,
            'readyQueueLength': bridge?.danmakuSource.debugReadyQueueLength,
            'lastBatchId': bridge?.danmakuSource.debugLastBatchId,
            'lastPositionUs': bridge?.danmakuSource.lastPositionUs,
            'lastGatedPositionUs': bridge?.debugLastGatedPositionUs,
          },
          'seenDanmakuIds': controller?.danmakuSeenIdCountForDiagnostics,
          'settings': <String, Object?>{
            'area': state.settings.area,
            'opacity': state.settings.opacity,
            'fontSizeScale': state.settings.fontSizeScale,
            'speed': state.settings.speed,
            'syncPlaybackSpeed': state.settings.syncPlaybackSpeed,
            'debugEnabled': state.settings.debugEnabled,
          },
          'diagnostics': diag,
        };
      case 'getMpvProps':
        final platform = _player?.platform;
        final keys = (args['keys'] is List)
            ? (args['keys'] as List).map((e) => e.toString()).toList()
            : const <String>[];
        final values = <String, Object?>{};
        if (platform is NativePlayer) {
          for (final key in keys) {
            try {
              values[key] = await platform.getProperty(key);
            } catch (e) {
              values[key] = 'ERR:$e';
            }
          }
        }
        return <String, Object?>{
          'hasNativePlayer': platform is NativePlayer,
          'values': values,
          'textureVideoControllerId':
              controller?.textureFallbackVideoController.value?.id.value,
        };
      case 'setMpvProps':
        final platform = _player?.platform;
        final props = args['props'] is Map
            ? Map<String, String>.from(
                (args['props'] as Map).map(
                  (k, v) => MapEntry(k.toString(), v.toString()),
                ),
              )
            : <String, String>{};
        final results = <String, Object?>{};
        if (platform is NativePlayer) {
          for (final entry in props.entries) {
            try {
              await platform.setProperty(entry.key, entry.value);
              results[entry.key] = 'ok';
            } catch (e) {
              results[entry.key] = 'ERR:$e';
            }
          }
        }
        return <String, Object?>{'results': results};
      case 'openMedia':
        final path = args['path'] as String?;
        if (_player == null || path == null) {
          return <String, Object?>{'opened': false};
        }
        await _player!.open(Media(path), play: true);
        return <String, Object?>{'opened': true, 'path': path};
      case 'setSettings':
        final notifier = ref.read(danmakuControllerProvider.notifier);
        if (args['visible'] is bool) {
          notifier.setUserVisibility(args['visible'] as bool);
        }
        if (args['area'] is num) {
          notifier.updateArea((args['area'] as num).toDouble());
        }
        if (args['opacity'] is num) {
          notifier.updateOpacity((args['opacity'] as num).toDouble());
        }
        if (args['fontSizeScale'] is num) {
          notifier.updateFontSizeScale(
            (args['fontSizeScale'] as num).toDouble(),
          );
        }
        if (args['speed'] is num) {
          notifier.updateSpeed((args['speed'] as num).toDouble());
        }
        if (args['syncPlaybackSpeed'] is bool) {
          notifier.updateSyncPlaybackSpeed(args['syncPlaybackSpeed'] as bool);
        }
        if (args['debugEnabled'] is bool) {
          notifier.updateDebugEnabled(args['debugEnabled'] as bool);
        }
        _pushNativeDanmakuProgress(_currentClockPosition());
        return <String, Object?>{'applied': true};
      case 'setRate':
        final rate = (args['rate'] as num).toDouble();
        await _player?.setRate(rate);
        _handlePlaybackRateChanged(rate);
        return <String, Object?>{'rate': _speed};
      case 'replay':
        _replayCurrentEpisode();
        if (args['positionMs'] is num) {
          final positionMs = (args['positionMs'] as num).toInt();
          await _player?.seek(Duration(milliseconds: positionMs));
          _danmakuPosition.value = Duration(milliseconds: positionMs);
          _resetNativeTimeline(
            targetUs: positionMs * 1000,
            reason: 'probeReplay',
          );
        }
        return <String, Object?>{'replayed': true};
      case 'seek':
        final positionMs = (args['positionMs'] as num).toInt();
        await _player?.seek(Duration(milliseconds: positionMs));
        _danmakuPosition.value = Duration(milliseconds: positionMs);
        _resetNativeTimeline(targetUs: positionMs * 1000, reason: 'probeSeek');
        setState(() => _danmakuResetGeneration++);
        return <String, Object?>{'positionMs': positionMs};
      case 'loadDanmakuJson':
        final rawItems = args['items'] is List
            ? args['items'] as List
            : jsonDecode(await File(args['path'] as String).readAsString())
                  as List;
        final list = rawItems.map((raw) {
          final map = Map<String, Object?>.from(raw as Map);
          final timeSec = map['timeMs'] is num
              ? (map['timeMs'] as num).toDouble() / 1000.0
              : (map['time'] as num).toDouble();
          return Danmaku(
            text: map['text'].toString(),
            time: timeSec,
            color: (map['color'] as String?) ?? '#FFFFFF',
            mode: (map['mode'] as num?)?.toInt() ?? 1,
          );
        }).toList();
        ref.read(danmakuControllerProvider.notifier).loadLocalDanmaku(list);
        _pushNativeDanmakuProgress(_currentClockPosition());
        return <String, Object?>{'loaded': list.length};
      case 'showUi':
        _overlayController.showUi(isPlaying: false);
        return <String, Object?>{'applied': true};
      case 'fallbackToTexture':
        controller?.debugFallbackToTexture(
          args['reason'] as String? ?? 'probe',
        );
        return <String, Object?>{'applied': true};
      case 'beginMedia':
        final gen = controller?.beginMedia(
          (args['token'] as num?)?.toInt() ?? 0,
        );
        return <String, Object?>{'mediaGen': gen};
      case 'play':
        await _player?.play();
        return <String, Object?>{'playing': true};
      case 'pause':
        await _player?.pause();
        _pushNativeClock(_currentClockPosition(), force: true);
        return <String, Object?>{'playing': false};
      case 'frameTimings':
        final action = args['action'] as String? ?? 'summary';
        final flutterTimings = jsonDecode(driverFrameTimingsJson(action));
        final overlayPerf = await controller?.overlayDiagnostics(
          resetPerf: action == 'stop',
        );
        return <String, Object?>{
          'flutter': flutterTimings,
          'overlay': overlayPerf,
        };
      case 'windowsDiagnostics':
        if (!Platform.isWindows) {
          return <String, Object?>{'supported': false};
        }
        if (controller == null) {
          return <String, Object?>{'supported': false};
        }
        return <String, Object?>{
          'supported': true,
          'windowsOverlay': await WindowsOverlayBridge.instance.getDiagnostics(
            hostId: controller.hostId,
          ),
          'status': <String, Object?>{
            'state': controller.status.value.state.name,
            'nativeReady': controller.status.value.nativeReady,
            'activeRenderer': controller.status.value.activeRenderer,
            'outputTransfer': controller.status.value.outputTransfer,
            'surfaceFormat': controller.status.value.surfaceFormat,
            'colorRevision': controller.status.value.colorRevision,
          },
        };
      case 'setBlurPreview':
        if (controller == null || !Platform.isWindows) {
          return <String, Object?>{'enabled': false};
        }
        final enabled = args['enabled'] == true;
        final textureId = await WindowsOverlayBridge.instance
            .setBlurPreviewEnabled(hostId: controller.hostId, enabled: enabled);
        return <String, Object?>{
          'enabled': enabled,
          'textureId': textureId,
          'diagnostics': await WindowsOverlayBridge.instance.getDiagnostics(
            hostId: controller.hostId,
          ),
        };
      case 'setColor':
        if (controller == null) return <String, Object?>{'applied': false};
        final rangeRaw = args['range'] as String? ?? 'auto';
        final range = switch (rangeRaw) {
          'forceSdr' => NativeCompositionColorRange.forceSdr,
          'preferHdr' => NativeCompositionColorRange.preferHdr,
          _ => NativeCompositionColorRange.auto,
        };
        final revision = controller.setColorIntent(
          ColorIntent(
            range: range,
            forceSdr: args['forceSdr'] as bool? ?? false,
            sourceTransfer: args['sourceTransfer'] as String?,
            sourcePrimaries: args['sourcePrimaries'] as String?,
          ),
        );
        return <String, Object?>{'applied': true, 'revision': revision};
      case 'setViewport':
        if (controller == null) return <String, Object?>{'applied': false};
        final fitRaw = args['fit'] as String? ?? 'contain';
        final fit = switch (fitRaw) {
          'cover' => NativeCompositionFit.cover,
          'fill' => NativeCompositionFit.fill,
          _ => NativeCompositionFit.contain,
        };
        final revision = controller.setViewport(
          CompositionViewport(
            width: (args['width'] as num?)?.toDouble() ?? 0,
            height: (args['height'] as num?)?.toDouble() ?? 0,
            fit: fit,
            aspectOverride: (args['aspectOverride'] as num?)?.toDouble(),
            safeTop: (args['safeTop'] as num?)?.toDouble() ?? 0,
            safeRight: (args['safeRight'] as num?)?.toDouble() ?? 0,
            safeBottom: (args['safeBottom'] as num?)?.toDouble() ?? 0,
            safeLeft: (args['safeLeft'] as num?)?.toDouble() ?? 0,
          ),
        );
        return <String, Object?>{'applied': true, 'revision': revision};
      case 'pushSubtitle':
        if (controller == null) return <String, Object?>{'applied': false};
        final rawLines = args['lines'] is List
            ? (args['lines'] as List).map((e) => e.toString()).toList()
            : const <String>[];
        final ack = controller.setSubtitle(
          SubtitleSnapshot(
            owner: SubtitleOwner.nativeText,
            trackId: (args['trackId'] as num?)?.toInt() ?? 999,
            fontFamily: args['fontFamily'] as String? ?? 'Microsoft YaHei',
            fontSize: (args['fontSize'] as num?)?.toDouble() ?? 28,
            lineHeight: (args['lineHeight'] as num?)?.toDouble() ?? 1.35,
            bottomInset: (args['bottomInset'] as num?)?.toDouble() ?? 90,
            horizontalInset:
                (args['horizontalInset'] as num?)?.toDouble() ?? 48,
            textColorArgb: (args['colorArgb'] as num?)?.toInt() ?? 0xFFFFFFFF,
            visible: args['visible'] as bool? ?? true,
            lines: rawLines,
          ),
        );
        return <String, Object?>{'applied': true, 'ack': ack.name};
      case 'openDetails':
        if (!mounted) return <String, Object?>{'open': false};
        setState(() => _isPlaybackDetailsVisible = true);
        return <String, Object?>{'open': true};
      case 'closeDetails':
        if (!mounted) return <String, Object?>{'open': false};
        _closePlaybackDetails();
        return <String, Object?>{'open': _isPlaybackDetailsVisible};
      case 'setLiquidGlass':
        final value = args['enabled'] == true;
        await ref
            .read(settingsProvider.notifier)
            .setPlayerDetailsLiquidGlass(value);
        return <String, Object?>{
          'liquidGlass': ref.read(settingsProvider).playerDetailsLiquidGlass,
        };
      default:
        return <String, Object?>{'error': 'unknown command $command'};
    }
  }

  // Keep the settings menu and persisted decode mode aligned with the current
  // machine's confirmed hardware/runtime support.
  Future<void> _restoreSupportedHwdecState() async {
    final settingsManager = ref.read(playerSettingsManagerProvider);
    final savedDecodeMode = _decodeMode;

    try {
      final supportedApis = await ref
          .read(playerInstanceContextServiceProvider)
          .loadSupportedHwdecApis();
      if (!mounted) return;
      final supportedOptions = List<HwdecOption>.unmodifiable(
        supportedApis
            .map((api) => HwdecOption(api: api, label: _hwdecApiLabel(api)))
            .toList(),
      );
      final sanitizedDecodeMode = sanitizePlayerDecodeMode(
        savedDecodeMode,
        supportedApis,
      );

      if (mounted) {
        setState(() {
          _availableHwdec = supportedOptions;
          _decodeMode = sanitizedDecodeMode;
        });
      } else {
        _availableHwdec = supportedOptions;
        _decodeMode = sanitizedDecodeMode;
      }

      if (sanitizedDecodeMode != savedDecodeMode) {
        await settingsManager.setDecodeMode(sanitizedDecodeMode);
      }
    } catch (error, stackTrace) {
      if (!mounted) return;
      AppTalker.warning('Player', 'Failed to resolve hwdec support: $error');
      AppTalker.instance.handle(error, stackTrace);
      _availableHwdec = const [];
      _decodeMode = sanitizePlayerDecodeMode(savedDecodeMode, const []);
      if (_decodeMode != savedDecodeMode) {
        await settingsManager.setDecodeMode(_decodeMode);
      }
    }
  }

  Future<void> _applyDefaultMpvSubtitleSettings(Player player) async {
    final platform = player.platform;
    if (platform is! NativePlayer) {
      return;
    }

    await platform.setProperty('sub-font-size', _defaultMpvSubtitleFontSize);
    if (!mounted || !identical(_player, player)) return;
    // mpv anchors text subtitles above a bottom baseline: `sub-margin-y`
    // (22/720 by default) for converted tracks and the ASS style's MarginV for
    // ASS tracks, and `sub-pos` can only move them further up from there. That
    // baseline kept the lowest slider value from reaching the screen bottom,
    // so clear both before any subtitle loads.
    await platform.setProperty('sub-margin-y', '0');
    if (!mounted || !identical(_player, player)) return;
    // `sub-ass-style-overrides` is not exposed as a runtime property by the
    // bundled mpv 0.36; its older alias `sub-ass-force-style` is.
    await platform.setProperty('sub-ass-force-style', 'MarginV=0');
    if (!mounted || !identical(_player, player)) return;
    await platform.setProperty(
      'sub-pos',
      _mpvSubPosForVerticalPosition(
        _defaultMpvSubtitleBottomFraction,
        isBitmap: false,
      ),
    );
  }

  /// Whether the active subtitle is a bitmap (image) track such as PGS/SUP.
  bool get _isCurrentSubtitleBitmap {
    final subtitle = _playingInfoCache?.currentSubtitleStream;
    if (subtitle == null) return false;
    if (subtitle.isBitmap == 1) return true;
    final format = subtitle.format.toLowerCase();
    if (format == 'sup' || format == 'pgs' || format == 'vobsub') {
      return true;
    }
    final codec = subtitle.codecName.toLowerCase();
    return codec.contains('pgs') ||
        codec.contains('dvd_subtitle') ||
        codec.contains('dvb_subtitle') ||
        codec.contains('xsub');
  }

  /// Converts a [SubtitleSettings.verticalPosition] value (0 = screen bottom,
  /// 1 = top) into mpv's integer `sub-pos` percentage. mpv 0.36 rejects
  /// non-integer strings for this property.
  ///
  /// Text subtitles map linearly to 0..100 (top..bottom). Bitmap subtitles
  /// only move up from their authored position with 0..100; values above 100
  /// push them down until they touch the video's bottom edge. Their mapping
  /// anchors on the authored bottom margin so 0 lands on the bottom edge and
  /// the default position keeps the legacy `sub-pos` 98 placement.
  static String _mpvSubPosForVerticalPosition(
    double verticalPosition, {
    required bool isBitmap,
  }) {
    final value = verticalPosition.clamp(0.0, 1.0).toDouble();
    final double percent;
    if (!isBitmap) {
      percent = (1 - value) * 100;
    } else {
      const margin = _bitmapSubtitleAssumedBottomMargin;
      const defaultPosition = SubtitleSettings.defaultVerticalPosition;
      final defaultGap = margin + _legacyDefaultVerticalPosition;
      final gap = value <= defaultPosition
          ? defaultGap * value / defaultPosition
          : defaultGap +
                (1 - defaultGap) *
                    (value - defaultPosition) /
                    (1 - defaultPosition);
      percent = 100 - 100 * (gap - margin);
    }
    final max = isBitmap ? 150 : 100;
    return percent.round().clamp(0, max).toString();
  }

  /// Applies the user's decode mode to mpv via the [hwdec] property. mpv
  /// re-initializes the video decoder on change, so this takes effect for the
  /// currently playing stream without reopening.
  Future<void> _applyDecodeMode(Player player) async {
    final platform = player.platform;
    if (platform is! NativePlayer) {
      return;
    }
    await platform.setProperty('hwdec', _decodeMode);
  }

  /// Codecs handed to mpv's [audio-spdif]. mpv only passes a track through when
  /// its codec matches one of these, so a transcoded (AAC) or PCM track silently
  /// falls back to normal decoded output instead of going mute.
  static const String _audioPassthroughCodecs = 'ac3,eac3,dts,dts-hd,truehd';

  /// Toggles compressed audio passthrough (S/PDIF / HDMI). When on, mpv hands
  /// the original bitstream to the output device for an external receiver to
  /// decode instead of decoding it to PCM locally. Changing the property
  /// re-initializes the audio output, so this also applies to a playing stream.
  ///
  /// On macOS this also toggles [coreaudio-spdif-hack]: most Mac digital outputs
  /// (HDMI, USB S/PDIF) do not advertise AC3/DTS to CoreAudio, and without the
  /// hack mpv refuses to open a passthrough audio output for them.
  ///
  /// Deliberately does not touch [audio-exclusive]: WASAPI shared mode already
  /// carries a compressed bitstream, while forcing exclusive mode makes mpv
  /// abort playback outright when the device refuses to open in exclusive mode
  /// (observed as a permanently frozen first frame).
  Future<void> _applyAudioPassthrough(Player player) async {
    final platform = player.platform;
    if (platform is! NativePlayer) {
      return;
    }
    await platform.setProperty(
      'audio-spdif',
      _isAudioPassthrough ? _audioPassthroughCodecs : '',
    );
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
      await platform.setProperty(
        'coreaudio-spdif-hack',
        _isAudioPassthrough ? 'yes' : 'no',
      );
    }
  }

  /// Applies the user's audio output device to mpv via the [audio-device]
  /// property. Changing it re-initializes the audio output, so this takes
  /// effect for the currently playing stream without reopening.
  Future<void> _applyAudioOutputDevice(Player player) async {
    if (player.platform is! NativePlayer) {
      return;
    }
    // mpv aborts playback entirely when it cannot open a device that was
    // *forced* through [audio-device] (it does not fall back on its own), so a
    // persisted device that has since disappeared (unplugged HDMI/AVR, or a
    // different machine) would freeze the very first frame. Only force a
    // concrete device when mpv still enumerates it; otherwise fall back to the
    // system default.
    final requested = _audioOutputDeviceName;
    final devices = await _resolveAvailableAudioDevices(player);
    final resolved = (requested.isEmpty || requested == 'auto')
        ? 'auto'
        : (devices.any((device) => device.name == requested)
              ? requested
              : 'auto');
    if (resolved != requested) {
      _audioOutputDeviceName = resolved;
      unawaited(
        ref.read(playerSettingsManagerProvider).setAudioOutputDevice(resolved),
      );
    }
    await player.setAudioDevice(AudioDevice(resolved, ''));
  }

  /// Returns the audio devices mpv currently exposes, waiting briefly for mpv
  /// to publish its `audio-device-list` when it has not done so yet.
  Future<List<AudioDevice>> _resolveAvailableAudioDevices(Player player) async {
    final cached = player.state.audioDevices;
    if (cached.isNotEmpty) {
      return cached;
    }
    try {
      return await player.stream.audioDevices
          .firstWhere((devices) => devices.isNotEmpty)
          .timeout(const Duration(milliseconds: 800));
    } catch (_) {
      return const <AudioDevice>[];
    }
  }

  /// Watches mpv's audio-output initialization failures and falls back to
  /// decoded audio.
  ///
  /// When the selected output device cannot carry a compressed bitstream, mpv
  /// fails to create the passthrough audio output. Left alone that means the
  /// user keeps the switch on but hears nothing, so drop the switch and restore
  /// normal decoding instead.
  void _setupAudioPassthroughGuard() {
    _audioPassthroughGuardSubscription?.cancel();
    final player = _player;
    if (player == null) return;
    _audioPassthroughGuardSubscription = player.stream.log.listen((entry) {
      if (!_isAudioPassthrough || !identical(_player, player)) return;
      if (entry.level != 'error' && entry.level != 'fatal') return;
      final text = entry.text;
      if (!text.contains('Failed to initialize audio driver') &&
          !text.contains('Received failure from audio thread')) {
        return;
      }
      _onAudioPassthroughUnsupported(player);
    });
  }

  void _onAudioPassthroughUnsupported(Player player) {
    if (!_isAudioPassthrough || !identical(_player, player)) return;
    _isAudioPassthrough = false;
    if (mounted) {
      setState(() {});
    }
    unawaited(
      ref.read(playerSettingsManagerProvider).setAudioPassthrough(false),
    );
    unawaited(_applyAudioPassthrough(player));
    AppTalker.warning(
      'Player',
      'audio passthrough unsupported by the selected output device; '
          'fell back to decoded audio',
    );
  }

  /// Probes which hardware decoders (hwdec APIs) actually work for the current
  /// file on this machine, without disturbing the active player. Because mpv's
  /// `hwdec-current` does not reliably update when `hwdec` is changed live on
  /// a playing instance (mpv issue #4289), each candidate is tried by opening
  /// the same playback source on a short-lived, picture-less dedicated [Player] and
  /// reading back `hwdec-current`. Runs once, in the background, with a
  /// timeout. The candidate list is already filtered by device/runtime support;
  /// this probe only narrows it down further for the current stream when mpv
  /// can confirm a concrete API.
  Future<void> _probeAvailableHwdec({required PlaybackSourceLease source}) {
    final pending = _hwdecProbeTask;
    if (pending != null) return pending;
    final task = _runHwdecProbe(
      source: source,
      generation: _hwdecProbeGeneration,
    );
    _hwdecProbeTask = task;
    return task;
  }

  Future<void> _runHwdecProbe({
    required PlaybackSourceLease source,
    required int generation,
  }) async {
    if (!mounted || !source.isCurrent || generation != _hwdecProbeGeneration) {
      return;
    }
    final playUri = source.playUri;
    if (_hwdecProbeDone || playUri.isEmpty) {
      return;
    }
    _hwdecProbeDone = true;

    final fallbackOptions = List<HwdecOption>.from(_availableHwdec);
    final candidates = fallbackOptions.map((option) => option.api).toList();
    if (candidates.isEmpty) {
      return;
    }

    final found = <HwdecOption>[];

    // Share the same referrer/origin headers as the real playback so the
    // source is reachable during the probe.
    final headers = source.playerHeaders;
    Player? probePlayer;
    try {
      // The probe only inspects `hwdec-current`; it must never produce sound.
      // Without `muted`, this second player audibly replays the start of the
      // stream while probing (the bug where resume playback was briefly
      // followed by ~1-2s of the opening audio).
      probePlayer = PlayerShutdown.create(
        const PlayerConfiguration(
          libass: false,
          muted: true,
          bufferSize: 4 * 1024 * 1024,
        ),
      );
      if (probePlayer == null) return;
      _hwdecProbePlayer = probePlayer;
      final platform = probePlayer.platform;
      for (final api in candidates) {
        if (platform is! NativePlayer ||
            !mounted ||
            !source.isCurrent ||
            generation != _hwdecProbeGeneration) {
          break;
        }
        try {
          if (probePlayer.state.playing) {
            await probePlayer.stop();
          }
          // Apply hwdec before opening so the decoder initializes with it
          // from the start. Setting `hwdec` on an already-playing instance
          // doesn't reliably update `hwdec-current` (mpv issue #4289), which
          // is exactly the path the old open-then-set ordering exercised.
          await platform.setProperty('hwdec', api);
          if (!mounted || generation != _hwdecProbeGeneration) break;
          await openPlaybackSource(
            source: source,
            configureSsl: (uri) => applySslTrustToPlayer(probePlayer!, uri),
            isConsumerCurrent: () =>
                mounted && generation == _hwdecProbeGeneration,
            open: () => probePlayer!.open(Media(playUri, httpHeaders: headers)),
          );
          // A non-empty result means the api engaged for this stream.
          final current = await _waitForHwdecCurrent(platform, api, generation);
          if (current.isNotEmpty && !found.any((option) => option.api == api)) {
            found.add(HwdecOption(api: api, label: _hwdecApiLabel(api)));
          }
        } catch (_) {
          // A candidate needs its own decoder and file support (e.g. HEVC
          // vs. AVC); fallthrough to the next one.
        }
      }

      // Also read the active player's chosen hwdec so current-stream success
      // can still narrow the list even if the probe player times out.
      final activePlayer = _player;
      final activePlatform = activePlayer?.platform;
      if (activePlatform is NativePlayer) {
        try {
          final activeCurrent = await activePlatform.getProperty(
            'hwdec-current',
          );
          if (activeCurrent.isNotEmpty &&
              activeCurrent != 'no' &&
              activeCurrent != 'auto' &&
              !found.any(
                (o) =>
                    o.api == activeCurrent || activeCurrent == '${o.api}-copy',
              )) {
            final normalizedApi = activeCurrent.endsWith('-copy')
                ? activeCurrent.substring(0, activeCurrent.length - 5)
                : activeCurrent;
            if (candidates.contains(normalizedApi)) {
              found.add(
                HwdecOption(
                  api: normalizedApi,
                  label: _hwdecApiLabel(normalizedApi),
                ),
              );
            }
          }
        } catch (_) {
          // The active player may have been disposed mid-probe; ignore.
        }
      }

      if (mounted &&
          source.isCurrent &&
          generation == _hwdecProbeGeneration &&
          found.isNotEmpty) {
        setState(() => _availableHwdec = List.unmodifiable(found));
      }
    } catch (e, st) {
      if (e is PlaybackSourceSuperseded || !source.isCurrent) return;
      AppTalker.error(
        'Player',
        error: e,
        stackTrace: st,
        message: 'hwdec probe failed',
      );
    } finally {
      if (identical(_hwdecProbePlayer, probePlayer)) {
        _hwdecProbePlayer = null;
      }
      try {
        await PlayerShutdown.release(probePlayer);
      } catch (_) {}
    }
  }

  /// Polls mpv's `hwdec-current` after switching [api] on a probe player. The
  /// value only becomes non-empty/reflecting the api once the decoder for the
  /// current stream has been re-initialized; a decoupled read would falsely
  /// report the fallback. Returns empty if it never converges within the
  /// timeout.
  ///
  /// MediaKit renders via libmpv's OpenGL render API (`mpv_render_context`),
  /// where hardware frames cannot be handed to the renderer zero-copy; mpv
  /// falls back to copy-back and reports `hwdec-current` with a `-copy`
  /// suffix (e.g. `videotoolbox-copy`). So an api both exact- and `-copy`-
  /// matched counts as usable. `hwdec` is still stored/returned as the plain
  /// api (mpv accepts it and just uses the copy variant).
  Future<String> _waitForHwdecCurrent(
    NativePlayer platform,
    String api,
    int generation,
  ) async {
    const attempts = 40;
    const step = Duration(milliseconds: 100);
    for (var i = 0; i < attempts; i++) {
      if (!mounted || generation != _hwdecProbeGeneration) {
        return '';
      }
      final current = await platform.getProperty('hwdec-current');
      if (current == api || current == '$api-copy') {
        return current;
      }
      await Future<void>.delayed(step);
    }
    return '';
  }

  /// Human-readable label for a hwdec API probe candidate.
  String _hwdecApiLabel(String api) {
    return switch (api) {
      'videotoolbox' => 'VideoToolbox',
      'd3d11va' => 'Windows D3D11',
      'nvdec' => 'NVIDIA NVDEC',
      'cuda' => 'CUDA',
      'vaapi' => 'Linux VAAPI',
      'vdpau' => 'VDPAU',
      _ => api.toUpperCase(),
    };
  }

  bool get _isLocalMode =>
      widget.localPath != null && widget.localPath!.trim().isNotEmpty;

  bool get _isStrmDirect =>
      !_isLocalMode &&
      _playingInfoCache?.isUseDirectLink == true &&
      _playingInfoCache?.streamInfo?.cloudStorageInfo?.isStrm == true;

  List<AudioStream> get _localAudioPanelStreams => <AudioStream>[
    _localTrackService.autoAudioStream(),
    ..._localEmbeddedAudioStreams,
  ];

  List<SubtitleStream> get _localSubtitlePanelStreams => <SubtitleStream>[
    ..._localEmbeddedSubtitleStreams,
    ..._localSidecarSubtitleStreams,
    ..._localServerExternalSubtitles,
  ];

  bool _isLocalEmbeddedSubtitleStream(SubtitleStream? subtitle) {
    return _isLocalMode &&
        _localTrackService.isLocalEmbeddedSubtitle(subtitle) &&
        _localEmbeddedSubtitleStreams.any(
          (stream) => stream.guid == subtitle!.guid,
        );
  }

  bool _isLocalSidecarSubtitleStream(SubtitleStream? subtitle) {
    return _isLocalMode && _localTrackService.isLocalSidecarSubtitle(subtitle);
  }

  String _cacheBudget(PlaybackSourceLease source) => playbackCacheBytes(
    baseUrl: ref.read(preferencesManagerProvider).getBaseUrl(),
    playUri: source.playUri,
    session: _playingInfoCache,
  ).toString();

  Future<void> _refreshCacheBudget() async {
    final source = _playbackSources.active;
    final platform = _player?.platform;
    if (source == null || platform is! NativePlayer) return;
    try {
      await platform.setProperty(
        'demuxer-max-bytes',
        _cacheBudget(source),
        waitForInitialization: false,
      );
    } catch (error) {
      if (mounted && source.isCurrent) {
        AppTalker.warning('Player', 'Cache budget update failed: $error');
      }
    }
  }

  Future<void> _applyDirectLinkCachePolicy(
    Player player,
    PlaybackSourceLease source,
  ) async {
    final platform = player.platform;
    if (platform is! NativePlayer) {
      return;
    }

    final isDirectLink = _playingInfoCache?.isUseDirectLink == true;
    final cachePauseWait = isDirectLink
        ? _directLinkMpvCachePauseWait
        : _defaultMpvCachePauseWait;
    final readAheadSeconds = isDirectLink
        ? _directLinkMpvReadAheadSeconds
        : _defaultMpvReadAheadSeconds;
    final demuxerMaxBytes = _cacheBudget(source);
    source.ensureCurrent(isConsumerCurrent: () => mounted);
    await platform.setProperty('cache', 'yes', waitForInitialization: false);
    source.ensureCurrent(isConsumerCurrent: () => mounted);
    await platform.setProperty(
      'demuxer-readahead-secs',
      readAheadSeconds,
      waitForInitialization: false,
    );
    source.ensureCurrent(isConsumerCurrent: () => mounted);
    await platform.setProperty(
      'demuxer-max-bytes',
      demuxerMaxBytes,
      waitForInitialization: false,
    );
    source.ensureCurrent(isConsumerCurrent: () => mounted);
    await platform.setProperty(
      'cache-pause-wait',
      cachePauseWait,
      waitForInitialization: false,
    );
    // Direct links start with cache-pause disabled so a fast local/CDN source
    // never pauses on a briefly empty cache. But a slow link then never builds
    // a read-ahead lead: mpv plays out the small decoded window, hits a
    // permanent underrun, and any forward seek lands in unfetched territory
    // that takes minutes to refetch. Keep the disabled policy only while the
    // link keeps up; once a direct-link source starts starving, allow mpv to
    // pause and rebuild the cache so it can resume promptly instead of
    // freezing. Non-direct (HLS/transcode) sessions always pause as before.
    source.ensureCurrent(isConsumerCurrent: () => mounted);
    await platform.setProperty(
      'cache-pause',
      isDirectLink ? _directLinkMpvCachePause : _defaultMpvCachePause,
      waitForInitialization: false,
    );
  }

  /// Whether a starving direct-link source should be allowed to pause on the
  /// cache. Returns false for non-direct sessions and while the cache leads the
  /// playhead, so the adaptive switch only fires under an actual underrun.
  ///
  /// [positionMilliseconds] is judged against the last commanded target rather
  /// than taken at face value: mpv's `time-pos` echoes a seek target before any
  /// data is decoded, so a raw reading reads "the cache is behind" whenever the
  /// echo sits past the buffered end, flipping cache-pause on and freezing
  /// playback permanently against a source that never refetches the abandoned
  /// position. Only starve when there is no cache lead at either the reported
  /// position or the target mpv is actually heading to.
  bool _shouldPauseCacheForStarvingDirectLink({
    required bool isDirectLink,
    required int positionMilliseconds,
    required int bufferMilliseconds,
    required bool isBuffering,
  }) {
    if (!isDirectLink) {
      return true;
    }
    if (!isBuffering) {
      return false;
    }
    const leadMilliseconds = 1000;
    final effectivePosition = positionMilliseconds > _lastCommandedSeekTarget
        ? _lastCommandedSeekTarget
        : positionMilliseconds;
    return bufferMilliseconds - effectivePosition < leadMilliseconds;
  }

  Future<void> _updateAdaptiveCachePausePolicy() async {
    final platform = _player?.platform;
    if (platform is! NativePlayer) {
      return;
    }
    final shouldPauseCache = _shouldPauseCacheForStarvingDirectLink(
      isDirectLink: _playingInfoCache?.isUseDirectLink == true,
      // Use the commanded anchor, not the optimistic echo, so a rewind burst
      // cannot make this think the cache is starved past its own target.
      positionMilliseconds: _lastCommandedSeekTarget,
      bufferMilliseconds: _bufferedPosition,
      isBuffering: _player?.state.buffering ?? false,
    );
    if (shouldPauseCache == _isCachePauseActive) {
      return;
    }
    _isCachePauseActive = shouldPauseCache;
    await platform.setProperty(
      'cache-pause',
      shouldPauseCache ? 'yes' : 'no',
      waitForInitialization: false,
    );
  }

  Timer? _strmStartupTimer;
  bool _canRestartStrm = false;

  void _watchStrmStartup(PlaybackSourceLease source, int startMs) {
    _strmStartupTimer?.cancel();
    _strmStartupTimer = Timer(_cloudDirectVerifyTimeout, () {
      final player = _player;
      if (!mounted ||
          !source.isCurrent ||
          _visibleVideoSource == source ||
          player == null ||
          !player.state.playing) {
        return;
      }
      unawaited(player.pause());
      setState(() {
        _canRestartStrm = startMs > 0;
        _cloudPlaybackErrorVisible = true;
        _cloudPlaybackErrorIsProxy = false;
      });
    });
  }

  PlaybackSourceLease? _visibleVideoSource;
  PlaybackSourceLease? _checkingVideoSource;

  Future<void> _checkVideoOutput(
    Player player,
    PlaybackSourceLease source,
  ) async {
    if (_checkingVideoSource == source || _visibleVideoSource == source) return;
    _checkingVideoSource = source;
    try {
      final platform = player.platform;
      if (platform is NativePlayer &&
          (await platform.getProperty('vo-configured') != 'yes' ||
              await platform.getProperty('seeking') != 'no')) {
        return;
      }
      if (mounted && source.isCurrent && player.state.playing) {
        _strmStartupTimer?.cancel();
        if (_isStrmDirect) {
          AppTalker.info(
            'Player',
            'STRM video output ready at ${player.state.position.inMilliseconds}ms',
          );
        }
        setState(() => _visibleVideoSource = source);
      }
    } catch (_) {
      // mpv properties may be unavailable while a file is being opened.
    } finally {
      if (_checkingVideoSource == source) _checkingVideoSource = null;
    }
  }

  void _setupPlayerPositionListener() {
    _positionSubscription?.cancel();
    final player = _player;
    if (player == null) return;
    _positionSubscription = player.stream.position.listen((position) {
      final positionMilliseconds = position.inMilliseconds;
      // A position tick is an optimistic echo when it snapped straight onto a
      // commanded target instead of advancing with wall-clock time; such a
      // tick must not re-anchor the relative-seek base. Only a tick that moved
      // roughly in step with the elapsed real time since the previous tick
      // counts as genuine playback progress.
      _updateSeekAnchorFromPosition(positionMilliseconds);
      final source = _playbackSources.active;
      if (source != null &&
          _visibleVideoSource != source &&
          player.state.playing &&
          positionMilliseconds > _currentPosition) {
        unawaited(_checkVideoOutput(player, source));
      }
      _timeline.value = (
        position: positionMilliseconds,
        buffered: _bufferedPosition,
      );
      _hlsSubtitleRepository?.onPlaybackPosition(positionMilliseconds);
      final overlayBridge = _overlayBridge;
      if (_isNativeOverlayActive &&
          overlayBridge != null &&
          overlayBridge.shouldAutoResetForPositionJump(position)) {
        _resetNativeTimeline(
          targetUs: position.inMicroseconds,
          reason: 'positionJump',
        );
      }
      _danmakuPosition.value = position;
      _pushNativeClock(position);
      _pushNativeDanmakuProgress(position);
      _introSkipController.dispatch(PositionChanged(positionMilliseconds));
      unawaited(_updateAdaptiveCachePausePolicy());
    });
  }

  /// Re-anchor [_lastCommandedSeekTarget] to a position tick only when the
  /// tick reflects genuine forward playback progress rather than mpv's
  /// optimistic seek echo, so a burst of relative seeks does not compound the
  /// echo into ever-larger targets.
  void _updateSeekAnchorFromPosition(int positionMilliseconds) {
    final player = _player;
    if (player == null) {
      return;
    }
    final now = DateTime.now();
    final previousTickAt = _lastPositionTickAt;
    final elapsedMs = previousTickAt == null
        ? 0
        : now.difference(previousTickAt).inMilliseconds;
    _lastPositionTickAt = now;
    if (elapsedMs <= 0 || !player.state.playing || player.state.buffering) {
      return;
    }
    // Natural playback advances the playhead by roughly the elapsed wall-clock
    // time (scaled by playback speed). An echo jumps far more or moves
    // backwards, so it fails this band and is ignored.
    final expected = elapsedMs * _speed;
    final tolerance = expected.abs() * 0.5 + 1500;
    final delta = positionMilliseconds - _lastCommandedSeekTarget;
    final isNaturalAdvance =
        delta >= 0 && (delta - expected).abs() <= tolerance;
    if (isNaturalAdvance) {
      _lastCommandedSeekTarget = positionMilliseconds;
    }
  }

  void _setupPlayerBufferListener() {
    _bufferSubscription?.cancel();
    final player = _player;
    if (player == null) return;

    _bufferSubscription = player.stream.buffer.listen((bufferPosition) {
      final bufferMilliseconds = bufferPosition.inMilliseconds;
      _timeline.value = (
        position: _currentPosition,
        buffered: bufferMilliseconds,
      );
    });
  }

  double get _bufferedProgressRatio {
    if (_duration <= 0) return 0.0;
    final effectiveBufferedPosition = _bufferedPosition > _currentPosition
        ? _bufferedPosition
        : _currentPosition;
    return (effectiveBufferedPosition / _duration).clamp(0.0, 1.0);
  }

  void _setupPlayerDurationListener() {
    _durationSubscription?.cancel();
    final player = _player;
    if (player == null) return;
    _durationSubscription = player.stream.duration.listen((duration) {
      final durationMilliseconds = duration.inMilliseconds;
      if (durationMilliseconds <= 0 || durationMilliseconds == _duration) {
        return;
      }
      if (mounted) {
        setState(() => _duration = durationMilliseconds);
      } else {
        _duration = durationMilliseconds;
      }
      _resolveAndDispatchSkipSegments();
      _introSkipController.dispatch(DurationChanged(durationMilliseconds));
    });
  }

  void _setupPlayerPlaybackListener() {
    _playingSubscription?.cancel();
    final player = _player;
    if (player == null) return;

    _isPlaying = player.state.playing;
    _watchTimeTracker.onPlaybackChanged(
      _isPlaying,
      userGuid: ref.read(currentUserGuidProvider),
    );
    _introSkipController.dispatch(PlayingChanged(_isPlaying));
    _playingSubscription = player.stream.playing.listen((isPlaying) {
      _handlePlaybackStateChanged(isPlaying);
      _watchTimeTracker.onPlaybackChanged(
        isPlaying,
        userGuid: ref.read(currentUserGuidProvider),
      );
      _introSkipController.dispatch(PlayingChanged(isPlaying));
    });
  }

  void _setupPlayerCompletedListener() {
    _completedSubscription?.cancel();
    final player = _player;
    if (player == null) return;

    _completedSubscription = player.stream.completed.listen((completed) {
      if (!completed || !mounted) return;
      _handlePlaybackCompleted();
    });
  }

  /// Tracks live decode-size changes so the AUTO window ratio keeps the
  /// window locked to the actual video aspect ratio, the same way PiP mode
  /// keeps its window matched to the video.
  void _setupVideoParamsListener() {
    _videoParamsSubscription?.cancel();
    final player = _player;
    if (player == null) return;

    _videoParamsSubscription = player.stream.videoParams.listen((params) {
      if (!mounted) return;
      final width = params.w ?? 0;
      final height = params.h ?? 0;
      if (width > 0 && height > 0) {
        _decodedVideoWidth = width;
        _decodedVideoHeight = height;
      }
      AppTalker.info(
        'WindowRatio',
        'videoParams: w=$width h=$height dw=${params.dw} dh=${params.dh}',
      );
      if (width <= 0 || height <= 0) return;
      if (_windowAspectRatio != PlayerWindowAspectRatioController.autoSetting) {
        return;
      }
      unawaited(_applyWindowAspectRatio());
    });
  }

  void _setupPlayerAudioDeviceListener() {
    _audioDeviceSubscription?.cancel();
    final player = _player;
    if (player == null) return;
    final devices = player.state.audioDevices;
    if (devices.isNotEmpty) {
      _audioDevices = devices;
    }
    _audioDeviceSubscription = player.stream.audioDevices.listen((devices) {
      if (devices.isEmpty || _isSameAudioDevices(_audioDevices, devices)) {
        return;
      }
      if (mounted) {
        setState(() => _audioDevices = devices);
      } else {
        _audioDevices = devices;
      }
    });
  }

  static bool _isSameAudioDevices(List<AudioDevice> a, List<AudioDevice> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].name != b[i].name || a[i].description != b[i].description) {
        return false;
      }
    }
    return true;
  }

  /// Output devices for the settings menu, normalized so an "auto" (system
  /// default) entry always exists and is labelled in the current language.
  List<AudioOutputOption> get _audioOutputOptions {
    final autoLabel = _l10n.playerSettingsAudioOutputDeviceAuto;
    final options = <AudioOutputOption>[
      AudioOutputOption(name: 'auto', label: autoLabel),
    ];
    for (final device in _audioDevices) {
      // mpv may also list its own "auto" pseudo-device; collapse it onto ours.
      if (device.name == 'auto') continue;
      final label = device.description.isNotEmpty
          ? device.description
          : device.name;
      options.add(AudioOutputOption(name: device.name, label: label));
    }
    return options;
  }

  bool get _shouldTrackDirectLinkEmbeddedSubtitles {
    return _playingInfoCache?.isUseDirectLink == true;
  }

  void _clearPendingEmbeddedSubtitleSwitch({bool advanceToken = false}) {
    if (advanceToken) {
      _embeddedSubtitleSwitchToken++;
    }
    _pendingEmbeddedSubtitleGuid = null;
    _pendingEmbeddedSubtitlePrevious = null;
  }

  void _resetDirectLinkEmbeddedSubtitleState() {
    _audioSwitchToken++;
    _embeddedAudioTracks = const <AudioTrack>[];
    _tracksSubscription?.cancel();
    _tracksSubscription = null;
    _embeddedSubtitleTracks = const <SubtitleTrack>[];
    _clearPendingEmbeddedSubtitleSwitch(advanceToken: true);
  }

  void _syncEmbeddedSubtitleTracks(Tracks tracks) {
    _embeddedSubtitleTracks = _directLinkSubtitleTrackResolver.embeddedTracksOf(
      tracks.subtitle,
    );
  }

  void _setupDirectLinkEmbeddedSubtitleTracking(PlaybackSourceLease source) {
    _tracksSubscription?.cancel();
    _tracksSubscription = null;

    if (!_shouldTrackDirectLinkEmbeddedSubtitles) {
      _embeddedSubtitleTracks = const <SubtitleTrack>[];
      return;
    }

    final player = _player;
    if (player == null) {
      return;
    }

    _syncEmbeddedSubtitleTracks(player.state.tracks);
    _tracksSubscription = player.stream.tracks.listen((tracks) {
      if (!mounted || !source.isCurrent || !identical(player, _player)) return;
      _syncEmbeddedSubtitleTracks(tracks);
      final pendingGuid = _pendingEmbeddedSubtitleGuid;
      final currentSubtitleGuid =
          _playingInfoCache?.currentSubtitleStream?.guid;
      if (pendingGuid == null || pendingGuid != currentSubtitleGuid) {
        return;
      }
      unawaited(
        _tryApplyPendingDirectLinkEmbeddedSubtitleSwitch(
          requestToken: _embeddedSubtitleSwitchToken,
        ),
      );
    });
  }

  /// Waits until [player.stream.tracks] first reports at least one real
  /// embedded subtitle track. Returns [true] if tracks became available
  /// before the timeout; [false] on timeout, disposal, or request staleness.
  Future<bool> _waitForDirectLinkEmbeddedSubtitleTracks({
    required SubtitleStream? subtitleStream,
    required int loadToken,
    required PlaybackSourceLease source,
  }) async {
    if (subtitleStream == null) return false;
    if (!_isDirectLinkEmbeddedSubtitle(subtitleStream)) return false;
    if (_embeddedSubtitleTracks.isNotEmpty) return true;

    final player = _player;
    if (player == null) return false;

    final completer = Completer<bool>();
    StreamSubscription<Tracks>? subscription;
    Timer? timeoutTimer;

    void cleanup() {
      subscription?.cancel();
      timeoutTimer?.cancel();
    }

    timeoutTimer = Timer(_directLinkEmbeddedSubtitleTracksTimeout, () {
      cleanup();
      if (!completer.isCompleted) {
        completer.complete(false);
      }
    });

    subscription = player.stream.tracks.listen(
      (tracks) {
        if (!source.isCurrent ||
            !mounted ||
            loadToken != _loadRequestToken ||
            !identical(player, _player)) {
          cleanup();
          if (!completer.isCompleted) completer.complete(false);
          return;
        }
        final embeddedTracks = _directLinkSubtitleTrackResolver
            .embeddedTracksOf(tracks.subtitle);
        if (embeddedTracks.isNotEmpty) {
          cleanup();
          if (!completer.isCompleted) {
            _syncEmbeddedSubtitleTracks(tracks);
            completer.complete(true);
          }
        }
      },
      onError: (_) {
        cleanup();
        if (!completer.isCompleted) {
          completer.complete(false);
        }
      },
    );

    final bool result;
    try {
      result = await source.guard(
        () => completer.future,
        isConsumerCurrent: () => mounted && loadToken == _loadRequestToken,
      );
    } finally {
      cleanup();
    }

    // Verify the request hasn't been superseded during the wait.
    if (loadToken != _loadRequestToken || !mounted || player != _player) {
      cleanup();
      return false;
    }

    return result;
  }

  void _handlePlaybackCompleted() {
    _introSkipController.dispatch(const PlaybackCompleted());
    if (mounted) {
      setState(() {});
    }
  }

  void _restoreAutoPlaySetting() {
    final autoPlay = ref.read(playerSettingsManagerProvider).getAutoPlay();
    _overlayController.setAutoPlayEnabled(autoPlay);
  }

  void _onAutoPlayChanged(bool value) {
    _overlayController.setAutoPlayEnabled(value);
    _introSkipController.dispatch(AutoPlayChanged(value));
    unawaited(ref.read(playerSettingsManagerProvider).setAutoPlay(value));
  }

  void _setupProviderListeners() {
    if (!mounted || _hasSetupProviderListeners) return;
    _hasSetupProviderListeners = true;

    ref.listenManual<MediaPState>(mediaPViewModelProvider, (previous, next) {
      if (!mounted) return;

      final previousError = previous?.error;
      final nextError = next.error;
      if (nextError != null &&
          nextError.isNotEmpty &&
          nextError != previousError) {
        AppTalker.warning('Player', 'mediaP state error: $nextError');
      }

      final previousQuitReqId = previous?.quitResponse?.reqId;
      final nextQuitResponse = next.quitResponse;
      if (nextQuitResponse != null &&
          nextQuitResponse.reqId != previousQuitReqId) {
        unawaited(_handleQuitSuccess(nextQuitResponse));
      }

      final previousResetQualityReqId = previous?.resetQualityResponse?.reqId;
      final nextResetQualityResponse = next.resetQualityResponse;
      if (nextResetQualityResponse != null &&
          nextResetQualityResponse.reqId != previousResetQualityReqId) {
        _handleResetQualitySuccess(nextResetQualityResponse);
      }

      final previousResetAudioReqId = previous?.resetAudioResponse?.reqId;
      final nextResetAudioResponse = next.resetAudioResponse;
      if (nextResetAudioResponse != null &&
          nextResetAudioResponse.reqId != previousResetAudioReqId) {
        _handleResetAudioSuccess(nextResetAudioResponse);
      }

      final previousResetSubtitleReqId = previous?.resetSubtitleResponse?.reqId;
      final nextResetSubtitleResponse = next.resetSubtitleResponse;
      if (nextResetSubtitleResponse != null &&
          nextResetSubtitleResponse.reqId != previousResetSubtitleReqId) {
        unawaited(_handleResetSubtitleSuccess(nextResetSubtitleResponse));
      }
    });

    ref.listenManual<SubtitleSettings>(subtitleSettingsProvider, (
      previous,
      next,
    ) {
      if (!mounted || _areSubtitleSettingsEqual(previous, next)) return;
      // Native text layer needs the latest font size / vertical position
      // even when mpv owns the subtitle track.
      _pushNativeSubtitleSnapshot();
      if (_isCurrentSubtitleMpvAdjustable) {
        unawaited(_applySubtitleSettingsToMpv(next));
        return;
      }
      if (previous?.offsetSeconds != next.offsetSeconds) {
        _syncSubtitleOffsetToHlsRepository(next);
      }
    });

    ref.listenManual<SettingsState>(settingsProvider, (previous, next) {
      if (!mounted ||
          previous?.flyNarwhalServerEnabled == next.flyNarwhalServerEnabled) {
        return;
      }
      if (!next.flyNarwhalServerEnabled) {
        ref.read(episodeAnalysisControllerProvider.notifier).stopAndClear();
        _introSkipController.dispatch(const FeatureDisabled());
      }
      _updateEpisodeAnalysisContext();
      _resolveAndDispatchSkipSegments();
      setState(() {});
    });

    ref.listenManual<SmartSkipSettingsState>(
      smartSkipSettingsControllerProvider,
      (previous, next) {
        if (!mounted || previous?.enabled == next.enabled) return;
        _updateEpisodeAnalysisContext();
        _resolveAndDispatchSkipSegments();
        setState(() {});
      },
    );

    ref.listenManual<SkipSwitchesState>(skipSwitchesControllerProvider, (
      previous,
      next,
    ) {
      if (!mounted) return;
      if (previous?.skipIntro == next.skipIntro &&
          previous?.skipCredits == next.skipCredits &&
          previous?.skipRecap == next.skipRecap &&
          previous?.skipPreview == next.skipPreview &&
          previous?.skipCommercial == next.skipCommercial) {
        return;
      }
      _resolveAndDispatchSkipSegments();
      setState(() {});
    });

    ref.listenManual<EpisodeAnalysisState>(episodeAnalysisControllerProvider, (
      previous,
      next,
    ) {
      if (!mounted) return;
      // When the intro/outro analysis request fails, temporarily disable the
      // smart skip switch for this session.
      final analysisFailed =
          next.errorMessage != null &&
          !next.isPolling &&
          next.smartSegments == null;
      if (analysisFailed && !_sessionSmartSkipDisabled) {
        _sessionSmartSkipDisabled = true;
      }
      if (previous?.smartSegments == next.smartSegments &&
          previous?.errorMessage == next.errorMessage &&
          previous?.isPolling == next.isPolling &&
          previous?.status == next.status &&
          previous?.episodeGuid == next.episodeGuid &&
          !analysisFailed) {
        return;
      }
      _resolveAndDispatchSkipSegments();
      setState(() {});
    });
  }

  /// Whether the active session plays netdisk (网盘) or STRM media. The server
  /// cannot analyze intro/outro segments for these sources, so the smart-skip
  /// toggle and its config entry must stay hidden and smart skip must not run.
  bool get _isCloudOrStrmPlayback {
    if (_isLocalMode) return false;
    final cloudType =
        _playingInfoCache?.streamInfo?.cloudStorageInfo?.cloudStorageType;
    return CloudStorageType.fromValue(cloudType).isKnown;
  }

  /// Whether the smart skip feature should be treated as enabled for the
  /// current session. Requires the FlyNarwhal server to be fully configured,
  /// the user's persisted smart-skip preference to be on, no session-scoped
  /// temporary disable, and a source the server can actually analyze (netdisk
  /// and STRM media are excluded).
  bool _effectiveSmartSkipEnabled() {
    final settings = ref.read(settingsProvider);
    final smartSkipSettings = ref.read(smartSkipSettingsControllerProvider);
    return settings.isFlyNarwhalServerAvailable &&
        smartSkipSettings.enabled &&
        !_isCloudOrStrmPlayback &&
        !_sessionSmartSkipDisabled;
  }

  /// Whether the server's smart-skip *config* endpoint can be used. Servers
  /// below 2.0.0 analyze segments but expose no config API, so the config entry
  /// must stay hidden there even though smart skip itself works.
  bool _smartSkipConfigAvailable(SettingsState settings) {
    if (!settings.flyNarwhalServerEnabled) return false;
    return ref
            .watch(flyNarwhalServerCapabilitiesProvider)
            .valueOrNull
            ?.supportsModernContract ??
        false;
  }

  void _resolveAndDispatchSkipSegments() {
    final cache = _playingInfoCache;
    final playConfig = cache?.playConfig;
    final smartSkipEnabled = _effectiveSmartSkipEnabled();
    final analysisState = ref.read(episodeAnalysisControllerProvider);
    final smartSegments = smartSkipEnabled ? analysisState.smartSegments : null;
    // While the server's intro analysis is still expected to report for this
    // episode, hold back the manual intro fallback. The manual intro starts
    // at 0, so the controller skips it as soon as playback advances inside it
    // — firing it before the analysis lands could carry the playhead past the
    // real (usually shorter) intro. Once the analysis settles (segments
    // arrive, it fails, or there is nothing to analyze), this re-resolves and
    // the manual fallback becomes eligible again.
    final isEpisode =
        cache?.isEpisode == true ||
        MediaType.tryParse(cache?.item?.type) == MediaType.episode;
    final smartIntroPending =
        isEpisode &&
        smartSkipEnabled &&
        analysisState.smartSegments == null &&
        analysisState.errorMessage == null &&
        (analysisState.isPolling ||
            (analysisState.episodeGuid != null &&
                analysisState.status == null));
    final switches = ref.read(skipSwitchesControllerProvider);
    _resolvedSkipSegments = _skipSegmentResolver.resolve(
      episodeGuid: cache?.itemGuid ?? _currentItemGuid,
      smartSegments: smartSegments,
      manualSkipOpeningSeconds: smartIntroPending
          ? 0
          : (playConfig?.skipOpening ?? 0),
      manualSkipEndingSeconds: playConfig?.skipEnding ?? 0,
      durationMilliseconds: _duration > 0 ? _duration : null,
      switches: SkipSwitches(
        intro: switches.skipIntro,
        recap: switches.skipRecap,
        credits: switches.skipCredits,
        preview: switches.skipPreview,
        commercial: switches.skipCommercial,
      ),
    );
    _introSkipController.dispatch(SegmentsChanged(_resolvedSkipSegments));
  }

  void _updateEpisodeAnalysisContext() {
    final cache = _playingInfoCache;
    if (_isLocalMode && !_localServerMetadataAvailable) {
      unawaited(
        ref
            .read(episodeAnalysisControllerProvider.notifier)
            .updateContext(
              isEpisode: false,
              serviceEnabled: false,
              smartSkipEnabled: false,
              episodeGuid: null,
              mediaGuid: null,
            ),
      );
      return;
    }
    final settings = ref.read(settingsProvider);
    final smartSkipSettings = ref.read(smartSkipSettingsControllerProvider);
    unawaited(
      ref
          .read(episodeAnalysisControllerProvider.notifier)
          .updateContext(
            isEpisode:
                cache?.isEpisode == true ||
                MediaType.tryParse(cache?.item?.type) == MediaType.episode,
            serviceEnabled: settings.flyNarwhalServerEnabled,
            // Netdisk/STRM sources cannot be analyzed server-side; skip the
            // analysis polling entirely for them.
            smartSkipEnabled:
                smartSkipSettings.enabled && !_isCloudOrStrmPlayback,
            episodeGuid: cache?.itemGuid,
            mediaGuid: cache?.currentVideoStream?.mediaGuid,
          ),
    );
  }

  PlayerThumbnailController? _watchThumbnails() {
    final cache = _playingInfoCache;
    final guid = cache?.currentVideoStream?.mediaGuid;
    if (!_isInitialized ||
        guid == null ||
        guid.isEmpty ||
        cache?.isEpisode == true ||
        MediaType.tryParse(cache?.item?.type) == MediaType.episode) {
      return null;
    }
    final provider = playerThumbnailControllerProvider((
      guid: guid,
      filePath: cache?.currentFileStream?.path,
    ));
    return ref.watch(provider)?.isReady == true
        ? ref.watch(provider.notifier)
        : null;
  }

  Future<void> _handleSkipAction(PlayerSkipAction action) async {
    if (action.sessionGeneration != _introSkipState.sessionGeneration) {
      return;
    }
    switch (action) {
      case SeekTo():
        await _seekExecutor.performSeek(
          targetMilliseconds: action.milliseconds,
          origin: action.origin,
        );
      case PlayNextEpisode():
        final nextEpisode = _nextEpisode;
        if (nextEpisode != null) {
          _openEpisode(nextEpisode);
        }
      case PausePlayback():
        await _player?.pause();
      case ShowPlaybackEnd():
        if (mounted) setState(() {});
      case AwaitNextEpisode():
        await _awaitNextEpisode(action);
    }
  }

  Future<void> _awaitNextEpisode(AwaitNextEpisode action) async {
    final deadline = DateTime.now().add(action.timeout);
    while (mounted &&
        action.sessionGeneration == _introSkipState.sessionGeneration &&
        _nextEpisodeLoadPhase == NextEpisodeLoadPhase.loading &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final phase = _nextEpisode != null
        ? NextEpisodeLoadPhase.available
        : _nextEpisodeLoadPhase == NextEpisodeLoadPhase.loading
        ? NextEpisodeLoadPhase.failed
        : _nextEpisodeLoadPhase;
    _introSkipController.dispatch(
      NextEpisodeWaitCompleted(
        sessionGeneration: action.sessionGeneration,
        phase: phase,
      ),
    );
  }

  Future<void> _ensureSubtitleLanguageMapsLoaded({bool force = false}) async {
    if (!force && _iso6391Map.isNotEmpty && _iso6392Map.isNotEmpty) {
      return;
    }
    try {
      final tagRepository = ref.read(iTagRepositoryProvider);
      final results = await Future.wait<ApiResult<Map<String, String>>>([
        tagRepository.getTag('iso6391', force: force),
        tagRepository.getTag('iso6392', force: force),
      ]);
      if (!mounted) return;
      setState(() {
        _iso6391Map = results[0].dataOrNull ?? const <String, String>{};
        _iso6392Map = results[1].dataOrNull ?? const <String, String>{};
      });
    } catch (error) {
      AppTalker.warning('Player', 'load subtitle language tags failed: $error');
    }
  }

  String _resolveCurrentFilePath() {
    return _playingInfoCache?.currentFileStream?.path ?? '';
  }

  Future<void> _refreshSubtitleStreams() async {
    if (_isLocalMode) {
      await _refreshLocalServerExternalSubtitles();
      return;
    }
    final cache = _playingInfoCache;
    if (cache == null) return;

    final result = await _sessionCoordinator.refreshSubtitleStreams(
      cache: cache,
      selectedSubtitleGuid: _selectedSubtitleGuid,
    );
    _playingInfoCache = result.playingInfoCache;
    ref
        .read(playerViewModelProvider.notifier)
        .updatePlayingInfo(result.playingInfoCache);

    if (!mounted) return;
    setState(() {
      _streamInfo = result.streamInfo;
      _selectedSubtitleGuid = result.selectedSubtitle?.guid;
      _requestedSubtitleGuid = result.selectedSubtitle?.guid;
    });
  }

  Future<void> _openSubtitleSearchDialog() async {
    if (_showSubtitleSearchDialog) return;
    final currentFile = _playingInfoCache?.currentFileStream;
    if (currentFile == null || currentFile.guid.isEmpty) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerInfoMissingSearchSubtitle,
            style: ToastStyle.liquidGlass,
            type: ToastType.info,
            category: 'subtitle-search:${widget.guid}',
          );
      return;
    }

    setState(() => _showSubtitleSearchDialog = true);
    try {
      await showDialog<void>(
        context: context,
        barrierColor: subtitleSearchScrimColor,
        barrierDismissible: true,
        builder: (_) => SubtitleSearchDialog(
          mediaFileName: currentFile.fileName,
          canDownloadForOtherEpisodes: _isPlayingEpisode,
          initialSubtitleGuidByTrimId: {
            for (final subtitle
                in _playingInfoCache?.currentSubtitleStreamList ?? const [])
              if (subtitle.trimId.isNotEmpty && subtitle.guid.isNotEmpty)
                subtitle.trimId: subtitle.guid,
          },
          onSearch: (language) {
            return ref
                .read(fileRepositoryProvider)
                .searchSubtitles(
                  mediaGuid: currentFile.guid,
                  language: language,
                );
          },
          onDownload: (item) async {
            try {
              final subtitleStream = await ref
                  .read(fileRepositoryProvider)
                  .downloadSubtitle(
                    mediaGuid: currentFile.guid,
                    trimId: item.trimId,
                  );
              if (!mounted) return subtitleStream.guid;
              ref
                  .read(toastManagerProvider.notifier)
                  .showToast(
                    _l10n.playerSubtitleDownloadSuccess,
                    style: ToastStyle.liquidGlass,
                    type: ToastType.success,
                    category: 'subtitle-download:${item.trimId}',
                  );
              unawaited(_switchToDownloadedSubtitle(subtitleStream));
              return subtitleStream.guid;
            } catch (error) {
              if (mounted) {
                ref
                    .read(toastManagerProvider.notifier)
                    .showToast(
                      _l10n.playerSubtitleDownloadFailed('$error'),
                      style: ToastStyle.liquidGlass,
                      type: ToastType.failed,
                      category: 'subtitle-download:${item.trimId}',
                    );
              }
              rethrow;
            }
          },
          onDownloadSimilar: (item, subtitleGuid) async {
            try {
              await ref
                  .read(fileRepositoryProvider)
                  .predownloadSimilarSubtitle(
                    mediaGuid: currentFile.guid,
                    subtitleGuid: subtitleGuid,
                  );
              if (!mounted) return;
              ref
                  .read(toastManagerProvider.notifier)
                  .showToast(
                    _l10n.playerSubtitleTaskCreated,
                    style: ToastStyle.liquidGlass,
                    type: ToastType.success,
                    category: 'subtitle-predownload:${item.trimId}',
                  );
            } catch (error) {
              if (mounted) {
                ref
                    .read(toastManagerProvider.notifier)
                    .showToast(
                      _l10n.playerSubtitleTaskFailed,
                      style: ToastStyle.liquidGlass,
                      type: ToastType.failed,
                      category: 'subtitle-predownload:${item.trimId}',
                    );
              }
            }
          },
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _showSubtitleSearchDialog = false);
      }
    }
  }

  Future<void> _handleRequestDeleteSubtitle(SubtitleStream subtitle) async {
    final languageName = FnDataConvertor.getLanguageName(
      subtitle.language,
      _iso6391Map,
      _iso6392Map,
    );
    final displayName = StringBuffer(languageName);
    if (subtitle.isExternal == 1)
      displayName.write(_l10n.playerSubtitleExternalSuffix);
    if (subtitle.isDefault == 1)
      displayName.write(_l10n.playerSubtitleDefaultSuffix);

    final confirmed = await showAppDialog<bool>(
      context: context,
      type: AppDialogType.danger,
      title: _l10n.playerSubtitleDeleteTitle,
      content: Text(_l10n.playerSubtitleDeleteConfirm('$displayName')),
      primaryButtonText: _l10n.commonDelete,
      secondaryButtonText: _l10n.commonCancel,
      primaryResult: true,
      secondaryResult: false,
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(fileRepositoryProvider).deleteSubtitle(subtitle.guid);
      if (!mounted) return;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerSubtitleDeleteSuccess,
            style: ToastStyle.liquidGlass,
            type: ToastType.success,
            category: 'subtitle-delete:${subtitle.guid}',
          );
      unawaited(_refreshSubtitleStreams());
    } catch (error) {
      if (!mounted) return;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerSubtitleDeleteFailed('$error'),
            style: ToastStyle.liquidGlass,
            type: ToastType.failed,
            category: 'subtitle-delete:${subtitle.guid}',
          );
    }
  }

  Future<void> _handlePredownloadSimilarSubtitle(
    SubtitleStream subtitle,
  ) async {
    final mediaGuid = _playingInfoCache?.currentFileStream?.guid;
    if (mediaGuid == null || mediaGuid.isEmpty) return;

    try {
      await ref
          .read(fileRepositoryProvider)
          .predownloadSimilarSubtitle(
            mediaGuid: mediaGuid,
            subtitleGuid: subtitle.guid,
          );
      if (!mounted) return;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerSubtitleTaskCreated,
            style: ToastStyle.liquidGlass,
            type: ToastType.success,
            category: 'subtitle-predownload-flyout:${subtitle.guid}',
          );
    } catch (error) {
      if (!mounted) return;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerSubtitleTaskFailed,
            style: ToastStyle.liquidGlass,
            type: ToastType.failed,
            category: 'subtitle-predownload-flyout:${subtitle.guid}',
          );
    }
  }

  Future<void> _openAddNasSubtitleDialog() async {
    if (_showAddNasSubtitleDialog) return;
    final mediaGuid = _playingInfoCache?.currentFileStream?.guid ?? '';
    if (mediaGuid.isEmpty) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerInfoMissingAddNasSubtitle,
            style: ToastStyle.liquidGlass,
            type: ToastType.info,
            category: 'nas-subtitle:${widget.guid}',
          );
      return;
    }

    setState(() => _showAddNasSubtitleDialog = true);
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => AddNasSubtitleDialog(
          title: _l10n.playerSubtitleAddNasTitle,
          currentPath: _resolveCurrentFilePath(),
          toastStyle: ToastStyle.liquidGlass,
          onConfirm: (paths) async {
            try {
              final markResult = await ref
                  .read(fileRepositoryProvider)
                  .markSubtitle(mediaGuid, paths);
              if (!mounted) return;
              ref
                  .read(toastManagerProvider.notifier)
                  .showToast(
                    _l10n.playerSubtitleAddNasSuccess,
                    style: ToastStyle.liquidGlass,
                    type: ToastType.success,
                    category: 'nas-subtitle:$mediaGuid',
                  );
              try {
                await _refreshSubtitleStreams();
              } catch (error) {
                AppTalker.warning(
                  'PlayerScreen',
                  'refresh subtitle streams after NAS mark failed: $error',
                );
              }
              if (!mounted) return;
              // Switch to the newly added subtitle: the guid returned by the
              // mark API is always the target. Prefer the entry from the
              // refreshed stream list; fall back to the API-provided object
              // when it is not listed yet.
              final targetSubtitle =
                  _streamInfo?.subtitleStreams
                      ?.where((s) => s.guid == markResult.guid)
                      .firstOrNull ??
                  markResult.toSubtitleStream();
              await _switchSubtitleWithSessionFlow(targetSubtitle);
            } catch (error) {
              if (!mounted) return;
              final toastManager = ref.read(toastManagerProvider.notifier);
              if (error is FailureInfo &&
                  error.code == ResponseCodes.subtitleAlreadyMarked) {
                toastManager.showToast(
                  _l10n.playerSubtitleAlreadyMarked,
                  style: ToastStyle.liquidGlass,
                  type: ToastType.info,
                  category: 'nas-subtitle:$mediaGuid',
                );
                return;
              }
              toastManager.showToast(
                _l10n.playerSubtitleAddNasFailed('$error'),
                style: ToastStyle.liquidGlass,
                type: ToastType.failed,
                category: 'nas-subtitle:$mediaGuid',
              );
            }
          },
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _showAddNasSubtitleDialog = false);
      }
    }
  }

  Future<void> _pickAndUploadLocalSubtitle() async {
    if (_isUploadingLocalSubtitle) return;
    final mediaGuid =
        _playInfo?.mediaGuid ??
        _playingInfoCache?.currentFileStream?.guid ??
        '';
    if (mediaGuid.isEmpty) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerInfoMissingUploadSubtitle,
            style: ToastStyle.liquidGlass,
            type: ToastType.info,
            category: 'local-subtitle:${widget.guid}',
          );
      return;
    }

    // Re-entrancy guard only — build() never reads this field, so assign it
    // directly instead of calling setState. A setState here rebuilds the
    // entire player tree and drops video frames mid-playback.
    _isUploadingLocalSubtitle = true;
    try {
      final uploaded = await pickAndUploadLocalSubtitles(
        ref: ref,
        context: context,
        mediaGuid: mediaGuid,
        toastStyle: ToastStyle.liquidGlass,
      );
      if (!mounted || uploaded == null) return;
      await _switchToUploadedSubtitle(uploaded: uploaded);
    } finally {
      _isUploadingLocalSubtitle = false;
    }
  }

  /// After a local subtitle upload, refresh the subtitle list and switch
  /// playback to the most recently uploaded subtitle. Mirrors the NAS-mark
  /// flow at [_openAddNasSubtitleDialog]: the upload endpoint returns the
  /// registered [SubtitleStream]; we look it up by guid in the refreshed list
  /// so its language/format fields line up with the cache that downstream
  /// [SubtitleControlFlyout] reads.
  Future<void> _switchToUploadedSubtitle({
    required SubtitleStream uploaded,
  }) async {
    try {
      await _refreshSubtitleStreams();
    } catch (error) {
      AppTalker.warning(
        'PlayerScreen',
        'refresh subtitle streams after local upload failed: $error',
      );
    }
    if (!mounted) return;

    final target =
        _streamInfo?.subtitleStreams
            ?.where((s) => s.guid == uploaded.guid)
            .firstOrNull ??
        uploaded;

    // The "字幕正在切换至" toast is emitted by [_switchSubtitleWithSessionFlow],
    // the single choke point shared by every subtitle-switch path.
    await _switchSubtitleWithSessionFlow(target);
  }

  /// After an online subtitle download, refresh the subtitle list and switch
  /// playback to the downloaded subtitle. Mirrors the NAS-mark flow at
  /// [_openAddNasSubtitleDialog] and the local-upload flow at
  /// [_switchToUploadedSubtitle]: a plain refresh only moves the UI selection,
  /// the running player applies the subtitle only through
  /// [_switchSubtitleWithSessionFlow].
  Future<void> _switchToDownloadedSubtitle(SubtitleStream downloaded) async {
    try {
      await _refreshSubtitleStreams();
    } catch (error) {
      AppTalker.warning(
        'PlayerScreen',
        'refresh subtitle streams after download failed: $error',
      );
    }
    if (!mounted) return;

    final target =
        _streamInfo?.subtitleStreams
            ?.where((s) => s.guid == downloaded.guid)
            .firstOrNull ??
        downloaded;
    await _switchSubtitleWithSessionFlow(target);
  }

  void _syncPlaybackTargetsFromWidget() {
    _currentItemGuid = widget.guid;
    _currentMediaGuid = widget.mediaGuid;
    _requestedAudioGuid = widget.audioGuid;
    _requestedSubtitleGuid = widget.subtitleGuid;
  }

  void _resetPlaybackStateForTargetChange() {
    ref.read(episodeAnalysisControllerProvider.notifier).stopAndClear();
    _introSkipController.dispatch(const SessionDisposed());
    _resolvedSkipSegments = ResolvedSkipSegments.empty();
    _nextEpisodeLoadPhase = NextEpisodeLoadPhase.idle;
    ref.read(danmakuControllerProvider.notifier).clear();
    _danmakuPosition.value = Duration.zero;
    _danmakuResetGeneration++;
    _resetNativeTimeline(targetUs: 0, reason: 'mediaSwitch');
    _disposeHlsSubtitleSession();
    _resetDirectLinkEmbeddedSubtitleState();
    _playRecordTimer?.cancel();
    _lastRecordedPosition = 0;
    _timeline.value = (position: 0, buffered: 0);
    _lastCommandedSeekTarget = 0;
    _lastPositionTickAt = null;
    _duration = 0;
    _selectedAudioGuid = null;
    _selectedSubtitleGuid = null;
    _qualities = [];
    _currentQuality = null;
    _currentResolution = '';
    _currentBitrate = null;
    _playInfo = null;
    _streamInfo = null;
    _playingInfoCache = null;
    _isPlaybackDetailsVisible = false;
    _playbackDetailsAnimClosing = false;
    _playbackDetailsMorphGeneration++;
    _playbackDetailsTranscodeStatus = null;
    _playbackDetailsRefreshTimer?.cancel();
    _playbackDetailsRefreshTimer = null;
    _episodeList = [];
    _currentEpisode = null;
    _nextEpisode = null;
  }

  void _queueQuitPlayback() {
    final cache = _playingInfoCache;
    final playLink = cache?.playLink;
    if (cache == null ||
        cache.isUseDirectLink ||
        playLink == null ||
        playLink.isEmpty) {
      return;
    }

    unawaited(() async {
      try {
        await ref
            .read(mediaPViewModelProvider.notifier)
            .quit(MediaPRequest(playLink: playLink), updateState: false);
      } catch (e) {
        AppTalker.warning('Player', 'quit media failed: $e');
      }
    }());
  }

  Future<void> _switchPlaybackTarget({
    required String guid,
    String? mediaGuid,
    String? audioGuid,
    String? subtitleGuid,
  }) async {
    final isSameTarget =
        guid == _currentItemGuid &&
        mediaGuid == _currentMediaGuid &&
        audioGuid == _requestedAudioGuid &&
        subtitleGuid == _requestedSubtitleGuid;
    if (isSameTarget) return;

    _queueQuitPlayback();

    setState(() {
      _currentItemGuid = guid;
      _currentMediaGuid = mediaGuid;
      _requestedAudioGuid = audioGuid;
      _requestedSubtitleGuid = subtitleGuid;
      _resetPlaybackStateForTargetChange();
      _isLoading = true;
    });

    await _loadAndPlayMedia();
  }

  /// Builds HTTP headers for the video player, mirroring the web player:
  /// - NAS proxy URLs (/media/range, /wp/m3u8) use NAS auth and carry the cloud
  ///   provider headers in X-Wp-Header when streamData.header is present.
  /// - Direct cloud CDN URLs use only the provider headers from streamData.header
  ///   and omit NAS auth, because the request goes to the cloud provider.
  Map<String, String> _buildPlaybackHttpHeaders(
    String playUri,
    PlayingInfoCache? directLinkContext,
  ) {
    final session = directLinkContext ?? _playingInfoCache;
    final cloudHeader = session?.streamInfo?.header;
    if (session?.streamInfo?.cloudStorageInfo?.isStrm == true &&
        !_isNasHostedUrl(playUri)) {
      return strmPlaybackHeaders(cloudHeader);
    }
    final isNasProxy =
        playUri.contains('/v/api/v1/media/range') ||
        playUri.contains('/v/api/v1/wp/m3u8') ||
        _isNasHostedUrl(playUri);

    if (isNasProxy) {
      final headers = _sessionCoordinator.buildPlayerHeaders();
      if (cloudHeader != null && cloudHeader.isNotEmpty) {
        headers['X-Wp-Header'] = jsonEncode(cloudHeader);
      }
      return headers;
    }

    // Provider headers arrive as lists (e.g. `User-Agent: ["Mozilla/5.0 ..."]`).
    // mpv sends each value verbatim, so flattening must follow HTTP semantics:
    // `toString()` would emit a bracketed User-Agent that 115 rejects with
    // 403 invalid signature.
    return strmPlaybackHeaders(cloudHeader);
  }

  /// Whether [playUri] is served by the NAS itself and therefore needs NAS
  /// auth. Covers transcode HLS links (play/play -> /v/media/ID/preset.m3u8
  /// and their .ts segments), which live on the same host:port as the
  /// configured base URL. The browser-based web player gets this for free via
  /// same-origin cookies; mpv needs the headers attached explicitly. Direct
  /// cloud CDN URLs live on other hosts and must not receive NAS credentials.
  bool _isNasHostedUrl(String playUri) {
    final baseUrl = ref.read(preferencesManagerProvider).getBaseUrl();
    return isNasPlaybackOrigin(baseUrl, playUri);
  }

  Future<void> _stopHwdecProbe() async {
    final probe = _hwdecProbePlayer;
    _hwdecProbePlayer = null;
    if (probe != null) {
      try {
        await probe.stop();
      } catch (_) {
        // The probe's finally block may already have disposed it.
      }
    }
  }

  Future<void> _releaseHwdecProbe() async {
    final probeTask = _hwdecProbeTask;
    await _stopHwdecProbe();
    if (probeTask != null) {
      try {
        await probeTask;
      } catch (_) {}
    }
    _hwdecProbeTask = null;
    _hwdecProbeDone = false;
  }

  Future<void> _closePlaybackSource() async {
    _resetLowBandwidthSuggestionState();
    // PlaybackSourceController.close() only releases the proxy/lease; mpv would
    // otherwise keep pre-buffering the old (possibly 4K) stream even while
    // paused and starve /play/play or /play/reset API requests on a weak link.
    final player = _player;
    if (player != null) {
      try {
        await player.stop();
      } catch (_) {
        // Player may already be disposed during route teardown.
      }
    }
    await _playbackSources.close();
  }

  void _stopLowBandwidthMonitorTimer() {
    _lowBandwidthMonitorTimer?.cancel();
    _lowBandwidthMonitorTimer = null;
  }

  void _resetLowBandwidthSuggestionState() {
    _stopLowBandwidthMonitorTimer();
    _lowBandwidthPolicy.reset();
    // Riverpod forbids mutating providers during widget build/unmount; defer
    // removal to a microtask so dispose() is never interrupted midway. Keep
    // _lowBandwidthSuggestionConsumed untouched because quality switching also
    // closes the playback source and must never re-arm suggestions.
    Future.microtask(
      () => _toastManager.removeCategory(_lowBandwidthSuggestionToastCategory),
    );
  }

  void _startLowBandwidthMonitor() {
    if (!mounted || _lowBandwidthSuggestionConsumed) return;
    if (_lowBandwidthMonitorClock.isRunning &&
        _lowBandwidthMonitorClock.elapsed >=
            _lowBandwidthPolicy.startupWindow) {
      return;
    }
    if (_lowBandwidthMonitorTimer != null) return;
    _lowBandwidthMonitorTimer = Timer.periodic(
      _lowBandwidthSampleInterval,
      (_) => unawaited(_sampleLowBandwidth()),
    );
    if (!_lowBandwidthMonitorClock.isRunning) {
      _lowBandwidthMonitorClock.start();
    }
  }

  Future<void> _sampleLowBandwidth() async {
    if (!mounted || _lowBandwidthSampleInFlight) return;
    if (_lowBandwidthSuggestionConsumed) {
      _stopLowBandwidthMonitorTimer();
      return;
    }
    if (_lowBandwidthMonitorClock.elapsed >=
        _lowBandwidthPolicy.startupWindow) {
      _lowBandwidthSuggestionConsumed = true;
      _stopLowBandwidthMonitorTimer();
      return;
    }
    final player = _player;
    final platform = player?.platform;
    final cache = _playingInfoCache;
    // Monitor both original direct-link streams and NAS transcode (HLS)
    // streams during startup; exclude local files and netdisk direct links.
    final isMonitoredSession =
        cache != null &&
        !_isLocalMode &&
        cache.directLinkQualities.isEmpty &&
        platform is NativePlayer;
    if (!isMonitoredSession) {
      _stopLowBandwidthMonitorTimer();
      return;
    }
    final nativePlatform = platform;

    _lowBandwidthSampleInFlight = true;
    try {
      final results = await Future.wait([
        nativePlatform.getProperty('cache-speed', waitForInitialization: false),
        nativePlatform.getProperty(
          'demuxer-cache-duration',
          waitForInitialization: false,
        ),
        nativePlatform.getProperty(
          'paused-for-cache',
          waitForInitialization: false,
        ),
      ]);
      if (!mounted || !identical(_player, player)) return;
      if (_lowBandwidthSuggestionConsumed) return;
      final latestCache = _playingInfoCache;
      if (latestCache == null || latestCache.directLinkQualities.isNotEmpty) {
        _stopLowBandwidthMonitorTimer();
        return;
      }

      final cacheSpeedBps = double.tryParse(results[0].trim());
      final bufferLeadSeconds = double.tryParse(results[1].trim()) ?? 0;
      final pausedForCache = results[2].trim() == 'yes';
      // Bitrate of the stream currently being decoded: for transcode sessions
      // currentVideoStream.bps still holds the original 4K bitrate, so use the
      // selected quality's bitrate instead.
      final currentQuality = _currentQuality ?? latestCache.currentQuality;
      var streamBitrateBps = (currentQuality?.bitrate ?? 0).toDouble();
      if (streamBitrateBps <= 0) {
        streamBitrateBps = (_currentBitrate ?? 0).toDouble();
      }
      if (streamBitrateBps <= 0 && latestCache.isUseDirectLink) {
        streamBitrateBps = (latestCache.currentVideoStream?.bps ?? 0)
            .toDouble();
      }

      final suggestion = _lowBandwidthPolicy.sample(
        elapsed: _lowBandwidthMonitorClock.elapsed,
        isMonitoredSession: true,
        cacheSpeedBytesPerSecond: cacheSpeedBps,
        sourceBitrateBps: streamBitrateBps,
        bufferLeadSeconds: bufferLeadSeconds,
        pausedForCache: pausedForCache,
        qualities: latestCache.currentQualities,
        currentQuality: currentQuality,
      );
      _lowBandwidthSampleTickCount++;
      if (suggestion != null || _lowBandwidthSampleTickCount % 5 == 1) {
        AppTalker.info(
          'Player',
          'low-bandwidth startup sample #$_lowBandwidthSampleTickCount: '
              'speedBps=${cacheSpeedBps?.toStringAsFixed(0)} '
              'bufferLead=${bufferLeadSeconds.toStringAsFixed(2)}s '
              'pausedForCache=$pausedForCache '
              'streamBitrateBps=${streamBitrateBps.toStringAsFixed(0)} '
              'direct=${latestCache.isUseDirectLink} '
              'suggested=${suggestion != null}',
        );
      }
      if (suggestion != null && mounted) {
        _lowBandwidthSuggestionConsumed = true;
        _stopLowBandwidthMonitorTimer();
        _showLowBandwidthSuggestionToast(suggestion);
      }
    } catch (e) {
      AppTalker.warning('Player', 'low-bandwidth sample failed: $e');
    } finally {
      _lowBandwidthSampleInFlight = false;
    }
  }

  void _showLowBandwidthSuggestionToast(
    LowBandwidthQualitySuggestion suggestion,
  ) {
    final target = suggestion.quality;
    final speedMbps = (suggestion.measuredBytesPerSecond * 8 / 1000000)
        .toStringAsFixed(2);
    AppTalker.info(
      'Player',
      'low-bandwidth quality suggestion shown: measured=${speedMbps}Mbps '
          'sourceBitrate=${(suggestion.sourceBitrateBps / 1000000).toStringAsFixed(2)}Mbps '
          'suggest=${target.resolution}/${target.bitrate} '
          'duration=${_lowBandwidthSuggestionToastDuration.inSeconds}s '
          '(manual tap only, no auto switch)',
    );
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          '与 NAS 的连接网速较慢，建议切换至${formatQualityResolutionLabel(target.resolution)}清晰度',
          type: ToastType.info,
          style: ToastStyle.liquidGlass,
          duration: _lowBandwidthSuggestionToastDuration,
          category: _lowBandwidthSuggestionToastCategory,
          coalesce: true,
          contentBuilder: (context, dismiss) => LowBandwidthQualityToastContent(
            suggestion: suggestion,
            onDismiss: dismiss,
            onSelect: () => _applyLowBandwidthQualitySuggestion(target),
          ),
        );
  }

  Future<void> _applyLowBandwidthQualitySuggestion(
    QualityResponse quality,
  ) async {
    if (_isSwitchingFromLowBandwidthToast || !mounted) return;
    _isSwitchingFromLowBandwidthToast = true;
    AppTalker.info(
      'Player',
      'user tapped low-bandwidth toast quality: '
          '${quality.resolution}/${quality.bitrate} -> switching quality',
    );
    try {
      await _onQualitySelected(quality);
    } finally {
      _isSwitchingFromLowBandwidthToast = false;
    }
  }

  Future<void> _closeFailedPlaybackSource(PlaybackSourceLease source) async {
    // Checking ownership and invalidating must happen without an intervening
    // await: a late failure must never close a newer playback source.
    if (!source.isCurrent) return;
    try {
      await _closePlaybackSource();
    } catch (error, stackTrace) {
      AppTalker.error(
        'Player',
        error: error,
        stackTrace: stackTrace,
        message: 'failed playback source cleanup failed',
      );
    }
  }

  bool Function() _capturePlaybackOperation() {
    final loadToken = _loadRequestToken;
    final switchToken = _cloudSwitchToken;
    return () =>
        mounted &&
        loadToken == _loadRequestToken &&
        switchToken == _cloudSwitchToken;
  }

  void _ensurePlaybackOperation(bool Function() isCurrent) {
    if (!isCurrent()) throw const PlaybackSourceSuperseded();
  }

  Future<PlaybackSourceLease> _openMediaWithResume({
    required String playUri,
    required int startPositionMs,
    required SubtitleStream? currentSubtitleStream,
    PlayingInfoCache? directLinkContext,
    bool Function()? isOperationCurrent,
    // When false the media is opened paused and left paused; the caller is
    // responsible for resuming once the video surface can show a frame. Used
    // by the initial load, where the surface is not mounted yet.
    bool resumeWhenReady = true,
  }) async {
    final operationIsCurrent =
        isOperationCurrent ?? _capturePlaybackOperation();
    _ensurePlaybackOperation(operationIsCurrent);
    final player = _player;
    if (player == null) throw const PlaybackSourceSuperseded();
    bool isCurrent() => operationIsCurrent() && identical(_player, player);
    final source = await _playbackSources.prepare(
      playUri: playUri,
      directLinkContext: directLinkContext,
      playerHeaders: _buildPlaybackHttpHeaders(playUri, directLinkContext),
      upstreamHeaders: directLinkContext?.streamInfo?.header ?? const {},
      preferCdnRange: _isDirectLinkCdnRange,
    );
    final platform = player.platform;
    final sourceScheme = Uri.tryParse(source.playUri)?.scheme.toLowerCase();
    final isNetworkSource = sourceScheme == 'http' || sourceScheme == 'https';
    var hrSeekDisabledForResume = false;
    try {
      source.ensureCurrent(isConsumerCurrent: isCurrent);
      // A new source starts with no decoded frame; keep the previous video's
      // size from satisfying this stream's playback verification.
      _decodedVideoWidth = 0;
      _decodedVideoHeight = 0;
      _resetDirectLinkEmbeddedSubtitleState();
      await source.guard(
        () => _applyDirectLinkCachePolicy(player, source),
        isConsumerCurrent: isCurrent,
      );

      // STRM uses the file-scoped start option. A corrective seek during
      // remote index loading can discard the first range before it decodes.
      final fileStart = _isStrmDirect && startPositionMs > 0
          ? Duration(milliseconds: startPositionMs)
          : null;
      if (platform is NativePlayer) {
        // media_kit defaults to hr-seek=yes, which makes mpv download and
        // decode-discard every packet from the preceding keyframe up to the
        // exact resume timestamp. On high-bitrate remote files with sparse Cues
        // (and a slow link) that pre-read can take minutes of black screen.
        // Land on the nearest keyframe first; restore hr-seek in `finally` so
        // later user-initiated seeks keep exact positioning.
        if (isNetworkSource) {
          await source.guard(
            () => platform.setProperty(
              'hr-seek',
              'no',
              waitForInitialization: false,
            ),
            isConsumerCurrent: isCurrent,
          );
          hrSeekDisabledForResume = true;
          AppTalker.info(
            'Player',
            'network resume uses keyframe seek (hr-seek=no) '
                'startMs=$startPositionMs playUri=${source.playUri}',
          );
        }
        await source.guard(
          () => platform.setProperty(
            'start',
            startPositionMs > 0 && fileStart == null
                ? (startPositionMs / 1000).toStringAsFixed(3)
                : 'none',
          ),
          isConsumerCurrent: isCurrent,
        );
      }
      await openPlaybackSource(
        source: source,
        configureSsl: (uri) => applySslTrustToPlayer(player, uri),
        isConsumerCurrent: isCurrent,
        // Tell the composition host a new media generation starts before mpv
        // is actually asked to load, so stale frames from the previous
        // generation cannot be mistaken for this one's first frame.
        open: () async {
          await _beginCompositionMedia(
            requestToken: _loadRequestToken,
            // The initial load opens paused and resumes after the surface
            // mounts and the native first-frame wait settles.
            openPaused: !resumeWhenReady,
          );
          source.ensureCurrent(isConsumerCurrent: isCurrent);
          return player.open(
            Media(
              source.playUri,
              start: fileStart,
              httpHeaders: source.playerHeaders.isEmpty
                  ? null
                  : source.playerHeaders,
            ),
            // Opening with `play: true` lets mpv emit audio the instant it
            // decodes, which happens before the Flutter video surface is in the
            // tree - the source of the "sound first, picture later" start. The
            // initial load opens paused and resumes after the surface mounts;
            // later opens (quality switches, reopens) have a surface already and
            // may start immediately.
            play: resumeWhenReady,
          );
        },
      );
      _setupDirectLinkEmbeddedSubtitleTracking(source);
      // mpv consumes `start` when the media loads, so the write above is lost
      // whenever the previous source left a position behind - playback then
      // starts at 0 and only the correction seek catches up, which shows a
      // flash of the opening. Re-applying it after open guarantees the target.
      if (platform is NativePlayer &&
          startPositionMs > 0 &&
          fileStart == null) {
        await source.guard(
          () => platform.setProperty(
            'start',
            (startPositionMs / 1000).toStringAsFixed(3),
          ),
          isConsumerCurrent: isCurrent,
        );
      }
      final deferAudio = _isStrmDirect && !resumeWhenReady;
      if (_playingInfoCache?.isUseDirectLink == true && !deferAudio) {
        await source.guard(
          () => _applyInitialDirectLinkAudioTrack(source: source),
          isConsumerCurrent: isCurrent,
        );
      }

      if (_isSupportedExternalSubtitle(currentSubtitleStream)) {
        _applyExternalSubtitleAsync(
          currentSubtitleStream!,
          _loadRequestToken,
          source: source,
        );
      } else if (_isDirectLinkEmbeddedSubtitle(currentSubtitleStream)) {
        final tracksReady = await source.guard(
          () => _waitForDirectLinkEmbeddedSubtitleTracks(
            subtitleStream: currentSubtitleStream,
            loadToken: _loadRequestToken,
            source: source,
          ),
          isConsumerCurrent: isCurrent,
        );
        if (tracksReady) {
          await source.guard(
            () => _applyCurrentSubtitleTrack(
              currentSubtitleStream,
              source: source,
            ),
            isConsumerCurrent: isCurrent,
          );
        } else {
          _pendingEmbeddedSubtitleGuid = currentSubtitleStream!.guid;
        }
      } else {
        await source.guard(
          () =>
              _applyCurrentSubtitleTrack(currentSubtitleStream, source: source),
          isConsumerCurrent: isCurrent,
        );
      }
      if (fileStart == null) {
        await source.guard(
          () => _verifyAndCorrectResume(
            startPositionMs,
            source,
            keyframeOnly: isNetworkSource,
          ),
          isConsumerCurrent: isCurrent,
        );
      }
      // The initial load opens paused (see [resumeWhenReady]); its caller
      // resumes once the video surface is mounted and painted. Every other
      // caller has a surface already, so resume here to preserve the old
      // unpause-at-open behavior.
      if (resumeWhenReady) {
        await source.guard(() => player.play(), isConsumerCurrent: isCurrent);
      }
      return source;
    } catch (_) {
      await _closeFailedPlaybackSource(source);
      rethrow;
    } finally {
      if (hrSeekDisabledForResume && platform is NativePlayer) {
        try {
          await platform.setProperty(
            'hr-seek',
            'yes',
            waitForInitialization: false,
          );
        } catch (_) {
          // Player may have been disposed if this open was superseded.
        }
      }
    }
  }

  PlayRecordRequest? _buildPlayRecordRequest({
    required int positionSeconds,
    required String instanceId,
    required String instanceName,
    PlayingInfoCache? cacheOverride,
  }) {
    // Route play/record requests through a pure builder so direct-link and
    // HLS sessions pick the correct play_link source consistently.
    final cache = cacheOverride ?? _playingInfoCache;
    if (_isLocalMode && cache != null) {
      // Local embedded/sidecar tracks have no server guids; omit both fields
      // rather than reporting local track ids or borrowing playInfo guids.
      return buildPlayRecordRequest(
        positionSeconds: positionSeconds,
        fallbackItemGuid: _currentItemGuid,
        instanceId: instanceId,
        instanceName: instanceName,
        cache: cache,
        useAudioGuidOverride: true,
        audioGuid: '',
        useSubtitleGuidOverride: true,
        subtitleGuid: null,
      );
    }
    return buildPlayRecordRequest(
      positionSeconds: positionSeconds,
      fallbackItemGuid: _currentItemGuid,
      instanceId: instanceId,
      instanceName: instanceName,
      cache: cache,
    );
  }

  void _queuePlayRecordUpdate({
    int? positionMs,
    PlayingInfoCache? cacheOverride,
  }) {
    if (!_isInitialized) return;
    if (_isLocalMode && !_localServerMetadataAvailable) return;

    final player = _player;
    final cache = cacheOverride ?? _playingInfoCache;
    if (player == null || cache == null) return;

    final targetMs = positionMs ?? player.state.position.inMilliseconds;
    if (targetMs < 0) return;

    unawaited(() async {
      try {
        // Resolve the current instance metadata right before sending play/record.
        final instanceContext = await ref
            .read(playerInstanceContextServiceProvider)
            .loadContext();
        final request = _buildPlayRecordRequest(
          positionSeconds: targetMs ~/ 1000,
          instanceId: instanceContext.instanceId,
          instanceName: instanceContext.instanceName,
          cacheOverride: cacheOverride,
        );
        if (request == null) return;
        await ref.read(playerServiceProvider).updatePlayRecord(request);
      } catch (_) {
        // PlayRecord failure must not affect the main playback flow.
      }
    }());
  }

  Future<PlaybackSourceLease?> _reopenPlaybackFromPlayLink({
    required String playLink,
    required int startPositionMs,
    bool resumeWhenReady = true,
  }) async {
    final isCurrent = _capturePlaybackOperation();
    await _closePlaybackSource();
    _ensurePlaybackOperation(isCurrent);
    final prefs = ref.read(preferencesManagerProvider);
    final baseUrl = prefs.getBaseUrl() ?? '';
    final cache = _playingInfoCache;
    if (baseUrl.isEmpty || cache == null) return null;

    final playUri = _sessionCoordinator.absolutePlayUrl(baseUrl, playLink);
    final dio = ref.read(dioClientProvider).dio;
    final prepared = await _sessionCoordinator.preparePlaySourceForMediaKit(
      playUri: playUri,
      currentSubtitleStream: cache.currentSubtitleStream,
    );
    _ensurePlaybackOperation(isCurrent);
    _prepareHlsSubtitleOverlayMode(
      subtitleStream: cache.currentSubtitleStream,
      subtitlePlaylistUrl: prepared.subtitlePlaylistUrl,
    );
    final source = await _openMediaWithResume(
      playUri: prepared.playUri,
      isOperationCurrent: isCurrent,
      startPositionMs: startPositionMs,
      currentSubtitleStream: cache.currentSubtitleStream,
      resumeWhenReady: resumeWhenReady,
    );
    source.ensureCurrent(isConsumerCurrent: isCurrent);
    _startHlsSubtitleSessionAsync(
      dio: dio,
      subtitleStream: cache.currentSubtitleStream,
      subtitlePlaylistUrl: prepared.subtitlePlaylistUrl,
      startPositionMs: startPositionMs,
      loadToken: _loadRequestToken,
    );
    return source;
  }

  Future<PlaybackSourceLease?> _reopenPlaybackWithDirectLink({
    required int startPositionMs,
  }) async {
    final isCurrent = _capturePlaybackOperation();
    await _closePlaybackSource();
    _ensurePlaybackOperation(isCurrent);
    final cache = _playingInfoCache;
    final videoStream = cache?.currentVideoStream;
    if (cache == null || videoStream == null) return null;

    // Cloud media reopens with the 原画 direct-link quality (index 0) and
    // restores the netdisk quality list in the UI; local files keep the
    // plain link.
    final directQualities = cache.directLinkQualities;
    final isCloud = directQualities.isNotEmpty;
    final cloudStorageType =
        cache.streamInfo?.cloudStorageInfo?.cloudStorageType;
    final filtered = PlayerSessionCoordinator.filterDirectLinkQualities(
      qualities: directQualities,
      cloudStorageType: cloudStorageType,
    );
    final visibleQualities = filtered.qualities.isNotEmpty
        ? filtered.qualities
        : directQualities;
    final visibleOriginalIndices = filtered.originalIndices.isNotEmpty
        ? filtered.originalIndices
        : List<int>.generate(directQualities.length, (i) => i);
    final originalIndex = isCloud ? visibleOriginalIndices.first : null;
    final directLink = await _sessionCoordinator.getDirectPlayLink(
      mediaGuid: videoStream.mediaGuid,
      startPositionMs: startPositionMs,
      directLinkQualityIndex: originalIndex,
      directLinkQualities: directQualities,
      cloudStorageType: cloudStorageType,
      directLinkAudioIndex: _playInfo?.directLinkAudioIndex,
    );
    _ensurePlaybackOperation(isCurrent);
    final convertedQualities = isCloud
        ? visibleQualities.map((q) => q.toQualityResponse()).toList()
        : null;
    _playingInfoCache = cache.copyWith(
      playLink: null,
      playRecordLink: _sessionCoordinator.ensureDirectPlayRecordLink(
        cache.playRecordLink,
      ),
      isUseDirectLink: true,
      directLinkQualityIndex: originalIndex,
      currentQualities: convertedQualities ?? cache.currentQualities,
      currentQuality: isCloud
          ? convertedQualities!.first
          : cache.currentQuality,
    );
    ref
        .read(playerViewModelProvider.notifier)
        .updatePlayingInfo(_playingInfoCache);
    _disposeHlsSubtitleSession();
    return _openMediaWithResume(
      playUri: directLink.playUri,
      directLinkContext: _playingInfoCache,
      isOperationCurrent: isCurrent,
      startPositionMs: directLink.effectiveStartMs,
      currentSubtitleStream: _playingInfoCache?.currentSubtitleStream,
    );
  }

  Future<PlaybackSourceLease?> _handlePlayPlaySuccess(
    PlayPlayResponse response, {
    required int startPositionMs,
  }) async {
    final cache = _playingInfoCache;
    if (cache == null) return null;

    _playingInfoCache = cache.copyWith(
      playLink: response.playLink,
      playRecordLink: null,
      isUseDirectLink: false,
    );
    ref
        .read(playerViewModelProvider.notifier)
        .updatePlayingInfo(_playingInfoCache);
    return _reopenPlaybackFromPlayLink(
      playLink: response.playLink,
      startPositionMs: startPositionMs,
    );
  }

  Future<void> _handleQuitSuccess(MediaResetQualityResponse response) async {
    ref.read(mediaPViewModelProvider.notifier).clearQuitResponse();
    if (response.result != 'succ' || _player == null) {
      return;
    }

    try {
      final startPositionMs = _player!.state.position.inMilliseconds;
      final source = await _reopenPlaybackWithDirectLink(
        startPositionMs: startPositionMs,
      );

      if (source == null) return;
      final verified = await _verifyPlaybackStarted(
        source: source,
        label: 'quit-reopen-direct',
      );
      if (!verified && mounted) {
        if (_verifyKeepSourceOpenForLowBandwidth) {
          _startLowBandwidthMonitor();
        } else {
          await _fallbackToHlsFromDirectLink(startPositionMs: startPositionMs);
        }
      }

      if (mounted) {
        setState(() {
          _isLoading = false;
          _currentQuality = _playingInfoCache?.currentQuality;
          _currentResolution = _currentQuality?.resolution ?? '';
          _currentBitrate = _currentQuality?.bitrate;
          // Cloud media reopens as a netdisk direct-link session; the flyout
          // list must follow the converted direct-link qualities.
          if (_playingInfoCache?.directLinkQualities.isNotEmpty ?? false) {
            _qualities = _playingInfoCache!.currentQualities;
          }
        });
      }
    } catch (e) {
      if (e is PlaybackSourceSuperseded) return;
      AppTalker.warning('Player', 'handle quit success failed: $e');
      if (mounted) {
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.playerSwitchOriginalQualityFailed('$e'),
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
              category: 'playback-source:${widget.guid}',
            );
        setState(() => _isLoading = false);
      }
    }
  }

  void _handleResetQualitySuccess(MediaResetQualityResponse response) {
    ref.read(mediaPViewModelProvider.notifier).clearResetQualityResponse();
    if (response.result != 'succ' || !mounted) {
      return;
    }
    // A quality reset can reuse the same mpv source without another open.
    unawaited(_refreshCacheBudget());
    setState(() {
      _isLoading = false;
      _currentQuality = _playingInfoCache?.currentQuality;
      _currentResolution = _currentQuality?.resolution ?? '';
      _currentBitrate = _currentQuality?.bitrate;
    });
  }

  void _handleResetAudioSuccess(MediaResetQualityResponse response) {
    ref.read(mediaPViewModelProvider.notifier).clearResetAudioResponse();
    if (response.result != 'succ' || !mounted) {
      return;
    }
    setState(() {
      _isLoading = false;
      _selectedAudioGuid = _playingInfoCache?.currentAudioStream?.guid;
    });
  }

  Future<void> _handleResetSubtitleSuccess(
    MediaResetQualityResponse response,
  ) async {
    ref.read(mediaPViewModelProvider.notifier).clearResetSubtitleResponse();
    if (response.result != 'succ') {
      if (mounted) {
        setState(() {
          _isSubtitleSwitching = false;
          _isLoading = false;
        });
      }
      return;
    }

    final cache = _playingInfoCache;
    if (cache == null) {
      if (mounted) {
        setState(() {
          _isSubtitleSwitching = false;
          _isLoading = false;
        });
      }
      return;
    }
    try {
      final player = _player;
      final link = cache.playLink;
      if (player != null &&
          !cache.isUseDirectLink &&
          link != null &&
          _sessionCoordinator.looksLikeM3u8(link) &&
          PlayerSessionCoordinator.requiresSubtitleReopen(
            previous: cache.previousSubtitle,
            next: cache.currentSubtitleStream,
          )) {
        final source = await _reopenPlaybackFromPlayLink(
          playLink: link,
          startPositionMs: player.state.position.inMilliseconds,
          resumeWhenReady: player.state.playing,
        );
        if (!mounted || source == null || !source.isCurrent) return;
        setState(() {
          _isSubtitleSwitching = false;
          _isLoading = false;
          _selectedSubtitleGuid = cache.currentSubtitleStream?.guid;
        });
        return;
      }
      final dio = ref.read(dioClientProvider).dio;
      final baseUrl = ref.read(preferencesManagerProvider).getBaseUrl() ?? '';
      final subtitlePlaylistUrl =
          cache.playLink != null &&
              baseUrl.isNotEmpty &&
              _sessionCoordinator.looksLikeM3u8(cache.playLink!)
          ? (await _sessionCoordinator.preparePlaySourceForMediaKit(
              playUri: _sessionCoordinator.absolutePlayUrl(
                baseUrl,
                cache.playLink!,
              ),
              currentSubtitleStream: cache.currentSubtitleStream,
            )).subtitlePlaylistUrl
          : null;
      final startPositionMs = _player?.state.position.inMilliseconds ?? 0;
      _prepareHlsSubtitleOverlayMode(
        subtitleStream: cache.currentSubtitleStream,
        subtitlePlaylistUrl: subtitlePlaylistUrl,
      );

      if (_isSupportedExternalSubtitle(cache.currentSubtitleStream)) {
        _startHlsSubtitleSessionAsync(
          dio: dio,
          subtitleStream: cache.currentSubtitleStream,
          subtitlePlaylistUrl: subtitlePlaylistUrl,
          startPositionMs: startPositionMs,
          loadToken: _loadRequestToken,
        );
        _applyExternalSubtitleAsync(
          cache.currentSubtitleStream!,
          _loadRequestToken,
        );
        if (mounted) {
          setState(() {
            _isSubtitleSwitching = false;
            _isLoading = false;
            _selectedSubtitleGuid = cache.currentSubtitleStream?.guid;
          });
        }
      } else {
        await _applyCurrentSubtitleTrack(cache.currentSubtitleStream);
        if (!mounted) {
          return;
        }
        _startHlsSubtitleSessionAsync(
          dio: dio,
          subtitleStream: cache.currentSubtitleStream,
          subtitlePlaylistUrl: subtitlePlaylistUrl,
          startPositionMs: startPositionMs,
          loadToken: _loadRequestToken,
        );
        if (mounted) {
          setState(() {
            _isSubtitleSwitching = false;
            _isLoading = false;
            _selectedSubtitleGuid = cache.currentSubtitleStream?.guid;
          });
        }
      }
    } catch (e) {
      AppTalker.warning('Player', 'handle reset subtitle success failed: $e');
      if (mounted) {
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.playerSubtitleSwitchFailed('$e'),
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
              category: 'subtitle-switch:${widget.guid}',
            );
        setState(() {
          _isSubtitleSwitching = false;
          _isLoading = false;
        });
      }
    }
  }

  PlayerSeekExecutor _createSeekExecutor({
    PlaybackSourceLease? source,
    bool keyframeOnly = false,
  }) {
    final sourceCache = source == null ? null : _playingInfoCache;
    return PlayerSeekExecutor(
      playerAdapter: CallbackPlayerSeekAdapter((targetMilliseconds) async {
        final player = _player;
        if (player == null) return;
        final nativePlatform = player.platform;
        Future<void> issueSeek() async {
          if (keyframeOnly && nativePlatform is NativePlayer) {
            await nativePlatform.command([
              'seek',
              (targetMilliseconds / 1000).toStringAsFixed(4),
              'absolute+keyframes',
            ]);
          } else {
            await player.seek(Duration(milliseconds: targetMilliseconds));
          }
        }

        if (source == null) {
          await issueSeek();
        } else {
          await source.guard(
            issueSeek,
            isConsumerCurrent: () => mounted && identical(_player, player),
          );
        }
      }),
      authoritativeDurationMilliseconds: () => _duration,
      resetDanmaku: () => _danmakuResetGeneration++,
      updateDanmakuPosition: (targetMilliseconds) {
        _danmakuPosition.value = Duration(milliseconds: targetMilliseconds);
        _resetNativeTimeline(targetUs: targetMilliseconds * 1000);
      },
      updatePlayRecord: (targetMilliseconds) {
        _queuePlayRecordUpdate(
          positionMs: targetMilliseconds,
          cacheOverride: sourceCache,
        );
      },
      notifyUserSeekStarted: () {
        _introSkipController.dispatch(const UserSeekStarted());
      },
      notifyUserSeekCompleted: () {
        _introSkipController.dispatch(const UserSeekCompleted());
      },
    );
  }

  Future<void> _verifyAndCorrectResume(
    int startPositionMs,
    PlaybackSourceLease source, {
    bool keyframeOnly = false,
  }) async {
    final player = _player;
    if (player == null || startPositionMs <= 0) return;

    final resumeExecutor = _createSeekExecutor(
      source: source,
      keyframeOnly: keyframeOnly,
    );

    // Wait until the media is actually ready before deciding whether to seek.
    // - Direct links: the mpv `start` property already applied the resume, so
    //   bail out as soon as position matches the target.
    // - HLS/transcode streams: the `start` property is ignored and a seek
    //   issued before the stream reports a real duration is dropped by mpv.
    //   So wait for duration > 0 (stream loaded) before the correction seek.
    for (int attempt = 0; attempt < 30; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      source.ensureCurrent(isConsumerCurrent: () => mounted);
      final state = player.state;
      final positionMs = state.position.inMilliseconds;
      final durationMs = state.duration.inMilliseconds;
      if (positionMs > 0 && (positionMs - startPositionMs).abs() <= 3000) {
        return;
      }
      if (durationMs > 0) {
        break;
      }
    }

    final currentPosition = player.state.position.inMilliseconds;
    final deviation = (currentPosition - startPositionMs).abs();

    if (deviation <= 3000) {
      return;
    }

    // mpv start property didn't fully apply. Correct through the runtime seek
    // executor without classifying the correction as a user interaction.
    source.ensureCurrent(isConsumerCurrent: () => mounted);
    await resumeExecutor.performSeek(
      targetMilliseconds: startPositionMs,
      origin: PlayerSeekOrigin.resumeCorrection,
    );
    await Future<void>.delayed(const Duration(milliseconds: 400));
    source.ensureCurrent(isConsumerCurrent: () => mounted);

    // If the seek was still dropped (stream not fully ready), retry once now
    // that duration is known so the correction is not silently lost.
    final afterSeekPosition = player.state.position.inMilliseconds;
    final afterSeekDeviation = (afterSeekPosition - startPositionMs).abs();
    if (!keyframeOnly &&
        afterSeekDeviation > 3000 &&
        player.state.duration.inMilliseconds > 0) {
      source.ensureCurrent(isConsumerCurrent: () => mounted);
      await resumeExecutor.performSeek(
        targetMilliseconds: startPositionMs,
        origin: PlayerSeekOrigin.resumeCorrection,
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      source.ensureCurrent(isConsumerCurrent: () => mounted);
    }
  }

  bool _isSupportedExternalSubtitle(SubtitleStream? subtitleStream) {
    if (subtitleStream == null || subtitleStream.isExternal != 1) {
      return false;
    }
    const supportedFormats = {'srt', 'ass', 'ssa', 'vtt'};
    return supportedFormats.contains(subtitleStream.format.toLowerCase());
  }

  bool _isDirectLinkEmbeddedSubtitle(SubtitleStream? subtitleStream) {
    final cache = _playingInfoCache;
    return subtitleStream != null &&
        subtitleStream.isExternal != 1 &&
        cache?.isUseDirectLink == true &&
        !_useHlsSubtitleOverlay;
  }

  /// 网盘直连播放且当前选择的是转码画质（非原画）。此时网盘方不提供内置
  /// 字幕轨道（对齐 web 端 `isDirectLinkEnabled && !isRemuxQuality`，STRM
  /// 除外）：字幕列表需隐藏内置字幕并提示「直连播放缺失内置字幕」。
  bool get _isDirectLinkTranscodePlayback {
    if (_isLocalMode) return false;
    final cache = _playingInfoCache;
    if (cache == null || !cache.isUseDirectLink) return false;
    final streamInfo = cache.streamInfo;
    if (streamInfo == null || !streamInfo.isCloudDirectMedia) return false;
    return PlayerSessionCoordinator.isDirectLinkTranscodePlayback(
      directLinkQualities: cache.directLinkQualities,
      directLinkQualityIndex: cache.directLinkQualityIndex,
      cloudStorageType: streamInfo.cloudStorageInfo?.cloudStorageType,
      isStrm: streamInfo.cloudStorageInfo?.isStrm ?? false,
    );
  }

  /// 传给字幕面板的列表：直连转码播放时过滤掉内置字幕（对齐 web 端
  /// `p_` 过滤器：仅保留 isExternal / extraFile 字幕）。
  List<SubtitleStream> get _subtitleStreamsForPanel {
    final cache = _playingInfoCache;
    final all = cache?.currentSubtitleStreamList ?? const <SubtitleStream>[];
    if (!_isDirectLinkTranscodePlayback) return all;
    return all
        .where(
          (subtitle) => subtitle.isExternal == 1 || subtitle.extraFile == 1,
        )
        .toList();
  }

  // Detect subtitles that pin every event to absolute coordinates via
  // \pos/\move (e.g. danmaku). For those, the global sub-pos has no effect,
  // so the vertical-position control should be disabled in the UI.
  bool _detectPositionLockedSubtitle(String content, String format) {
    final normalizedFormat = format.toLowerCase();
    if (normalizedFormat != 'ass' && normalizedFormat != 'ssa') {
      return false;
    }
    final dialogueLines = content
        .split('\n')
        .where((line) => line.trimLeft().startsWith('Dialogue:'))
        .toList();
    if (dialogueLines.isEmpty) {
      return false;
    }
    final positionedCount = dialogueLines
        .where((line) => line.contains('\\pos') || line.contains('\\move'))
        .length;
    // Treat as position-locked when the vast majority of events are absolutely
    // positioned, which is the signature of danmaku / effect-only tracks.
    return positionedCount / dialogueLines.length >= 0.8;
  }

  void _updatePositionLockedSubtitle(String content, String format) {
    final locked = _detectPositionLockedSubtitle(content, format);
    if (locked == _isPositionLockedSubtitle) return;
    if (!mounted) {
      _isPositionLockedSubtitle = locked;
      return;
    }
    setState(() => _isPositionLockedSubtitle = locked);
  }

  void _clearPositionLockedSubtitle() {
    if (!_isPositionLockedSubtitle) {
      return;
    }
    if (!mounted) {
      _isPositionLockedSubtitle = false;
      return;
    }
    setState(() => _isPositionLockedSubtitle = false);
  }

  bool _areSubtitleSettingsEqual(
    SubtitleSettings? left,
    SubtitleSettings right,
  ) {
    return left != null &&
        left.offsetSeconds == right.offsetSeconds &&
        left.verticalPosition == right.verticalPosition &&
        left.fontScale == right.fontScale &&
        left.fontSize == right.fontSize &&
        left.fontColor == right.fontColor &&
        left.backgroundColor == right.backgroundColor;
  }

  bool get _isCurrentSubtitleMpvAdjustable {
    final subtitleStream = _playingInfoCache?.currentSubtitleStream;
    return _isSupportedExternalSubtitle(subtitleStream) ||
        _isDirectLinkEmbeddedSubtitle(subtitleStream);
  }

  Future<void> _applySubtitleSettingsToMpv(
    SubtitleSettings settings, {
    PlaybackSourceLease? source,
  }) async {
    final player = _player;
    if (player == null || !_isCurrentSubtitleMpvAdjustable) {
      return;
    }

    final platform = player.platform;
    if (platform is! NativePlayer) {
      return;
    }

    final subPos = _mpvSubPosForVerticalPosition(
      settings.verticalPosition,
      isBitmap: _isCurrentSubtitleBitmap,
    );
    try {
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      await platform.setProperty(
        'sub-delay',
        (-settings.offsetSeconds).toStringAsFixed(3),
      );
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      await platform.setProperty(
        'sub-scale',
        settings.fontScale.toStringAsFixed(3),
      );
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      await platform.setProperty(
        'sub-font',
        AppFonts.primaryFor(ref.read(settingsProvider).language),
      );
      // Let subtitles render into letterbox bars so the slider maps across the
      // whole window height instead of only the video area.
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      await platform.setProperty('sub-ass-force-margins', 'yes');
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      await platform.setProperty('sub-pos', subPos);
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      await platform.setProperty('sub-visibility', 'yes');
    } catch (e) {
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      AppTalker.warning('Player', 'apply subtitle settings to mpv failed: $e');
    }
  }

  void _applyExternalSubtitleAsync(
    SubtitleStream subtitleStream,
    int loadToken, {
    PlaybackSourceLease? source,
  }) {
    unawaited(() async {
      try {
        if (_isLocalSidecarSubtitleStream(subtitleStream)) {
          await _applyLocalSidecarSubtitle(subtitleStream);
          return;
        }
        final content = await ref
            .read(playerServiceProvider)
            .downloadExternalSubtitle(subtitleStream.guid);
        source?.ensureCurrent(isConsumerCurrent: () => mounted);
        final player = _player;
        if (!mounted || player == null || loadToken != _loadRequestToken) {
          return;
        }

        final expectedSubtitleGuid =
            _requestedSubtitleGuid ?? _selectedSubtitleGuid;
        if (expectedSubtitleGuid != null &&
            expectedSubtitleGuid != subtitleStream.guid) {
          return;
        }

        _clearPositionLockedSubtitle();
        if (_isLocalMode) _sealLocalTrackCapture();
        await player.setSubtitleTrack(SubtitleTrack.no());
        source?.ensureCurrent(isConsumerCurrent: () => mounted);
        await player.setSubtitleTrack(
          SubtitleTrack.data(
            content,
            title: subtitleStream.title.isNotEmpty
                ? subtitleStream.title
                : null,
            language: subtitleStream.language.isNotEmpty
                ? subtitleStream.language
                : null,
          ),
        );
        source?.ensureCurrent(isConsumerCurrent: () => mounted);
        _updatePositionLockedSubtitle(content, subtitleStream.format);
        await _applySubtitleSettingsToMpv(
          ref.read(subtitleSettingsProvider),
          source: source,
        );
      } catch (e) {
        if (e is PlaybackSourceSuperseded || source?.isCurrent == false) return;
        AppTalker.warning('Player', 'apply external subtitle async failed: $e');
      }
    }());
  }

  SubtitleTrack? _resolveDirectLinkSubtitleTrack(
    SubtitleStream subtitleStream,
  ) {
    final cache = _playingInfoCache;
    if (cache == null) {
      return null;
    }
    return _directLinkSubtitleTrackResolver.resolve(
      subtitleStreams: cache.currentSubtitleStreamList,
      subtitleTracks: _embeddedSubtitleTracks,
      targetSubtitle: subtitleStream,
    );
  }

  Future<bool> _applyDirectLinkEmbeddedSubtitleTrack(
    SubtitleStream subtitleStream, {
    PlaybackSourceLease? source,
  }) async {
    source?.ensureCurrent(isConsumerCurrent: () => mounted);
    final player = _player;
    if (player == null) {
      return false;
    }

    final targetTrack = _resolveDirectLinkSubtitleTrack(subtitleStream);
    if (targetTrack == null) {
      _pendingEmbeddedSubtitleGuid = subtitleStream.guid;
      return false;
    }

    _clearPositionLockedSubtitle();
    final platform = player.platform;
    try {
      if (platform is NativePlayer) {
        // Use mpv sid directly to avoid the heavier synchronized track-switch
        // path on hot subtitle interactions.
        await platform.setProperty(
          'sid',
          targetTrack.id,
          waitForInitialization: false,
        );
      } else {
        await player.setSubtitleTrack(targetTrack);
      }
    } catch (error) {
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      AppTalker.warning(
        'Player',
        'lightweight sid switch failed, fallback to setSubtitleTrack: $error',
      );
      await player.setSubtitleTrack(targetTrack);
    }

    source?.ensureCurrent(isConsumerCurrent: () => mounted);
    _pendingEmbeddedSubtitleGuid = null;
    await _applySubtitleSettingsToMpv(
      ref.read(subtitleSettingsProvider),
      source: source,
    );
    return true;
  }

  Future<void> _handleDirectLinkEmbeddedSubtitleSwitchFailure({
    required int requestToken,
    required SubtitleStream targetSubtitle,
    required Object error,
  }) async {
    if (requestToken != _embeddedSubtitleSwitchToken) {
      return;
    }

    final previousSubtitle = _pendingEmbeddedSubtitlePrevious;
    final cache = _playingInfoCache;
    if (cache != null &&
        cache.currentSubtitleStream?.guid == targetSubtitle.guid) {
      _playingInfoCache = cache.copyWith(
        currentSubtitleStream: previousSubtitle,
        previousSubtitle: previousSubtitle,
      );
      ref
          .read(playerViewModelProvider.notifier)
          .updatePlayingInfo(_playingInfoCache);
    }
    _pendingEmbeddedSubtitleGuid = null;
    _pendingEmbeddedSubtitlePrevious = null;
    AppTalker.warning(
      'Player',
      'direct-link embedded subtitle switch failed: $error',
    );
    if (!mounted) {
      _selectedSubtitleGuid = previousSubtitle?.guid;
      return;
    }
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          _l10n.playerSubtitleSwitchFailed('$error'),
          style: ToastStyle.liquidGlass,
          type: ToastType.failed,
          category: 'subtitle-switch:${widget.guid}',
        );
    setState(() {
      _selectedSubtitleGuid = previousSubtitle?.guid;
    });
  }

  Future<void> _tryApplyPendingDirectLinkEmbeddedSubtitleSwitch({
    required int requestToken,
  }) async {
    if (requestToken != _embeddedSubtitleSwitchToken) {
      return;
    }
    final pendingGuid = _pendingEmbeddedSubtitleGuid;
    final cache = _playingInfoCache;
    final targetSubtitle = cache?.currentSubtitleStream;
    if (pendingGuid == null ||
        targetSubtitle == null ||
        targetSubtitle.guid != pendingGuid ||
        !_isDirectLinkEmbeddedSubtitle(targetSubtitle)) {
      return;
    }

    try {
      final applied = await _applyDirectLinkEmbeddedSubtitleTrack(
        targetSubtitle,
      );
      if (!applied || requestToken != _embeddedSubtitleSwitchToken) {
        return;
      }
      _pendingEmbeddedSubtitlePrevious = null;
      if (!mounted) {
        _selectedSubtitleGuid = targetSubtitle.guid;
        return;
      }
      setState(() => _selectedSubtitleGuid = targetSubtitle.guid);
    } catch (error) {
      await _handleDirectLinkEmbeddedSubtitleSwitchFailure(
        requestToken: requestToken,
        targetSubtitle: targetSubtitle,
        error: error,
      );
    }
  }

  void _scheduleDirectLinkEmbeddedSubtitleSwitch({
    required SubtitleStream targetSubtitle,
    required SubtitleStream? previousSubtitle,
  }) {
    final requestToken = ++_embeddedSubtitleSwitchToken;
    _pendingEmbeddedSubtitleGuid = targetSubtitle.guid;
    _pendingEmbeddedSubtitlePrevious = previousSubtitle;
    unawaited(
      _tryApplyPendingDirectLinkEmbeddedSubtitleSwitch(
        requestToken: requestToken,
      ),
    );
  }

  Future<void> _applyCurrentSubtitleTrack(
    SubtitleStream? subtitleStream, {
    bool strict = false,
    PlaybackSourceLease? source,
  }) async {
    source?.ensureCurrent(isConsumerCurrent: () => mounted);
    final player = _player;
    if (player == null) return;

    if (subtitleStream == null) {
      _clearPendingEmbeddedSubtitleSwitch();
      _clearPositionLockedSubtitle();
      await player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }

    if (_isLocalEmbeddedSubtitleStream(subtitleStream)) {
      _clearPendingEmbeddedSubtitleSwitch();
      final applied = await _applyLocalEmbeddedSubtitleTrack(subtitleStream);
      if (!applied) {
        final error = StateError(
          'Unable to resolve embedded subtitle track for ${subtitleStream.guid}',
        );
        AppTalker.warning(
          'Player',
          'apply local embedded subtitle failed: $error',
        );
        if (strict) {
          throw error;
        }
      }
      return;
    }

    if (_isLocalSidecarSubtitleStream(subtitleStream)) {
      _clearPendingEmbeddedSubtitleSwitch();
      try {
        await _applyLocalSidecarSubtitle(subtitleStream);
      } catch (error) {
        AppTalker.warning(
          'Player',
          'apply local sidecar subtitle failed: $error',
        );
        if (strict) rethrow;
      }
      return;
    }

    if (_useHlsSubtitleOverlay && subtitleStream.isExternal != 1) {
      _clearPendingEmbeddedSubtitleSwitch();
      _clearPositionLockedSubtitle();
      await player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }

    if (!_isSupportedExternalSubtitle(subtitleStream)) {
      if (!_isDirectLinkEmbeddedSubtitle(subtitleStream)) {
        _clearPendingEmbeddedSubtitleSwitch();
        _clearPositionLockedSubtitle();
        return;
      }

      final applied = await _applyDirectLinkEmbeddedSubtitleTrack(
        subtitleStream,
        source: source,
      );
      if (!applied) {
        final error = StateError(
          'Unable to resolve embedded subtitle track for ${subtitleStream.guid}',
        );
        AppTalker.warning('Player', 'apply embedded subtitle failed: $error');
        if (strict) {
          throw error;
        }
        return;
      }

      return;
    }

    try {
      _clearPendingEmbeddedSubtitleSwitch();
      _clearPositionLockedSubtitle();
      if (_isLocalMode) _sealLocalTrackCapture();
      await player.setSubtitleTrack(SubtitleTrack.no());
      final content = await ref
          .read(playerServiceProvider)
          .downloadExternalSubtitle(subtitleStream.guid);
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      if (!mounted || player != _player) {
        return;
      }

      final expectedSubtitleGuid =
          _requestedSubtitleGuid ?? _selectedSubtitleGuid;
      if (expectedSubtitleGuid != null &&
          expectedSubtitleGuid != subtitleStream.guid) {
        return;
      }

      await player.setSubtitleTrack(
        SubtitleTrack.data(
          content,
          title: subtitleStream.title.isNotEmpty ? subtitleStream.title : null,
          language: subtitleStream.language.isNotEmpty
              ? subtitleStream.language
              : null,
        ),
      );
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      _updatePositionLockedSubtitle(content, subtitleStream.format);
      await _applySubtitleSettingsToMpv(
        ref.read(subtitleSettingsProvider),
        source: source,
      );
    } catch (e) {
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      AppTalker.warning('Player', 'apply external subtitle failed: $e');
      if (player == _player) {
        await player.setSubtitleTrack(SubtitleTrack.no());
      }
      if (strict) {
        rethrow;
      }
    }
  }

  void _disposeHlsSubtitleSession() {
    // Invalidate stale async subtitle startup work before clearing the session.
    _hlsSessionToken++;
    final repository = _hlsSubtitleRepository;
    final listener = _hlsSubtitleTextsListener;
    if (repository != null && listener != null) {
      repository.visibleTexts.removeListener(listener);
    }
    repository?.dispose();
    _hlsSubtitleRepository = null;
    _hlsSubtitleTextsListener = null;
    _hlsSubtitleTexts.value = const [];
    _useHlsSubtitleOverlay = false;
    _pushNativeSubtitleSnapshot();
  }

  void _prepareHlsSubtitleOverlayMode({
    required SubtitleStream? subtitleStream,
    required String? subtitlePlaylistUrl,
  }) {
    _disposeHlsSubtitleSession();
    final shouldUseOverlay =
        subtitleStream != null &&
        subtitleStream.isExternal != 1 &&
        subtitlePlaylistUrl != null &&
        subtitlePlaylistUrl.isNotEmpty;
    _useHlsSubtitleOverlay = shouldUseOverlay;
    if (shouldUseOverlay) {
      AppTalker.info(
        'Player',
        'hls subtitle overlay prepared: playlist=$subtitlePlaylistUrl',
      );
    } else {
      // AppTalker.info('Player', 'hls subtitle overlay disabled');
    }
  }

  void _syncSubtitleOffsetToHlsRepository(SubtitleSettings settings) {
    _hlsSubtitleRepository?.updateSubtitleOffsetSeconds(settings.offsetSeconds);
  }

  void _startHlsSubtitleSessionAsync({
    required Dio dio,
    required SubtitleStream? subtitleStream,
    required String? subtitlePlaylistUrl,
    required int startPositionMs,
    int? loadToken,
  }) {
    if (!_useHlsSubtitleOverlay) {
      return;
    }
    final sessionToken = ++_hlsSessionToken;
    unawaited(
      _configureHlsSubtitleSession(
        dio: dio,
        subtitleStream: subtitleStream,
        subtitlePlaylistUrl: subtitlePlaylistUrl,
        startPositionMs: startPositionMs,
        sessionToken: sessionToken,
        loadToken: loadToken,
      ),
    );
  }

  Future<void> _configureHlsSubtitleSession({
    required Dio dio,
    required SubtitleStream? subtitleStream,
    required String? subtitlePlaylistUrl,
    required int startPositionMs,
    required int sessionToken,
    int? loadToken,
  }) async {
    if (subtitleStream == null ||
        subtitleStream.isExternal == 1 ||
        subtitlePlaylistUrl == null ||
        subtitlePlaylistUrl.isEmpty) {
      _disposeHlsSubtitleSession();
      return;
    }

    final repository = HlsSubtitleRepository(
      dio: dio,
      headers: _sessionCoordinator.buildPlayerHeaders(),
      subtitlePlaylistUrl: subtitlePlaylistUrl,
    );
    repository.updateSubtitleOffsetSeconds(
      ref.read(subtitleSettingsProvider).offsetSeconds,
    );
    try {
      // Keep subtitle startup best-effort so video recovery is never blocked.
      await repository
          .initialize(startPositionMs: startPositionMs)
          .timeout(_hlsSubtitleInitTimeout);
      final isStaleSession =
          !mounted ||
          _hlsSessionToken != sessionToken ||
          (loadToken != null && loadToken != _loadRequestToken);
      if (isStaleSession) {
        repository.dispose();
        return;
      }

      void listener() {
        if (_hlsSessionToken != sessionToken) {
          return;
        }
        _hlsSubtitleTexts.value = repository.visibleTexts.value;
        _pushNativeSubtitleSnapshot();
      }

      repository.visibleTexts.addListener(listener);
      _hlsSubtitleRepository = repository;
      _hlsSubtitleTextsListener = listener;
      _hlsSubtitleTexts.value = repository.visibleTexts.value;
      _useHlsSubtitleOverlay = true;
      _pushNativeSubtitleSnapshot();
      AppTalker.info(
        'Player',
        'hls subtitle overlay enabled: playlist=$subtitlePlaylistUrl',
      );
    } catch (e) {
      repository.dispose();
      AppTalker.warning('Player', 'hls subtitle overlay init failed: $e');
      if (_hlsSessionToken == sessionToken) {
        _hlsSubtitleTexts.value = const [];
        _useHlsSubtitleOverlay = false;
        _pushNativeSubtitleSnapshot();
      }
    }
  }

  /// Attempts direct-link playback; if player.open fails, automatically
  /// falls back to HLS transcode playback.
  Future<PlaybackSourceLease?> _openDirectLinkWithHlsFallback({
    required PlayerSessionLoadResult result,
    required Dio dio,
    required int startPositionMs,
    required int requestToken,
  }) async {
    final isCurrent = _capturePlaybackOperation();
    try {
      _ensurePlaybackOperation(isCurrent);
      final source = await _openMediaWithResume(
        playUri: result.preparedPlaySource.playUri,
        directLinkContext: result.playingInfoCache,
        isOperationCurrent: isCurrent,
        startPositionMs: startPositionMs,
        currentSubtitleStream: result.playingInfoCache.currentSubtitleStream,
        // Initial load: leave paused until the surface is mounted (see the
        // non-direct branch in [_loadAndPlayMedia]).
        resumeWhenReady: false,
      );
      _ensurePlaybackOperation(isCurrent);
      if (!mounted || requestToken != _loadRequestToken) return null;

      final isCloudDirect =
          _playingInfoCache?.directLinkQualities.isNotEmpty ?? false;
      final verified = await _verifyPlaybackStarted(
        source: source,
        timeout: isCloudDirect
            ? _cloudDirectVerifyTimeout
            : _localDirectVerifyTimeout,
        label: isCloudDirect ? 'open-cloud-direct' : 'open-local-direct',
      );
      if (verified) {
        if (_isStrmDirect) {
          await source.guard(
            () => _applyInitialDirectLinkAudioTrack(source: source),
            isConsumerCurrent: isCurrent,
          );
        }
        return source;
      }
      if (_verifyKeepSourceOpenForLowBandwidth) {
        AppTalker.info(
          'Player',
          'direct link open is limited by link bandwidth; keeping direct '
              'source open and offering manual quality switch via toast '
              'instead of automatic HLS transcode',
        );
        _startLowBandwidthMonitor();
        return source;
      }
    } catch (e) {
      if (e is PlaybackSourceSuperseded) rethrow;
      _ensurePlaybackOperation(isCurrent);
      AppTalker.warning(
        'Player',
        result.playingInfoCache.streamInfo?.cloudStorageInfo?.isStrm == true
            ? 'STRM playback failed'
            : 'direct link playback failed, falling back to HLS: $e',
      );
    }

    _ensurePlaybackOperation(isCurrent);
    if (!mounted || requestToken != _loadRequestToken) return null;
    // Cloud direct-link failure: instead of silently falling back to a NAS
    // transcode of the same huge file, mirror the web player's error guard —
    // show the reason and let the user switch quality or play mode.
    if (_playingInfoCache?.directLinkQualities.isNotEmpty ?? false) {
      setState(() {
        _isLoading = false;
        _cloudPlaybackErrorVisible = true;
        _cloudPlaybackErrorIsProxy = false;
      });
      return null;
    }
    return _fallbackToHlsFromDirectLink(
      startPositionMs: startPositionMs,
      // Part of the initial load (see [_loadAndPlayMedia]); stay paused until
      // the surface is mounted.
      resumeWhenReady: false,
    );
  }

  /// Returns true when the player has started producing frames.
  /// Waits up to [timeout] for the player to report a non-zero duration,
  /// which indicates the container was successfully opened. An mpv error
  /// event during the window short-circuits the wait. Cloud direct links can
  /// take much longer than local files (huge remote containers), so callers
  /// pass a longer timeout for netdisk sessions. [label] identifies the call
  /// path in the logs so a timeout/failure can be traced back to its trigger.
  Future<bool> _verifyPlaybackStarted({
    required PlaybackSourceLease source,
    Duration timeout = _localDirectVerifyTimeout,
    String label = 'playback',
  }) async {
    _verifyKeepSourceOpenForLowBandwidth = false;
    try {
      final verified = await _verifyPlaybackStartedForSource(
        source: source,
        timeout: timeout,
        label: label,
      );
      source.ensureCurrent(isConsumerCurrent: () => mounted);
      if (!verified && !_verifyKeepSourceOpenForLowBandwidth) {
        await _closeFailedPlaybackSource(source);
      }
      return verified;
    } catch (_) {
      await _closeFailedPlaybackSource(source);
      rethrow;
    }
  }

  Future<bool> _verifyPlaybackStartedForSource({
    required PlaybackSourceLease source,
    Duration timeout = _localDirectVerifyTimeout,
    String label = 'playback',
  }) async {
    source.ensureCurrent(isConsumerCurrent: () => mounted);
    final player = _player;
    if (player == null) {
      AppTalker.warning(
        'Player',
        '[$label] playback verification skipped: player is null',
      );
      return false;
    }

    var errored = false;
    String? lastError;
    final errorSub = player.stream.error.listen((message) {
      errored = true;
      lastError = message;
    });
    final stopwatch = Stopwatch()..start();
    // A direct-link source that cannot fetch from the requested position opens
    // the container but never decodes a frame: duration is known while
    // size stays null and the buffer stays empty. Grinding through the full
    // timeout only delays the fallback, and on a slow link the fallback request
    // then races the user leaving the screen. Fail fast once that stalled-open
    // shape has held long enough that it is clearly not just slow startup.
    //
    // The grace period mirrors the web player's stuck check, which only counts
    // time while playback makes no progress: 15s of a frozen position means
    // stuck, but a stream that keeps advancing (even slowly, while it buffers)
    // resets the timer and is allowed to keep waiting.
    const stalledOpenGrace = Duration(seconds: 15);
    // Position sampled at each tick, to detect forward progress the way the web
    // player compares currentTime against its previous reading.
    var lastPositionMs = -1;
    var progressAnchorMs = 0;
    const progressEpsilonMs = 100;
    final platform = player.platform;
    final useVoOutputProbe = platform is NativePlayer;
    final sourceBitrateBps =
        (_playingInfoCache?.currentVideoStream?.bps ?? _currentBitrate ?? 0)
            .toDouble();
    double smoothedCacheSpeedBytes = -1;
    var probedOutputWidth = 0;

    bool isLinkBelowSourceBitrate() {
      return sourceBitrateBps > 0 &&
          smoothedCacheSpeedBytes >= 0 &&
          sourceBitrateBps > smoothedCacheSpeedBytes * 8 * 1.5;
    }

    try {
      final attempts = (timeout.inMilliseconds / 500).ceil();
      for (int attempt = 0; attempt < attempts; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        source.ensureCurrent(isConsumerCurrent: () => mounted);
        if (!mounted) {
          AppTalker.warning(
            'Player',
            '[$label] playback verification aborted: widget unmounted after '
                '${stopwatch.elapsedMilliseconds}ms',
          );
          return false;
        }
        if (errored) {
          AppTalker.warning(
            'Player',
            '[$label] playback verification failed: mpv error after '
                '${stopwatch.elapsedMilliseconds}ms: $lastError',
          );
          return false;
        }
        if (useVoOutputProbe) {
          final rawOutWidth = await platform.getProperty(
            'video-out-params/dw',
            waitForInitialization: false,
          );
          final rawCacheSpeed = await platform.getProperty(
            'cache-speed',
            waitForInitialization: false,
          );
          source.ensureCurrent(isConsumerCurrent: () => mounted);
          probedOutputWidth = int.tryParse(rawOutWidth.trim()) ?? 0;
          final speedSample = double.tryParse(rawCacheSpeed.trim()) ?? 0;
          smoothedCacheSpeedBytes = smoothedCacheSpeedBytes < 0
              ? speedSample
              : smoothedCacheSpeedBytes * 0.5 + speedSample * 0.5;
        }

        final state = player.state;
        // `video-params` / `state.width` come from the container/decoder config
        // and are populated long before any frame is rendered (they stayed
        // 3840 during a 4-minute black-screen stall). On NativePlayer only
        // count `video-out-params/dw`, which mpv populates once a frame reaches
        // the video output chain. Keep legacy signals for non-native players.
        final decodedWidth = useVoOutputProbe
            ? probedOutputWidth
            : (state.width ?? _decodedVideoWidth);
        final decodedHeight = useVoOutputProbe
            ? (probedOutputWidth > 0 ? (state.height ?? 0) : 0)
            : (state.height ?? _decodedVideoHeight);
        if (state.duration.inMilliseconds > 0 &&
            (decodedWidth > 0 || (!useVoOutputProbe && state.playing))) {
          final status = _isStrmDirect ? 'source ready' : 'playback verified';
          AppTalker.info(
            'Player',
            '[$label] $status in ${stopwatch.elapsedMilliseconds}ms '
                '(duration=${state.duration.inMilliseconds}ms '
                'size=${decodedWidth}x$decodedHeight '
                'voOutW=$probedOutputWidth '
                'cacheSpeedBps=${smoothedCacheSpeedBytes.toStringAsFixed(0)} '
                'playing=${state.playing})',
          );
          return true;
        }
        // Any forward movement restarts the stuck window, so a stream that is
        // merely slow to buffer is never mistaken for a dead one.
        final positionMs = state.position.inMilliseconds;
        if (lastPositionMs < 0 ||
            positionMs - lastPositionMs > progressEpsilonMs) {
          progressAnchorMs = stopwatch.elapsedMilliseconds;
        }
        lastPositionMs = positionMs;
        final isStalledOpen = useVoOutputProbe
            ? state.duration.inMilliseconds > 0 && decodedWidth <= 0
            : state.duration.inMilliseconds > 0 &&
                  decodedWidth <= 0 &&
                  !state.playing &&
                  state.buffer.inMilliseconds <= 0;
        final msSinceProgress =
            stopwatch.elapsedMilliseconds - progressAnchorMs;
        if (isStalledOpen &&
            msSinceProgress >= stalledOpenGrace.inMilliseconds) {
          if (isLinkBelowSourceBitrate()) {
            _verifyKeepSourceOpenForLowBandwidth = true;
            AppTalker.info(
              'Player',
              '[$label] low-bandwidth open after '
                  '${stopwatch.elapsedMilliseconds}ms without VO frame: '
                  'measured=${(smoothedCacheSpeedBytes * 8 / 1e6).toStringAsFixed(2)}Mbps '
                  'vs source=${(sourceBitrateBps / 1e6).toStringAsFixed(2)}Mbps; '
                  'keeping direct source open for manual toast switch',
            );
            return false;
          }
          AppTalker.warning(
            'Player',
            '[$label] playback verification aborted early: container opened but '
                'no frame decoded after ${stopwatch.elapsedMilliseconds}ms '
                '(no progress for ${msSinceProgress}ms '
                'duration=${state.duration.inMilliseconds}ms '
                'buffer=${state.buffer.inMilliseconds}ms '
                'position=${positionMs}ms)',
          );
          return false;
        }
      }
    } finally {
      await errorSub.cancel();
    }
    // Timeout: dump the full player state so the next occurrence shows whether
    // mpv never opened the container (duration=0, width=null), opened it but
    // has not decoded a frame yet (duration>0, width=null), or stalled mid
    // network (buffer/buffering/position values).
    source.ensureCurrent(isConsumerCurrent: () => mounted);
    final state = player.state;
    if (isLinkBelowSourceBitrate() && !errored) {
      _verifyKeepSourceOpenForLowBandwidth = true;
    }
    AppTalker.warning(
      'Player',
      '[$label] playback verification timed out after '
          '${stopwatch.elapsedMilliseconds}ms (limit ${timeout.inSeconds}s): '
          'duration=${state.duration.inMilliseconds}ms '
          'size=${state.width}x${state.height} '
          'decoded=${_decodedVideoWidth}x$_decodedVideoHeight '
          'position=${state.position.inMilliseconds}ms '
          'buffer=${state.buffer.inMilliseconds}ms '
          'buffering=${state.buffering} '
          'playing=${state.playing} '
          'completed=${state.completed} '
          'errored=$errored lastError=$lastError',
    );
    return false;
  }

  /// Switches from a failed direct-link session to HLS transcode playback.
  Future<PlaybackSourceLease?> _fallbackToHlsFromDirectLink({
    required int startPositionMs,
    // See [_openMediaWithResume]. The initial-load caller passes false so the
    // fallback also stays paused until the surface is mounted.
    bool resumeWhenReady = true,
  }) async {
    final isCurrent = _capturePlaybackOperation();
    await _closePlaybackSource();
    _ensurePlaybackOperation(isCurrent);
    final cache = _playingInfoCache;
    final videoStream = cache?.currentVideoStream;
    final fileStream = cache?.currentFileStream;
    if (cache == null || videoStream == null || fileStream == null) return null;

    final audioGuid =
        cache.currentAudioStream?.guid ??
        _selectedAudioGuid ??
        _requestedAudioGuid ??
        _playInfo?.audioGuid ??
        '';
    final subtitleGuid = cache.currentSubtitleStream?.guid;

    AppTalker.info('Player', 'falling back to HLS transcode playback');
    final hlsResult = await _sessionCoordinator.requestHlsPlayLink(
      videoStream: videoStream,
      fileStream: fileStream,
      audioGuid: audioGuid,
      subtitleGuid: subtitleGuid,
      startPositionMs: startPositionMs,
      quality: cache.currentQuality,
    );
    if (!mounted) return null;

    _ensurePlaybackOperation(isCurrent);
    _playingInfoCache = cache.copyWith(
      playLink: hlsResult.playLinkRaw,
      playRecordLink: null,
      isUseDirectLink: false,
    );
    ref
        .read(playerViewModelProvider.notifier)
        .updatePlayingInfo(_playingInfoCache);

    return _reopenPlaybackFromPlayLink(
      playLink: hlsResult.playLinkRaw,
      startPositionMs: startPositionMs,
      resumeWhenReady: resumeWhenReady,
    );
  }

  DanmakuRequest _buildDanmakuRequest(PlayInfoResponse playInfo) {
    final item = playInfo.item;
    final isSeason = MediaType.tryParse(playInfo.type) != MediaType.movie;
    final parentGuid = item.parentGuid.isNotEmpty
        ? item.parentGuid
        : playInfo.parentGuid;
    return DanmakuRequest(
      doubanId: item.imdbId ?? '',
      episodeNumber: item.episodeNumber,
      episodeTitle: item.title,
      title: isSeason && item.tvTitle.isNotEmpty ? item.tvTitle : item.title,
      seasonNumber: item.seasonNumber,
      season: isSeason,
      guid: item.guid,
      parentGuid: parentGuid,
    );
  }

  void _captureLocalEmbeddedTracks(Tracks tracks, {bool notify = false}) {
    final audioTracks = _directLinkAudioTrackResolver.embeddedTracksOf(
      tracks.audio,
    );
    final subtitleTracks = _directLinkSubtitleTrackResolver.embeddedTracksOf(
      tracks.subtitle,
    );
    if (audioTracks.isNotEmpty || _localEmbeddedAudioTrackIds == null) {
      _localEmbeddedAudioTrackIds = audioTracks
          .map((track) => track.id)
          .toSet();
      if (audioTracks.isNotEmpty) {
        _localCapturedAudioTracks = audioTracks;
      }
    }
    if (subtitleTracks.isNotEmpty || _localEmbeddedSubtitleTrackIds == null) {
      _localEmbeddedSubtitleTrackIds = subtitleTracks
          .map((track) => track.id)
          .toSet();
      if (subtitleTracks.isNotEmpty) {
        _localCapturedSubtitleTracks = subtitleTracks;
      }
    }
    _applyLocalTrackSnapshot(tracks, notify: notify);
  }

  void _applyLocalTrackSnapshot(Tracks tracks, {bool notify = true}) {
    final audioTracks = _directLinkAudioTrackResolver.embeddedTracksOf(
      tracks.audio,
    );
    final subtitleTracks = _directLinkSubtitleTrackResolver.embeddedTracksOf(
      tracks.subtitle,
    );
    // Until an explicitly added sidecar/server subtitle enters mpv's track
    // list, keep absorbing the real embedded tracks: mpv can publish them in
    // more than one track-list update, and at EOF it reports an empty list
    // that must not wipe out the tracks already discovered.
    if (!_localTrackCaptureSealed) {
      if (audioTracks.isNotEmpty) {
        _localEmbeddedAudioTrackIds = audioTracks
            .map((track) => track.id)
            .toSet();
        _localCapturedAudioTracks = audioTracks;
      } else {
        _localEmbeddedAudioTrackIds ??= <String>{};
      }
      if (subtitleTracks.isNotEmpty) {
        _localEmbeddedSubtitleTrackIds = subtitleTracks
            .map((track) => track.id)
            .toSet();
        _localCapturedSubtitleTracks = subtitleTracks;
      } else {
        _localEmbeddedSubtitleTrackIds ??= <String>{};
      }
    }
    final capturedAudioIds = _localEmbeddedAudioTrackIds;
    final capturedSubtitleIds = _localEmbeddedSubtitleTrackIds;
    final visibleAudioTracks = audioTracks.isNotEmpty
        ? audioTracks
        : _localCapturedAudioTracks;
    final visibleSubtitleTracks = subtitleTracks.isNotEmpty
        ? subtitleTracks
        : _localCapturedSubtitleTracks;
    _embeddedAudioTracks = capturedAudioIds == null
        ? const <AudioTrack>[]
        : visibleAudioTracks
              .where((track) => capturedAudioIds.contains(track.id))
              .toList(growable: false);
    _embeddedSubtitleTracks = capturedSubtitleIds == null
        ? const <SubtitleTrack>[]
        : visibleSubtitleTracks
              .where((track) => capturedSubtitleIds.contains(track.id))
              .toList(growable: false);
    _localEmbeddedAudioStreams = _localTrackService.audioStreamsFromTracks(
      _embeddedAudioTracks,
    );
    _localEmbeddedSubtitleStreams = _localTrackService
        .subtitleStreamsFromTracks(_embeddedSubtitleTracks);
    if (_selectedAudioGuid == null ||
        !_localAudioPanelStreams.any(
          (audio) => audio.guid == _selectedAudioGuid,
        )) {
      _selectedAudioGuid = LocalPlaybackTrackService.audioAutoGuid;
    }
    if (_selectedSubtitleGuid != null &&
        !_localSubtitlePanelStreams.any(
          (subtitle) => subtitle.guid == _selectedSubtitleGuid,
        )) {
      _selectedSubtitleGuid = null;
      _requestedSubtitleGuid = null;
    }
    _rebuildLocalPlayingInfoCache(notifyState: false);
    if (notify && mounted) setState(() {});
    final pendingGuid = _pendingEmbeddedSubtitleGuid;
    if (pendingGuid != null && pendingGuid == _selectedSubtitleGuid) {
      final target = _localEmbeddedSubtitleStreams
          .where((subtitle) => subtitle.guid == pendingGuid)
          .firstOrNull;
      if (target != null) {
        unawaited(() async {
          final applied = await _applyLocalEmbeddedSubtitleTrack(target);
          if (applied && mounted && _selectedSubtitleGuid == pendingGuid) {
            _rebuildLocalPlayingInfoCache();
          }
        }());
      }
    }
  }

  void _attachLocalTrackTracking(Player player) {
    _tracksSubscription?.cancel();
    _tracksSubscription = null;
    _localEmbeddedAudioTrackIds = null;
    _localEmbeddedSubtitleTrackIds = null;
    _localTrackCaptureSealed = false;
    _localCapturedAudioTracks = const <AudioTrack>[];
    _localCapturedSubtitleTracks = const <SubtitleTrack>[];
    _tracksSubscription = player.stream.tracks.listen((tracks) {
      if (!mounted || !identical(player, _player) || !_isLocalMode) return;
      _applyLocalTrackSnapshot(tracks);
    });
  }

  void _sealLocalTrackCapture() {
    if (_localTrackCaptureSealed) return;
    final player = _player;
    if (player != null) {
      final tracks = player.state.tracks;
      final audioTracks = _directLinkAudioTrackResolver.embeddedTracksOf(
        tracks.audio,
      );
      final subtitleTracks = _directLinkSubtitleTrackResolver.embeddedTracksOf(
        tracks.subtitle,
      );
      if (audioTracks.isNotEmpty) {
        _localEmbeddedAudioTrackIds = audioTracks
            .map((track) => track.id)
            .toSet();
        _localCapturedAudioTracks = audioTracks;
      } else {
        _localEmbeddedAudioTrackIds ??= <String>{};
      }
      if (subtitleTracks.isNotEmpty) {
        _localEmbeddedSubtitleTrackIds = subtitleTracks
            .map((track) => track.id)
            .toSet();
        _localCapturedSubtitleTracks = subtitleTracks;
      } else {
        _localEmbeddedSubtitleTrackIds ??= <String>{};
      }
    }
    _localTrackCaptureSealed = true;
  }

  Future<void> _captureInitialLocalTracks(Player player) async {
    var tracks = player.state.tracks;
    if (tracks.video.isEmpty &&
        tracks.audio.isEmpty &&
        tracks.subtitle.isEmpty) {
      try {
        tracks = await player.stream.tracks
            .firstWhere(
              (candidate) =>
                  candidate.video.isNotEmpty ||
                  candidate.audio.isNotEmpty ||
                  candidate.subtitle.isNotEmpty,
            )
            .timeout(const Duration(seconds: 2));
      } catch (_) {
        tracks = player.state.tracks;
      }
    }
    if (!mounted || !identical(player, _player) || !_isLocalMode) return;
    _captureLocalEmbeddedTracks(tracks);
  }

  PlayingInfoCache _composeLocalPlayingInfoCache() {
    final existing = _playingInfoCache;
    final playInfo = _playInfo;
    final item = playInfo?.item ?? existing?.item;
    final audioList = _localAudioPanelStreams;
    final selectedAudio =
        audioList
            .where((audio) => audio.guid == _selectedAudioGuid)
            .firstOrNull ??
        audioList.first;
    final subtitleList = _localSubtitlePanelStreams;
    final selectedSubtitle = _selectedSubtitleGuid == null
        ? null
        : subtitleList
              .where((subtitle) => subtitle.guid == _selectedSubtitleGuid)
              .firstOrNull;
    final itemGuid =
        playInfo?.item.guid ??
        (widget.guid.isNotEmpty && widget.guid != 'local'
            ? widget.guid
            : existing?.itemGuid);
    final isEpisode =
        item != null && MediaType.tryParse(item.type) == MediaType.episode;
    return PlayingInfoCache(
      itemGuid: itemGuid,
      parentGuid: playInfo?.parentGuid ?? existing?.parentGuid,
      item: item,
      currentFileStream: _streamInfo?.fileStream ?? existing?.currentFileStream,
      currentVideoStream:
          _streamInfo?.videoStream ?? existing?.currentVideoStream,
      currentAudioStream: selectedAudio,
      currentSubtitleStream: selectedSubtitle,
      currentQualities: const [],
      currentQuality: null,
      currentAudioStreamList: audioList,
      currentSubtitleStreamList: subtitleList,
      playLink: null,
      playRecordLink:
          existing?.playRecordLink ??
          _sessionCoordinator.ensureDirectPlayRecordLink(null),
      isUseDirectLink: true,
      playConfig: playInfo?.playConfig ?? existing?.playConfig,
      streamInfo: _streamInfo ?? existing?.streamInfo,
      isEpisode: isEpisode,
      subhead: item == null
          ? ''
          : _sessionCoordinator.buildDisplaySubhead(
              item,
              episodeNumber: item.episodeNumber,
            ),
    );
  }

  void _rebuildLocalPlayingInfoCache({bool notifyState = true}) {
    if (!_isLocalMode) return;
    final updated = _composeLocalPlayingInfoCache();
    _playingInfoCache = updated;
    ref.read(playerViewModelProvider.notifier).updatePlayingInfo(updated);
    if (notifyState && mounted) setState(() {});
  }

  Future<void> _scanLocalSidecarSubtitles(int requestToken) async {
    final path = widget.localPath;
    if (path == null || path.isEmpty) return;
    final sidecars = await _localTrackService.sidecarSubtitlesForVideo(path);
    if (!mounted || requestToken != _loadRequestToken || !_isLocalMode) return;
    _localSidecarSubtitleStreams = sidecars;
    if (_selectedSubtitleGuid != null &&
        _localTrackService.isLocalSidecarSubtitle(
          _localSubtitlePanelStreams
              .where((subtitle) => subtitle.guid == _selectedSubtitleGuid)
              .firstOrNull,
        ) &&
        !_localSidecarSubtitleStreams.any(
          (subtitle) => subtitle.guid == _selectedSubtitleGuid,
        )) {
      _selectedSubtitleGuid = null;
    }
    _rebuildLocalPlayingInfoCache();
  }

  DanmakuRequest? _parseLocalDanmakuRequest() {
    final raw = widget.localDanmakuRequestJson;
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return DanmakuRequest.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadLocalDanmaku({required int requestToken}) async {
    final controller = ref.read(danmakuControllerProvider.notifier);
    final savedVisible = ref
        .read(playerSettingsManagerProvider)
        .getDanmakuVisible();

    Future<bool> applyLocalDanmaku(List<Danmaku> list) async {
      if (!mounted || requestToken != _loadRequestToken || !_isLocalMode) {
        return false;
      }
      final loaded = controller.loadLocalDanmaku(list);
      controller.setVisibility(savedVisible && loaded);
      _localDanmakuLoadedLocally = loaded;
      _localDanmakuAvailable = loaded;
      if (mounted) setState(() {});
      return loaded;
    }

    final file = widget.localDanmakuFile;
    if (file != null && file.isNotEmpty) {
      final list = await _localTrackService.readDanmakuFile(file);
      if (list != null && list.isNotEmpty) {
        if (await applyLocalDanmaku(list)) return;
      }
    }

    final cacheGuid = widget.guid;
    if (cacheGuid.isNotEmpty && cacheGuid != 'local') {
      try {
        final cached = await ref
            .read(danmakuCacheStoreProvider)
            .load(cacheGuid);
        if (!mounted || requestToken != _loadRequestToken) return;
        if (cached != null && cached.isNotEmpty) {
          if (await applyLocalDanmaku(cached)) return;
        }
      } catch (error) {
        AppTalker.warning('Player', 'read local danmaku cache failed: $error');
      }
    }

    await _loadLocalDanmakuFromServer(requestToken: requestToken);
  }

  Future<bool> _loadLocalDanmakuFromServer({
    required int requestToken,
    PlayInfoResponse? playInfo,
  }) async {
    if (!mounted || requestToken != _loadRequestToken || !_isLocalMode) {
      return false;
    }
    if (_localDanmakuServerLoading) return false;
    _localDanmakuServerLoading = true;
    final controller = ref.read(danmakuControllerProvider.notifier);
    final savedVisible = ref
        .read(playerSettingsManagerProvider)
        .getDanmakuVisible();

    void markUnavailable() {
      if (!mounted || requestToken != _loadRequestToken) return;
      _localDanmakuAvailable = false;
      controller.clear();
      controller.setVisibility(false);
      if (mounted) setState(() {});
    }

    try {
      final settings = ref.read(settingsProvider);
      final request =
          _parseLocalDanmakuRequest() ??
          (playInfo != null ? _buildDanmakuRequest(playInfo) : null);
      if (!settings.isFlyNarwhalServerAvailable ||
          ref.read(legacyAuthRestrictedProvider) ||
          request == null) {
        markUnavailable();
        return false;
      }
      final capabilities = await probeFlyNarwhalServerCapabilities(ref);
      if (!mounted || requestToken != _loadRequestToken) return false;
      final loaded = await controller.loadDanmaku(
        request,
        allowLegacyKeyFallback: !capabilities.supportsModernContract,
      );
      if (!mounted || requestToken != _loadRequestToken) return false;
      _localDanmakuAvailable = loaded;
      controller.setVisibility(savedVisible && loaded);
      if (mounted) setState(() {});
      return loaded;
    } catch (error) {
      AppTalker.warning(
        'Player',
        'local danmaku server fallback failed: $error',
      );
      markUnavailable();
      return false;
    } finally {
      _localDanmakuServerLoading = false;
    }
  }

  Future<void> _loadLocalServerMetadata({required int requestToken}) async {
    final itemGuid = widget.guid;
    if (itemGuid.isEmpty || itemGuid == 'local') return;
    final prefs = ref.read(preferencesManagerProvider);
    final baseUrl = prefs.getBaseUrl() ?? '';
    final token = prefs.getToken() ?? '';
    if (baseUrl.isEmpty || token.isEmpty) return;
    try {
      final service = ref.read(playerServiceProvider);
      final playInfo = await service
          .getPlayInfo(itemGuid, mediaGuid: widget.mediaGuid)
          .timeout(const Duration(seconds: 12));
      if (!mounted || requestToken != _loadRequestToken || !_isLocalMode) {
        return;
      }
      final mediaGuid = playInfo.mediaGuid.isNotEmpty
          ? playInfo.mediaGuid
          : (widget.mediaGuid ?? '');
      if (mediaGuid.isEmpty) {
        throw StateError('Missing media guid for local metadata');
      }
      final streamInfo = await service
          .getStreamInfo(mediaGuid, ip: service.getIpHash(token))
          .timeout(const Duration(seconds: 12));
      if (!mounted || requestToken != _loadRequestToken || !_isLocalMode) {
        return;
      }
      _playInfo = playInfo;
      _streamInfo = streamInfo;
      _localServerExternalSubtitles =
          (streamInfo.subtitleStreams ?? const <SubtitleStream>[])
              .where(
                (subtitle) =>
                    subtitle.isExternal == 1 || subtitle.extraFile == 1,
              )
              .toList();
      _localServerMetadataAvailable = true;
      if (playInfo.item.guid.isNotEmpty) {
        _currentItemGuid = playInfo.item.guid;
      }
      _rebuildLocalPlayingInfoCache();
      if (mounted) {
        setState(() {
          _episodeList = const [];
          _currentEpisode = null;
          _nextEpisode = null;
          _nextEpisodeLoadPhase = NextEpisodeLoadPhase.unavailable;
        });
      }
      _updateEpisodeAnalysisContext();
      _resolveAndDispatchSkipSegments();
      await _applyLocalMetadataResumeIfNeeded(playInfo);
      if (!mounted || requestToken != _loadRequestToken || !_isLocalMode) {
        return;
      }
      _queuePlayRecordUpdate(
        positionMs: math.max(_timeline.value.position, 1000),
      );
      if (!_localDanmakuLoadedLocally && !_localDanmakuAvailable) {
        unawaited(
          _loadLocalDanmakuFromServer(
            requestToken: requestToken,
            playInfo: playInfo,
          ),
        );
      }
    } catch (error) {
      AppTalker.warning(
        'Player',
        'local playback server metadata unavailable: $error',
      );
      if (!mounted || requestToken != _loadRequestToken) return;
      if (_localServerMetadataAvailable) {
        _localServerMetadataAvailable = false;
        if (mounted) setState(() {});
      }
    }
  }

  Future<void> _applyLocalMetadataResumeIfNeeded(
    PlayInfoResponse playInfo,
  ) async {
    if (_localMetadataResumeApplied || _localUserSeeked) return;
    final player = _player;
    if (player == null) return;
    final resumeMs = playInfo.ts * 1000;
    if (resumeMs <= 0) return;
    if (player.state.position.inMilliseconds > 1500) return;
    var target = resumeMs;
    final durationMs = player.state.duration.inMilliseconds;
    if (durationMs > 0 && target > durationMs - 1000) {
      target = math.max(0, durationMs - 1000);
    }
    if (target <= 1000) return;
    _localMetadataResumeApplied = true;
    try {
      await player.seek(Duration(milliseconds: target));
      _lastCommandedSeekTarget = target;
      _timeline.value = (position: target, buffered: _bufferedPosition);
      _danmakuPosition.value = Duration(milliseconds: target);
      _resetNativeTimeline(targetUs: target * 1000);
    } catch (error) {
      AppTalker.warning('Player', 'local resume seek failed: $error');
    }
  }

  Future<void> _refreshLocalServerExternalSubtitles() async {
    final mediaGuid =
        _playInfo?.mediaGuid ??
        _playingInfoCache?.currentVideoStream?.mediaGuid ??
        '';
    if (mediaGuid.isEmpty) return;
    final service = ref.read(playerServiceProvider);
    final prefs = ref.read(preferencesManagerProvider);
    final token = prefs.getToken() ?? '';
    final streamInfo = await service
        .getStreamInfo(mediaGuid, ip: service.getIpHash(token))
        .timeout(const Duration(seconds: 12));
    if (!mounted || !_isLocalMode) return;
    _streamInfo = streamInfo;
    _localServerExternalSubtitles =
        (streamInfo.subtitleStreams ?? const <SubtitleStream>[])
            .where(
              (subtitle) => subtitle.isExternal == 1 || subtitle.extraFile == 1,
            )
            .toList();
    _localServerMetadataAvailable = true;
    if (_selectedSubtitleGuid != null &&
        !_localSubtitlePanelStreams.any(
          (subtitle) => subtitle.guid == _selectedSubtitleGuid,
        )) {
      _selectedSubtitleGuid = null;
      _requestedSubtitleGuid = null;
    }
    _rebuildLocalPlayingInfoCache();
  }

  Future<bool> _applyLocalEmbeddedSubtitleTrack(
    SubtitleStream subtitleStream,
  ) async {
    final player = _player;
    if (player == null) return false;
    final trackId = _localTrackService.embeddedSubtitleTrackId(subtitleStream);
    final currentTracks = _directLinkSubtitleTrackResolver.embeddedTracksOf(
      player.state.tracks.subtitle,
    );
    if (currentTracks.isNotEmpty) {
      final capturedIds = _localEmbeddedSubtitleTrackIds;
      _embeddedSubtitleTracks = capturedIds == null
          ? currentTracks
          : currentTracks
                .where((track) => capturedIds.contains(track.id))
                .toList(growable: false);
    }
    var targetTrack = _embeddedSubtitleTracks
        .where((track) => track.id == trackId)
        .firstOrNull;
    targetTrack ??= _localCapturedSubtitleTracks
        .where((track) => track.id == trackId)
        .firstOrNull;
    if (targetTrack == null) {
      _pendingEmbeddedSubtitleGuid = subtitleStream.guid;
      return false;
    }
    _clearPositionLockedSubtitle();
    final platform = player.platform;
    try {
      if (platform is NativePlayer) {
        await platform.setProperty(
          'sid',
          targetTrack.id,
          waitForInitialization: false,
        );
      } else {
        await player.setSubtitleTrack(targetTrack);
      }
    } catch (error) {
      AppTalker.warning(
        'Player',
        'local embedded subtitle sid switch failed: $error',
      );
      await player.setSubtitleTrack(targetTrack);
    }
    _pendingEmbeddedSubtitleGuid = null;
    if (mounted && _isLocalMode) {
      await _applySubtitleSettingsToMpv(ref.read(subtitleSettingsProvider));
    }
    return true;
  }

  Future<void> _applyLocalSidecarSubtitle(SubtitleStream subtitleStream) async {
    final player = _player;
    if (player == null) return;
    final path = _localTrackService.sidecarFilePath(subtitleStream);
    final bytes = await File(path).readAsBytes();
    final content = utf8.decode(bytes, allowMalformed: true);
    if (!mounted || !identical(player, _player)) return;
    final expectedGuid = _requestedSubtitleGuid ?? _selectedSubtitleGuid;
    if (expectedGuid != null && expectedGuid != subtitleStream.guid) return;
    _clearPositionLockedSubtitle();
    _sealLocalTrackCapture();
    await player.setSubtitleTrack(SubtitleTrack.no());
    await player.setSubtitleTrack(
      SubtitleTrack.data(
        content,
        title: subtitleStream.title.isNotEmpty ? subtitleStream.title : null,
        language: subtitleStream.language.isNotEmpty
            ? subtitleStream.language
            : null,
      ),
    );
    _updatePositionLockedSubtitle(content, subtitleStream.format);
    if (mounted && _isLocalMode) {
      await _applySubtitleSettingsToMpv(ref.read(subtitleSettingsProvider));
    }
  }

  Future<void> _switchLocalSubtitleWithSessionFlow(
    SubtitleStream? subtitle,
  ) async {
    final player = _player;
    if (player == null) return;
    final previousCache = _playingInfoCache;
    final previousSubtitle = previousCache?.currentSubtitleStream;
    if (subtitle != null && subtitle.guid != previousSubtitle?.guid) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _subtitleSwitchToastText(subtitle),
            style: ToastStyle.liquidGlass,
            type: ToastType.info,
            category: 'subtitle-switch',
          );
    }
    _clearPendingEmbeddedSubtitleSwitch(advanceToken: true);
    if (subtitle != null &&
        !_localSubtitlePanelStreams.any((item) => item.guid == subtitle.guid) &&
        !_isLocalEmbeddedSubtitleStream(subtitle) &&
        !_isLocalSidecarSubtitleStream(subtitle)) {
      _localServerExternalSubtitles = [
        ..._localServerExternalSubtitles,
        subtitle,
      ];
    }
    try {
      setState(() {
        _isSubtitleSwitching = true;
        _requestedSubtitleGuid = subtitle?.guid;
        _selectedSubtitleGuid = subtitle?.guid;
      });
      final updatedCache = _composeLocalPlayingInfoCache();
      _playingInfoCache = updatedCache;
      ref
          .read(playerViewModelProvider.notifier)
          .updatePlayingInfo(updatedCache);
      if (_localServerMetadataAvailable) {
        _queuePlayRecordUpdate(
          positionMs: player.state.position.inMilliseconds,
          cacheOverride: updatedCache,
        );
      }
      await _applyCurrentSubtitleTrack(subtitle, strict: true);
      if (mounted) {
        setState(() {
          _isSubtitleSwitching = false;
          _selectedSubtitleGuid = subtitle?.guid;
        });
      }
    } catch (error) {
      _playingInfoCache = previousCache;
      if (previousCache != null) {
        ref
            .read(playerViewModelProvider.notifier)
            .updatePlayingInfo(previousCache);
      }
      AppTalker.warning('Player', 'local switch subtitle failed: $error');
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerSubtitleSwitchFailed('$error'),
            style: ToastStyle.liquidGlass,
            type: ToastType.failed,
            category: 'subtitle-switch:${widget.guid}',
          );
      if (mounted) {
        setState(() {
          _isSubtitleSwitching = false;
          _selectedSubtitleGuid = previousSubtitle?.guid;
          _requestedSubtitleGuid = previousSubtitle?.guid;
        });
      }
    }
  }

  Future<void> _switchLocalAudioWithSessionFlow(AudioStream audio) async {
    final player = _player;
    if (player == null) return;
    final cache = _playingInfoCache;
    if (audio.guid.isNotEmpty &&
        cache?.currentAudioStream?.guid == audio.guid) {
      return;
    }
    final previousAudio = cache?.currentAudioStream;
    final switchToken = ++_audioSwitchToken;
    _requestedAudioGuid = audio.guid;
    setState(() => _isLoading = true);
    try {
      final currentAudioTracks = _directLinkAudioTrackResolver.embeddedTracksOf(
        player.state.tracks.audio,
      );
      if (currentAudioTracks.isNotEmpty) {
        final capturedIds = _localEmbeddedAudioTrackIds;
        _embeddedAudioTracks = capturedIds == null
            ? currentAudioTracks
            : currentAudioTracks
                  .where((track) => capturedIds.contains(track.id))
                  .toList(growable: false);
      }
      if (!_isCurrentAudioSwitch(switchToken)) return;
      if (_localTrackService.isAutoAudio(audio) || audio.guid.isEmpty) {
        await player.setAudioTrack(AudioTrack.auto());
      } else {
        final trackId = _localTrackService.embeddedAudioTrackId(audio);
        var track = _embeddedAudioTracks
            .where((item) => item.id == trackId)
            .firstOrNull;
        track ??= _localCapturedAudioTracks
            .where((item) => item.id == trackId)
            .firstOrNull;
        if (track == null) {
          throw StateError('未找到匹配的本地音轨');
        }
        final platform = player.platform;
        try {
          if (platform is NativePlayer) {
            await platform.setProperty(
              'aid',
              track.id,
              waitForInitialization: false,
            );
          } else {
            await player.setAudioTrack(track);
          }
        } catch (error) {
          AppTalker.warning(
            'Player',
            'local mpv aid switch failed, fallback to setAudioTrack: $error',
          );
          await player.setAudioTrack(track);
        }
      }
      if (!_isCurrentAudioSwitch(switchToken)) return;
      _selectedAudioGuid = audio.guid;
      final updatedCache = _composeLocalPlayingInfoCache();
      _playingInfoCache = updatedCache;
      ref
          .read(playerViewModelProvider.notifier)
          .updatePlayingInfo(updatedCache);
      if (_localServerMetadataAvailable) {
        _queuePlayRecordUpdate(
          positionMs: player.state.position.inMilliseconds,
          cacheOverride: updatedCache,
        );
      }
      if (mounted) {
        setState(() {
          _selectedAudioGuid = audio.guid;
          _isLoading = false;
        });
      }
      _refreshPlaybackDetailsImmediately();
    } catch (error, stackTrace) {
      if (_isCurrentAudioSwitch(switchToken)) {
        _requestedAudioGuid = null;
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.playerSwitchAudioFailed('$error'),
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
              category: 'player-audio-switch',
            );
        if (mounted) {
          setState(() {
            _selectedAudioGuid = previousAudio?.guid;
            _isLoading = false;
          });
        }
      }
      AppTalker.error(
        'Player',
        error: error,
        stackTrace: stackTrace,
        message: 'local audio switch failed',
      );
    }
  }

  Future<void> _loadAndPlayLocalMedia({
    required int requestToken,
    required bool Function() isCurrent,
    required bool fromBeginning,
  }) async {
    final localPath = widget.localPath?.trim() ?? '';
    final player = _player;
    if (player == null || localPath.isEmpty) return;
    try {
      await _closePlaybackSource();
      _ensurePlaybackOperation(isCurrent);
      _suspendPlaybackTransitionFeedback = true;
      _hidePlaybackIndicator();
      setState(() {
        _isLoading = true;
        _missingStrmLink = false;
        _cloudPlaybackErrorVisible = false;
      });

      _localEmbeddedAudioTrackIds = null;
      _localEmbeddedSubtitleTrackIds = null;
      _localTrackCaptureSealed = false;
      _localCapturedAudioTracks = const <AudioTrack>[];
      _localCapturedSubtitleTracks = const <SubtitleTrack>[];
      _localEmbeddedAudioStreams = const <AudioStream>[];
      _localEmbeddedSubtitleStreams = const <SubtitleStream>[];
      _localSidecarSubtitleStreams = const <SubtitleStream>[];
      _localServerExternalSubtitles = const <SubtitleStream>[];
      _localServerMetadataAvailable = false;
      _localDanmakuAvailable = false;
      _localDanmakuLoadedLocally = false;
      _localDanmakuServerLoading = false;
      _localUserSeeked = false;
      _localMetadataResumeApplied = false;
      _embeddedAudioTracks = const <AudioTrack>[];
      _embeddedSubtitleTracks = const <SubtitleTrack>[];
      _clearPendingEmbeddedSubtitleSwitch(advanceToken: true);
      _disposeHlsSubtitleSession();
      _playInfo = null;
      _streamInfo = null;
      _qualities = const [];
      _currentQuality = null;
      _currentResolution = '';
      _currentBitrate = null;
      _selectedAudioGuid = LocalPlaybackTrackService.audioAutoGuid;
      _selectedSubtitleGuid = null;
      _requestedAudioGuid = null;
      _requestedSubtitleGuid = null;
      _episodeList = const [];
      _currentEpisode = null;
      _nextEpisode = null;
      _nextEpisodeLoadPhase = NextEpisodeLoadPhase.unavailable;
      ref.read(danmakuControllerProvider.notifier).clear();
      ref.read(danmakuControllerProvider.notifier).setVisibility(false);
      _playingInfoCache = _composeLocalPlayingInfoCache();
      ref
          .read(playerViewModelProvider.notifier)
          .updatePlayingInfo(_playingInfoCache!);

      final platform = player.platform;
      if (platform is NativePlayer) {
        try {
          await platform.setProperty('start', 'none');
        } catch (_) {}
        // Sidecar subtitles are discovered and applied explicitly below; stop
        // mpv from auto-loading co-located files as extra external tracks.
        try {
          await platform.setProperty('sub-auto', 'no');
        } catch (_) {}
        // Local playback starts with subtitles off; mpv would otherwise
        // auto-select a default embedded track while the panel shows off.
        try {
          await platform.setProperty('sid', 'no');
        } catch (_) {}
      }
      _attachLocalTrackTracking(player);
      await _beginCompositionMedia(
        requestToken: requestToken,
        openPaused: true,
      );
      if (!mounted || !isCurrent() || !identical(player, _player)) return;
      await player.open(Media(localPath), play: false);
      if (!mounted || !isCurrent() || !identical(player, _player)) return;
      await _captureInitialLocalTracks(player);
      if (!mounted || !isCurrent() || !identical(player, _player)) return;
      unawaited(_scanLocalSidecarSubtitles(requestToken));

      _volume = ref.read(playerSettingsManagerProvider).getVolume();
      await player.setVolume(uiVolumeToMpvVolume(_volume));
      if (!mounted || !isCurrent() || !identical(player, _player)) return;
      _speed = ref.read(playerSettingsManagerProvider).getSpeed();
      await player.setRate(_speed);
      if (!mounted || !isCurrent() || !identical(player, _player)) return;

      final playerDuration = player.state.duration.inMilliseconds;
      setState(() {
        _isLoading = false;
        _isInitialized = true;
        _isPlaying = player.state.playing;
        _duration = playerDuration > 0 ? playerDuration : 0;
      });

      await _resumeAfterInitialSurfaceMount(isCurrent);
      if (!isCurrent()) return;
      if (!_localTrackCaptureSealed) {
        _captureLocalEmbeddedTracks(player.state.tracks);
      }
      unawaited(() async {
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (!mounted ||
            !isCurrent() ||
            !identical(player, _player) ||
            _localTrackCaptureSealed) {
          return;
        }
        _captureLocalEmbeddedTracks(player.state.tracks);
      }());

      _resolveAndDispatchSkipSegments();
      _introSkipController.dispatch(
        EpisodeSessionStarted(
          episodeGuid: _currentItemGuid,
          effectiveStartPositionMilliseconds: fromBeginning
              ? 0
              : (widget.initialPositionMs ?? 0),
          segments: _resolvedSkipSegments,
          isAutoPlayEnabled: ref
              .read(playerOverlayControllerProvider)
              .isAutoPlayEnabled,
          nextEpisodeLoadPhase: _nextEpisodeLoadPhase,
        ),
      );
      _introSkipController.dispatch(const MediaOpened());
      _introSkipController.dispatch(PlayingChanged(_isPlaying));
      _updateEpisodeAnalysisContext();
      _startPlayRecordTimer();
      _suspendPlaybackTransitionFeedback = false;
      _showUi();
      unawaited(_applyWindowAspectRatio());

      unawaited(_loadLocalDanmaku(requestToken: requestToken));
      unawaited(_loadLocalServerMetadata(requestToken: requestToken));
    } catch (error, stackTrace) {
      if (error is PlaybackSourceSuperseded || !isCurrent()) return;
      AppTalker.error(
        'Player',
        error: error,
        stackTrace: stackTrace,
        message: 'Error loading local media: $localPath',
      );
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerLoadFailed('$error'),
            style: ToastStyle.liquidGlass,
            type: ToastType.failed,
            category: 'playback-load:${widget.guid}',
          );
      _suspendPlaybackTransitionFeedback = false;
    } finally {
      if (isCurrent() && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadAndPlayMedia({bool fromBeginning = false}) async {
    _strmStartupTimer?.cancel();
    _canRestartStrm = false;
    final requestToken = ++_loadRequestToken;
    final isCurrent = _capturePlaybackOperation();
    if (_isLocalMode) {
      await _loadAndPlayLocalMedia(
        requestToken: requestToken,
        isCurrent: isCurrent,
        fromBeginning: fromBeginning,
      );
      return;
    }
    PlaybackSourceLease? source;
    try {
      await _closePlaybackSource();
      _ensurePlaybackOperation(isCurrent);
      _suspendPlaybackTransitionFeedback = true;
      _hidePlaybackIndicator();
      setState(() {
        _isLoading = true;
        _missingStrmLink = false;
        _cloudPlaybackErrorVisible = false;
      });

      final dio = ref.read(dioClientProvider).dio;
      final result = await _sessionCoordinator.loadSession(
        PlayerRouteTarget(
          guid: _currentItemGuid,
          mediaGuid: _currentMediaGuid,
          audioGuid: _requestedAudioGuid,
          subtitleGuid: _requestedSubtitleGuid,
          userGuid: ref.read(userInfoProvider).valueOrNull?.guid,
        ),
      );
      if (!isCurrent()) {
        return;
      }

      _playInfo = result.playInfo;
      _streamInfo = result.streamInfo;
      _playingInfoCache = result.playingInfoCache;
      final flyNarwhalSettings = ref.read(settingsProvider);
      // A legacy FN1 code on a new-authorization server keeps basic playback
      // but loses danmaku / smart-skip / thumbnail generation until the user
      // regenerates the code; gate the capability requests locally so the
      // server never sees them (released old clients are unaffected).
      final legacyLimited = ref.read(legacyAuthRestrictedProvider);
      final serverFullyConfigured =
          flyNarwhalSettings.isFlyNarwhalServerAvailable && !legacyLimited;
      if (serverFullyConfigured) {
        // Probe before every playback: the server may have been updated or
        // rolled back since the last one, and the danmaku contract differs.
        final capabilities = await probeFlyNarwhalServerCapabilities(ref);
        if (!isCurrent()) {
          return;
        }
        unawaited(
          ref
              .read(danmakuControllerProvider.notifier)
              .loadDanmaku(
                _buildDanmakuRequest(result.playInfo),
                allowLegacyKeyFallback: !capabilities.supportsModernContract,
              ),
        );
      } else {
        ref.read(danmakuControllerProvider.notifier).clear();
        // When the server isn't fully configured, turn the danmaku switch off.
        ref.read(danmakuControllerProvider.notifier).setVisibility(false);
      }
      // Mirror for the smart skip feature: when the server isn't fully
      // configured, treat smart skip as temporarily disabled for this session.
      _sessionSmartSkipDisabled = !serverFullyConfigured;
      _currentItemGuid =
          result.playingInfoCache.itemGuid ?? result.playInfo.item.guid;
      _qualities = result.qualities;
      _currentQuality = result.currentQuality;
      ref
          .read(playerViewModelProvider.notifier)
          .updatePlayingInfo(result.playingInfoCache);
      _prepareHlsSubtitleOverlayMode(
        subtitleStream: result.playingInfoCache.currentSubtitleStream,
        subtitlePlaylistUrl: result.preparedPlaySource.subtitlePlaylistUrl,
      );

      final requestedStart = fromBeginning
          ? 0
          : widget.initialPositionMs ?? result.effectiveStartPositionMs;
      final startMs = _isStrmDirect
          ? strmResumePosition(requestedStart)
          : requestedStart;

      if (result.playingInfoCache.isUseDirectLink) {
        // Start low-bandwidth monitoring before opening so the suggestion
        // toast can appear while the original-quality direct link is still
        // buffering, giving the user an early manual escape hatch.
        _startLowBandwidthMonitor();
        source = await _openDirectLinkWithHlsFallback(
          result: result,
          dio: dio,
          startPositionMs: startMs,
          requestToken: requestToken,
        );
      } else {
        // Also monitor initial NAS transcode (HLS) startup bandwidth; still
        // bounded by the single startup window and one-shot latch.
        _startLowBandwidthMonitor();
        try {
          source = await _openMediaWithResume(
            playUri: result.preparedPlaySource.playUri,
            isOperationCurrent: isCurrent,
            startPositionMs: startMs,
            currentSubtitleStream:
                result.playingInfoCache.currentSubtitleStream,
            // Initial load: the video surface is not mounted yet, so leave the
            // media paused and resume after [_isInitialized] puts it on screen.
            resumeWhenReady: false,
          );
          if (!isCurrent()) {
            return;
          }
          // For cloud NAS proxy sessions, verify the stream actually started.
          // If the proxy negotiation already failed (empty play URI) or the
          // transcode never produced frames (common when the NAS cannot proxy
          // a huge cloud file), show the same error guard the web player does
          // so the user can retry or switch to 网盘直连播放.
          final isCloudProxy =
              !result.playingInfoCache.isUseDirectLink &&
              (result.playingInfoCache.streamInfo?.isCloudDirectMedia ?? false);
          if (isCloudProxy) {
            final verified = await _verifyPlaybackStarted(
              source: source,
              timeout: const Duration(seconds: 20),
              label: 'open-cloud-proxy',
            );
            if (!verified && mounted && requestToken == _loadRequestToken) {
              setState(() {
                _isLoading = false;
                _cloudPlaybackErrorVisible = true;
                _cloudPlaybackErrorIsProxy = true;
              });
              _suspendPlaybackTransitionFeedback = false;
              return;
            }
          }
        } catch (e) {
          if (e is PlaybackSourceSuperseded) rethrow;
          AppTalker.warning(
            'Player',
            'initial cloud proxy playback failed: $e',
          );
          if (mounted && requestToken == _loadRequestToken) {
            setState(() {
              _isLoading = false;
              _cloudPlaybackErrorVisible = true;
              _cloudPlaybackErrorIsProxy = true;
            });
            _suspendPlaybackTransitionFeedback = false;
          }
          return;
        }
      }
      if (!isCurrent()) {
        return;
      }
      _startHlsSubtitleSessionAsync(
        dio: dio,
        subtitleStream:
            _playingInfoCache?.currentSubtitleStream ??
            result.playingInfoCache.currentSubtitleStream,
        subtitlePlaylistUrl: result.preparedPlaySource.subtitlePlaylistUrl,
        startPositionMs: startMs,
        loadToken: requestToken,
      );

      source?.ensureCurrent(isConsumerCurrent: isCurrent);
      _volume = ref.read(playerSettingsManagerProvider).getVolume();
      await _player!.setVolume(uiVolumeToMpvVolume(_volume));

      source?.ensureCurrent(isConsumerCurrent: isCurrent);
      _ensurePlaybackOperation(isCurrent);
      _speed = ref.read(playerSettingsManagerProvider).getSpeed();
      await _player!.setRate(_speed);
      source?.ensureCurrent(isConsumerCurrent: isCurrent);
      _ensurePlaybackOperation(isCurrent);

      setState(() {
        _isLoading = false;
        _isInitialized = true;
        _isPlaying = _player?.state.playing ?? false;
        final playerDuration = _player?.state.duration.inMilliseconds ?? 0;
        final serviceDuration =
            result.playingInfoCache.currentVideoStream!.duration > 0
            ? result.playingInfoCache.currentVideoStream!.duration * 1000
            : result.playInfo.item.duration * 1000;
        _duration = playerDuration > 0 ? playerDuration : serviceDuration;
        _currentResolution = _currentQuality?.resolution ?? '';
        _currentBitrate = _currentQuality?.bitrate;
        _selectedAudioGuid = result.audioGuid;
        _selectedSubtitleGuid = result.subtitleGuid;
        _episodeList = result.episodeList;
        _currentEpisode = result.currentEpisode;
        _nextEpisode = result.nextEpisode;
        _nextEpisodeLoadPhase = result.nextEpisode != null
            ? NextEpisodeLoadPhase.available
            : result.playInfo.item.type == MediaType.episode.value
            ? NextEpisodeLoadPhase.loading
            : NextEpisodeLoadPhase.unavailable;
      });
      // The media was opened paused so mpv could not emit audio while the
      // opening awaits ran. Now that the surface is mounted, wait for one
      // frame to be painted and then resume, so picture and sound land
      // together instead of audio starting a beat early.
      await _resumeAfterInitialSurfaceMount(isCurrent);
      if (!isCurrent()) return;
      if (_isStrmDirect) {
        if (source == null) return;
        _watchStrmStartup(source, startMs);
      }
      _resolveAndDispatchSkipSegments();
      _introSkipController.dispatch(
        EpisodeSessionStarted(
          episodeGuid: _currentItemGuid,
          effectiveStartPositionMilliseconds: startMs,
          segments: _resolvedSkipSegments,
          isAutoPlayEnabled: ref
              .read(playerOverlayControllerProvider)
              .isAutoPlayEnabled,
          nextEpisodeLoadPhase: _nextEpisodeLoadPhase,
        ),
      );
      _introSkipController.dispatch(const MediaOpened());
      _introSkipController.dispatch(PlayingChanged(_isPlaying));
      _updateEpisodeAnalysisContext();
      _startPlayRecordTimer();
      // Immediately record playback start, using at least 1s to avoid zero-second record.
      final recordStartMs = startMs > 0 ? startMs : 1000;
      _queuePlayRecordUpdate(positionMs: recordStartMs);
      _lastRecordedPosition = recordStartMs;
      _suspendPlaybackTransitionFeedback = false;

      // Start the initial idle countdown after playback state is finalized.
      _showUi();

      // Probe which hardware decoders actually work for this file (in the
      // background, without touching the active player) so the
      // 指定硬件解码器 menu can list them.
      if (source != null &&
          source.isCurrent &&
          !_cloudPlaybackErrorVisible &&
          allowsDecoderProbe(
            result.playingInfoCache.streamInfo,
            candidateCount: _availableHwdec.length,
          )) {
        unawaited(_probeAvailableHwdec(source: source));
      }

      _fetchEpisodeContextAsync(requestToken);

      // Resize/lock the window per the window aspect ratio setting now that
      // the new video stream is known (KMP does this on every media load).
      unawaited(_applyWindowAspectRatio());
    } catch (e, st) {
      if (e is PlaybackSourceSuperseded || !isCurrent()) return;
      if (source != null) await _closeFailedPlaybackSource(source);
      if (!isCurrent()) return;
      if (e is MissingStrmLink) {
        _suspendPlaybackTransitionFeedback = false;
        setState(() => _missingStrmLink = true);
        return;
      }
      AppTalker.error(
        'Player',
        error: e,
        stackTrace: st,
        message: 'Error loading media',
      );
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerLoadFailed('$e'),
            style: ToastStyle.liquidGlass,
            type: ToastType.failed,
            category: 'playback-load:${widget.guid}',
          );
      _suspendPlaybackTransitionFeedback = false;
    } finally {
      // Always clear the loading flag for the active request, covering the
      // early-return paths above where the request stays current but never
      // reached the success branch (e.g. a superseded or aborted load).
      if (isCurrent() && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Resumes the initial-load media once its video surface can show a frame.
  ///
  /// The media is opened paused (see [_openMediaWithResume]'s `resumeWhenReady`)
  /// so mpv cannot emit audio during the opening awaits, which is what made
  /// sound start ahead of the picture. This is called right after
  /// `_isInitialized` is set, so the Video widget is in the tree; one painted
  /// frame is then enough for the platform texture to attach, after which
  /// audio starts alongside the visible picture.
  Future<void> _resumeAfterInitialSurfaceMount(
    bool Function() isCurrent,
  ) async {
    final player = _player;
    if (player == null) return;
    if (_isNativeCompositionActive) {
      final session = _compositionSession;
      await session?.waitForReady();
      final nativeResult = await _waitForNativeFirstFrameIfActive();
      if (!mounted || !isCurrent() || !identical(player, _player)) return;
      if (nativeResult != null) {
        final ready = await session?.waitForReady();
        if (!mounted || !isCurrent() || !identical(player, _player)) return;
        if (ready?.isNativeReady == true) {
          if (session != null &&
              session.shouldResumeAfterFirstFrame(nativeResult)) {
            _pushNativeSubtitleSnapshot();
          } else {
            AppTalker.warning(
              'Player',
              'native composition did not resume playback: '
                  'outcome=${nativeResult.firstFrame.outcome.name} '
                  'current=${nativeResult.isCurrentGeneration} '
                  'openedPaused=${nativeResult.wasOpenedPaused}',
            );
            return;
          }
        }
      }
      // The host is not native-ready (texture fallback): run the legacy
      // two-frame resume below.
    }
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !isCurrent() || !identical(player, _player)) return;
    try {
      await player.play();
    } catch (e) {
      AppTalker.warning('Player', 'resume after surface mount failed: $e');
    }
  }

  void _fetchEpisodeContextAsync(int requestToken) {
    final info = _playInfo;
    if (info == null ||
        MediaType.tryParse(info.item.type) != MediaType.episode ||
        info.parentGuid.isEmpty) {
      return;
    }
    unawaited(() async {
      try {
        final context = await _sessionCoordinator.loadEpisodeContext(
          parentGuid: info.parentGuid,
          currentGuid: info.item.guid,
        );
        if (!mounted || requestToken != _loadRequestToken) return;
        if (context.currentEpisode?.guid != info.item.guid) return;

        setState(() {
          _episodeList = context.episodeList;
          _currentEpisode = context.currentEpisode;
          _nextEpisode = context.nextEpisode;
          _nextEpisodeLoadPhase = context.nextEpisode != null
              ? NextEpisodeLoadPhase.available
              : NextEpisodeLoadPhase.unavailable;
        });
        _introSkipController.dispatch(
          NextEpisodeLoadChanged(_nextEpisodeLoadPhase),
        );
      } catch (e) {
        _nextEpisodeLoadPhase = NextEpisodeLoadPhase.failed;
        _introSkipController.dispatch(
          const NextEpisodeLoadChanged(NextEpisodeLoadPhase.failed),
        );
        AppTalker.warning('Player', 'load episode context failed: $e');
      }
    }());
  }

  void _startPlayRecordTimer() {
    _startLowBandwidthMonitor();
    _playRecordTimer?.cancel();
    var previousPosition = _player?.state.position.inMilliseconds ?? 0;
    _playRecordTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      final state = _player?.state;
      final position = state?.position.inMilliseconds ?? 0;
      if (_isStrmDirect && state != null && state.playing) {
        final advanced = position - previousPosition;
        final buffered = state.buffer.inMilliseconds - position;
        AppTalker.info(
          'Player',
          'STRM progress: delta=${advanced}ms lead=${buffered}ms '
              'buffering=${state.buffering}',
        );
      }
      previousPosition = position;
      if (position > 0 && position != _lastRecordedPosition) {
        _lastRecordedPosition = position;
        _queuePlayRecordUpdate(positionMs: position);
      }
    });
  }

  void _showUi() {
    _overlayController.showUi(isPlaying: _isPlaying);
  }

  Future<void> _syncMacOSWindowButtonsVisibility({
    required bool visible,
    bool force = false,
  }) async {
    if (!_isMacOS) {
      return;
    }
    final effectiveVisibility = _isPipMode ? false : visible;
    if (!force && _lastMacOSWindowButtonsVisibility == effectiveVisibility) {
      return;
    }
    try {
      await windowManager.setTitleBarStyle(
        TitleBarStyle.hidden,
        windowButtonVisibility: effectiveVisibility,
      );
      _lastMacOSWindowButtonsVisibility = effectiveVisibility;
    } catch (error, stackTrace) {
      AppTalker.error(
        'Player',
        error: error,
        stackTrace: stackTrace,
        message:
            'sync macOS window buttons visibility failed: $effectiveVisibility',
      );
    }
  }

  void _scheduleMacOSWindowButtonsSync({
    required bool visible,
    bool force = false,
  }) {
    if (!_isMacOS) {
      return;
    }
    final effectiveVisibility = _isPipMode ? false : visible;
    if (!force &&
        _lastMacOSWindowButtonsVisibility == effectiveVisibility &&
        _pendingMacOSWindowButtonsVisibility == null) {
      return;
    }
    _pendingMacOSWindowButtonsVisibility = effectiveVisibility;
    _pendingMacOSWindowButtonsForce = _pendingMacOSWindowButtonsForce || force;
    if (_macOSWindowButtonsSyncQueued) {
      return;
    }
    _macOSWindowButtonsSyncQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _macOSWindowButtonsSyncQueued = false;
      final pendingVisibility = _pendingMacOSWindowButtonsVisibility;
      final pendingForce = _pendingMacOSWindowButtonsForce;
      _pendingMacOSWindowButtonsVisibility = null;
      _pendingMacOSWindowButtonsForce = false;
      if (!mounted || pendingVisibility == null) {
        return;
      }
      unawaited(
        _syncMacOSWindowButtonsVisibility(
          visible: pendingVisibility,
          force: pendingForce,
        ),
      );
    });
  }

  // Reveals the PiP control overlay and (re)starts the idle hide timer.
  void _showPipControls() {
    if (!_isPipMode) {
      return;
    }
    if (!_isPipHovered) {
      setState(() => _isPipHovered = true);
    }
    _restartPipIdleTimer();
  }

  // Restarts the 3s idle timer. While paused the UI stays pinned, so no timer.
  void _restartPipIdleTimer() {
    _pipIdleTimer?.cancel();
    if (!_isPlaying) {
      return;
    }
    _pipIdleTimer = Timer(_pipIdleHideDuration, _hidePipControls);
  }

  // Hides the PiP control overlay unless playback is paused.
  void _hidePipControls() {
    _pipIdleTimer?.cancel();
    if (!_isPlaying) {
      return;
    }
    if (_isPipHovered && mounted) {
      setState(() => _isPipHovered = false);
    }
  }

  void _handlePlaybackStateChanged(bool isPlaying) {
    final wasPlaying = _isPlaying;
    if (mounted && wasPlaying != isPlaying) {
      setState(() => _isPlaying = isPlaying);
    } else {
      _isPlaying = isPlaying;
    }
    if (wasPlaying != isPlaying) {
      // State changes must reach the native timeline immediately (no throttle).
      _pushNativeClock(_currentClockPosition(), force: true);
    }

    // In PiP, keep controls pinned while paused; resume the idle timer on play.
    if (_isPipMode && wasPlaying != isPlaying) {
      if (!isPlaying) {
        _showPipControls();
      } else {
        _restartPipIdleTimer();
      }
    }

    if (_suspendPlaybackTransitionFeedback ||
        wasPlaying == isPlaying ||
        _isPipMode) {
      return;
    }

    if (!isPlaying) {
      _showPlaybackIndicator(_PlaybackIndicatorType.pause);
    } else {
      _showPlaybackIndicator(_PlaybackIndicatorType.play);
    }
    _showUi();
    _queuePlayRecordUpdate();
  }

  void _showPlaybackIndicator(_PlaybackIndicatorType type) {
    _playbackIndicatorTimer?.cancel();
    _playbackIndicatorExitController.stop();
    _playbackIndicatorExitController.value = 0;

    if (mounted) {
      setState(() {
        _playbackIndicatorType = type;
        _isPlaybackIndicatorVisible = true;
      });
    } else {
      _playbackIndicatorType = type;
      _isPlaybackIndicatorVisible = true;
    }

    _playbackIndicatorTimer = Timer(_playbackIndicatorVisibleDuration, () {
      if (!mounted || !_isPlaybackIndicatorVisible) return;
      _playbackIndicatorExitController.forward(from: 0);
    });
  }

  void _hidePlaybackIndicator() {
    _playbackIndicatorTimer?.cancel();
    _playbackIndicatorExitController.stop();
    _playbackIndicatorExitController.value = 0;
    _playbackIndicatorType = null;
    _isPlaybackIndicatorVisible = false;
  }

  void _handleFlyoutHoverStateChanged(PlayerFlyoutType type, bool hovered) {
    _overlayController.setFlyoutHovered(type, hovered);
  }

  void _handleNextEpisodeHoverStateChanged(bool hovered) {
    _handleFlyoutHoverStateChanged(PlayerFlyoutType.nextEpisode, hovered);
  }

  void _togglePlayPause() {
    if (_player == null) return;
    if (_player!.state.playing) {
      _player!.pause();
    } else {
      _player!.play();
    }
  }

  void _handleVideoDoubleTap() {
    _playerFocusNode.requestFocus();

    if (_isPipMode || _pipController.isPipMode) {
      return;
    }

    // Toggle fullscreen when the primary mouse button is double-clicked.
    unawaited(_toggleFullscreen());
  }

  void _seekRelative(int milliseconds) {
    if (_player == null) return;
    final target = (_resolveRelativeSeekBase() + milliseconds)
        .clamp(0, _duration)
        .toInt();
    final origin = _isPipMode
        ? PlayerSeekOrigin.pipShortcut
        : PlayerSeekOrigin.keyboard;
    _scheduleCoalescedSeek(target, origin);
  }

  /// The position a relative seek must be measured from. mpv's
  /// `player.state.position` echoes the requested target optimistically, so
  /// using it as the base makes a burst of arrow-key seeks compound the echo
  /// and run away from the real playhead. Anchor on the app's last commanded
  /// target, re-anchored by genuine playback ticks in the position listener;
  /// take the later of that and the last authoritative position to stay
  /// correct right after a fresh open or a resume correction.
  int _resolveRelativeSeekBase() {
    final reported = _player?.state.position.inMilliseconds ?? 0;
    return reported > _lastCommandedSeekTarget
        ? reported
        : _lastCommandedSeekTarget;
  }

  void _seekTo(double progress) {
    if (_player == null) return;
    final target = (progress * _duration).toInt();
    final origin = _isPipMode
        ? PlayerSeekOrigin.pipProgressBar
        : PlayerSeekOrigin.progressBar;
    unawaited(_performSeek(target, origin));
  }

  Future<void> _performSeek(
    int targetMilliseconds,
    PlayerSeekOrigin origin,
  ) async {
    // Record the commanded target before awaiting the seek: this is the
    // authoritative anchor a subsequent relative seek must use, since mpv's
    // reported position echoes the request optimistically.
    final clampedTarget = targetMilliseconds.clamp(0, _duration).toInt();
    _lastCommandedSeekTarget = clampedTarget;
    if (_isLocalMode) _localUserSeeked = true;
    await _seekExecutor.performSeek(
      targetMilliseconds: targetMilliseconds,
      origin: origin,
    );
  }

  void _setVolume(double volume) {
    if (_player == null) return;
    setState(() => _volume = volume);
    _player!.setVolume(uiVolumeToMpvVolume(volume));
    ref.read(playerSettingsManagerProvider).setVolume(volume);
  }

  void _setSpeed(double speed) {
    if (_player == null) return;
    setState(() => _speed = speed);
    _player!.setRate(speed);
    _handlePlaybackRateChanged(speed);
    ref.read(playerSettingsManagerProvider).setSpeed(speed);
  }

  KeyEventResult _handlePlayerKeyEvent(FocusNode node, KeyEvent event) {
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
    if (_isSystemVolumeShortcut(event)) {
      return KeyEventResult.ignored;
    }
    final shortcutStore = ref.read(shortcutSettingsStoreProvider);
    if (shortcutStore.matches(event, ShortcutActionId.mute)) {
      _toggleMute();
      return KeyEventResult.handled;
    }
    if (shortcutStore.matches(event, ShortcutActionId.seekBackward)) {
      _seekRelativeWithToast(-10000);
      return KeyEventResult.handled;
    }
    if (shortcutStore.matches(event, ShortcutActionId.seekForward)) {
      _seekRelativeWithToast(10000);
      return KeyEventResult.handled;
    }
    if (shortcutStore.matches(event, ShortcutActionId.volumeUp)) {
      _changeVolumeBy(0.1);
      return KeyEventResult.handled;
    }
    if (shortcutStore.matches(event, ShortcutActionId.volumeDown)) {
      _changeVolumeBy(-0.1);
      return KeyEventResult.handled;
    }
    if (shortcutStore.matches(event, ShortcutActionId.togglePlayPause)) {
      _togglePlayPause();
      return KeyEventResult.handled;
    }
    if (shortcutStore.matches(event, ShortcutActionId.toggleFullscreen)) {
      if (!_isPipMode && !_pipController.isPipMode) {
        unawaited(_toggleFullscreen());
      }
      return KeyEventResult.handled;
    }
    if (shortcutStore.matches(event, ShortcutActionId.exitFullscreen)) {
      if (!_isPipMode && !_pipController.isPipMode && _isFullscreen) {
        unawaited(_toggleFullscreen());
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _isSystemVolumeShortcut(KeyEvent event) {
    return event.logicalKey == LogicalKeyboardKey.f2 ||
        event.logicalKey == LogicalKeyboardKey.f3 ||
        event.logicalKey == LogicalKeyboardKey.audioVolumeUp ||
        event.logicalKey == LogicalKeyboardKey.audioVolumeDown ||
        event.logicalKey == LogicalKeyboardKey.audioVolumeMute;
  }

  void _seekRelativeWithToast(int milliseconds) {
    final player = _player;
    if (player == null) return;
    final base = _resolveRelativeSeekBase();
    final target = (base + milliseconds).clamp(0, _duration).toInt();
    final origin = _isPipMode
        ? PlayerSeekOrigin.pipShortcut
        : PlayerSeekOrigin.keyboard;
    _scheduleCoalescedSeek(target, origin);
    final label = milliseconds < 0
        ? _l10n.playerSeekRewindTo
        : _l10n.playerSeekForwardTo;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          _l10n.playerSeekTimeToast(label, formatDurationToDateTime(target)),
          style: ToastStyle.liquidGlass,
          type: ToastType.info,
          category: 'seek',
          coalesce: true,
        );
  }

  /// Seek to [target] once the key-seek burst settles. A held arrow key emits
  /// an auto-repeat event every ~80ms; forwarding each one to mpv overruns its
  /// seek queue, which silently drops almost all of them and settles far from
  /// the final target (observed: 719 commands, 25 low-level seeks, mpv 130s
  /// off). Holding the newest target and issuing a single seek after a short
  /// quiet window keeps mpv's landing point equal to the last press. The quiet
  /// window is extended on every press; [_keySeekReleaseDelay] bounds the total
  /// wait so a continuously-held key still advances in steps.
  void _scheduleCoalescedSeek(int target, PlayerSeekOrigin origin) {
    _pendingKeySeekTarget = target;
    _pendingKeySeekOrigin = origin;
    _keySeekDebounceTimer?.cancel();
    final startedAt = _keySeekBurstStartedAt;
    if (startedAt == null) {
      _keySeekBurstStartedAt = DateTime.now();
      _keySeekDebounceTimer = Timer(_keySeekQuietWindow, _flushCoalescedSeek);
      return;
    }
    final heldFor = DateTime.now().difference(startedAt);
    if (heldFor >= _keySeekReleaseDelay) {
      // Long continuous hold: commit the accumulated step now and start a new
      // window so the seek keeps up with the user without flooding mpv.
      _flushCoalescedSeek();
      return;
    }
    final remaining = _keySeekReleaseDelay - heldFor;
    final delay = remaining < _keySeekQuietWindow
        ? remaining
        : _keySeekQuietWindow;
    _keySeekDebounceTimer = Timer(delay, _flushCoalescedSeek);
  }

  void _flushCoalescedSeek() {
    _keySeekDebounceTimer?.cancel();
    _keySeekDebounceTimer = null;
    _keySeekBurstStartedAt = null;
    final target = _pendingKeySeekTarget;
    final origin = _pendingKeySeekOrigin;
    _pendingKeySeekTarget = null;
    _pendingKeySeekOrigin = null;
    if (target == null || origin == null) {
      return;
    }
    unawaited(_performSeek(target, origin));
    unawaited(_confirmSeekConverged(target));
  }

  /// mpv's seek pipeline lags behind a burst of seeks, and forward playback
  /// keeps advancing in the meantime, so a cleared burst can leave the real
  /// playhead far past the last commanded target (observed: commanded 525s,
  /// resumed at 963s). Confirm the completed seek actually landed near the
  /// target; if playback overtook it, re-issue the seek until it converges.
  Future<void> _confirmSeekConverged(int target) async {
    _seekConvergenceToken++;
    final token = _seekConvergenceToken;
    const toleranceMs = 3000;
    const maxAttempts = 4;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      await Future<void>.delayed(_seekConvergenceCheckDelay);
      if (token != _seekConvergenceToken || !mounted) {
        return;
      }
      final platform = _player?.platform;
      if (platform is! NativePlayer) {
        return;
      }
      if (_pendingKeySeekTarget != null) {
        // A new burst started; its own flush will confirm instead.
        return;
      }
      final completedSeekMs = await _readCompletedSeekMilliseconds(platform);
      // Converge only on mpv's completed-seek reading. The reported position is
      // the optimistic echo and always equals the target right after a seek, so
      // treating it as confirmation makes this check a no-op.
      final converged =
          completedSeekMs != null &&
          (completedSeekMs - target).abs() <= toleranceMs;
      if (converged) {
        return;
      }
      // mpv did not report a completed seek (property unavailable or no seek
      // recorded): we cannot verify, so stop rather than re-issue blindly.
      if (completedSeekMs == null) {
        return;
      }
      // A starving link cannot complete any seek; re-issuing only piles more
      // abandoned targets onto it. Leave the seek in mpv's queue and let it
      // settle once data arrives.
      if (_player?.state.buffering == true) {
        return;
      }
      // Playback ran past the target during the burst; re-issue the seek.
      _lastCommandedSeekTarget = target;
      await _player?.seek(Duration(milliseconds: target));
    }
  }

  Future<int?> _readCompletedSeekMilliseconds(NativePlayer platform) async {
    try {
      final raw = await platform.getProperty('demuxer-cache-state');
      final text = raw.toString();
      if (text.isEmpty) {
        return null;
      }
      final marker = '"debug-seeking":';
      final index = text.indexOf(marker);
      if (index < 0) {
        return null;
      }
      final start = index + marker.length;
      final end = text.indexOf(',', start);
      final slice = end < 0
          ? text.substring(start)
          : text.substring(start, end);
      final seconds = double.tryParse(slice);
      if (seconds == null) {
        return null;
      }
      return (seconds * 1000).round();
    } catch (_) {
      return null;
    }
  }

  void _changeVolumeBy(double delta) {
    final newVolume = ((_volume + delta) * 10).round() / 10.0;
    final clampedVolume = newVolume.clamp(0.0, 1.0).toDouble();
    _setVolume(clampedVolume);
    _lastVolumeBeforeMute = 0.0;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          _l10n.playerVolumeLabel('${(clampedVolume * 100).toInt()}'),
          style: ToastStyle.liquidGlass,
          type: ToastType.info,
          category: 'volume',
          coalesce: true,
        );
  }

  void _toggleMute() {
    if (_player == null) return;
    if (_volume > 0) {
      _lastVolumeBeforeMute = _volume;
      _setVolume(0.0);
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerVolumeMute,
            style: ToastStyle.liquidGlass,
            type: ToastType.info,
            category: 'volume',
            coalesce: true,
          );
    } else {
      final restoreVolume = _lastVolumeBeforeMute > 0
          ? _lastVolumeBeforeMute
          : 0.05;
      _setVolume(restoreVolume);
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerVolumeUnmuteLabel('${(restoreVolume * 100).toInt()}'),
            style: ToastStyle.liquidGlass,
            type: ToastType.info,
            category: 'volume',
            coalesce: true,
          );
    }
  }

  Future<void> _toggleFullscreen() async {
    try {
      final isFullscreen = await _fullscreenController.toggle();
      if (!mounted) {
        return;
      }

      setState(() {
        _isFullscreen = isFullscreen;
      });
      _syncWindowAspectRatioWithFullscreen(isFullscreen);
    } catch (error, stackTrace) {
      AppTalker.error(
        'Player',
        error: error,
        stackTrace: stackTrace,
        message: 'toggle fullscreen failed',
      );
      if (mounted) {
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.playerToggleFullscreenFailed('$error'),
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
            );
      }
    }
  }

  /// Resolves the playing video's aspect ratio (width / height). Prefers the
  /// aspect-corrected decode size so anamorphic or letterboxed sources lock
  /// the window to what is actually displayed, falling back to the raw decode
  /// size and then to the negotiated stream info.
  double? _resolveVideoAspectRatio() {
    final state = _player?.state;
    final params = state?.videoParams;
    final displayWidth = params?.dw ?? 0;
    final displayHeight = params?.dh ?? 0;
    if (displayWidth > 0 && displayHeight > 0) {
      return displayWidth / displayHeight;
    }
    final liveWidth = state?.width ?? 0;
    final liveHeight = state?.height ?? 0;
    if (liveWidth > 0 && liveHeight > 0) {
      return liveWidth / liveHeight;
    }
    final videoStream = _playingInfoCache?.currentVideoStream;
    if (videoStream != null &&
        videoStream.width > 0 &&
        videoStream.height > 0) {
      return videoStream.width / videoStream.height;
    }
    return null;
  }

  /// Applies the current window aspect ratio setting to the main window,
  /// mirroring the KMP player's dynamic resize effect (keyed on the video
  /// stream and the ratio setting). AUTO mode follows the PiP approach by
  /// locking the window to the video's own ratio so the video frame and the
  /// window stay perfectly matched.
  Future<void> _applyWindowAspectRatio() async {
    if (!_isDesktopPlatform()) return;
    AppTalker.info(
      'WindowRatio',
      'apply requested: setting=$_windowAspectRatio '
          'captured=$_windowSessionCaptured pip=$_isPipMode '
          'fullscreen=$_isFullscreen initialized=$_isInitialized',
    );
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

    // Delay slightly so the window state has settled, matching the KMP
    // behavior right after window creation or state transitions.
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

  void _onWindowAspectRatioChanged(String ratio) {
    if (ratio == _windowAspectRatio) return;
    setState(() => _windowAspectRatio = ratio);
    ref.read(playerSettingsManagerProvider).setWindowAspectRatio(ratio);
    unawaited(_applyWindowAspectRatio());
  }

  double? get _videoFillModeRatio {
    switch (_videoFillMode) {
      case '4:3':
        return 4 / 3;
      case '16:9':
        return 16 / 9;
      case '21:9':
        return 21 / 9;
      default:
        return null;
    }
  }

  /// Mirrors the web player's 画面比例: a fixed mode renders the video stretched
  /// into a box of the selected ratio, contain-fitted inside the player area.
  void _onVideoFillModeChanged(String mode) {
    if (mode == _videoFillMode) return;
    setState(() => _videoFillMode = mode);
    unawaited(
      ref
          .read(playerSettingsManagerProvider)
          .setVideoFillMode(widget.guid, mode),
    );
  }

  String? get _forceH264DisabledReason {
    final codec = _playingInfoCache?.currentVideoStream?.codecName ?? '';
    return codec.toLowerCase() == 'h264' ? _l10n.playerForceH264Disabled : null;
  }

  String? get _forceSdrDisabledReason {
    final colorRangeType =
        _playingInfoCache?.currentVideoStream?.colorRangeType ?? '';
    return colorRangeType.toLowerCase() == 'sdr'
        ? _l10n.playerForceSdrDisabled
        : null;
  }

  void _onForceH264Changed(bool enabled) {
    if (enabled == _isForceH264) return;
    setState(() => _isForceH264 = enabled);
    _sessionCoordinator.forceH264 = enabled;
    unawaited(ref.read(playerSettingsManagerProvider).setForceH264(enabled));
    unawaited(_restartPlaybackForTranscodeSettings());
  }

  void _onForceSdrColorChanged(bool enabled) {
    if (enabled == _isForceSdrColor) return;
    setState(() => _isForceSdrColor = enabled);
    _sessionCoordinator.forceSdrColor = enabled;
    unawaited(
      ref.read(playerSettingsManagerProvider).setForceSdrColor(enabled),
    );
    _pushNativeColorIntent();
    unawaited(_restartPlaybackForTranscodeSettings());
  }

  /// Only a Quark netdisk direct session routes through the CDN range proxy, so
  /// the switch is hidden for every other source.
  bool get _showDirectLinkCdnRange {
    final cache = _playingInfoCache;
    if (cache == null || !cache.isUseDirectLink) return false;
    final cloudType = cache.streamInfo?.cloudStorageInfo?.cloudStorageType;
    return CloudStorageType.fromValue(cloudType).isQuarkPan;
  }

  void _onDirectLinkCdnRangeChanged(bool enabled) {
    if (enabled == _isDirectLinkCdnRange) return;
    setState(() => _isDirectLinkCdnRange = enabled);
    unawaited(
      ref.read(playerSettingsManagerProvider).setDirectLinkCdnRange(enabled),
    );
    final player = _player;
    if (player == null) return;
    unawaited(
      _reopenPlaybackWithDirectLink(
        startPositionMs: player.state.position.inMilliseconds,
      ),
    );
  }

  void _onDecodeModeChanged(String mode) {
    if (mode == _decodeMode) return;
    setState(() => _decodeMode = mode);
    unawaited(ref.read(playerSettingsManagerProvider).setDecodeMode(mode));
    final player = _player;
    if (player != null) {
      unawaited(_applyDecodeMode(player));
    }
  }

  void _onAudioPassthroughChanged(bool enabled) {
    if (enabled == _isAudioPassthrough) return;
    setState(() => _isAudioPassthrough = enabled);
    unawaited(
      ref.read(playerSettingsManagerProvider).setAudioPassthrough(enabled),
    );
    final player = _player;
    if (player != null) {
      unawaited(_applyAudioPassthrough(player));
    }
  }

  void _onAudioOutputDeviceChanged(String name) {
    if (name == _audioOutputDeviceName) return;
    setState(() => _audioOutputDeviceName = name);
    unawaited(
      ref.read(playerSettingsManagerProvider).setAudioOutputDevice(name),
    );
    final player = _player;
    if (player != null) {
      unawaited(_applyAudioOutputDevice(player));
    }
  }

  /// Mirrors the web player's switchURL flow: re-issue play/play with the
  /// current position and quality so the server applies the new encoder/SDR
  /// settings, quitting the old transcode session first. When both force
  /// settings are off again, a session that was originally direct-link is
  /// restored to direct-link playback instead of staying on the transcode
  /// session created for the toggles.
  Future<void> _restartPlaybackForTranscodeSettings() async {
    final cache = _playingInfoCache;
    final player = _player;
    if (cache == null || player == null) return;
    final videoStream = cache.currentVideoStream;
    final fileStream = cache.currentFileStream;
    if (videoStream == null || fileStream == null) return;

    ++_cloudSwitchToken;
    final isCurrent = _capturePlaybackOperation();
    try {
      await _closePlaybackSource();
      _ensurePlaybackOperation(isCurrent);
      setState(() => _isLoading = true);
      final currentPosition = player.state.position.inMilliseconds;
      final currentPlayLink = cache.playLink;
      final hasTranscodeSession =
          !cache.isUseDirectLink &&
          currentPlayLink != null &&
          currentPlayLink.isNotEmpty;
      // Direct link is only available for the original quality, so restoring
      // it must not silently change a quality the user picked while forcing.
      final restoreDirectLink =
          !_sessionCoordinator.transcodeForced &&
          hasTranscodeSession &&
          _sessionCoordinator.supportsDirectLink(
            videoStream,
            cache.currentQuality,
            cache.currentQualities,
          );
      if (restoreDirectLink) {
        // updateState: false — this flow drives the direct-link restore
        // itself, so the quit-response listener must not reopen the direct
        // link in parallel.
        await ref
            .read(mediaPViewModelProvider.notifier)
            .quit(MediaPRequest(playLink: currentPlayLink), updateState: false);
        _ensurePlaybackOperation(isCurrent);
        final source = await _reopenPlaybackWithDirectLink(
          startPositionMs: currentPosition,
        );
        if (source == null) return;
        final verified = await _verifyPlaybackStarted(
          source: source,
          timeout: (_playingInfoCache?.directLinkQualities.isNotEmpty ?? false)
              ? _cloudDirectVerifyTimeout
              : _localDirectVerifyTimeout,
          label: 'restart-transcode-settings',
        );
        if (!verified && mounted) {
          if (_verifyKeepSourceOpenForLowBandwidth) {
            _startLowBandwidthMonitor();
          } else if (_playingInfoCache?.directLinkQualities.isNotEmpty ??
              false) {
            setState(() {
              _isLoading = false;
              _cloudPlaybackErrorVisible = true;
              _cloudPlaybackErrorIsProxy = false;
            });
          } else {
            await _fallbackToHlsFromDirectLink(
              startPositionMs: currentPosition,
            );
          }
        }
      } else {
        if (hasTranscodeSession) {
          // updateState: false — this flow reopens playback itself via
          // play/play below, so the quit-response listener must not reopen
          // the direct link in parallel.
          await ref
              .read(mediaPViewModelProvider.notifier)
              .quit(
                MediaPRequest(playLink: currentPlayLink),
                updateState: false,
              );
        }
        _ensurePlaybackOperation(isCurrent);
        final audioGuid =
            cache.currentAudioStream?.guid ??
            _selectedAudioGuid ??
            _requestedAudioGuid ??
            _playInfo?.audioGuid ??
            '';
        final playRequest = _sessionCoordinator.createPlayRequest(
          videoStream: videoStream,
          fileStream: fileStream,
          audioGuid: audioGuid,
          subtitleGuid: cache.currentSubtitleStream?.guid,
        );
        final response = await ref
            .read(playerServiceProvider)
            .playVideo(
              PlayPlayRequest(
                mediaGuid: playRequest.mediaGuid,
                videoGuid: playRequest.videoGuid,
                videoEncoder: playRequest.videoEncoder,
                resolution: _currentResolution.isNotEmpty
                    ? _currentResolution
                    : playRequest.resolution,
                bitrate: _currentBitrate ?? playRequest.bitrate,
                startTimestamp: currentPosition ~/ 1000,
                audioEncoder: playRequest.audioEncoder,
                audioGuid: playRequest.audioGuid,
                subtitleGuid: playRequest.subtitleGuid,
                channels: playRequest.channels,
                forcedSdr: playRequest.forcedSdr,
              ),
            );
        _ensurePlaybackOperation(isCurrent);
        await _handlePlayPlaySuccess(
          response,
          startPositionMs: currentPosition,
        );
      }
      _ensurePlaybackOperation(isCurrent);
      if (mounted) setState(() => _isLoading = false);
      // The server-side playback session was recreated (or restored to
      // direct link), so any transcode statistics held by the details panel
      // are stale; re-query the media/p endpoint immediately.
      _refreshPlaybackDetailsImmediately();
    } catch (e) {
      if (e is PlaybackSourceSuperseded || !isCurrent()) return;
      AppTalker.warning('Player', 'restart for transcode settings failed: $e');
      if (mounted) {
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.playerSwitchPlaybackSettingsFailed('$e'),
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
            );
        setState(() => _isLoading = false);
      }
    }
  }

  Widget _buildLegacyVideoView(VideoController controller, double? ratio) {
    if (ratio == null) {
      return Video(
        controller: controller,
        controls: NoVideoControls,
        fit: _isPipMode ? BoxFit.cover : BoxFit.contain,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        if (maxW <= 0 || maxH <= 0) return const SizedBox.shrink();
        double width;
        double height;
        if (maxW / maxH > ratio) {
          height = maxH;
          width = maxH * ratio;
        } else {
          width = maxW;
          height = maxW / ratio;
        }
        return Center(
          child: SizedBox(
            width: width,
            height: height,
            child: Video(
              controller: controller,
              controls: NoVideoControls,
              fit: BoxFit.fill,
            ),
          ),
        );
      },
    );
  }

  Widget _buildVideoView() {
    final compositionController = _compositionController;
    final ratio = _isPipMode ? null : _videoFillModeRatio;
    if (compositionController == null) {
      // Legacy texture path keeps the original layout: Video fills the
      // available space or a centered box with the requested fill ratio.
      return _buildLegacyVideoView(_videoController!, ratio);
    }
    // The composition surface is kept in the tree for the whole player
    // session so the platform view (native host or texture fallback) never
    // tears down mid-session. The placeholder is drawn over it until a valid
    // first frame arrives.
    final surface = KeyedSubtree(
      key: _playerVideoSurfaceKey,
      child: PlayerVideoSurface(
        key: const ValueKey('player-video-surface'),
        controller: compositionController,
        fillRatio: ratio,
        isPipMode: _isPipMode,
        onSurfaceReady: _pushNativeColorIntent,
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        surface,
        if (!_nativeFirstFrameReady)
          const PlayerVideoPlaceholder(visible: true),
      ],
    );
  }

  /// Fullscreen owns the window shape: release the ratio lock while in it,
  /// re-apply the setting once back in windowed mode.
  void _syncWindowAspectRatioWithFullscreen(bool isFullscreen) {
    if (!_isDesktopPlatform()) return;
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

  Future<void> _enterPipMode() async {
    AppTalker.info('PiP', 'PiP requested from player screen');
    if (!_isDesktopPlatform()) {
      _showFeatureComingSoon(_l10n.playerPip);
      return;
    }

    final player = _player;
    if (player == null || !_isInitialized) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerNotReady,
            style: ToastStyle.liquidGlass,
            type: ToastType.info,
          );
      return;
    }

    try {
      _isPipTransitioning = true;
      if (!mounted) {
        return;
      }
      setState(() {
        _isPipMode = true;
        _isPipHovered = true;
      });
      // PiP v1 forces SDR output on the native host as well.
      _pushNativeColorIntent();
      // Reveal controls on entry, then let the idle timer hide them.
      _restartPipIdleTimer();
      _dismissTransientPlayerUiBeforeExit();

      // Persist playback progress in the background; do not block window shrink.
      _queuePlayRecordUpdate();

      // Reuse the same window and the same player by switching the window into
      // a compact, borderless, always-on-top form.
      // PiP manages its own aspect ratio lock; hand the window over cleanly.
      await _windowAspectRatioController.release();
      await _pipController.enter(videoAspectRatio: _resolveVideoAspectRatio());

      if (!mounted) {
        return;
      }
    } catch (error, stackTrace) {
      AppTalker.error(
        'Player',
        error: error,
        stackTrace: stackTrace,
        message: 'enter PiP failed',
      );
      // Roll back to the normal window form on any failure.
      try {
        await _pipController.exit();
      } catch (_) {}
      if (mounted) {
        setState(() => _isPipMode = false);
        _pushNativeColorIntent();
        // PiP exit cleared the ratio lock; restore the player's setting.
        unawaited(_applyWindowAspectRatio());
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.playerEnterPipFailed('$error'),
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
            );
      }
    } finally {
      _isPipTransitioning = false;
    }
  }

  Future<void> _exitPipMode() async {
    if (!_isPipMode || _isPipTransitioning) {
      return;
    }
    try {
      _isPipTransitioning = true;
      _pipBoundsSaveTimer?.cancel();
      _pipIdleTimer?.cancel();

      await _pipController.persistCurrentBounds();
      await _pipController.exit();

      if (!mounted) {
        return;
      }
      setState(() {
        _isPipMode = false;
        _isPipHovered = false;
      });
      _pushNativeColorIntent();
      _scheduleMacOSWindowButtonsSync(
        visible: ref.read(playerOverlayControllerProvider).isUiVisible,
        force: true,
      );
      // PiP cleared the aspect ratio lock; restore the player's setting.
      unawaited(_applyWindowAspectRatio());
    } catch (error, stackTrace) {
      AppTalker.error(
        'Player',
        error: error,
        stackTrace: stackTrace,
        message: 'exit PiP failed',
      );
      if (mounted) {
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.playerExitPipFailed('$error'),
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
            );
      }
    } finally {
      _isPipTransitioning = false;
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

  Future<void> _onQualitySelected(QualityResponse quality) async {
    // Once the user switches quality (manually or via the suggestion toast),
    // never show startup low-bandwidth suggestions again this session.
    _lowBandwidthSuggestionConsumed = true;
    _stopLowBandwidthMonitorTimer();
    _toastManager.removeCategory(_lowBandwidthSuggestionToastCategory);
    final cache = _playingInfoCache;
    // Cloud-storage direct-link sessions switch quality by reopening the
    // media/range link with the new direct_link_quality_index — no server
    // transcode session is involved.
    if (cache != null &&
        cache.isUseDirectLink &&
        cache.directLinkQualities.isNotEmpty) {
      await _switchCloudDirectQuality(quality);
      return;
    }
    await _switchQualityWithSessionFlow(quality);
  }

  /// Whether the active session is a cloud-storage direct-link session
  /// (网盘直连播放): quality list and errors behave like the web player's
  /// netdisk flow.
  bool get _isCloudDirectSession {
    final cache = _playingInfoCache;
    return cache != null &&
        cache.isUseDirectLink &&
        cache.directLinkQualities.isNotEmpty;
  }

  Future<void> _switchCloudDirectQuality(QualityResponse quality) async {
    final cache = _playingInfoCache;
    final player = _player;
    if (cache == null || player == null) return;
    final videoStream = cache.currentVideoStream;
    if (videoStream == null) return;

    final targetIndex = cache.directLinkQualities.indexWhere(
      (q) => q.resolution == quality.resolution && !q.isM3u8,
    );
    if (targetIndex < 0 || targetIndex == cache.directLinkQualityIndex) {
      return;
    }

    unawaited(
      ref
          .read(playerSettingsManagerProvider)
          .setNetdiskQuality(
            quality.resolution,
            userGuid: ref.read(userInfoProvider).valueOrNull?.guid,
          ),
    );

    final switchToken = ++_cloudSwitchToken;
    final isCurrent = _capturePlaybackOperation();
    setState(() => _isLoading = true);
    try {
      await _closePlaybackSource();
      _ensurePlaybackOperation(isCurrent);
      final currentPosition = player.state.position.inMilliseconds;
      final directLink = await _sessionCoordinator.getDirectPlayLink(
        mediaGuid: videoStream.mediaGuid,
        startPositionMs: currentPosition,
        directLinkQualityIndex: targetIndex,
        directLinkQualities: cache.directLinkQualities,
        cloudStorageType: cache.streamInfo?.cloudStorageInfo?.isStrm == true
            ? cache.streamInfo?.cloudStorageInfo?.cloudStorageType
            : null,
      );
      _ensurePlaybackOperation(isCurrent);
      if (!_isCurrentCloudSwitch(switchToken)) return;

      _playingInfoCache = cache.copyWith(
        currentQuality: quality,
        directLinkQualityIndex: targetIndex,
        playRecordLink: _sessionCoordinator.ensureDirectPlayRecordLink(
          cache.playRecordLink,
        ),
      );
      ref
          .read(playerViewModelProvider.notifier)
          .updatePlayingInfo(_playingInfoCache);
      _queuePlayRecordUpdate(positionMs: currentPosition);

      final source = await _openMediaWithResume(
        playUri: directLink.playUri,
        directLinkContext: _playingInfoCache,
        isOperationCurrent: isCurrent,
        startPositionMs: currentPosition,
        currentSubtitleStream: _playingInfoCache?.currentSubtitleStream,
      );
      if (!_isCurrentCloudSwitch(switchToken)) return;

      final verified = await _verifyPlaybackStarted(
        source: source,
        timeout: _cloudDirectVerifyTimeout,
        label: 'switch-cloud-direct-quality',
      );
      if (!verified && mounted && _isCurrentCloudSwitch(switchToken)) {
        // The newly selected direct quality could not be opened; guide the
        // user instead of silently retrying the same failing link. Keep the
        // UI labels on the attempted quality so the dialog context matches
        // the (stalled) session state.
        setState(() {
          _isLoading = false;
          _currentQuality = quality;
          _currentResolution = quality.resolution;
          _currentBitrate = quality.bitrate;
          _cloudPlaybackErrorVisible = true;
          _cloudPlaybackErrorIsProxy = false;
        });
        return;
      }

      setState(() {
        _isLoading = false;
        _currentQuality = quality;
        _currentResolution = quality.resolution;
        _currentBitrate = quality.bitrate;
      });
      _refreshPlaybackDetailsImmediately();
    } catch (e) {
      if (e is PlaybackSourceSuperseded || !isCurrent()) return;
      AppTalker.warning('Player', 'cloud direct quality switch failed: $e');
      if (mounted && _isCurrentCloudSwitch(switchToken)) {
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.playerSwitchQualityFailed('$e'),
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
            );
        setState(() => _isLoading = false);
      }
    }
  }

  int _cloudSwitchToken = 0;

  bool _isCurrentCloudSwitch(int token) =>
      mounted && token == _cloudSwitchToken;

  /// Non-m3u8 direct-link qualities other than the currently selected one —
  /// shown as switch targets in the cloud playback error dialog.
  List<String> _cloudAlternativeQualityLabels() {
    final cache = _playingInfoCache;
    if (cache == null) return const [];
    final currentIndex = cache.directLinkQualityIndex ?? -1;
    return [
      for (var i = 0; i < cache.directLinkQualities.length; i++)
        if (i != currentIndex && !cache.directLinkQualities[i].isM3u8)
          cache.directLinkQualities[i].resolution,
    ];
  }

  /// Error-dialog actions persist the chosen play mode / quality and reload
  /// the whole session via [_loadAndPlayMedia], mirroring the web player's
  /// error-guard buttons (which refetch the play URL and reopen the player).
  /// The reload drives the full success path, so playback records, episode
  /// context and window sizing all run as on a fresh launch.
  Future<void> _retryCloudPlaybackWithReload() async {
    final cache = _playingInfoCache;
    if (cache == null) return;
    setState(() => _cloudPlaybackErrorVisible = false);
    if (cache.isUseDirectLink) {
      // 直连重试: remember the attempted netdisk quality like a manual pick.
      final resolution = cache.currentQuality?.resolution;
      if (resolution != null && resolution.isNotEmpty) {
        unawaited(
          ref
              .read(playerSettingsManagerProvider)
              .setNetdiskQuality(
                resolution,
                userGuid: ref.read(userInfoProvider).valueOrNull?.guid,
              ),
        );
      }
    }
    await _loadAndPlayMedia();
  }

  /// Error-dialog action: switch to the first alternative direct-link
  /// quality (or NAS proxy when none exists) and reload the session.
  Future<void> _switchCloudAlternativeQualityWithReload() async {
    final cache = _playingInfoCache;
    if (cache == null) return;
    setState(() => _cloudPlaybackErrorVisible = false);
    final labels = _cloudAlternativeQualityLabels();
    if (labels.isEmpty) {
      await _persistCloudPlayMode(CloudPlayMode.proxy);
      await _loadAndPlayMedia();
      return;
    }
    final target = cache.directLinkQualities.firstWhere(
      (q) => q.resolution == labels.first && !q.isM3u8,
    );
    unawaited(
      ref
          .read(playerSettingsManagerProvider)
          .setNetdiskQuality(
            target.resolution,
            userGuid: ref.read(userInfoProvider).valueOrNull?.guid,
          ),
    );
    await _loadAndPlayMedia();
  }

  Future<void> _switchCloudPlayModeWithReloadToProxy() =>
      _switchCloudPlayModeWithReload(CloudPlayMode.proxy);

  Future<void> _switchCloudPlayModeWithReloadToDirect() =>
      _switchCloudPlayModeWithReload(CloudPlayMode.direct);

  /// Persists the play-mode choice (the web player persists it on switch)
  /// and reloads the session from scratch.
  Future<void> _switchCloudPlayModeWithReload(String mode) async {
    setState(() => _cloudPlaybackErrorVisible = false);
    await _persistCloudPlayMode(mode);
    await _loadAndPlayMedia();
  }

  Future<void> _persistCloudPlayMode(String mode) async {
    final cloudType =
        _playingInfoCache?.streamInfo?.cloudStorageInfo?.cloudStorageType;
    await ref
        .read(playerSettingsManagerProvider)
        .setCloudPlayMode(
          cloudType,
          mode,
          userGuid: ref.read(userInfoProvider).valueOrNull?.guid,
        );
  }

  /// Switches between 网盘直连播放 and NAS 代理播放 for cloud media, mirroring
  /// the web player's playMode selector (the choice is persisted per cloud
  /// storage type + user).
  Future<void> _switchCloudPlayMode(String mode) async {
    final cache = _playingInfoCache;
    final player = _player;
    if (cache == null || player == null) return;
    final streamInfo = cache.streamInfo;
    final directQualities = cache.directLinkQualities;
    if (streamInfo == null || directQualities.isEmpty) return;

    final cloudType = streamInfo.cloudStorageInfo?.cloudStorageType;
    final userGuid = ref.read(userInfoProvider).valueOrNull?.guid;
    final alreadyInMode =
        (mode == CloudPlayMode.direct) ==
        (cache.isUseDirectLink && cache.directLinkQualityIndex != null);
    if (alreadyInMode) return;

    unawaited(
      ref
          .read(playerSettingsManagerProvider)
          .setCloudPlayMode(cloudType, mode, userGuid: userGuid),
    );
    final label = mode == CloudPlayMode.direct
        ? _l10n.playerCloudModeDirect
        : _l10n.playerCloudModeNasProxy;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          _l10n.playerCloudModeSwitchedToast(label),
          style: ToastStyle.liquidGlass,
          type: ToastType.success,
        );

    final switchToken = ++_cloudSwitchToken;
    final isCurrent = _capturePlaybackOperation();
    setState(() {
      _isLoading = true;
      _cloudPlaybackErrorVisible = false;
    });
    try {
      await _closePlaybackSource();
      _ensurePlaybackOperation(isCurrent);
      final currentPosition = player.state.position.inMilliseconds;
      if (mode == CloudPlayMode.direct) {
        final entered = await _enterCloudDirectMode(
          switchToken: switchToken,
          startPositionMs: currentPosition,
        );
        if (!entered && mounted && _isCurrentCloudSwitch(switchToken)) {
          setState(() {
            _isLoading = false;
            _cloudPlaybackErrorVisible = true;
            _cloudPlaybackErrorIsProxy = false;
          });
          return;
        }
      } else {
        // NAS 代理播放: open a regular transcode session with the server
        // quality list (play/play + media/p).
        try {
          final transcodeQualities = streamInfo.qualities ?? const [];
          final quality = _sessionCoordinator.initializeQuality(
            transcodeQualities,
            userGuid: userGuid,
          );
          final audioGuid =
              cache.currentAudioStream?.guid ??
              _selectedAudioGuid ??
              _requestedAudioGuid ??
              _playInfo?.audioGuid ??
              '';
          final playRequest = _sessionCoordinator.createPlayRequest(
            videoStream: cache.currentVideoStream!,
            fileStream: cache.currentFileStream!,
            audioGuid: audioGuid,
            subtitleGuid: cache.currentSubtitleStream?.guid,
            quality: quality,
            startTimestamp: currentPosition ~/ 1000,
          );
          // Transcode startup for huge cloud files can exceed the client's
          // 10 s receive timeout; extend it for this one negotiation.
          final dio = ref.read(dioClientProvider).dio;
          final previousReceiveTimeout = dio.options.receiveTimeout;
          dio.options.receiveTimeout = const Duration(seconds: 60);
          PlayPlayResponse response;
          try {
            response = await ref
                .read(playerServiceProvider)
                .playVideo(playRequest);
          } finally {
            dio.options.receiveTimeout = previousReceiveTimeout;
          }
          _ensurePlaybackOperation(isCurrent);
          if (!_isCurrentCloudSwitch(switchToken)) return;

          _playingInfoCache = cache.copyWith(
            isUseDirectLink: false,
            playLink: response.playLink,
            playRecordLink: null,
            directLinkQualityIndex: null,
            currentQualities: transcodeQualities,
            currentQuality: quality,
          );
          ref
              .read(playerViewModelProvider.notifier)
              .updatePlayingInfo(_playingInfoCache);
          setState(() {
            _qualities = transcodeQualities;
            _currentQuality = quality;
            _currentResolution = quality?.resolution ?? '';
            _currentBitrate = quality?.bitrate;
          });
          final source = await _handlePlayPlaySuccess(
            response,
            startPositionMs: currentPosition,
          );
          if (!_isCurrentCloudSwitch(switchToken)) return;

          if (source == null) return;
          final proxyVerified = await _verifyPlaybackStarted(
            source: source,
            timeout: const Duration(seconds: 20),
            label: 'switch-cloud-play-mode-proxy',
          );
          if (!proxyVerified) {
            throw Exception('NAS proxy playback verification failed');
          }
        } catch (e) {
          if (e is PlaybackSourceSuperseded) rethrow;
          _ensurePlaybackOperation(isCurrent);
          // Mid-playback switch from 网盘直连播放 to NAS proxy: when the proxy
          // negotiation fails, revert to the direct session the user came
          // from (the web player keeps the previous mode on switch failure).
          AppTalker.warning(
            'Player',
            'NAS proxy play mode failed, falling back to direct: $e',
          );
          ref
              .read(toastManagerProvider.notifier)
              .showToast(
                _l10n.playerCloudProxyFailedFallbackDirect,
                style: ToastStyle.liquidGlass,
                type: ToastType.info,
              );
          if (!_isCurrentCloudSwitch(switchToken)) return;
          final directEntered = await _enterCloudDirectMode(
            switchToken: switchToken,
            startPositionMs: currentPosition,
          );
          if (directEntered && mounted && _isCurrentCloudSwitch(switchToken)) {
            // Fallback succeeded; let the common success block below reset
            // the loading state and refresh playback details.
          } else if (!directEntered &&
              mounted &&
              _isCurrentCloudSwitch(switchToken)) {
            setState(() {
              _isLoading = false;
              _cloudPlaybackErrorVisible = true;
              _cloudPlaybackErrorIsProxy = false;
            });
            return;
          }
        }
      }
      if (mounted && _isCurrentCloudSwitch(switchToken)) {
        setState(() => _isLoading = false);
        _refreshPlaybackDetailsImmediately();
      }
    } catch (e, st) {
      if (e is PlaybackSourceSuperseded || !isCurrent()) return;
      AppTalker.error(
        'Player',
        error: e,
        stackTrace: st,
        message: 'cloud play mode switch failed',
      );
      if (mounted && _isCurrentCloudSwitch(switchToken)) {
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.playerSwitchPlayModeFailed('$e'),
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
            );
        setState(() => _isLoading = false);
      }
    }
  }

  /// Switches the current cloud session to netdisk direct-link playback, mirroring the direct
  /// branch of [_switchCloudPlayMode]. Returns true when the direct link opens
  /// and verifies successfully; otherwise returns false so callers can decide
  /// whether to show the error overlay.
  Future<bool> _enterCloudDirectMode({
    required int switchToken,
    required int startPositionMs,
  }) async {
    final isCurrent = _capturePlaybackOperation();
    final cache = _playingInfoCache;
    final player = _player;
    if (cache == null || player == null) return false;
    final directQualities = cache.directLinkQualities;
    final videoStream = cache.currentVideoStream;
    if (videoStream == null || directQualities.isEmpty) return false;

    final userGuid = ref.read(userInfoProvider).valueOrNull?.guid;
    final savedResolution = ref
        .read(playerSettingsManagerProvider)
        .getNetdiskQuality(userGuid: userGuid)
        ?.resolution;
    final cloudStorageType =
        cache.streamInfo?.cloudStorageInfo?.cloudStorageType;
    final filtered = PlayerSessionCoordinator.filterDirectLinkQualities(
      qualities: directQualities,
      cloudStorageType: cloudStorageType,
    );
    final visibleQualities = filtered.qualities.isNotEmpty
        ? filtered.qualities
        : directQualities;
    final visibleOriginalIndices = filtered.originalIndices.isNotEmpty
        ? filtered.originalIndices
        : List<int>.generate(directQualities.length, (i) => i);
    final visibleIndex = PlayerSessionCoordinator.defaultDirectLinkQualityIndex(
      visibleQualities,
      savedResolution: savedResolution,
    );
    final originalIndex = visibleOriginalIndices[visibleIndex];
    final directLink = await _sessionCoordinator.getDirectPlayLink(
      mediaGuid: videoStream.mediaGuid,
      startPositionMs: startPositionMs,
      directLinkQualityIndex: originalIndex,
      directLinkQualities: directQualities,
      cloudStorageType: cloudStorageType,
      directLinkAudioIndex: _playInfo?.directLinkAudioIndex,
    );
    _ensurePlaybackOperation(isCurrent);
    if (!_isCurrentCloudSwitch(switchToken)) return false;

    final convertedQualities = visibleQualities
        .map((q) => q.toQualityResponse())
        .toList();
    _playingInfoCache = cache.copyWith(
      isUseDirectLink: true,
      playLink: null,
      playRecordLink: _sessionCoordinator.ensureDirectPlayRecordLink(
        cache.playRecordLink,
      ),
      directLinkQualityIndex: originalIndex,
      currentQualities: convertedQualities,
      currentQuality: convertedQualities[visibleIndex],
    );
    ref
        .read(playerViewModelProvider.notifier)
        .updatePlayingInfo(_playingInfoCache);
    setState(() {
      _qualities = convertedQualities;
      _currentQuality = convertedQualities[visibleIndex];
      _currentResolution = convertedQualities[visibleIndex].resolution;
      _currentBitrate = convertedQualities[visibleIndex].bitrate;
    });
    unawaited(
      ref
          .read(playerSettingsManagerProvider)
          .setCloudPlayMode(
            cache.streamInfo?.cloudStorageInfo?.cloudStorageType,
            CloudPlayMode.direct,
            userGuid: userGuid,
          ),
    );
    _queuePlayRecordUpdate(positionMs: startPositionMs);

    final source = await _openMediaWithResume(
      playUri: directLink.playUri,
      directLinkContext: _playingInfoCache,
      isOperationCurrent: isCurrent,
      startPositionMs: startPositionMs,
      currentSubtitleStream: _playingInfoCache?.currentSubtitleStream,
    );
    if (!_isCurrentCloudSwitch(switchToken)) return false;
    final verified = await _verifyPlaybackStarted(
      source: source,
      timeout: _cloudDirectVerifyTimeout,
      label: 'enter-cloud-direct-mode',
    );
    if (!verified && mounted && _isCurrentCloudSwitch(switchToken)) {
      return false;
    }
    return true;
  }

  Future<void> _onAudioSelected(AudioStream audio) async {
    await _switchAudioWithSessionFlow(audio);
  }

  Future<void> _onSubtitleSelected(String? subtitleGuid) async {
    final stream = _isLocalMode
        ? (subtitleGuid == null
              ? null
              : _localSubtitlePanelStreams
                    .where((item) => item.guid == subtitleGuid)
                    .firstOrNull)
        : _streamInfo?.subtitleStreams
              ?.where((item) => item.guid == subtitleGuid)
              .firstOrNull;
    await _switchSubtitleWithSessionFlow(stream);
  }

  Future<void> _switchQualityWithSessionFlow(QualityResponse quality) async {
    final cache = _playingInfoCache;
    final player = _player;
    if (cache == null || player == null) {
      return;
    }

    final videoStream = cache.currentVideoStream;
    final fileStream = cache.currentFileStream;
    final currentAudio = cache.currentAudioStream;
    if (videoStream == null || fileStream == null) return;
    // Persist the selected quality so the next playback session can restore it.
    unawaited(
      ref
          .read(playerSettingsManagerProvider)
          .setQuality(
            quality.resolution,
            quality.bitrate,
            userGuid: ref.read(userInfoProvider).valueOrNull?.guid,
          ),
    );

    ++_cloudSwitchToken;
    final isCurrent = _capturePlaybackOperation();
    try {
      setState(() => _isLoading = true);
      final currentPosition = player.state.position.inMilliseconds;
      final currentPlayLink = cache.playLink;
      final isTargetDirectLink = _sessionCoordinator.supportsDirectLink(
        videoStream,
        quality,
        cache.currentQualities,
      );
      if (isTargetDirectLink && cache.isUseDirectLink) {
        // Already playing the original quality through a direct link (e.g.
        // after the 8192 transcode fallback): there is no transcode session
        // to renegotiate, so just sync the selection without touching playback.
        _playingInfoCache = cache.copyWith(currentQuality: quality);
        ref
            .read(playerViewModelProvider.notifier)
            .updatePlayingInfo(_playingInfoCache);
        setState(() {
          _isLoading = false;
          _currentQuality = quality;
          _currentResolution = quality.resolution;
          _currentBitrate = quality.bitrate;
        });
        _refreshPlaybackDetailsImmediately();
        return;
      }
      // resetQuality updates the current NAS session without opening media;
      // keep its lease until an operation actually replaces the playback source.
      final resetsCurrentSession =
          !isTargetDirectLink &&
          !cache.isUseDirectLink &&
          currentPlayLink != null;
      if (!resetsCurrentSession) {
        await _closePlaybackSource();
      }
      _ensurePlaybackOperation(isCurrent);
      _playingInfoCache = cache.copyWith(
        currentQuality: quality,
        isUseDirectLink: isTargetDirectLink,
        playLink: isTargetDirectLink ? null : cache.playLink,
        playRecordLink: isTargetDirectLink
            ? _sessionCoordinator.ensureDirectPlayRecordLink(
                cache.playRecordLink,
              )
            : cache.playRecordLink,
      );
      ref
          .read(playerViewModelProvider.notifier)
          .updatePlayingInfo(_playingInfoCache);
      _queuePlayRecordUpdate(positionMs: currentPosition);

      if (isTargetDirectLink &&
          !cache.isUseDirectLink &&
          currentPlayLink != null) {
        await ref
            .read(mediaPViewModelProvider.notifier)
            .quit(MediaPRequest(playLink: currentPlayLink));
      } else if (!cache.isUseDirectLink && currentPlayLink != null) {
        await ref
            .read(mediaPViewModelProvider.notifier)
            .resetQuality(
              MediaPRequest(
                playLink: currentPlayLink,
                quality: MediaPQuality(
                  resolution: quality.resolution,
                  bitrate: quality.bitrate,
                ),
                startTimestamp: currentPosition ~/ 1000,
                clearCache: true,
              ),
            );
      } else {
        final audioGuid =
            currentAudio?.guid ??
            _selectedAudioGuid ??
            _requestedAudioGuid ??
            _playInfo?.audioGuid ??
            '';
        final playRequest = _sessionCoordinator.createPlayRequest(
          videoStream: videoStream,
          fileStream: fileStream,
          audioGuid: audioGuid,
          subtitleGuid: cache.currentSubtitleStream?.guid,
        );
        final playerService = ref.read(playerServiceProvider);
        final response = await playerService.playVideo(
          PlayPlayRequest(
            mediaGuid: playRequest.mediaGuid,
            videoGuid: playRequest.videoGuid,
            videoEncoder: playRequest.videoEncoder,
            resolution: quality.resolution,
            bitrate: quality.bitrate,
            startTimestamp: currentPosition ~/ 1000,
            audioEncoder: playRequest.audioEncoder,
            audioGuid: playRequest.audioGuid,
            subtitleGuid: playRequest.subtitleGuid,
            channels: playRequest.channels,
            forcedSdr: playRequest.forcedSdr,
          ),
        );
        _ensurePlaybackOperation(isCurrent);
        await _handlePlayPlaySuccess(
          response,
          startPositionMs: currentPosition,
        );
      }

      _ensurePlaybackOperation(isCurrent);
      setState(() {
        _isLoading = false;
        _currentQuality = quality;
        _currentResolution = quality.resolution;
        _currentBitrate = quality.bitrate;
      });
      _refreshPlaybackDetailsImmediately();
    } catch (e) {
      if (e is PlaybackSourceSuperseded || !isCurrent()) return;
      // Restore the pre-switch session state: the optimistic cache update
      // above already ran, and leaving it in place would make later switches
      // believe the session is in a mode it is not actually in.
      _playingInfoCache = cache;
      ref.read(playerViewModelProvider.notifier).updatePlayingInfo(cache);
      AppTalker.warning('Player', 'switch quality failed: $e');
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerSwitchQualityFailed('$e'),
            style: ToastStyle.liquidGlass,
            type: ToastType.failed,
          );
      setState(() => _isLoading = false);
      if (cache.isUseDirectLink) {
        _startLowBandwidthMonitor();
      }
    }
  }

  Future<void> _switchAudioWithSessionFlow(AudioStream audio) async {
    if (_isLocalMode) {
      await _switchLocalAudioWithSessionFlow(audio);
      return;
    }
    final cache = _playingInfoCache;
    final player = _player;
    if (cache == null || player == null) {
      return;
    }
    if (audio.guid.isNotEmpty && cache.currentAudioStream?.guid == audio.guid) {
      return;
    }

    final switchToken = ++_audioSwitchToken;
    final previousAudio = cache.currentAudioStream;
    _requestedAudioGuid = audio.guid;
    setState(() => _isLoading = true);

    try {
      if (cache.isUseDirectLink) {
        final audioTrack = await _resolveDirectLinkAudioTrack(
          audio,
          switchToken,
        );
        if (!_isCurrentAudioSwitch(switchToken)) {
          return;
        }
        await _applyDirectLinkAudioTrack(audioTrack);
      } else {
        final playLink = cache.playLink;
        if (playLink == null || playLink.isEmpty) {
          throw StateError('服务端播放会话链接缺失');
        }
        final response = await ref
            .read(mediaPViewModelProvider.notifier)
            .resetAudio(
              MediaPRequest(
                playLink: playLink,
                startTimestamp: player.state.position.inMilliseconds ~/ 1000,
                clearCache: true,
                audioEncoder: 'aac',
                channels: 2,
                audioIndex: audio.index,
              ),
            );
        if (!response.isSuccess) {
          throw StateError('服务端未能切换音频轨道');
        }
      }

      if (!_isCurrentAudioSwitch(switchToken)) {
        return;
      }
      final updatedCache = cache.copyWith(currentAudioStream: audio);
      _playingInfoCache = updatedCache;
      ref
          .read(playerViewModelProvider.notifier)
          .updatePlayingInfo(updatedCache);
      _queuePlayRecordUpdate(cacheOverride: updatedCache);
      setState(() {
        _selectedAudioGuid = audio.guid;
        _isLoading = false;
      });
      _refreshPlaybackDetailsImmediately();
    } catch (error, stackTrace) {
      if (_isCurrentAudioSwitch(switchToken)) {
        _requestedAudioGuid = null;
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.playerSwitchAudioFailed('$error'),
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
              category: 'player-audio-switch',
            );
        setState(() {
          _selectedAudioGuid = previousAudio?.guid;
          _isLoading = false;
        });
      }
      AppTalker.error(
        'Player',
        error: error,
        stackTrace: stackTrace,
        message: 'audio switch failed',
      );
    }
  }

  Future<AudioTrack> _resolveDirectLinkAudioTrack(
    AudioStream audio,
    int switchToken, {
    PlaybackSourceLease? source,
  }) async {
    AudioTrack? resolveCurrentTracks() {
      return _directLinkAudioTrackResolver.resolve(
        audioStreams:
            _playingInfoCache?.currentAudioStreamList ?? const <AudioStream>[],
        audioTracks: _embeddedAudioTracks,
        targetAudio: audio,
      );
    }

    _embeddedAudioTracks = _directLinkAudioTrackResolver.embeddedTracksOf(
      _player!.state.tracks.audio,
    );
    final immediateTrack = resolveCurrentTracks();
    if (immediateTrack != null) {
      return immediateTrack;
    }

    final player = _player;
    if (player == null) {
      throw StateError('播放器尚未初始化');
    }
    final completer = Completer<AudioTrack>();
    late final StreamSubscription<Tracks> subscription;
    final timeoutTimer = Timer(_directLinkEmbeddedAudioTracksTimeout, () {
      if (!completer.isCompleted) {
        completer.completeError(StateError('等待音频轨道超时'));
      }
    });
    subscription = player.stream.tracks.listen(
      (tracks) {
        if (source != null && !source.isCurrent) return;
        _embeddedAudioTracks = _directLinkAudioTrackResolver.embeddedTracksOf(
          tracks.audio,
        );
        final resolvedTrack = resolveCurrentTracks();
        if (resolvedTrack != null && !completer.isCompleted) {
          completer.complete(resolvedTrack);
        }
      },
      onError: (Object error) {
        if (!completer.isCompleted) {
          completer.completeError(error);
        }
      },
    );

    try {
      final resolvedTrack = source == null
          ? await completer.future
          : await source.guard(
              () => completer.future,
              isConsumerCurrent: () => _isCurrentAudioSwitch(switchToken),
            );
      if (!_isCurrentAudioSwitch(switchToken)) {
        throw StateError('音频切换请求已过期');
      }
      return resolvedTrack;
    } finally {
      timeoutTimer.cancel();
      await subscription.cancel();
    }
  }

  Future<void> _applyInitialDirectLinkAudioTrack({
    PlaybackSourceLease? source,
  }) async {
    final targetAudio = _playingInfoCache?.currentAudioStream;
    if (targetAudio == null) {
      return;
    }

    final switchToken = ++_audioSwitchToken;
    try {
      final targetTrack = await _resolveDirectLinkAudioTrack(
        targetAudio,
        switchToken,
        source: source,
      );
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      if (!_isCurrentAudioSwitch(switchToken)) {
        return;
      }
      if (_isStrmDirect && _player?.state.track.audio.id == targetTrack.id) {
        return;
      }
      await _applyDirectLinkAudioTrack(targetTrack, source: source);
    } catch (error, stackTrace) {
      source?.ensureCurrent(isConsumerCurrent: () => mounted);
      AppTalker.error(
        'Player',
        error: error,
        stackTrace: stackTrace,
        message: 'initial direct-link audio alignment failed',
      );
    }
  }

  Future<void> _applyDirectLinkAudioTrack(
    AudioTrack audioTrack, {
    PlaybackSourceLease? source,
  }) async {
    source?.ensureCurrent(isConsumerCurrent: () => mounted);
    final player = _player;
    if (player == null) {
      throw StateError('播放器尚未初始化');
    }
    final platform = player.platform;
    if (platform is NativePlayer) {
      try {
        await platform.setProperty(
          'aid',
          audioTrack.id,
          waitForInitialization: false,
        );
        return;
      } catch (error) {
        source?.ensureCurrent(isConsumerCurrent: () => mounted);
        AppTalker.warning(
          'Player',
          'mpv aid switch failed, fallback to setAudioTrack: $error',
        );
      }
    }
    await player.setAudioTrack(audioTrack);
  }

  bool _isCurrentAudioSwitch(int switchToken) {
    return mounted && switchToken == _audioSwitchToken;
  }

  Future<void> _switchSubtitleWithSessionFlow(SubtitleStream? subtitle) async {
    if (_isLocalMode) {
      await _switchLocalSubtitleWithSessionFlow(subtitle);
      return;
    }
    final cache = _playingInfoCache;
    final player = _player;
    if (cache == null || player == null) {
      return;
    }

    final videoStream = cache.currentVideoStream;
    final fileStream = cache.currentFileStream;
    if (videoStream == null || fileStream == null) return;

    final previousSubtitle = cache.currentSubtitleStream;
    // Announce the subtitle switch with an info toast, mirroring the web
    // player. Every user-triggered switch (manual menu pick, online download,
    // local upload, NAS mark/add) funnels through this method, so a single
    // toast covers them all. Shown only when switching to a different subtitle:
    // never on switch-off, never on the initial restore, and not when
    // re-selecting the already-active track.
    if (subtitle != null && subtitle.guid != previousSubtitle?.guid) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _subtitleSwitchToastText(subtitle),
            style: ToastStyle.liquidGlass,
            type: ToastType.info,
            category: 'subtitle-switch',
          );
    }
    final isDirectLinkEmbeddedSwitch =
        subtitle != null &&
        subtitle.isExternal != 1 &&
        cache.isUseDirectLink &&
        !_useHlsSubtitleOverlay;
    if (!isDirectLinkEmbeddedSwitch) {
      _clearPendingEmbeddedSubtitleSwitch(advanceToken: true);
    }
    final subtitleIndex = subtitle == null
        ? null
        : subtitle.isExternal == 1
        ? -1
        : subtitle.index;

    try {
      setState(() {
        _isSubtitleSwitching = true;
        _isLoading = !isDirectLinkEmbeddedSwitch;
      });
      _requestedSubtitleGuid = subtitle?.guid;
      final currentPosition = player.state.position.inMilliseconds;
      final initialPlayLink = cache.playLink;
      final updatedCache = cache.copyWith(
        previousSubtitle: previousSubtitle,
        currentSubtitleStream: subtitle,
      );
      _playingInfoCache = updatedCache;
      ref
          .read(playerViewModelProvider.notifier)
          .updatePlayingInfo(updatedCache);

      // Persist the newly selected subtitle via /play/record so the server
      // remembers it for the next session.
      _queuePlayRecordUpdate(
        positionMs: currentPosition,
        cacheOverride: updatedCache,
      );

      final currentPlayLink = updatedCache.playLink;
      final resetPlayLink = currentPlayLink ?? initialPlayLink;
      if (resetPlayLink != null && resetPlayLink.isNotEmpty) {
        await ref
            .read(mediaPViewModelProvider.notifier)
            .resetSubtitle(
              MediaPRequest(
                playLink: resetPlayLink,
                subtitleIndex: subtitleIndex,
                startTimestamp: currentPosition ~/ 1000,
              ),
            );
      } else if (isDirectLinkEmbeddedSwitch) {
        _scheduleDirectLinkEmbeddedSubtitleSwitch(
          targetSubtitle: subtitle,
          previousSubtitle: previousSubtitle,
        );
        if (mounted) {
          setState(() {
            _isSubtitleSwitching = false;
            _selectedSubtitleGuid = subtitle.guid;
            _isLoading = false;
          });
        }
      } else {
        // Direct-link playback (no server-side session): apply the chosen
        // subtitle track locally and clear the loading state immediately.
        await _applyCurrentSubtitleTrack(subtitle, strict: true);
        if (mounted) {
          setState(() {
            _isSubtitleSwitching = false;
            _selectedSubtitleGuid = subtitle?.guid;
            _isLoading = false;
          });
        }
      }
      _refreshPlaybackDetailsImmediately();
    } catch (e) {
      _playingInfoCache = cache.copyWith(
        currentSubtitleStream: previousSubtitle,
        previousSubtitle: previousSubtitle,
      );
      ref
          .read(playerViewModelProvider.notifier)
          .updatePlayingInfo(_playingInfoCache);
      AppTalker.warning('Player', 'switch subtitle failed: $e');
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerSubtitleSwitchFailed('$e'),
            style: ToastStyle.liquidGlass,
            type: ToastType.failed,
          );
      if (mounted) {
        setState(() {
          _isSubtitleSwitching = false;
          _selectedSubtitleGuid = previousSubtitle?.guid;
          _isLoading = false;
        });
      }
    }
  }

  /// Builds the toast text shown when switching to a new subtitle, matching the
  /// web player's "字幕正在切换至：{language} {FORMAT}" format (format uppercased,
  /// omitted when empty).
  String _subtitleSwitchToastText(SubtitleStream subtitle) {
    final languageName = FnDataConvertor.getLanguageName(
      subtitle.language,
      _iso6391Map,
      _iso6392Map,
    );
    final format = subtitle.format.isNotEmpty
        ? subtitle.format.toUpperCase()
        : '';
    return format.isEmpty
        ? _l10n.playerSubtitleSwitchingTo(languageName)
        : _l10n.playerSubtitleSwitchingToFormat(languageName, format);
  }

  Future<void> _handleBack() async {
    await _leavePlayerRoute(() {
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
    });
  }

  Future<void> _closeFromPip() async {
    await _exitPipMode();
    if (!mounted) return;
    await _handleBack();
  }

  // Dismiss transient overlays before leaving the player route.
  void _dismissTransientPlayerUiBeforeExit() {
    _playRecordTimer?.cancel();
    _playbackIndicatorTimer?.cancel();
    _hidePlaybackIndicator();
    Tooltip.dismissAllToolTips();
    _overlayController.dismissTransientUi();
  }

  Future<void> _leavePlayerRoute(VoidCallback onLeave) async {
    _dismissTransientPlayerUiBeforeExit();
    _episodeAnalysisController.stopAndClear();
    // Keep the main surface alive for the reverse poster transition, but the
    // secondary decoder no longer has a consumer during window restoration.
    ++_hwdecProbeGeneration;
    unawaited(_stopHwdecProbe());

    // Restore the host window before leaving the fullscreen player route.
    await _restoreWindowModeBeforeLeave();
    unawaited(_syncMacOSWindowButtonsVisibility(visible: true, force: true));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      onLeave();
    });
  }

  @override
  void dispose() {
    _watchTimeTracker.stopSession();
    unawaited(_closePlaybackSource());
    final compositionSession = _compositionSession;
    final compositionController = _compositionController;
    compositionController?.status.removeListener(
      _onNativeCompositionStatusChanged,
    );
    if (kDriverTestMode) {
      driverProbeHandlers.remove('nativeOverlay');
    }
    _compositionSession = null;
    _compositionController = null;
    _overlayBridge = null;
    if (compositionController != null) {
      // PlayerShutdown.release drains the hook registered in
      // _prepareNativeComposition before the Player disposes; disposing the
      // session here too is idempotent (the plugin controller's dispose and
      // PlaybackCompositionSession.dispose both share one in-flight future).
      unawaited(compositionSession?.dispose());
    }
    if (_isDesktopPlatform()) {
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
    if (!_pipController.isPipMode) {
      unawaited(_syncMacOSWindowButtonsVisibility(visible: true, force: true));
    }
    _pipBoundsSaveTimer?.cancel();
    _pipIdleTimer?.cancel();
    _playerWindowSizeSaveTimer?.cancel();
    _keySeekDebounceTimer?.cancel();
    _positionSubscription?.cancel();
    _bufferSubscription?.cancel();
    _bufferingSubscription?.cancel();
    _rateSubscription?.cancel();
    _durationSubscription?.cancel();
    _playingSubscription?.cancel();
    _completedSubscription?.cancel();
    _tracksSubscription?.cancel();
    _videoParamsSubscription?.cancel();
    _audioDeviceSubscription?.cancel();
    _audioPassthroughGuardSubscription?.cancel();
    _skipActionSubscription?.cancel();
    _removeIntroSkipStateListener?.call();
    _introSkipController.dispose();
    _disposeHlsSubtitleSession();
    _playRecordTimer?.cancel();
    _lowBandwidthMonitorTimer?.cancel();
    _playbackDetailsRefreshTimer?.cancel();
    _playbackIndicatorTimer?.cancel();
    _playbackIndicatorExitController.dispose();
    _playerFocusNode.dispose();
    unawaited(PlayerShutdown.release(_player));
    _hlsSubtitleTexts.dispose();
    _strmStartupTimer?.cancel();
    _timeline.dispose();
    _danmakuPosition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final thumbnails = _watchThumbnails();
    final subtitleSettings = ref.watch(subtitleSettingsProvider);
    final danmakuState = ref.watch(danmakuControllerProvider);
    // Native composition draws danmaku on the host, where progress pushes are
    // driven by position ticks. Push on state changes too so toggling the
    // switch or editing settings applies immediately while paused.
    ref.listen<DanmakuState>(danmakuControllerProvider, (_, _) {
      if (!_isNativeOverlayActive) return;
      _pushNativeDanmakuProgress(_currentClockPosition());
    });
    final isVideoDebugEnabled = ref.watch(
      settingsProvider.select((s) => s.videoDebugEnabled),
    );
    // 字幕与弹幕跟界面语言使用同一字体族（繁体需要 TC 字形）。
    final playerFontFamily = AppFonts.primaryFor(
      ref.watch(settingsProvider.select((s) => s.language)),
    );

    // Watch visibility only inside small Consumers and pass the heavy Stack
    // subtrees via `child` so showing/hiding the transport UI on mouse idle or
    // movement does not rebuild the whole player screen or the control bars.
    final playerStack = Consumer(
      builder: (context, ref, child) {
        final isOverlayUiVisible = ref.watch(
          playerOverlayControllerProvider.select((s) => s.isUiVisible),
        );
        _scheduleMacOSWindowButtonsSync(visible: isOverlayUiVisible);
        final playerCursor =
            _isInitialized && !_isPipMode && !isOverlayUiVisible
            ? SystemMouseCursors.none
            : SystemMouseCursors.click;
        return MouseRegion(
          cursor: playerCursor,
          onHover: (_) => _showUi(),
          child: child!,
        );
      },
      child: Stack(
        children: [
          // Windows native underlay is a top-level WS_POPUP below the host
          // window: punch a genuine alpha=0 hole in the background at the
          // exact video rect. Controls/dialogs are painted above this layer
          // and remain fully visible and interactive.
          Positioned.fill(
            child: NativeUnderlayBackground(controller: _compositionController),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _playerFocusNode.requestFocus();
              _togglePlayPause();
            },
            onDoubleTap: _handleVideoDoubleTap,
            child: Container(
              // On Windows the native underlay popup sits beneath the host
              // top-level HWND, so the wrapper must not paint opaque black
              // over the hole once native output owns the surface.
              color:
                  Platform.isWindows &&
                      _compositionController != null &&
                      !_compositionController!.isTextureFallback
                  ? Colors.transparent
                  : Colors.black,
              // Native composition mounts its stable host as soon as the
              // controller exists (the surface is covered by the placeholder
              // until a valid first frame) so it never waits on _isInitialized.
              // The texture path keeps its original mount condition.
              child:
                  _videoController != null &&
                      (_isInitialized || _isNativeCompositionActive)
                  ? _buildVideoView()
                  : const SizedBox.expand(),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: ValueListenableBuilder<Duration>(
                valueListenable: _danmakuPosition,
                builder: (context, position, _) {
                  if (!_isInitialized ||
                      (_visibleVideoSource?.isCurrent != true &&
                          !_isLocalMode)) {
                    return const SizedBox.shrink();
                  }
                  // When native host is active it draws danmaku itself; the
                  // Flutter overlay would double-render, so it stays out of
                  // the tree until native falls back to texture.
                  if (_isNativeOverlayActive) {
                    return const SizedBox.shrink();
                  }
                  return PlayerDanmakuOverlay(
                    danmakuList: danmakuState.danmakuList,
                    position: position,
                    // Gate danmaku on real playback readiness: media_kit's
                    // playing flag flips true as soon as mpv starts loading,
                    // long before the first frame renders, which would let
                    // danmaku fly over the loading spinner.
                    isPlaying: _isPlaying && _isInitialized && !_isLoading,
                    playbackRate: _speed,
                    isVisible: danmakuState.isVisible,
                    settings: danmakuState.settings,
                    loadStatus: danmakuState.loadStatus,
                    resetGeneration: _danmakuResetGeneration,
                    fontFamily: playerFontFamily,
                  );
                },
              ),
            ),
          ),
          if (_isNativeOverlayActive &&
              _isInitialized &&
              danmakuState.settings.debugEnabled)
            Positioned(
              top: 16,
              right: 16,
              child: IgnorePointer(
                child: ValueListenableBuilder<Duration>(
                  valueListenable: _danmakuPosition,
                  builder: (context, position, _) {
                    final options = overlayOptionsForDanmakuSettings(
                      settings: danmakuState.settings,
                      fontFamily: playerFontFamily,
                      playbackRate: _speed,
                      visible: danmakuState.isVisible,
                    );
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          'Danmaku native ${danmakuState.loadStatus.name}\n'
                          'position ${position.inMilliseconds} ms\n'
                          'playing ${_isPlaying && _isInitialized && !_isLoading} · rate ${_speed.toStringAsFixed(2)}\n'
                          'visible ${danmakuState.isVisible} · area ${options.area}\n'
                          'duration ${(options.durationUs / 1e6).toStringAsFixed(2)}s · static ${(options.staticDurationUs / 1e6).toStringAsFixed(2)}s',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            height: 1.35,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          Positioned.fill(
            child: ValueListenableBuilder<List<String>>(
              valueListenable: _hlsSubtitleTexts,
              builder: (context, lines, _) {
                // Native composition owns HLS subtitle text when it is
                // active; hide the Flutter layer so text never draws twice.
                final nativeSubtitleVisible =
                    _isNativeOverlayActive &&
                    _useHlsSubtitleOverlay &&
                    lines.isNotEmpty;
                return PlayerSubtitleOverlay(
                  lines: lines,
                  visible: _useHlsSubtitleOverlay && !nativeSubtitleVisible,
                  settings: subtitleSettings,
                  fontFamily: playerFontFamily,
                );
              },
            ),
          ),
          // Keep subtitle switches visually lightweight and avoid blocking the
          // video.
          if (_isLoading && !_isSubtitleSwitching)
            const Center(
              child: RepaintBoundary(child: AppLoadingProgressRing()),
            )
          else if (_isStrmDirect &&
              _isInitialized &&
              (_isPlaying || _suspendPlaybackTransitionFeedback) &&
              !_isLoading &&
              !_cloudPlaybackErrorVisible &&
              !_missingStrmLink)
            ListenableBuilder(
              listenable: _timeline,
              builder: (_, _) =>
                  StrmStallIndicator(positionMs: _currentPosition),
            ),
          // The normal top bar (and its back button) is only rendered once the
          // player is initialized. Show a standalone back button during the
          // initial load — and after a failed load — so the user can always
          // return to the previous screen instead of being stuck.
          if (!_isInitialized && !_isPipMode)
            Positioned(
              top: _needsTrafficLightInset ? 12.0 : 6.0,
              left: 16 + (_needsTrafficLightInset ? 72.0 : 0.0),
              child: _buildBackButton(),
            ),
          Positioned.fill(
            child: IgnorePointer(
              child: Center(child: _buildPlaybackIndicator()),
            ),
          ),
          if (_isInitialized && !_isPipMode)
            // Positioned.fill keeps this subtree from sizing the parent
            // Stack to its (overlay-sized) children, so the playback details
            // morph can compute the button's position via localToGlobal from
            // inside the top bar.
            Positioned.fill(
              child: Consumer(
                builder: (context, ref, child) {
                  final isOverlayUiVisible = ref.watch(
                    playerOverlayControllerProvider.select(
                      (s) => s.isUiVisible,
                    ),
                  );
                  return AnimatedOpacity(
                    opacity: isOverlayUiVisible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: child!,
                  );
                },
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
                        height: 168,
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
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildProgressBar(thumbnails),
                                const SizedBox(height: 12),
                                Consumer(
                                  builder: (context, ref, _) {
                                    final overlayState = ref.watch(
                                      playerOverlayControllerProvider,
                                    );
                                    return _buildControlButtons(
                                      overlayState: overlayState,
                                      subtitleSettings: subtitleSettings,
                                      danmakuState: danmakuState,
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // The “播放详细信息” panel is deliberately rendered OUTSIDE the
          // AnimatedOpacity that fades the transport controls, so it stays on
          // screen when the controls auto-hide. Its open state is independent
          // of the overlay's auto-hide: moving the mouse arms the 3s control
          // hide timer even while hovering the panel, and the panel itself
          // remains until explicitly closed.
          if (_isInitialized &&
              !_isPipMode &&
              (_isPlaybackDetailsVisible || _playbackDetailsAnimClosing))
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final cache = _playingInfoCache;
                  if (cache == null) return const SizedBox.shrink();
                  // The frosted style has no morph, so a settled close never
                  // leaves a collapsing subtree behind.
                  if (!ref.watch(settingsProvider).playerDetailsLiquidGlass) {
                    if (!_isPlaybackDetailsVisible) {
                      return const SizedBox.shrink();
                    }
                    return ListenableBuilder(
                      listenable: _timeline,
                      builder: (_, _) => FrostedPlaybackDetails(
                        cache: cache,
                        transcodeStatus: _playbackDetailsTranscodeStatus,
                        bufferedSeconds: _isInitialized
                            ? ((_bufferedPosition - _currentPosition) / 1000)
                                  .clamp(0.0, double.infinity)
                            : null,
                        onClose: _closePlaybackDetails,
                        closeTooltip: _l10n.playerClose,
                        blurPreviewBackdrop:
                            Platform.isWindows && _isNativeOverlayActive
                            ? NativeBlurPreviewBackdrop(
                                hostId: _compositionController!.hostId,
                                videoSurfaceKey: _playerVideoSurfaceKey,
                              )
                            : null,
                      ),
                    );
                  }
                  final maxWidth = constraints.maxWidth - 32;
                  final maxHeight = constraints.maxHeight - 76;
                  final spawnSize = _isMacOS ? 30.0 : 34.0;
                  final spawnRect = _resolvePlaybackDetailsSpawnRect(
                    context,
                    Rect.fromLTWH(
                      constraints.maxWidth - 20 - spawnSize,
                      56 - spawnSize,
                      spawnSize,
                      spawnSize,
                    ),
                  );
                  return PlaybackDetailsMorph(
                    key: ValueKey(
                      'player-playback-details-morph-'
                      '$_playbackDetailsMorphGeneration',
                    ),
                    controller: _playbackDetailsMorphController,
                    maxSize: Size(
                      math.min(560.0, maxWidth),
                      math.min(530.0, maxHeight),
                    ),
                    anchor: spawnRect.bottomRight,
                    spawnRect: spawnRect,
                    onSettled: () => _handlePlaybackDetailsMorphSettled(
                      _playbackDetailsMorphGeneration,
                    ),
                    header: PlayerActionButton.icon(
                      key: const ValueKey('player-playback-details-close'),
                      iconData: FluentIcons.chrome_close,
                      onPressed: _closePlaybackDetails,
                      tooltip: _l10n.playerClose,
                      size: 30,
                      iconSize: 14,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: ListenableBuilder(
                      listenable: _timeline,
                      builder: (_, _) => PlaybackDetailsPanel(
                        key: const ValueKey('player-playback-details-panel'),
                        cache: cache,
                        transcodeStatus: _playbackDetailsTranscodeStatus,
                        bufferedSeconds: _isInitialized
                            ? ((_bufferedPosition - _currentPosition) / 1000)
                                  .clamp(0.0, double.infinity)
                            : null,
                      ),
                    ),
                  );
                },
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
                requestedDecodeMode: _decodeMode,
                dolbyVisionProfileFallback:
                    _playingInfoCache?.currentVideoStream?.dvProfile,
              ),
            ),
          if (_isInitialized && _isPipMode) _buildPipOverlay(),
          if (_missingStrmLink ||
              (_cloudPlaybackErrorVisible &&
                  (_playingInfoCache?.streamInfo?.isCloudDirectMedia ?? false)))
            CloudPlaybackErrorDialog(
              key: const ValueKey('player-cloud-playback-error'),
              isProxyMode: !_missingStrmLink && _cloudPlaybackErrorIsProxy,
              isStrm:
                  _missingStrmLink ||
                  (_playingInfoCache?.streamInfo?.cloudStorageInfo?.isStrm ??
                      false),
              onRestart: _canRestartStrm
                  ? () => _loadAndPlayMedia(fromBeginning: true)
                  : null,
              onRetry: _missingStrmLink
                  ? _loadAndPlayMedia
                  : _retryCloudPlaybackWithReload,
              onSwitchQuality: _switchCloudAlternativeQualityWithReload,
              onSwitchProxy: _switchCloudPlayModeWithReloadToProxy,
              onSwitchDirect: _switchCloudPlayModeWithReloadToDirect,
              onBack: _handleBack,
            ),
          ..._buildSkipAndEndOverlays(),
        ],
      ),
    );

    Widget focusedPlayer(Widget child) {
      return Focus(
        focusNode: _playerFocusNode,
        autofocus: true,
        onKeyEvent: _handlePlayerKeyEvent,
        child: child,
      );
    }

    return focusedPlayer(playerStack);
  }

  List<Widget> _buildSkipAndEndOverlays() {
    final state = _introSkipState;
    final activeOutro = state.activeOutroSegment;
    final hasContentAfterCredits =
        activeOutro != null &&
        state.durationMilliseconds != null &&
        activeOutro.endMilliseconds < state.durationMilliseconds! - 1000;
    final item = _playInfo?.item ?? _playingInfoCache?.item;

    return [
      if (state.isIntroUndoVisible)
        SkipIntroPrompt(
          countdown: state.introUndoRemainingSeconds,
          isPip: _isPipMode,
          onHoverChanged: _handleSkipPromptHover,
          message: _l10n.playerSkipAutoSkipped(
            state.lastSkippedIntroSegment == null
                ? _l10n.playerSkipSegmentIntro
                : skipSegmentLabel(_l10n, state.lastSkippedIntroSegment!.kinds),
          ),
          onUndo: () {
            _introSkipController.dispatch(const IntroUndoRequested());
          },
        ),
      if (state.isOutroPromptVisible)
        SkipOutroPrompt(
          countdown: state.outroRemainingSeconds,
          autoPlayEnabled: state.isAutoPlayEnabled,
          hasContentAfterCredits: hasContentAfterCredits,
          nextEpisodePhase: state.nextEpisodeLoadPhase,
          isPip: _isPipMode,
          onHoverChanged: _handleSkipPromptHover,
          subject: activeOutro == null
              ? _l10n.playerSkipSegmentOutro
              : skipSegmentLabel(_l10n, activeOutro.kinds),
          onCancel: () {
            _introSkipController.dispatch(const OutroCancelRequested());
          },
        ),
      if (state.isPlaybackEndVisible)
        PlaybackEndOverlay(
          title: item?.title ?? '',
          episodeNumber: item?.episodeNumber ?? 0,
          backdropPath: item?.backdrops,
          isWatched: (item?.isWatched ?? 0) == 1,
          durationSeconds: _duration ~/ 1000,
          mediaType: item?.type,
          isPip: _isPipMode,
          onReplay: _replayCurrentEpisode,
          onReturnHome: () => unawaited(_handleBack()),
        ),
    ];
  }

  void _handleSkipPromptHover(bool hovered) {
    if (!_isPipMode) return;
    if (hovered) {
      _showPipControls();
    } else {
      _restartPipIdleTimer();
    }
  }

  void _replayCurrentEpisode() {
    final smartSkipEnabled = _effectiveSmartSkipEnabled();
    final manualIntroEnd =
        _resolvedSkipSegments.introSource == SkipSegmentSource.manual
        ? _resolvedSkipSegments.introSegment?.endMilliseconds ?? 0
        : 0;
    final replayTarget = smartSkipEnabled ? 0 : manualIntroEnd;
    _introSkipController.dispatch(const SessionDisposed());
    _resolveAndDispatchSkipSegments();
    _introSkipController.dispatch(
      EpisodeSessionStarted(
        episodeGuid: _currentItemGuid,
        effectiveStartPositionMilliseconds: replayTarget,
        segments: _resolvedSkipSegments,
        isAutoPlayEnabled: ref
            .read(playerOverlayControllerProvider)
            .isAutoPlayEnabled,
        nextEpisodeLoadPhase: _nextEpisodeLoadPhase,
      ),
    );
    _introSkipController.dispatch(const MediaOpened());
    unawaited(() async {
      await _performSeek(replayTarget, PlayerSeekOrigin.settings);
      await _player?.play();
    }());
  }

  Widget _buildPipDragLayer() {
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _togglePlayPause,
        onDoubleTap: () {},
        onPanStart: (_) => unawaited(windowManager.startDragging()),
        child: const SizedBox.expand(),
      ),
    );
  }

  Widget _buildPipOverlay() {
    // The hover driver must wrap the whole stack as an ancestor (not sit as a
    // sibling). As an ancestor it stays in the hit-test path regardless of
    // which child is on top, so toggling the controls' IgnorePointer never
    // forces a spurious onExit. A sibling region gets occluded by the opaque
    // controls layer, causing an enter/exit feedback loop that flickers the
    // cursor between click and arrow.
    return Positioned.fill(
      child: MouseRegion(
        opaque: false,
        hitTestBehavior: HitTestBehavior.translucent,
        onEnter: (_) => _showPipControls(),
        onHover: (_) => _showPipControls(),
        onExit: (_) => _hidePipControls(),
        child: Stack(
          children: [
            _buildPipDragLayer(),
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_isPipHovered,
                child: AnimatedOpacity(
                  opacity: _isPipHovered ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: _buildPipControlsLayer(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPipControlsLayer() {
    return Stack(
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
        Positioned(
          top: 8,
          right: 8,
          child: PlayerActionButton.icon(
            key: const ValueKey('pip-close'),
            iconData: FluentIcons.chrome_close,
            tooltip: _l10n.playerClose,
            onPressed: () => unawaited(_closeFromPip()),
            size: 28,
            iconSize: 14,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        // Centered transport cluster: rewind / play-pause / forward.
        Positioned.fill(
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PlayerActionButton.svg(
                  key: const ValueKey('pip-seek-backward'),
                  svgAssetPath: 'assets/images/back10s.svg',
                  tooltip: _l10n.playerRewindTenSeconds,
                  onPressed: () => _seekRelative(-10000),
                  size: 38,
                  iconSize: 24,
                  borderRadius: BorderRadius.circular(19),
                ),
                const SizedBox(width: 28),
                PlayerActionButton.svg(
                  key: const ValueKey('pip-play-pause'),
                  svgAssetPath: _isPlaying
                      ? 'assets/images/pause.svg'
                      : 'assets/images/play.svg',
                  tooltip: _l10n.playerPlayPause,
                  onPressed: _togglePlayPause,
                  size: 52,
                  iconSize: 34,
                  borderRadius: BorderRadius.circular(26),
                ),
                const SizedBox(width: 28),
                PlayerActionButton.svg(
                  key: const ValueKey('pip-seek-forward'),
                  svgAssetPath: 'assets/images/forward10s.svg',
                  tooltip: _l10n.playerForwardTenSeconds,
                  onPressed: () => _seekRelative(10000),
                  size: 38,
                  iconSize: 24,
                  borderRadius: BorderRadius.circular(19),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 44,
          child: ListenableBuilder(
            listenable: _timeline,
            builder: (_, _) => _buildPipProgressBar(),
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
            key: const ValueKey('pip-exit'),
            lottieAssetPath: 'assets/lottie/quit_pip.json',
            tooltip: _l10n.playerExitPip,
            onPressed: () => unawaited(_exitPipMode()),
            size: 30,
            iconSize: 22,
          ),
        ),
      ],
    );
  }

  Widget _buildPipProgressBar() {
    final bufferedProgressRatio = _bufferedProgressRatio;
    return VideoPlayerProgressBar(
      currentPosition: _currentPosition,
      totalDuration: _duration,
      buffered: bufferedProgressRatio,
      segments: _resolvedSkipSegments.allSegmentMarkers,
      showHoverTimestamp: false,
      seekOnRelease: _isStrmDirect,
      onSeek: _seekTo,
    );
  }

  Widget _buildProgressBar(PlayerThumbnailController? thumbnails) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) =>
          _overlayController.setHovered(PlayerHoverZone.progressBar, true),
      onExit: (_) =>
          _overlayController.setHovered(PlayerHoverZone.progressBar, false),
      child: ListenableBuilder(
        listenable: _timeline,
        builder: (_, _) => VideoPlayerProgressBar(
          currentPosition: _currentPosition,
          totalDuration: _duration,
          buffered: _bufferedProgressRatio,
          segments: _resolvedSkipSegments.allSegmentMarkers,
          seekOnRelease: _isStrmDirect,
          onSeek: _seekTo,
          thumbnailResolver: thumbnails?.previewAt,
        ),
      ),
    );
  }

  Widget _buildPlaybackTimeText() {
    return Text(
      '${formatDurationToDateTime(_currentPosition)} / ${formatDurationToDateTime(_duration)}',
      style: TextStyle(
        color: Colors.white.withValues(alpha: 0.92),
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Future<void> _saveSkipConfig(int skipOpening, int skipEnding) async {
    if (_isSavingSkipConfig) return;
    final cache = _playingInfoCache;
    // Skip settings are keyed by the parent (season/show) guid, mirroring the
    // web player which always saves with infoItem.parent_guid. Falling back to
    // the episode's own guid stores the config under a key the server never
    // returns in play/info, losing the settings on episode switch or replay.
    final configGuid = cache?.playConfig?.guid ?? cache?.parentGuid;
    if (cache == null || configGuid == null || configGuid.isEmpty) return;

    final previousConfig = cache.playConfig;
    final optimisticConfig = PlayConfig(
      guid: configGuid,
      skipOpening: skipOpening.clamp(0, 600),
      skipEnding: skipEnding.clamp(0, 600),
    );
    setState(() {
      _isSavingSkipConfig = true;
      _playingInfoCache = cache.copyWith(playConfig: optimisticConfig);
    });
    ref
        .read(playerViewModelProvider.notifier)
        .updatePlayingInfo(_playingInfoCache);
    _resolveAndDispatchSkipSegments();

    try {
      await ref
          .read(playerServiceProvider)
          .setSkipConfig(
            guid: configGuid,
            skipOpening: optimisticConfig.skipOpening ?? 0,
            skipEnding: optimisticConfig.skipEnding ?? 0,
          );
      if (!mounted) return;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerSkipConfigSaved,
            style: ToastStyle.liquidGlass,
            type: ToastType.success,
            category: 'skip-config',
          );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _playingInfoCache = cache.copyWith(playConfig: previousConfig);
      });
      ref
          .read(playerViewModelProvider.notifier)
          .updatePlayingInfo(_playingInfoCache);
      _resolveAndDispatchSkipSegments();
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerSkipConfigSaveFailed('$error'),
            style: ToastStyle.liquidGlass,
            type: ToastType.failed,
            category: 'skip-config',
          );
    } finally {
      if (mounted) setState(() => _isSavingSkipConfig = false);
    }
  }

  Future<void> _onDanmakuTogglePressed() async {
    final danmakuState = ref.read(danmakuControllerProvider);
    if (_isLocalMode) {
      if (!_localDanmakuAvailable) {
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.localPlayerDanmakuUnavailable,
              style: ToastStyle.liquidGlass,
              type: ToastType.warning,
              category: 'danmaku-unavailable',
            );
        return;
      }
      ref
          .read(danmakuControllerProvider.notifier)
          .setUserVisibility(!danmakuState.isVisible);
      return;
    }
    final turningOn = !danmakuState.isVisible;

    if (!turningOn) {
      ref.read(danmakuControllerProvider.notifier).setUserVisibility(false);
      return;
    }

    // Guard: require full FlyNarwhal config before enabling danmaku.
    final fnSettings = ref.read(settingsProvider);
    if (!fnSettings.isFlyNarwhalServerAvailable) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            buildFlyNarwhalConfigWarning(
              AppLocalizations.of(context),
              missingUrl: fnSettings.flyNarwhalServerBaseUrl.isEmpty,
              missingAuthCode: !fnSettings.hasFlyNarwhalAuthCode,
            ),
            style: ToastStyle.liquidGlass,
            type: ToastType.warning,
            category: 'fly-narwhal-config',
          );
      return;
    }

    final controller = ref.read(danmakuControllerProvider.notifier);
    final playInfo = _playInfo;
    final shouldReload =
        danmakuState.loadStatus == DanmakuLoadStatus.failure ||
        danmakuState.loadStatus == DanmakuLoadStatus.idle;
    if (shouldReload) {
      if (playInfo == null) {
        controller.setUserVisibility(true);
        return;
      }
      final capabilities = await probeFlyNarwhalServerCapabilities(ref);
      if (!mounted) return;
      final loaded = await controller.loadDanmaku(
        _buildDanmakuRequest(playInfo),
        allowLegacyKeyFallback: !capabilities.supportsModernContract,
      );
      if (!mounted) return;
      if (loaded) {
        controller.setUserVisibility(true);
      } else {
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              _l10n.playerDanmakuRequestFailed,
              style: ToastStyle.liquidGlass,
              type: ToastType.failed,
              category: 'danmaku-load-error',
            );
      }
      return;
    }

    // Already loaded (loaded / empty): just toggle visibility, no re-request.
    controller.setUserVisibility(true);
  }

  Future<bool> _setSmartSkipEnabled(bool enabled) async {
    // Guard: require full FlyNarwhal config before enabling smart skip
    if (enabled) {
      final fnSettings = ref.read(settingsProvider);
      if (!fnSettings.isFlyNarwhalServerAvailable) {
        if (!mounted) return false;
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              buildFlyNarwhalConfigWarning(
                AppLocalizations.of(context),
                missingUrl: fnSettings.flyNarwhalServerBaseUrl.isEmpty,
                missingAuthCode: !fnSettings.hasFlyNarwhalAuthCode,
              ),
              style: ToastStyle.liquidGlass,
              type: ToastType.warning,
              category: 'fly-narwhal-config',
            );
        return false;
      }
      // Re-enabling after a previous failure: re-request the analysis first.
      if (_sessionSmartSkipDisabled) {
        final succeeded = await _retrySmartSkipAnalysis();
        if (!mounted) return false;
        if (!succeeded) {
          ref
              .read(toastManagerProvider.notifier)
              .showToast(
                _l10n.playerSmartSkipRequestFailed,
                style: ToastStyle.liquidGlass,
                type: ToastType.failed,
                category: 'smart-skip-load-error',
              );
          return false;
        }
      }
    }
    try {
      await ref
          .read(smartSkipSettingsControllerProvider.notifier)
          .setEnabled(enabled);
      if (enabled) {
        _sessionSmartSkipDisabled = false;
      }
    } catch (error) {
      if (!mounted) return false;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            _l10n.playerSkipConfigSaveFailed('$error'),
            style: ToastStyle.liquidGlass,
            type: ToastType.failed,
            category: 'smart-skip-setting',
          );
      return false;
    }
    if (mounted) {
      _resolveAndDispatchSkipSegments();
      setState(() {});
    }
    return true;
  }

  Future<bool> _retrySmartSkipAnalysis() async {
    final analysis = ref.read(episodeAnalysisControllerProvider);
    final controller = ref.read(episodeAnalysisControllerProvider.notifier);
    final cache = _playingInfoCache;
    final mediaGuid =
        analysis.mediaGuid ?? cache?.currentVideoStream?.mediaGuid;
    if (mediaGuid == null) return false;

    await controller.updateContext(
      isEpisode:
          cache?.isEpisode == true ||
          MediaType.tryParse(cache?.item?.type) == MediaType.episode,
      serviceEnabled: true,
      smartSkipEnabled: true,
      episodeGuid: cache?.itemGuid,
      mediaGuid: mediaGuid,
    );
    final next = ref.read(episodeAnalysisControllerProvider);
    return next.smartSegments != null;
  }

  Widget _buildControlButtons({
    required PlayerOverlayState overlayState,
    required SubtitleSettings subtitleSettings,
    required DanmakuState danmakuState,
  }) {
    final prefs = ref.watch(preferencesManagerProvider);
    final settings = ref.watch(settingsProvider);
    final skipConfigAvailable = _smartSkipConfigAvailable(settings);
    final baseUrl = prefs.getBaseUrl() ?? '';
    final token = prefs.getToken();
    final cookie = prefs.getCookie();
    final httpHeaders = token != null || (cookie != null && cookie.isNotEmpty)
        ? {
            'Authorization': ?token,
            if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
          }
        : null;
    final cacheManager = ref.watch(imageCacheManagerProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final controls = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            PlayerActionButton.svg(
              key: const ValueKey('player-play-pause'),
              svgAssetPath: _isPlaying
                  ? 'assets/images/pause.svg'
                  : 'assets/images/play.svg',
              onPressed: _togglePlayPause,
              tooltip: _l10n.playerPlayPause,
              size: 34,
              iconSize: 22,
            ),
            const SizedBox(width: 28),
            PlayerActionButton.svg(
              svgAssetPath: 'assets/images/back10s.svg',
              onPressed: () => _seekRelative(-10000),
              tooltip: _l10n.playerRewindTenSeconds,
              size: 30,
              iconSize: 20,
            ),
            const SizedBox(width: 28),
            PlayerActionButton.svg(
              svgAssetPath: 'assets/images/forward10s.svg',
              onPressed: () => _seekRelative(10000),
              tooltip: _l10n.playerForwardTenSeconds,
              size: 30,
              iconSize: 20,
            ),
            if (_nextEpisode != null) ...[
              const SizedBox(width: 12),
              NextEpisodePreviewFlyout(
                nextEpisode: _nextEpisode!,
                baseUrl: baseUrl,
                httpHeaders: httpHeaders,
                cacheManager: cacheManager,
                isActiveControl:
                    overlayState.activeFlyout == PlayerFlyoutType.nextEpisode,
                onClick: () => _openEpisode(_nextEpisode!),
                onHoverStateChanged: _handleNextEpisodeHoverStateChanged,
              ),
            ],
            const SizedBox(width: 16),
            ListenableBuilder(
              listenable: _timeline,
              builder: (_, _) => _buildPlaybackTimeText(),
            ),
            const Spacer(),
            // Cloud-storage media shows the account chip (网盘直连/NAS 代理 selector)
            // ahead of the trailing control cluster, mirroring the web player.
            // STRM files instead show a plain cloud icon with a static
            // 「正在直连播放 STRM 文件」hover tip (no direct/proxy switch, like web).
            if (!_isLocalMode &&
                (_playingInfoCache?.streamInfo?.cloudStorageInfo?.isStrm ??
                    false)) ...[
              StrmPlayTipsFlyout(
                key: const ValueKey('player-strm-play-tips'),
                yOffset: _controlFlyoutOffset,
                isActiveControl:
                    overlayState.activeFlyout ==
                    PlayerFlyoutType.strmDirectPlay,
                onHoverStateChanged: (hovered) =>
                    _handleFlyoutHoverStateChanged(
                      PlayerFlyoutType.strmDirectPlay,
                      hovered,
                    ),
              ),
              const SizedBox(width: _trailingControlSpacing),
            ] else if (!_isLocalMode &&
                (_playingInfoCache?.streamInfo?.isCloudDirectMedia ??
                    false)) ...[
              CloudAccountChip(
                key: const ValueKey('player-cloud-account-chip'),
                cloudStorageInfo:
                    _playingInfoCache!.streamInfo!.cloudStorageInfo!,
                isDirectLink: _playingInfoCache!.isUseDirectLink,
                yOffset: _controlFlyoutOffset,
                isActiveControl:
                    overlayState.activeFlyout == PlayerFlyoutType.cloudPlayMode,
                onHoverStateChanged: (hovered) =>
                    _handleFlyoutHoverStateChanged(
                      PlayerFlyoutType.cloudPlayMode,
                      hovered,
                    ),
                onPlayModeSelected: _switchCloudPlayMode,
              ),
              const SizedBox(width: _trailingControlSpacing),
            ],
            // Keep the trailing control cluster visually consistent.
            SpeedControlFlyout(
              key: const ValueKey('player-speed-control'),
              defaultSpeed: _speed,
              yOffset: _controlFlyoutOffset,
              isActiveControl:
                  overlayState.activeFlyout == PlayerFlyoutType.speed,
              onHoverStateChanged: (hovered) => _handleFlyoutHoverStateChanged(
                PlayerFlyoutType.speed,
                hovered,
              ),
              onSpeedSelected: (speed) => _setSpeed(speed.value),
            ),
            const SizedBox(width: _trailingControlSpacing),
            if (_episodeList.isNotEmpty && _displaySubhead.isNotEmpty) ...[
              EpisodeSelectionFlyout(
                episodes: _episodeList,
                currentEpisodeGuid: _currentItemGuid,
                parentTitle: _episodeFlyoutTitle,
                baseUrl: baseUrl,
                httpHeaders: httpHeaders,
                cacheManager: cacheManager,
                yOffset: _controlFlyoutOffset,
                isActiveControl:
                    overlayState.activeFlyout == PlayerFlyoutType.episode,
                onHoverStateChanged: (hovered) =>
                    _handleFlyoutHoverStateChanged(
                      PlayerFlyoutType.episode,
                      hovered,
                    ),
                onEpisodeSelected: _openEpisode,
              ),
              const SizedBox(width: _trailingControlSpacing),
            ],
            if (!_isLocalMode &&
                _qualities.isNotEmpty &&
                _currentResolution.isNotEmpty)
              QualityControlFlyout(
                qualities: _qualities,
                currentResolution: _currentResolution,
                currentBitrate: _currentBitrate,
                cloudMode: _isCloudDirectSession,
                isStrm:
                    _playingInfoCache?.streamInfo?.cloudStorageInfo?.isStrm ??
                    false,
                yOffset: _controlFlyoutOffset,
                isActiveControl:
                    overlayState.activeFlyout == PlayerFlyoutType.quality,
                onHoverStateChanged: (hovered) =>
                    _handleFlyoutHoverStateChanged(
                      PlayerFlyoutType.quality,
                      hovered,
                    ),
                onQualitySelected: _onQualitySelected,
              ),
            const SizedBox(width: _trailingControlSpacing),
            if (settings.flyNarwhalServerEnabled || _isLocalMode) ...[
              MouseRegion(
                onEnter: (_) => _overlayController.setHovered(
                  PlayerHoverZone.danmakuControl,
                  true,
                ),
                onExit: (_) => _overlayController.setHovered(
                  PlayerHoverZone.danmakuControl,
                  false,
                ),
                child: PlayerActionButton.svg(
                  key: const ValueKey('player-danmaku-toggle'),
                  svgAssetPath: danmakuState.isVisible
                      ? 'assets/images/danmu_open.svg'
                      : 'assets/images/danmu_close.svg',
                  onPressed: _isLocalMode
                      ? (_localDanmakuAvailable
                            ? () => unawaited(_onDanmakuTogglePressed())
                            : null)
                      : () => unawaited(_onDanmakuTogglePressed()),
                  tooltip: _isLocalMode && !_localDanmakuAvailable
                      ? _l10n.localPlayerDanmakuUnavailable
                      : danmakuState.isVisible
                      ? _l10n.playerDanmakuClose
                      : _l10n.playerDanmakuOpen,
                  size: 34,
                  iconSize: 24,
                ),
              ),
              const SizedBox(width: _trailingControlSpacing),
              DanmakuSettingsFlyout(
                settings: danmakuState.settings,
                loadStatus: danmakuState.loadStatus,
                isVisible: danmakuState.isVisible,
                popupBottomOffset: _controlFlyoutOffset.toDouble(),
                isActiveControl:
                    overlayState.activeFlyout == PlayerFlyoutType.danmaku,
                onAreaChanged: ref
                    .read(danmakuControllerProvider.notifier)
                    .updateArea,
                onOpacityChanged: ref
                    .read(danmakuControllerProvider.notifier)
                    .updateOpacity,
                onFontSizeScaleChanged: ref
                    .read(danmakuControllerProvider.notifier)
                    .updateFontSizeScale,
                onSpeedChanged: ref
                    .read(danmakuControllerProvider.notifier)
                    .updateSpeed,
                onSyncPlaybackSpeedChanged: ref
                    .read(danmakuControllerProvider.notifier)
                    .updateSyncPlaybackSpeed,
                onDebugEnabledChanged: ref
                    .read(danmakuControllerProvider.notifier)
                    .updateDebugEnabled,
                onHoverStateChanged: (hovered) =>
                    _handleFlyoutHoverStateChanged(
                      PlayerFlyoutType.danmaku,
                      hovered,
                    ),
              ),
              const SizedBox(width: _trailingControlSpacing),
            ],
            SubtitleControlFlyout(
              subtitles: _subtitleStreamsForPanel,
              selectedSubtitleGuid: _selectedSubtitleGuid,
              iso6391Map: _iso6391Map,
              iso6392Map: _iso6392Map,
              subtitleSettings: subtitleSettings,
              canAdjustSubtitle: _canAdjustSubtitle,
              isPositionLocked: _isPositionLockedSubtitle,
              yOffset: _controlFlyoutOffset,
              isActiveControl:
                  overlayState.activeFlyout == PlayerFlyoutType.subtitle,
              showDirectLinkSubtitleHint: _isDirectLinkTranscodePlayback,
              onHoverStateChanged: (hovered) => _handleFlyoutHoverStateChanged(
                PlayerFlyoutType.subtitle,
                hovered,
              ),
              onSubtitleSettingsChanged: (settings) =>
                  ref.read(subtitleSettingsProvider.notifier).state = settings,
              onSubtitleSelected: _onSubtitleSelected,
              onOpenSubtitleSearch:
                  _isLocalMode && !_localServerMetadataAvailable
                  ? null
                  : _openSubtitleSearchDialog,
              onOpenAddNasSubtitle:
                  _isLocalMode && !_localServerMetadataAvailable
                  ? null
                  : _openAddNasSubtitleDialog,
              onOpenAddLocalSubtitle:
                  _isLocalMode && !_localServerMetadataAvailable
                  ? null
                  : _pickAndUploadLocalSubtitle,
              onRequestDelete: _handleRequestDeleteSubtitle,
              onPredownloadSimilar:
                  _isLocalMode && !_localServerMetadataAvailable
                  ? null
                  : _handlePredownloadSimilarSubtitle,
              canDeleteSubtitle: _isLocalMode
                  ? (subtitle) =>
                        !_isLocalEmbeddedSubtitleStream(subtitle) &&
                        !_isLocalSidecarSubtitleStream(subtitle)
                  : null,
              isEpisode: _isPlayingEpisode,
            ),
            const SizedBox(width: _trailingControlSpacing),
            ListenableBuilder(
              listenable: _timeline,
              builder: (_, _) => PlayerSettingsMenu(
                playingInfoCache: _playingInfoCache,
                localPlaybackMode: _isLocalMode,
                iso6391Map: _iso6391Map,
                iso6392Map: _iso6392Map,
                currentPositionMillis: _currentPosition,
                totalDurationMillis: _duration,
                popupBottomOffset: _controlFlyoutOffset.toDouble(),
                smartSkipEnabled: _effectiveSmartSkipEnabled(),
                // Netdisk/STRM sources cannot be analyzed server-side, so present
                // smart skip as unavailable there: the toggle, the config entry and
                // the "智能跳过" value text all follow this flag.
                isSmartAnalysisGloballyEnabled:
                    settings.flyNarwhalServerEnabled && !_isCloudOrStrmPlayback,
                // Smart skip itself works on every server that serves
                // /api/analysis/segments; only the config endpoint is newer. The flag
                // below drives the config entry alone, so an old server keeps the
                // toggle but loses the config page.
                isSmartSkipConfigAvailable: skipConfigAvailable,
                isSavingSkipConfig: _isSavingSkipConfig,
                onSmartSkipEnabledChanged: _setSmartSkipEnabled,
                isFlyNarwhalServerAvailable:
                    settings.isFlyNarwhalServerAvailable,
                onFlyNarwhalConfigMissing: () {
                  ref
                      .read(toastManagerProvider.notifier)
                      .showToast(
                        buildFlyNarwhalConfigWarning(
                          AppLocalizations.of(context),
                          missingUrl: settings.flyNarwhalServerBaseUrl.isEmpty,
                          missingAuthCode: !settings.hasFlyNarwhalAuthCode,
                        ),
                        style: ToastStyle.liquidGlass,
                        type: ToastType.warning,
                        category: 'fly-narwhal-config',
                      );
                },
                isAutoPlay: overlayState.isAutoPlayEnabled,
                onAutoPlayChanged: _onAutoPlayChanged,
                isActiveControl:
                    overlayState.activeFlyout == PlayerFlyoutType.settingsMenu,
                onHoverStateChanged: (hovered) =>
                    _handleFlyoutHoverStateChanged(
                      PlayerFlyoutType.settingsMenu,
                      hovered,
                    ),
                onAudioSelected: _onAudioSelected,
                windowAspectRatio: _windowAspectRatio,
                onWindowAspectRatioChanged: _onWindowAspectRatioChanged,
                videoFillMode: _videoFillMode,
                onVideoFillModeChanged: _onVideoFillModeChanged,
                forceH264: _isForceH264,
                onForceH264Changed: _forceH264DisabledReason == null
                    ? _onForceH264Changed
                    : null,
                forceH264DisabledReason: _forceH264DisabledReason,
                forceSdrColor: _isForceSdrColor,
                onForceSdrColorChanged: _forceSdrDisabledReason == null
                    ? _onForceSdrColorChanged
                    : null,
                forceSdrDisabledReason: _forceSdrDisabledReason,
                directLinkCdnRange: _isDirectLinkCdnRange,
                onDirectLinkCdnRangeChanged: _onDirectLinkCdnRangeChanged,
                directLinkCdnRangeVisible:
                    !_isLocalMode && _showDirectLinkCdnRange,
                decodeMode: _decodeMode,
                onDecodeModeChanged: _onDecodeModeChanged,
                audioPassthrough: _isAudioPassthrough,
                onAudioPassthroughChanged: _onAudioPassthroughChanged,
                audioOutputDevices: _audioOutputOptions,
                audioOutputDeviceName: _audioOutputDeviceName,
                onAudioOutputDeviceChanged: _onAudioOutputDeviceChanged,
                availableHwdec: _availableHwdec,
                onSkipConfigChanged: (skipOpening, skipEnding) {
                  unawaited(_saveSkipConfig(skipOpening, skipEnding));
                },
              ),
            ),
            const SizedBox(width: _trailingControlSpacing),
            VolumeControl(
              key: const ValueKey('player-volume-control'),
              volume: _volume,
              popupBottomOffset: _controlFlyoutOffset.toDouble(),
              onHoverStateChanged: (hovered) => _overlayController.setHovered(
                PlayerHoverZone.volumeControl,
                hovered,
              ),
              onVolumeChange: _setVolume,
            ),
            const SizedBox(width: _trailingControlSpacing),
            MouseRegion(
              onEnter: (_) => _overlayController.setHovered(
                PlayerHoverZone.pipControl,
                true,
              ),
              onExit: (_) => _overlayController.setHovered(
                PlayerHoverZone.pipControl,
                false,
              ),
              child: PlayerActionButton.lottie(
                key: const ValueKey('player-enter-pip'),
                lottieAssetPath: 'assets/lottie/to_pip.json',
                onPressed: () => unawaited(_enterPipMode()),
                tooltip: _l10n.playerPip,
                size: 30,
                iconSize: 22,
              ),
            ),
            const SizedBox(width: _trailingControlSpacing),
            FullScreenControl(
              isFullScreen: _isFullscreen,
              onClick: _toggleFullscreen,
            ),
          ],
        );
        if (!maxWidth.isFinite || maxWidth <= 0) {
          return controls;
        }
        // On narrow windows the control bar scales down uniformly instead of
        // overflowing: IntrinsicWidth lets the row lay out at its natural width
        // (the Spacer collapses to zero) and FittedBox scales it back to the
        // available width.
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: maxWidth),
            child: IntrinsicWidth(child: controls),
          ),
        );
      },
    );
  }

  void _toggleDebugOverlay() {
    if (!ref.read(settingsProvider).videoDebugEnabled) return;
    setState(() => _isDebugOverlayVisible = !_isDebugOverlayVisible);
  }

  void _togglePlaybackDetails() {
    if (_isPlaybackDetailsVisible) {
      _closePlaybackDetails();
      return;
    }
    // A close morph that is still collapsing snaps straight to the closed
    // state before the panel re-spawns from the trigger.
    _playbackDetailsAnimClosing = false;
    _playbackDetailsMorphGeneration++;
    setState(() => _isPlaybackDetailsVisible = true);
    _showUi();
    _refreshPlaybackDetailsTranscodeStatus();
    // The web panel polls the transcode statistics while open, so quality
    // or audio switches and live counters update without reopening it.
    _playbackDetailsRefreshTimer ??= Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshPlaybackDetailsTranscodeStatus(),
    );
  }

  /// Closes the “播放详细信息” panel. Kept a single code path so the panel's
  /// close button and the top-bar toggle run the exact same cleanup. In the
  /// liquid glass style the panel collapses back into its trigger button with
  /// the morph animation and the widget tree is disposed once the morph has
  /// settled (see [_handlePlaybackDetailsMorphSettled]); the frosted style has
  /// no transition, so the subtree simply disappears.
  void _closePlaybackDetails() {
    if (!_isPlaybackDetailsVisible) return;
    final liquidGlass = ref.read(settingsProvider).playerDetailsLiquidGlass;
    setState(() => _isPlaybackDetailsVisible = false);
    _playbackDetailsAnimClosing = liquidGlass;
    if (liquidGlass) _playbackDetailsMorphController.close();
    _stopPlaybackDetailsPolling();
    _showUi();
  }

  void _stopPlaybackDetailsPolling() {
    _playbackDetailsRefreshTimer?.cancel();
    _playbackDetailsRefreshTimer = null;
  }

  /// Fires when the panel morph has come to rest. Opening just clears the
  /// closing flag; closing disposes the morph subtree so the glass layer
  /// stops rendering.
  void _handlePlaybackDetailsMorphSettled(int generation) {
    if (generation != _playbackDetailsMorphGeneration || !mounted) return;
    if (_isPlaybackDetailsVisible) return;
    if (!_playbackDetailsAnimClosing) return;
    setState(() => _playbackDetailsAnimClosing = false);
  }

  /// The “播放详细信息” trigger button's rect, converted into the panel's
  /// `Positioned.fill` local coordinate space. The liquid morph ghosts this
  /// rect as its spawn blob and collapses back into it on close, while the
  /// panel body's top-right corner stays pinned to the rect's bottom-right
  /// corner. A fresh value is recomputed every rebuild to follow
  /// fullscreen/windowed layout changes. Falls back to [fallback] when the
  /// trigger isn't laid out yet (first frame) or is gone (controls hidden).
  Rect _resolvePlaybackDetailsSpawnRect(
    BuildContext stackContext,
    Rect fallback,
  ) {
    final buttonContext = _playbackDetailsButtonKey.currentContext;
    if (buttonContext == null || !buttonContext.mounted) return fallback;
    final buttonBox = buttonContext.findRenderObject();
    if (buttonBox is! RenderBox || !buttonBox.hasSize) return fallback;
    final topLeft = buttonBox.localToGlobal(
      Offset.zero,
      ancestor: stackContext.findRenderObject(),
    );
    return topLeft & buttonBox.size;
  }

  /// Mirrors the web player's play-type derivation: direct-link sessions are
  /// labelled as such, otherwise the server transcode statistics decide
  /// between transcoded and direct play.
  Future<void> _refreshPlaybackDetailsTranscodeStatus() async {
    final cache = _playingInfoCache;
    final playLink = cache?.playLink;
    final hasNoTranscodeSession =
        cache == null ||
        cache.isUseDirectLink ||
        playLink == null ||
        playLink.isEmpty;

    // A direct-link / original session has no server-side transcode session,
    // so any previously fetched transcode status is stale (e.g. left over
    // after switching back to 原画). Clear it so the panel reports 直接播放
    // rather than the old 转码播放 statistics.
    if (hasNoTranscodeSession) {
      if (mounted && _playbackDetailsTranscodeStatus != null) {
        setState(() => _playbackDetailsTranscodeStatus = null);
      }
      return;
    }
    if (_isFetchingPlaybackDetails) return;

    _isFetchingPlaybackDetails = true;
    try {
      final status = await ref
          .read(mediaPViewModelProvider.notifier)
          .fetchTranscodeStatus(MediaPRequest(playLink: playLink));
      if (!mounted || !_isPlaybackDetailsVisible) return;
      // Re-check the session is still the same transcode session before
      // applying, since it may have switched to direct-link while fetching.
      final currentCache = _playingInfoCache;
      if (currentCache == null ||
          currentCache.isUseDirectLink ||
          currentCache.playLink != playLink) {
        return;
      }
      setState(() => _playbackDetailsTranscodeStatus = status);
    } catch (e) {
      AppTalker.warning('Player', 'fetch transcode status failed: $e');
    } finally {
      _isFetchingPlaybackDetails = false;
    }
  }

  /// Quality/subtitle/audio switches change the server-side playback session,
  /// so the open details panel refreshes immediately instead of waiting for
  /// the next poll tick.
  void _refreshPlaybackDetailsImmediately() {
    unawaited(_refreshPlaybackDetailsTranscodeStatus());
  }

  /// The native traffic-light buttons stay pinned to the window's own
  /// top-left corner whether or not it is fullscreen — unlike Flutter's
  /// SafeArea, they do not move down when macOS reveals the menu bar /
  /// title-bar accessory on hover in fullscreen. Reserving space for them
  /// must therefore follow [_isFullscreen] alone: deferring it to a separate
  /// flag driven only by the enter/leave-full-screen callbacks left the back
  /// button indented as if still windowed whenever that callback was missed
  /// (e.g. the player opened while the app window was already fullscreen),
  /// while the traffic lights sat at the true corner.
  bool get _needsTrafficLightInset => _isMacOS && !_isFullscreen;

  Widget _buildTopBar({required bool isVideoDebugEnabled}) {
    final leftInset = _needsTrafficLightInset ? 72.0 : 0.0;
    final topPadding = _needsTrafficLightInset ? 12.0 : 6.0;
    final topBarContentHeight = _isMacOS ? 30.0 : 36.0;
    // Size the strip for the taller windowed layout so the back button is
    // never clipped while [_needsTrafficLightInset] swaps.
    final topBarDragHeight = (_isMacOS ? 12.0 : 6.0) + topBarContentHeight;
    final isWindowsStyle =
        !kIsWeb &&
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
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 720),
                          child: RichText(
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            text: _buildTitleSpan(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(width: leftInset),
                        _buildBackButton(),
                      ],
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        WindowCaptionPinButton(
                          key: const ValueKey(
                            'player-window-caption-pin-button',
                          ),
                          brightness: Brightness.dark,
                          // Match the square window controls' 34x34 hover area.
                          compact: isWindowsStyle,
                          buttonSize: _isMacOS ? 30 : 34,
                          iconSize: isWindowsStyle || _isMacOS ? 16 : 18,
                          borderRadius: playerTopBarActionBorderRadius,
                        ),
                        if (isVideoDebugEnabled) ...[
                          const SizedBox(width: 4),
                          PlayerActionButton.icon(
                            key: const ValueKey('player-debug-overlay-button'),
                            iconData: FluentIcons.bug,
                            onPressed: _toggleDebugOverlay,
                            tooltip: _l10n.playerDebugOverlayTooltip,
                            size: _isMacOS ? 30 : 34,
                            iconSize: isWindowsStyle || _isMacOS ? 16 : 18,
                            color: _isDebugOverlayVisible
                                ? const Color(0xFF4ADE80)
                                : Colors.white,
                            borderRadius: playerTopBarActionBorderRadius,
                          ),
                        ],
                        if (!_isLocalMode) ...[
                          const SizedBox(width: 4),
                          // The GlobalKey lets the playback details morph
                          // measure the trigger's rect as its spawn anchor (see
                          // _resolvePlaybackDetailsSpawnRect).
                          Builder(
                            key: _playbackDetailsButtonKey,
                            builder: (context) => PlayerActionButton.icon(
                              key: const ValueKey(
                                'player-playback-details-button',
                              ),
                              iconData: FluentIcons.info,
                              onPressed: _togglePlaybackDetails,
                              tooltip: _l10n.playerPlaybackDetailsTooltip,
                              size: _isMacOS ? 30 : 34,
                              iconSize: isWindowsStyle || _isMacOS ? 16 : 18,
                              borderRadius: playerTopBarActionBorderRadius,
                            ),
                          ),
                        ],
                        const SizedBox(width: 8),
                        const PlayerWindowCaptionControls(
                          keyPrefix: 'player-window',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackButton() {
    return PlayerActionButton.icon(
      key: const ValueKey('player-back-button'),
      iconData: FluentIcons.back,
      onPressed: _handleBack,
      tooltip: _l10n.playerBack,
      size: _isMacOS ? 30 : 34,
      iconSize: _isMacOS ? 15 : 18,
      borderRadius: BorderRadius.circular(_isMacOS ? 15 : 17),
    );
  }

  Widget _buildPlaybackIndicator() {
    if (!_isPlaybackIndicatorVisible || _playbackIndicatorType == null) {
      return const SizedBox.shrink();
    }

    final animation = CurvedAnimation(
      parent: _playbackIndicatorExitController,
      curve: Curves.easeOutCubic,
    );

    return FadeTransition(
      opacity: Tween<double>(begin: 1, end: 0).animate(animation),
      child: ScaleTransition(
        scale: Tween<double>(begin: 1, end: 1.18).animate(animation),
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.black.withValues(alpha: 0.5),
          ),
          alignment: Alignment.center,
          child: SvgPicture.asset(
            _playbackIndicatorType == _PlaybackIndicatorType.pause
                ? 'assets/images/pause.svg'
                : 'assets/images/play.svg',
            width: 34,
            height: 34,
            colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
          ),
        ),
      ),
    );
  }

  TextSpan _buildTitleSpan() {
    final baseFontSize = _isMacOS ? 16.0 : 20.0;
    final subhead = _displaySubhead;
    if (subhead.isEmpty) {
      return TextSpan(
        text: _displayTitle,
        style: TextStyle(
          color: Colors.white,
          fontSize: baseFontSize,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    return TextSpan(
      children: [
        TextSpan(
          text: _displayTitle,
          style: TextStyle(
            color: Colors.white,
            fontSize: baseFontSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        TextSpan(
          text: _isMacOS ? ' / ' : ' | ',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.84),
            fontSize: baseFontSize,
            fontWeight: FontWeight.w300,
          ),
        ),
        TextSpan(
          text: subhead,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.76),
            fontSize: _isMacOS ? 16 : 14,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }

  bool get _isMacOS => defaultTargetPlatform == TargetPlatform.macOS;

  Future<void> _syncFullscreenState() async {
    final isFullscreen = await _fullscreenController.syncState();
    if (!mounted || _isFullscreen == isFullscreen) {
      return;
    }

    setState(() {
      _isFullscreen = isFullscreen;
    });
  }

  Future<void> _restoreWindowModeBeforeLeave() async {
    if (!_isDesktopPlatform()) {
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
      // back still fullscreen; otherwise native fullscreen is left here (the
      // next route cannot be fullscreen), and the remembered player form
      // alone brings the next video back to fullscreen.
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
    if (!_isDesktopPlatform()) {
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
        'Player',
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
      'captured app bounds=${WindowGeometry.describeRect(bounds)} '
          'maximized=$wasMaximized fullscreen=$wasFullScreen',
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
        'Player',
        error: error,
        stackTrace: stackTrace,
        message: 'restore player window bounds failed',
      );
    } finally {
      _isRestoringWindowSession = false;
    }
  }

  void _schedulePlayerWindowBoundsSave() {
    if (!_isDesktopPlatform()) return;
    if (_isPipMode || _pipController.isPipMode) return;
    _playerWindowSizeSaveTimer?.cancel();
    _playerWindowSizeSaveTimer = Timer(const Duration(milliseconds: 500), () async {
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
        if (!_isFullscreen &&
            !_isRestoringWindowSession &&
            !_fullscreenController.isTransitioning &&
            !_isPipMode &&
            !_pipController.isPipMode &&
            _windowAspectRatioController.observeSettledBounds(bounds)) {
          // Persist the corrected geometry on the next settled resize,
          // not the intermediate size left by the compositor's drag.
          await _applyWindowAspectRatio();
          return;
        }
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

    if (!_isDesktopPlatform()) {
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
      if (!wasFullScreen) {
        // Native fullscreen exits animate; wait for the window to settle
        // before restoring the captured bounds.
        for (
          var attempt = 0;
          attempt < 15 && await windowManager.isFullScreen();
          attempt++
        ) {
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
        'Player',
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

  bool _isDesktopPlatform() {
    // Use Flutter target platform checks to avoid relying on dart:io in UI code.
    return !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.macOS);
  }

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
        ref.read(playerSettingsManagerProvider).setPlayerWindowFullscreen(true),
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
      _isDesktopPlatform() &&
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
  void onWindowResize() {
    // The GTK plugin emits resize, not the end-of-gesture resized event.
    if (defaultTargetPlatform == TargetPlatform.linux) {
      _schedulePlayerWindowBoundsSave();
    }
  }

  @override
  void onWindowResized() {
    _schedulePipBoundsSave();
    _schedulePlayerWindowBoundsSave();
  }

  @override
  void onWindowMaximize() {
    if (!mounted || !_isDesktopPlatform()) return;
    if (_isPipMode || _pipController.isPipMode) return;
    if (_isRestoringWindowSession) return;
    if (_isFullscreen) return;
    // macOS reports a window that is entering (or sitting in) native
    // fullscreen as zoomed, so a fullscreen form must never be recorded as
    // the maximized one — that would restore the next video maximized
    // instead of fullscreen.
    unawaited(() async {
      final fullscreen = ref
          .read(playerSettingsManagerProvider)
          .getPlayerWindowFullscreen();
      if (fullscreen || await windowManager.isFullScreen()) {
        return;
      }
      await ref
          .read(playerSettingsManagerProvider)
          .setPlayerWindowMaximized(true);
    }());
    // Maximize owns the window shape (like fullscreen/PiP): drop the ratio
    // lock so the maximized window is left intact, and persist the player's
    // maximized form so other videos also open maximized.
    // Keep the ratio-aware (small) window minimum while maximized: un-
    // maximizing restores the pre-maximize frame, and a raised minimum
    // would clamp that restore, shifting small windows.
    unawaited(
      _windowAspectRatioController.release(restoreNormalMinimumSize: false),
    );
  }

  @override
  void onWindowUnmaximize() {
    if (!mounted || !_isDesktopPlatform()) return;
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

  bool get _canAdjustSubtitle {
    final subtitleStream = _playingInfoCache?.currentSubtitleStream;
    if (_isSupportedExternalSubtitle(subtitleStream) ||
        _isDirectLinkEmbeddedSubtitle(subtitleStream)) {
      return true;
    }
    return _useHlsSubtitleOverlay &&
        (subtitleStream != null || _hlsSubtitleTexts.value.isNotEmpty);
  }

  /// Whether the media being played is an episode of a series, i.e. it has
  /// sibling episodes that a subtitle can also be fetched for.
  bool get _isPlayingEpisode {
    final cache = _playingInfoCache;
    return cache?.isEpisode == true ||
        MediaType.tryParse(cache?.item?.type) == MediaType.episode;
  }

  String get _displayTitle {
    final item = _playInfo?.item ?? _playingInfoCache?.item;
    if (item == null) {
      if (_isLocalMode) {
        final path = widget.localPath ?? '';
        final base = p.basenameWithoutExtension(path).trim();
        return base;
      }
      return '';
    }
    if (item.type == 'Episode' && item.tvTitle.isNotEmpty) {
      return item.tvTitle;
    }
    return item.title;
  }

  String get _displaySubhead {
    final item = _playInfo?.item ?? _playingInfoCache?.item;
    if (item == null || item.type != 'Episode') {
      return '';
    }
    return _sessionCoordinator.buildDisplaySubhead(
      item,
      episodeNumber:
          _currentEpisode?.episodeNumber ?? _playInfo?.item.episodeNumber ?? 0,
    );
  }

  String get _episodeFlyoutTitle {
    final currentEpisode = _currentEpisode;
    if (currentEpisode != null) {
      final tvTitle = currentEpisode.tvTitle.trim();
      final seasonTitle = currentEpisode.parentTitle.trim();
      if (tvTitle.isNotEmpty && seasonTitle.isNotEmpty) {
        return '$tvTitle・$seasonTitle';
      }
      if (seasonTitle.isNotEmpty) {
        return seasonTitle;
      }
    }

    final item = _playInfo?.item ?? _playingInfoCache?.item;
    if (item != null && item.type == 'Episode') {
      final tvTitle = item.tvTitle.trim();
      final seasonTitle = item.parentTitle.trim();
      if (tvTitle.isNotEmpty && seasonTitle.isNotEmpty) {
        return '$tvTitle・$seasonTitle';
      }
      if (seasonTitle.isNotEmpty) {
        return seasonTitle;
      }
    }

    return _displaySubhead;
  }

  void _openEpisode(EpisodeListResponse episode) {
    if (episode.guid == _currentItemGuid) {
      return;
    }
    unawaited(_switchPlaybackTarget(guid: episode.guid));
  }

  void _showFeatureComingSoon(String feature) {
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          _l10n.playerFeatureComingSoon(feature),
          style: ToastStyle.liquidGlass,
          type: ToastType.info,
        );
  }
}
