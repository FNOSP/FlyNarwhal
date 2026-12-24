import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart' hide DragToMoveArea;

import '../../../core/utils/app_fonts.dart';
import '../../../core/utils/log/app_talker.dart';
import '../../../core/window/player_shutdown.dart';
import '../../../data/models/fly_narwhal/danmaku.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/danmaku_controller.dart';
import '../../../providers/fly_narwhal_client_auth.dart';
import '../../../providers/fly_narwhal_server_capabilities.dart';
import '../../../providers/providers.dart';
import '../../shared/app_button.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../shared/g2_corner.dart';
import '../../shared/toast.dart';
import '../../shared/window_caption.dart';
import 'controllers/desktop_pseudo_fullscreen_controller.dart';
import 'services/direct_link_audio_track_resolver.dart';
import 'services/direct_link_subtitle_track_resolver.dart';
import 'utils/player_volume_helper.dart';
import 'widgets/fullscreen_control.dart';
import 'widgets/player_action_button.dart';
import 'widgets/player_danmaku_overlay.dart';
import 'widgets/video_player_progress_bar.dart';
import 'widgets/volume_control.dart';

/// Plays a locally downloaded video file. Subtitle/audio tracks are read from
/// the file itself (media_kit embedded tracks) and never from the server, so
/// this works fully offline. Danmaku resolves in priority order: the downloaded
/// danmaku file, the local playback cache, the FlyNarwhal server, or none —
/// with the danmaku switch disabled when nothing is available.
class LocalPlayerScreen extends ConsumerStatefulWidget {
  const LocalPlayerScreen({
    super.key,
    required this.path,
    this.itemGuid,
    this.posterFile,
    this.danmakuFile,
    this.danmakuRequestJson,
  });

  final String path;
  final String? itemGuid;
  final String? posterFile;
  final String? danmakuFile;
  final String? danmakuRequestJson;

  @override
  ConsumerState<LocalPlayerScreen> createState() => _LocalPlayerScreenState();
}

class _LocalPlayerScreenState extends ConsumerState<LocalPlayerScreen>
    with WindowListener {
  AppLocalizations get _l10n => AppLocalizations.of(context);

  final FocusNode _playerFocusNode = FocusNode(debugLabel: 'local-player');
  final DesktopPseudoFullscreenController _fullscreenController =
      DesktopPseudoFullscreenController();

  Player? _player;
  VideoController? _videoController;

  bool _isLoading = true;
  bool _isInitialized = false;
  bool _isPlaying = false;
  bool _isBuffering = false;
  bool _isFullscreen = false;
  bool _danmakuAvailable = false;
  String? _errorMessage;

  int _positionMs = 0;
  int _durationMs = 0;

  double _volume = 1.0;

  final _position = ValueNotifier<Duration>(Duration.zero);

  List<AudioTrack> _embeddedAudioTracks = const <AudioTrack>[];
  List<SubtitleTrack> _embeddedSubtitleTracks = const <SubtitleTrack>[];
  String? _selectedAudioId;
  String? _selectedSubtitleId;

  StreamSubscription<bool>? _playingSubscription;
  StreamSubscription<bool>? _bufferingSubscription;
  StreamSubscription<bool>? _completedSubscription;
  StreamSubscription<String>? _errorSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration>? _durationSubscription;
  StreamSubscription<Tracks>? _tracksSubscription;

  static const DirectLinkAudioTrackResolver _audioResolver =
      DirectLinkAudioTrackResolver();
  static const DirectLinkSubtitleTrackResolver _subtitleResolver =
      DirectLinkSubtitleTrackResolver();

  bool get _isDesktop => !kIsWeb;

  @override
  void initState() {
    super.initState();
    if (_isDesktop) {
      windowManager.addListener(this);
      unawaited(_syncFullscreenState());
    }
    _volume = ref.read(playerSettingsManagerProvider).getVolume();
    _initializePlayer();
  }

  @override
  void dispose() {
    _playingSubscription?.cancel();
    _bufferingSubscription?.cancel();
    _completedSubscription?.cancel();
    _errorSubscription?.cancel();
    _positionSubscription?.cancel();
    _durationSubscription?.cancel();
    _tracksSubscription?.cancel();
    _position.dispose();
    _playerFocusNode.dispose();
    if (_isDesktop) {
      windowManager.removeListener(this);
      unawaited(
        _fullscreenController.exitForRouteLeave(keepFullscreen: false),
      );
    }
    unawaited(PlayerShutdown.release(_player));
    super.dispose();
  }

  Future<void> _initializePlayer() async {
    final player = PlayerShutdown.create(const PlayerConfiguration(libass: true));
    if (player == null) {
      setState(() {
        _isLoading = false;
        _errorMessage = _l10n.playerLoadFailedBackRetry;
      });
      return;
    }
    _player = player;
    _videoController = VideoController(player);

    _playingSubscription = player.stream.playing.listen((playing) {
      if (!mounted) return;
      setState(() => _isPlaying = playing);
    });
    _bufferingSubscription = player.stream.buffering.listen((buffering) {
      if (!mounted) return;
      setState(() => _isBuffering = buffering);
    });
    _completedSubscription = player.stream.completed.listen((completed) {
      if (completed && mounted && _player?.state.playing == true) {
        unawaited(_player?.pause());
      }
    });
    _errorSubscription = player.stream.error.listen((error) {
      if (!mounted || error.isEmpty) return;
      AppTalker.warning('LocalPlayer', 'mpv error: $error');
      if (_isInitialized) {
        setState(() => _errorMessage = _l10n.playerPlayErrorRetrySwitch);
      }
    });
    _positionSubscription = player.stream.position.listen((position) {
      if (!mounted) return;
      _position.value = position;
      _positionMs = position.inMilliseconds;
      if (_isInitialized) setState(() {});
    });
    _durationSubscription = player.stream.duration.listen((duration) {
      if (!mounted) return;
      _durationMs = duration.inMilliseconds;
      if (_isInitialized) setState(() {});
    });
    _tracksSubscription = player.stream.tracks.listen((tracks) {
      if (!mounted) return;
      _embeddedAudioTracks = _audioResolver.embeddedTracksOf(tracks.audio);
      _embeddedSubtitleTracks = _subtitleResolver.embeddedTracksOf(
        tracks.subtitle,
      );
      if (_isInitialized) setState(() {});
    });

    await player.setVolume(uiVolumeToMpvVolume(_volume));
    unawaited(_loadDanmaku());
    await _openFile();
  }

  Future<void> _openFile() async {
    final player = _player;
    if (player == null) return;
    try {
      await player.open(Media(widget.path));
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isInitialized = true;
        _errorMessage = null;
      });
      _playerFocusNode.requestFocus();
    } catch (error, stackTrace) {
      AppTalker.error(
        'LocalPlayer',
        error: error,
        stackTrace: stackTrace,
        message: 'open local file failed: ${widget.path}',
      );
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = _l10n.playerLoadFailedBackRetry;
      });
    }
  }

  // ------------------------------------------------------------ danmaku

  DanmakuRequest? _parseDanmakuRequest() {
    final raw = widget.danmakuRequestJson;
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return DanmakuRequest.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return null;
    }
  }

  Future<List<Danmaku>?> _readDanmakuFile(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return null;
      final list = decoded
          .whereType<Map>()
          .map((item) => Danmaku.fromJson(Map<String, dynamic>.from(item)))
          .toList();
      return list.isEmpty ? null : list;
    } catch (error) {
      AppTalker.warning('LocalPlayer', 'read danmaku file failed: $error');
      return null;
    }
  }

  Future<void> _loadDanmaku() async {
    final controller = ref.read(danmakuControllerProvider.notifier);
    final savedVisible = ref
        .read(playerSettingsManagerProvider)
        .getDanmakuVisible();

    // 1. Downloaded danmaku file next to the video.
    if (widget.danmakuFile?.isNotEmpty == true) {
      final list = await _readDanmakuFile(widget.danmakuFile!);
      if (!mounted) return;
      if (list != null && list.isNotEmpty) {
        _danmakuAvailable = controller.loadLocalDanmaku(list);
        controller.setVisibility(savedVisible && _danmakuAvailable);
        setState(() {});
        return;
      }
    }

    // 2. Local cache from a previous playback of the same work.
    if (widget.itemGuid?.isNotEmpty == true) {
      final cacheStore = ref.read(danmakuCacheStoreProvider);
      final cached = await cacheStore.load(widget.itemGuid!);
      if (!mounted) return;
      if (cached != null && cached.isNotEmpty) {
        _danmakuAvailable = controller.loadLocalDanmaku(cached);
        controller.setVisibility(savedVisible && _danmakuAvailable);
        setState(() {});
        return;
      }
    }

    // 3. FlyNarwhal server fallback.
    final request = _parseDanmakuRequest();
    final settings = ref.read(settingsProvider);
    if (settings.isFlyNarwhalServerAvailable &&
        !ref.read(legacyAuthRestrictedProvider) &&
        request != null) {
      final capabilities = await probeFlyNarwhalServerCapabilities(ref);
      if (!mounted) return;
      final loaded = await controller.loadDanmaku(
        request,
        allowLegacyKeyFallback: !capabilities.supportsModernContract,
      );
      if (!mounted) return;
      _danmakuAvailable = loaded;
      controller.setVisibility(savedVisible && loaded);
      setState(() {});
      return;
    }

    // 4. No danmaku anywhere: force the switch off and keep it disabled.
    _danmakuAvailable = false;
    controller.clear();
    controller.setVisibility(false);
    if (mounted) setState(() {});
  }

  void _toggleDanmaku() {
    if (!_danmakuAvailable) {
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
    ref.read(danmakuControllerProvider.notifier).setUserVisibility(
      !ref.read(danmakuControllerProvider).isVisible,
    );
  }

  // ------------------------------------------------------------ tracks

  void _applyAudioTrack(String id) {
    final player = _player;
    if (player == null) return;
    _selectedAudioId = id;
    if (mounted) setState(() {});
    final track = id == 'auto'
        ? AudioTrack.auto()
        : id == 'no'
            ? AudioTrack.no()
            : _embeddedAudioTracks.where((t) => t.id == id).firstOrNull;
    if (track != null) {
      unawaited(player.setAudioTrack(track));
    }
  }

  void _applySubtitleTrack(String id) {
    final player = _player;
    if (player == null) return;
    _selectedSubtitleId = id;
    if (mounted) setState(() {});
    final track = id == 'no'
        ? SubtitleTrack.no()
        : _embeddedSubtitleTracks.where((t) => t.id == id).firstOrNull;
    if (track != null) {
      unawaited(player.setSubtitleTrack(track));
    }
  }

  String _trackLabel(String? title, String? language, String id) {
    final parts = <String>[
      if (language != null && language.isNotEmpty) language,
      if (title != null && title.isNotEmpty && title != language) title,
    ];
    return parts.isEmpty ? id : parts.join(' · ');
  }

  // ------------------------------------------------------------ controls

  void _togglePlayPause() {
    final player = _player;
    if (player == null || !_isInitialized) return;
    if (player.state.playing) {
      unawaited(player.pause());
    } else {
      unawaited(player.play());
    }
  }

  void _seek(double progress) {
    final player = _player;
    if (player == null || _durationMs <= 0) return;
    final target = (progress.clamp(0.0, 1.0) * _durationMs).round();
    unawaited(player.seek(Duration(milliseconds: target)));
  }

  void _setVolume(double volume) {
    setState(() => _volume = volume);
    _player?.setVolume(uiVolumeToMpvVolume(volume));
    ref.read(playerSettingsManagerProvider).setVolume(volume);
  }

  Future<void> _toggleFullscreen() async {
    if (!_isDesktop) return;
    try {
      final fullscreen = await _fullscreenController.toggle();
      if (mounted) setState(() => _isFullscreen = fullscreen);
    } catch (error, stackTrace) {
      AppTalker.error(
        'LocalPlayer',
        error: error,
        stackTrace: stackTrace,
        message: 'toggle fullscreen failed',
      );
    }
  }

  Future<void> _syncFullscreenState() async {
    final fullscreen = await _fullscreenController.syncState();
    if (mounted) setState(() => _isFullscreen = fullscreen);
  }

  Future<void> _handleBack() async {
    if (_isFullscreen) {
      await _fullscreenController.exitForRouteLeave(keepFullscreen: false);
    }
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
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

  @override
  void onWindowEnterFullScreen() {
    if (!mounted) return;
    setState(() => _isFullscreen = true);
  }

  @override
  void onWindowLeaveFullScreen() {
    if (!mounted) return;
    setState(() => _isFullscreen = false);
  }

  // ------------------------------------------------------------ build

  bool get _needsTrafficLightInset =>
      _isDesktop &&
      defaultTargetPlatform == TargetPlatform.macOS &&
      !_isFullscreen;

  @override
  Widget build(BuildContext context) {
    final danmakuState = ref.watch(danmakuControllerProvider);
    final playerFontFamily = AppFonts.primaryFor(
      ref.watch(settingsProvider.select((s) => s.language)),
    );

    return Focus(
      focusNode: _playerFocusNode,
      onKeyEvent: _handleKeyEvent,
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
              if (!_isPipModeLike) unawaited(_toggleFullscreen());
            },
            child: Container(
              key: const ValueKey('local-video'),
              color: Colors.black,
              child: _isInitialized && _videoController != null
                  ? Video(
                      controller: _videoController!,
                      controls: NoVideoControls,
                      fit: BoxFit.contain,
                    )
                  : const SizedBox.expand(),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: ValueListenableBuilder<Duration>(
                valueListenable: _position,
                builder: (context, position, _) {
                  if (!_isInitialized) return const SizedBox.shrink();
                  return PlayerDanmakuOverlay(
                    danmakuList: danmakuState.danmakuList,
                    position: position,
                    isPlaying: _isPlaying && !_isLoading,
                    playbackRate: 1.0,
                    isVisible: danmakuState.isVisible && _danmakuAvailable,
                    settings: danmakuState.settings,
                    loadStatus: danmakuState.loadStatus,
                    resetGeneration: 0,
                    fontFamily: playerFontFamily,
                  );
                },
              ),
            ),
          ),
          if (_isLoading || (_isInitialized && _isBuffering))
            const Center(
              key: ValueKey('local-loading'),
              child: AppLoadingProgressRing(),
            ),
          if (!_isLoading && _errorMessage != null)
            Center(
              child: Container(
                key: const ValueKey('local-error'),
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
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      onPressed: () => unawaited(_openFile()),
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
          // Always-visible chrome: top bar + bottom control bar.
          if (!_isLoading && _errorMessage == null) ...[
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _buildTopBar(),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: _buildBottomBar(danmakuState),
            ),
          ],
        ],
      ),
    );
  }

  // The local player has no PiP mode; kept as a constant so the gesture
  // handler reads naturally.
  bool get _isPipModeLike => false;

  Widget _buildTopBar() {
    final leftInset = _needsTrafficLightInset ? 72.0 : 0.0;
    final topPadding = _needsTrafficLightInset ? 12.0 : 6.0;
    final title = p.basenameWithoutExtension(widget.path);

    return Container(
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
      child: SafeArea(
        child: SizedBox(
          height: (_needsTrafficLightInset ? 42.0 : 36.0) + topPadding,
          child: Stack(
            children: [
              const Positioned.fill(
                child: DragToMoveArea(child: SizedBox.expand()),
              ),
              Positioned(
                top: topPadding,
                left: 16,
                right: 16,
                height: _needsTrafficLightInset ? 30.0 : 36.0,
                child: Row(
                  children: [
                    SizedBox(width: leftInset),
                    PlayerActionButton.icon(
                      key: const ValueKey('local-back-button'),
                      iconData: FluentIcons.back,
                      onPressed: () => unawaited(_handleBack()),
                      tooltip: _l10n.playerBack,
                      size: _needsTrafficLightInset ? 30 : 34,
                      iconSize: _needsTrafficLightInset ? 15 : 18,
                      borderRadius: BorderRadius.circular(
                        _needsTrafficLightInset ? 15 : 17,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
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
                    const PlayerWindowCaptionControls(
                      keyPrefix: 'local-window',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar(DanmakuState danmakuState) {
    return Container(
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
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              VideoPlayerProgressBar(
                currentPosition: _positionMs,
                totalDuration: _durationMs,
                onSeek: _seek,
                segments: const [],
                thumbnailResolver: null,
              ),
              Row(
                children: [
                  PlayerActionButton.svg(
                    key: const ValueKey('local-play-pause'),
                    svgAssetPath: _isPlaying
                        ? 'assets/images/pause.svg'
                        : 'assets/images/play.svg',
                    onPressed: _togglePlayPause,
                    tooltip: _isPlaying ? _l10n.playerPause : _l10n.playerPlay,
                    size: 34,
                    iconSize: 24,
                  ),
                  const SizedBox(width: 12),
                  _TrackButton(
                    key: const ValueKey('local-audio-button'),
                    label: _l10n.localPlayerAudio,
                    options: [
                      _TrackMenuOption(
                        id: 'auto',
                        label: _l10n.localPlayerTrackAuto,
                        selected: _selectedAudioId == null ||
                            _selectedAudioId == 'auto',
                      ),
                      ..._embeddedAudioTracks.map(
                        (track) => _TrackMenuOption(
                          id: track.id,
                          label: _trackLabel(
                            track.title,
                            track.language,
                            track.id,
                          ),
                          selected: _selectedAudioId == track.id,
                        ),
                      ),
                    ],
                    onSelected: _applyAudioTrack,
                  ),
                  const SizedBox(width: 8),
                  _TrackButton(
                    key: const ValueKey('local-subtitle-button'),
                    label: _l10n.localPlayerSubtitle,
                    options: [
                      _TrackMenuOption(
                        id: 'no',
                        label: _l10n.localPlayerTrackOff,
                        selected: _selectedSubtitleId == null ||
                            _selectedSubtitleId == 'no',
                      ),
                      ..._embeddedSubtitleTracks.map(
                        (track) => _TrackMenuOption(
                          id: track.id,
                          label: _trackLabel(
                            track.title,
                            track.language,
                            track.id,
                          ),
                          selected: _selectedSubtitleId == track.id,
                        ),
                      ),
                    ],
                    onSelected: _applySubtitleTrack,
                  ),
                  const Spacer(),
                  PlayerActionButton.svg(
                    key: const ValueKey('local-danmaku-toggle'),
                    svgAssetPath: danmakuState.isVisible && _danmakuAvailable
                        ? 'assets/images/danmu_open.svg'
                        : 'assets/images/danmu_close.svg',
                    onPressed: _danmakuAvailable ? _toggleDanmaku : null,
                    tooltip: danmakuState.isVisible && _danmakuAvailable
                        ? _l10n.playerDanmakuClose
                        : _l10n.playerDanmakuOpen,
                    size: 30,
                    iconSize: 22,
                  ),
                  const SizedBox(width: 8),
                  VolumeControl(
                    key: const ValueKey('local-volume-control'),
                    volume: _volume,
                    onVolumeChange: _setVolume,
                  ),
                  const SizedBox(width: 8),
                  FullScreenControl(
                    key: const ValueKey('local-fullscreen'),
                    isFullScreen: _isFullscreen,
                    onClick: () => unawaited(_toggleFullscreen()),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackMenuOption {
  const _TrackMenuOption({
    required this.id,
    required this.label,
    required this.selected,
  });
  final String id;
  final String label;
  final bool selected;
}

class _TrackButton extends StatefulWidget {
  const _TrackButton({
    super.key,
    required this.label,
    required this.options,
    required this.onSelected,
  });
  final String label;
  final List<_TrackMenuOption> options;
  final ValueChanged<String> onSelected;

  @override
  State<_TrackButton> createState() => _TrackButtonState();
}

class _TrackButtonState extends State<_TrackButton> {
  final _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FlyoutTarget(
      controller: _controller,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => _controller.showFlyout<void>(
            placementMode: FlyoutPlacementMode.topCenter,
            builder: (menu) => FlyoutContent(
              padding: const EdgeInsets.all(4),
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              child: SizedBox(
                width: 200,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final option in widget.options)
                      Button(
                        key: ValueKey('local-track-${option.id}'),
                        onPressed: () {
                          Navigator.of(menu).pop();
                          widget.onSelected(option.id);
                        },
                        style: ButtonStyle(
                          backgroundColor: WidgetStatePropertyAll(
                            option.selected
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                option.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (option.selected)
                              const Icon(FluentIcons.check_mark, size: 12),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: g2Decoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              widget.label,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ),
      ),
    );
  }
}
