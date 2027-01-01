import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../../core/utils/log/app_talker.dart';

/// Intent captured when the player begins opening a media source.
@immutable
class PlaybackCompositionMediaRequest {
  /// Player-side request token (the existing `_loadRequestToken`).
  final int requestToken;

  /// True when the caller has not asked to play the media yet (initial load,
  /// pause-for-first-frame flow).
  final bool openPaused;

  const PlaybackCompositionMediaRequest({
    required this.requestToken,
    this.openPaused = false,
  });
}

/// App-level lifecycle tracking over the media_kit_video
/// [NativeCompositionController].
///
/// The plugin controller owns the wire protocol (media generations, timeline
/// generations, command revisions, first-frame attribution and status). This
/// session only remembers the app's request context (`requestToken`,
/// `openPaused`) and decides whether playback may resume after a first frame.
class PlaybackCompositionSession {
  PlaybackCompositionSession({
    required this.controller,
    this.firstFrameTimeout = const Duration(seconds: 20),
  }) {
    controller.status.addListener(_onStatusChanged);
  }

  /// The plugin-owned composition controller for this player session.
  final NativeCompositionController controller;

  /// How long [waitForFirstFrame] waits before treating the generation as
  /// superseded/cancelled and reporting a diagnostic. Network opens can be
  /// slow, so this is intentionally generous; it only prevents a stuck spin.
  final Duration firstFrameTimeout;

  final StreamController<PlaybackCompositionSessionEvent> _events =
      StreamController<PlaybackCompositionSessionEvent>.broadcast();

  Stream<PlaybackCompositionSessionEvent> get events => _events.stream;

  int _currentMediaGeneration = 0;
  int? _currentRequestToken;
  bool _currentOpenPaused = false;
  bool _disposed = false;
  int _timelineGeneration = 0;

  String get hostId => controller.hostId;

  int get mediaGeneration => _currentMediaGeneration;

  int? get requestToken => _currentRequestToken;

  int get timelineGeneration => _timelineGeneration;

  CompositionStatus get status => controller.status.value;

  /// Resolves when the native host has attached its context (`nativeReady`)
  /// or fallen back to the texture path (`textureReady` / `failed`). This is
  /// *not* the first frame; it gates whether the native first-frame wait can
  /// be used at all.
  Future<ReadyResult> get ready => controller.ready;

  /// Whether the host has reported a native-ready outcome so far.
  bool get isHostNativeReady => controller.status.value.nativeReady;

  /// True once the plugin controller settled on the texture path.
  bool get isTextureFallback => controller.isTextureFallback;

  /// Waits for [controller.ready] bounded by [readyTimeout]; returns the
  /// result, or a failed result on timeout.
  Future<ReadyResult> waitForReady({
    Duration readyTimeout = const Duration(seconds: 3),
  }) async {
    try {
      return await controller.ready.timeout(readyTimeout);
    } on TimeoutException {
      return const ReadyResult(
        NativeCompositionReadyOutcome.failed,
        reason: 'readyTimeout',
      );
    }
  }

  /// Starts a new media generation. Always clears first-frame waiters; the
  /// previous generation's pending [waitForFirstFrame] completes superseded.
  int beginMedia(PlaybackCompositionMediaRequest request) {
    if (_disposed) return _currentMediaGeneration;
    _currentRequestToken = request.requestToken;
    _currentOpenPaused = request.openPaused;
    _timelineGeneration = 0;
    final generation = controller.beginMedia(request.requestToken);
    _currentMediaGeneration = generation;
    return generation;
  }

  /// Waits for the first frame of the current media generation.
  ///
  /// Returns the generation's result (submitted/superseded/failed/cancelled).
  Future<PlaybackCompositionSessionResult> waitForFirstFrame(
    int generation,
  ) async {
    final result = await controller
        .firstFrame(generation)
        .timeout(
          firstFrameTimeout,
          onTimeout: () => const FirstFrameResult(
            outcome: NativeCompositionFirstFrameOutcome.cancelled,
            reason: 'firstFrameTimeout',
          ),
        );
    final isCurrent = !_disposed && generation == _currentMediaGeneration;
    final outcome = PlaybackCompositionSessionResult(
      generation: generation,
      firstFrame: result,
      isCurrentGeneration: isCurrent,
      wasOpenedPaused: _currentOpenPaused,
    );
    if (!_events.isClosed) {
      _events.add(PlaybackCompositionSessionEvent(outcome));
    }
    return outcome;
  }

  /// Whether playback should be resumed after [outcome].
  ///
  /// A paused decoder may need playback to advance before it submits a frame.
  bool shouldResumeAfterFirstFrame(PlaybackCompositionSessionResult outcome) {
    return outcome.wasOpenedPaused &&
        isCurrentGeneration(outcome.generation) &&
        outcome.canRevealSurface;
  }

  /// Whether the current wait is still active for [generation].
  bool isCurrentGeneration(int generation) =>
      !_disposed && generation == _currentMediaGeneration;

  /// Resets the timeline after a seek or media switch and bumps a local
  /// generation that callers mix into their own state keys.
  int resetTimeline(String reason, {required int targetUs}) {
    if (_disposed) return _timelineGeneration;
    final ack = controller.resetTimeline(reason, targetUs: targetUs);
    if (ack == NativeCompositionAck.accepted) {
      _timelineGeneration++;
    }
    return _timelineGeneration;
  }

  void _onStatusChanged() {
    if (_disposed) return;
    final current = controller.status.value;
    if (!_events.isClosed) {
      _events.add(PlaybackCompositionSessionEvent(null, status: current));
    }
    if (current.state == NativeCompositionState.unavailable) {
      AppTalker.warning(
        'Player',
        'native composition unavailable: '
            '${current.fallbackReason ?? 'unknown'}',
      );
    }
  }

  Future<void>? _disposeFuture;

  /// Idempotent: concurrent callers (page dispose and the player release
  /// hook) share the same in-flight future so the Player never disposes while
  /// the binding is still draining.
  Future<void> dispose() {
    return _disposeFuture ??= _dispose();
  }

  Future<void> _dispose() async {
    _disposed = true;
    controller.status.removeListener(_onStatusChanged);
    await controller.dispose();
    await _events.close();
  }
}

/// One first-frame outcome plus the context needed to decide what to do next.
@immutable
class PlaybackCompositionSessionResult {
  final int generation;
  final FirstFrameResult firstFrame;
  final bool isCurrentGeneration;
  final bool wasOpenedPaused;

  // The native host keeps its own cover until submission. A Dart deadline
  // must not leave a second, permanent cover over a late native frame.
  bool get canRevealSurface =>
      isCurrentGeneration &&
      (firstFrame.outcome == NativeCompositionFirstFrameOutcome.submitted ||
          (firstFrame.outcome == NativeCompositionFirstFrameOutcome.cancelled &&
              firstFrame.reason == 'firstFrameTimeout'));

  const PlaybackCompositionSessionResult({
    required this.generation,
    required this.firstFrame,
    required this.isCurrentGeneration,
    required this.wasOpenedPaused,
  });
}

/// Event published when a first-frame outcome resolves or the host status
/// changes.
@immutable
class PlaybackCompositionSessionEvent {
  final PlaybackCompositionSessionResult? result;
  final CompositionStatus? status;

  const PlaybackCompositionSessionEvent(this.result, {this.status});
}
