import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/player_seek_origin.dart';
import '../models/player_skip_action.dart';
import '../models/resolved_skip_segments.dart';
import 'intro_skip_state.dart';

typedef SkipTimerFactory = Timer Function(
  Duration duration,
  void Function() callback,
);

class IntroSkipController extends StateNotifier<IntroSkipState> {
  IntroSkipController({
    SkipTimerFactory timerFactory = _defaultTimerFactory,
  })  : _timerFactory = timerFactory,
        super(IntroSkipState.initial());

  static const Duration introUndoDuration = Duration(seconds: 5);
  static const Duration outroCountdownDuration = Duration(seconds: 5);
  static const Duration nextEpisodeWaitTimeout = Duration(seconds: 5);
  static const int introConfirmationToleranceMilliseconds = 200;
  static const int contentAfterCreditsToleranceMilliseconds = 1000;
  // A playhead this close to a segment boundary counts as "at the boundary",
  // not "inside" the segment. The skip-settings shortcut that sets the intro
  // end (or credits start) to the current time lands the playhead within one
  // second of the new boundary by construction; treating that as "inside"
  // would fire a sub-second auto-skip plus undo prompt right after the tap.
  static const int segmentBoundaryToleranceMilliseconds = 1000;

  final SkipTimerFactory _timerFactory;
  final StreamController<PlayerSkipAction> _actionsController =
      StreamController<PlayerSkipAction>.broadcast();
  Timer? _introUndoTimer;
  Timer? _outroCountdownTimer;
  bool _isDisposed = false;

  Stream<PlayerSkipAction> get actions => _actionsController.stream;

  void dispatch(PlayerSkipEvent event) {
    if (_isDisposed && event is! SessionDisposed) {
      return;
    }

    switch (event) {
      case EpisodeSessionStarted():
        _startEpisodeSession(event);
      case MediaOpened():
        state = state.copyWith(mediaOpened: true);
      case PositionChanged():
        _handlePositionChanged(event.positionMilliseconds);
      case DurationChanged():
        state = state.copyWith(
          durationMilliseconds: event.durationMilliseconds,
        );
      case PlayingChanged():
        _handlePlayingChanged(event.isPlaying);
      case UserSeekStarted():
        state = state.copyWith(isUserSeeking: true);
      case UserSeekCompleted():
        state = state.copyWith(
          isUserSeeking: false,
          hasUserSeekedThisSession: true,
          shouldResetPositionBaseline: true,
        );
      case SegmentsChanged():
        state = state.copyWith(
          segments: event.segments,
          durationMilliseconds: event.segments.durationMilliseconds,
        );
        _applySegmentsToCurrentPosition();
      case IntroUndoRequested():
        _undoIntro();
      case OutroCancelRequested():
        _cancelOutro();
      case PlaybackCompleted():
        _completePlayback();
      case IntroUndoTicked():
        _tickIntroUndo(event.sessionGeneration);
      case OutroCountdownTicked():
        _tickOutroCountdown(event.sessionGeneration);
      case NextEpisodeLoadChanged():
        state = state.copyWith(nextEpisodeLoadPhase: event.phase);
      case AutoPlayChanged():
        state = state.copyWith(isAutoPlayEnabled: event.isEnabled);
      case NextEpisodeWaitCompleted():
        _completeNextEpisodeWait(event);
      case FeatureDisabled():
        _disableFeature();
      case SessionDisposed():
        _disposeSession();
    }
  }

  void _startEpisodeSession(EpisodeSessionStarted event) {
    _cancelTimers();
    final nextGeneration = state.sessionGeneration + 1;
    state = IntroSkipState.initial().copyWith(
      sessionGeneration: nextGeneration,
      episodeGuid: event.episodeGuid,
      effectiveStartPositionMilliseconds:
          event.effectiveStartPositionMilliseconds,
      currentPositionMilliseconds: event.effectiveStartPositionMilliseconds,
      durationMilliseconds: event.segments.durationMilliseconds,
      segments: event.segments,
      isAutoPlayEnabled: event.isAutoPlayEnabled,
      nextEpisodeLoadPhase: event.nextEpisodeLoadPhase,
    );
  }

  /// Re-evaluate the resolved segments against the current playhead when they
  /// change mid-session (e.g. the user manually edits skip intro/outro while
  /// playing). The natural-crossing detection in [_handlePositionChanged] only
  /// fires when playback crosses a boundary, so a manual edit that lands the
  /// playhead inside a segment would otherwise never apply until the next
  /// episode or replay. This makes an edit take effect immediately: if the
  /// current position is inside the intro, skip to its end; if inside the
  /// credits, show the outro prompt. Positions within
  /// [segmentBoundaryToleranceMilliseconds] of the intro end or credits start
  /// are exempt — the skip-settings shortcuts that set a boundary to the
  /// current time park the playhead there by construction, and firing an
  /// immediate skip for them would undo the user's own edit.
  void _applySegmentsToCurrentPosition() {
    final position = state.currentPositionMilliseconds;
    final isNaturalPlayback =
        state.mediaOpened && state.isPlaying && !state.isUserSeeking;
    if (!isNaturalPlayback || state.isPlaybackEndVisible) {
      return;
    }

    // Intro role: jump to the end of the segment when the playhead sits in it.
    final introRole = _introRoleSegmentContaining(position);
    if (introRole != null &&
        // A manual intro fallback must not be applied here. This hook runs the
        // moment segments change — which, at session start, is before the
        // server's analysis has reported the real intro — and the manual
        // duration is usually far longer, so jumping to its end would overshoot
        // the real intro. The manual segment still skips via a genuine crossing.
        introRole.source != SkipSegmentSource.manual &&
        // Never auto-skip a segment this session already started at or past —
        // it was already watched. Mirrors the guard in [_crossedIntroRoleSegment].
        // Without it, a resume from past the intro (or an HLS/cloud reload that
        // transiently reports a position back inside the already-watched intro)
        // re-fires the skip: the undo prompt appears for a split second and is
        // then wiped by the reload's session dispose, so the user sees the intro
        // jump with no undo prompt.
        state.effectiveStartPositionMilliseconds < introRole.endMilliseconds &&
        state.pendingIntroSegment == null &&
        state.lastSkippedIntroSegment == null &&
        !state.isIntroUndoVisible &&
        !state.isOutroPromptVisible &&
        !_hasActiveIntroSuppression(position) &&
        introRole.endMilliseconds - position >
            segmentBoundaryToleranceMilliseconds) {
      _triggerIntro(introRole);
      return;
    }

    // Outro role: show the countdown prompt when the playhead sits in it.
    final outroRole = _outroRoleSegmentContaining(position);
    if (outroRole != null &&
        !state.isOutroCancelled &&
        !state.isOutroPromptVisible &&
        state.pendingIntroSegment == null &&
        !state.isIntroUndoVisible &&
        !_hasActiveIntroSuppression(position) &&
        position - outroRole.startMilliseconds >
            segmentBoundaryToleranceMilliseconds) {
      _triggerOutro(outroRole);
    }
  }

  void _handlePositionChanged(int positionMilliseconds) {
    final previousPosition = state.previousMonitoredPositionMilliseconds;
    final isBaselineOnly = state.shouldResetPositionBaseline;
    var nextState = state.copyWith(
      currentPositionMilliseconds: positionMilliseconds,
      previousMonitoredPositionMilliseconds: positionMilliseconds,
      shouldResetPositionBaseline: false,
    );

    final pendingIntro = nextState.pendingIntroSegment;
    if (pendingIntro != null &&
        positionMilliseconds >=
            pendingIntro.endMilliseconds -
                introConfirmationToleranceMilliseconds) {
      nextState = nextState.copyWith(
        pendingIntroSegment: null,
        lastSkippedIntroSegment: pendingIntro,
        isIntroUndoVisible: true,
        introUndoRemainingSeconds: introUndoDuration.inSeconds,
      );
      state = nextState;
      _scheduleIntroUndoTick();
      return;
    }

    final suppressionEnd = nextState.introSuppressedUntilMilliseconds;
    if (suppressionEnd != null && positionMilliseconds >= suppressionEnd) {
      nextState = nextState.copyWith(
        introSuppressedUntilMilliseconds: null,
      );
    }

    nextState = _updateOutroRangeExit(nextState, positionMilliseconds);
    state = nextState;
    if (isBaselineOnly) {
      return;
    }

    final isNaturalPlayback = state.mediaOpened &&
        state.isPlaying &&
        !state.isUserSeeking &&
        (previousPosition == null || positionMilliseconds >= previousPosition);
    if (!isNaturalPlayback) {
      return;
    }

    final crossingIntro = _crossedIntroRoleSegment(
      previousPosition,
      positionMilliseconds,
    );
    if (crossingIntro != null) {
      _triggerIntro(crossingIntro);
      return;
    }
    final crossingOutro = _crossedOutroRoleSegment(
      previousPosition,
      positionMilliseconds,
    );
    if (crossingOutro != null) {
      _triggerOutro(crossingOutro);
    }
  }

  IntroSkipState _updateOutroRangeExit(
    IntroSkipState currentState,
    int positionMilliseconds,
  ) {
    final active = currentState.activeOutroSegment;
    final outroSegments = currentState.segments.outroRoleSegments;
    if (outroSegments.isEmpty || active == null) {
      if (currentState.isOutroPromptVisible) {
        _outroCountdownTimer?.cancel();
      }
      return currentState.copyWith(
        isOutroPromptVisible: false,
        outroRemainingSeconds: 0,
        isOutroCancelled: false,
        activeOutroSegment: null,
      );
    }

    final isBeforeSegment = positionMilliseconds < active.startMilliseconds;
    final isAfterSegment = positionMilliseconds >= active.endMilliseconds;
    if (!isBeforeSegment && !isAfterSegment) {
      return currentState;
    }
    _outroCountdownTimer?.cancel();
    return currentState.copyWith(
      isOutroPromptVisible: false,
      outroRemainingSeconds: 0,
      isOutroCancelled: isBeforeSegment ? false : currentState.isOutroCancelled,
    );
  }

  /// First intro-role segment whose start boundary was just crossed by natural
  /// playback (or the very first position report of the session).
  ResolvedSkipSegment? _crossedIntroRoleSegment(
    int? previousPosition,
    int currentPosition,
  ) {
    if (state.pendingIntroSegment != null ||
        state.lastSkippedIntroSegment != null ||
        state.isIntroUndoVisible ||
        state.isOutroPromptVisible ||
        state.introSuppressedUntilMilliseconds != null) {
      return null;
    }
    for (final segment in state.segments.introRoleSegments) {
      if (!segment.segment.contains(currentPosition)) {
        continue;
      }
      // If this session resumed at or past the segment end, the segment was
      // already watched — never auto-skip it again. Without this guard, a
      // quality switch that reopens an HLS stream transiently reports
      // position ~0 (the mpv `start` property is ignored for HLS until the
      // correction seek applies), and the crossing detection below mistakes
      // that 0->small jump for natural playback crossing the segment start.
      if (state.effectiveStartPositionMilliseconds >=
          segment.endMilliseconds) {
        continue;
      }
      // A segment whose start is at or before the session's start position is
      // entered without a boundary crossing: the playhead sits inside it from
      // the very first report (an intro starting at 0), so `prev <= start`
      // below can never hold. Treat natural forward progress inside it as the
      // crossing instead — but only until the user's first manual seek, so a
      // seek back into the intro to rewatch it does not re-trigger the skip.
      if (!state.hasUserSeekedThisSession &&
          state.effectiveStartPositionMilliseconds <=
              segment.startMilliseconds) {
        return segment;
      }
      if (previousPosition == null) {
        // The session's very first position report is treated as a crossing so
        // a resume that lands inside the intro still skips. Only trust a
        // server-analyzed segment here: the manual intro fallback is resolved
        // the instant the session starts, while the smart analysis result
        // arrives a moment later and is usually far shorter, so acting on the
        // manual value would carry the playhead well past the real intro. The
        // manual segment still skips — just via a genuine crossing below,
        // once playback actually enters it.
        if (segment.source == SkipSegmentSource.manual) {
          continue;
        }
        return segment;
      }
      if (previousPosition <= segment.startMilliseconds &&
          currentPosition >= segment.startMilliseconds) {
        return segment;
      }
    }
    return null;
  }

  ResolvedSkipSegment? _crossedOutroRoleSegment(
    int? previousPosition,
    int currentPosition,
  ) {
    if (previousPosition == null ||
        state.isOutroCancelled ||
        state.isOutroPromptVisible ||
        state.isPlaybackEndVisible ||
        state.pendingIntroSegment != null ||
        state.isIntroUndoVisible ||
        _hasActiveIntroSuppression(currentPosition)) {
      return null;
    }
    for (final segment in state.segments.outroRoleSegments) {
      if (!segment.segment.contains(currentPosition)) {
        continue;
      }
      if (previousPosition < segment.startMilliseconds &&
          currentPosition >= segment.startMilliseconds) {
        return segment;
      }
    }
    return null;
  }

  ResolvedSkipSegment? _introRoleSegmentContaining(int position) {
    for (final segment in state.segments.introRoleSegments) {
      if (segment.segment.contains(position)) {
        return segment;
      }
    }
    return null;
  }

  ResolvedSkipSegment? _outroRoleSegmentContaining(int position) {
    for (final segment in state.segments.outroRoleSegments) {
      if (segment.segment.contains(position)) {
        return segment;
      }
    }
    return null;
  }

  bool _hasActiveIntroSuppression(int currentPosition) {
    final suppressionEnd = state.introSuppressedUntilMilliseconds;
    return suppressionEnd != null && currentPosition < suppressionEnd;
  }

  void _triggerIntro(ResolvedSkipSegment intro) {
    state = state.copyWith(pendingIntroSegment: intro);
    _emitAction(
      SeekTo(
        sessionGeneration: state.sessionGeneration,
        milliseconds: intro.endMilliseconds,
        origin: PlayerSeekOrigin.introAutoSkip,
      ),
    );
  }

  void _undoIntro() {
    final skippedIntro = state.lastSkippedIntroSegment;
    if (!state.isIntroUndoVisible || skippedIntro == null) {
      return;
    }
    // Restore the resumed position when the auto-skip jumped over it
    // (start position before the segment end); otherwise fall back to the
    // segment start for a fresh play or a resume already past the segment.
    final startPosition = state.effectiveStartPositionMilliseconds;
    final undoTarget =
        startPosition > 0 && startPosition < skippedIntro.endMilliseconds
            ? startPosition
            : skippedIntro.startMilliseconds;
    _introUndoTimer?.cancel();
    state = state.copyWith(
      isIntroUndoVisible: false,
      introUndoRemainingSeconds: 0,
      introSuppressedUntilMilliseconds: skippedIntro.endMilliseconds,
      lastSkippedIntroSegment: null,
    );
    _emitAction(
      SeekTo(
        sessionGeneration: state.sessionGeneration,
        milliseconds: undoTarget,
        origin: PlayerSeekOrigin.introUndo,
      ),
    );
  }

  void _triggerOutro(ResolvedSkipSegment outro) {
    state = state.copyWith(
      isOutroPromptVisible: true,
      outroRemainingSeconds: outroCountdownDuration.inSeconds,
      activeOutroSegment: outro,
    );
    _scheduleOutroCountdownTick();
  }

  void _cancelOutro() {
    if (!state.isOutroPromptVisible) {
      return;
    }
    _outroCountdownTimer?.cancel();
    state = state.copyWith(
      isOutroPromptVisible: false,
      outroRemainingSeconds: 0,
      isOutroCancelled: true,
    );
  }

  void _handlePlayingChanged(bool isPlaying) {
    state = state.copyWith(isPlaying: isPlaying);
    if (!state.isOutroPromptVisible) {
      return;
    }
    if (isPlaying) {
      _scheduleOutroCountdownTick();
    } else {
      _outroCountdownTimer?.cancel();
    }
  }

  void _tickIntroUndo(int sessionGeneration) {
    if (sessionGeneration != state.sessionGeneration ||
        !state.isIntroUndoVisible) {
      return;
    }
    final remainingSeconds = state.introUndoRemainingSeconds - 1;
    if (remainingSeconds <= 0) {
      state = state.copyWith(
        isIntroUndoVisible: false,
        introUndoRemainingSeconds: 0,
        lastSkippedIntroSegment: null,
      );
      return;
    }
    state = state.copyWith(introUndoRemainingSeconds: remainingSeconds);
    _scheduleIntroUndoTick();
  }

  void _tickOutroCountdown(int sessionGeneration) {
    if (sessionGeneration != state.sessionGeneration ||
        !state.isOutroPromptVisible ||
        !state.isPlaying) {
      return;
    }
    final remainingSeconds = state.outroRemainingSeconds - 1;
    if (remainingSeconds <= 0) {
      state = state.copyWith(
        isOutroPromptVisible: false,
        outroRemainingSeconds: 0,
      );
      _decideOutroCompletion();
      return;
    }
    state = state.copyWith(outroRemainingSeconds: remainingSeconds);
    _scheduleOutroCountdownTick();
  }

  void _decideOutroCompletion() {
    final outro = state.activeOutroSegment;
    if (outro == null) {
      return;
    }
    final durationMilliseconds =
        state.durationMilliseconds ?? state.segments.durationMilliseconds;
    final hasContentAfterCredits = durationMilliseconds == null ||
        outro.endMilliseconds <
            durationMilliseconds - contentAfterCreditsToleranceMilliseconds;
    if (!state.isAutoPlayEnabled || hasContentAfterCredits) {
      _emitOutroSeek(outro.endMilliseconds);
      return;
    }
    _decideNextEpisode(
      PendingCompletionDecision.outroCountdown,
      durationMilliseconds: durationMilliseconds,
    );
  }

  void _completePlayback() {
    _outroCountdownTimer?.cancel();
    state = state.copyWith(
      isOutroPromptVisible: false,
      outroRemainingSeconds: 0,
      activeOutroSegment: null,
    );
    if (!state.isAutoPlayEnabled) {
      _showPlaybackEnd();
      return;
    }
    _decideNextEpisode(PendingCompletionDecision.playbackCompleted);
  }

  void _decideNextEpisode(
    PendingCompletionDecision decision, {
    int? durationMilliseconds,
  }) {
    switch (state.nextEpisodeLoadPhase) {
      case NextEpisodeLoadPhase.available:
        state = state.copyWith(pendingCompletionDecision: null);
        _emitAction(
          PlayNextEpisode(sessionGeneration: state.sessionGeneration),
        );
      case NextEpisodeLoadPhase.loading:
      case NextEpisodeLoadPhase.idle:
        state = state.copyWith(pendingCompletionDecision: decision);
        _emitAction(
          AwaitNextEpisode(
            sessionGeneration: state.sessionGeneration,
            timeout: nextEpisodeWaitTimeout,
          ),
        );
      case NextEpisodeLoadPhase.unavailable:
      case NextEpisodeLoadPhase.failed:
        state = state.copyWith(pendingCompletionDecision: null);
        if (decision == PendingCompletionDecision.outroCountdown) {
          _finishAtMediaEnd(durationMilliseconds);
        } else {
          _showPlaybackEnd();
        }
    }
  }

  void _completeNextEpisodeWait(NextEpisodeWaitCompleted event) {
    if (event.sessionGeneration != state.sessionGeneration ||
        state.pendingCompletionDecision == null) {
      return;
    }
    final decision = state.pendingCompletionDecision!;
    state = state.copyWith(
      nextEpisodeLoadPhase: event.phase,
      pendingCompletionDecision: null,
    );
    if (event.phase == NextEpisodeLoadPhase.available) {
      _emitAction(PlayNextEpisode(sessionGeneration: state.sessionGeneration));
      return;
    }
    if (decision == PendingCompletionDecision.outroCountdown) {
      _finishAtMediaEnd(state.durationMilliseconds);
    } else {
      _showPlaybackEnd();
    }
  }

  void _finishAtMediaEnd(int? durationMilliseconds) {
    final mediaEnd = durationMilliseconds ?? state.currentPositionMilliseconds;
    _emitOutroSeek(mediaEnd);
    _emitAction(PausePlayback(sessionGeneration: state.sessionGeneration));
    _showPlaybackEnd();
  }

  void _emitOutroSeek(int milliseconds) {
    _emitAction(
      SeekTo(
        sessionGeneration: state.sessionGeneration,
        milliseconds: milliseconds,
        origin: PlayerSeekOrigin.outroAutoSkip,
      ),
    );
  }

  void _showPlaybackEnd() {
    state = state.copyWith(isPlaybackEndVisible: true);
    _emitAction(ShowPlaybackEnd(sessionGeneration: state.sessionGeneration));
  }

  void _disableFeature() {
    _cancelTimers();
    state = state.copyWith(
      segments: ResolvedSkipSegments.empty(
        episodeGuid: state.episodeGuid ?? '',
        durationMilliseconds: state.durationMilliseconds,
      ),
      pendingIntroSegment: null,
      lastSkippedIntroSegment: null,
      introSuppressedUntilMilliseconds: null,
      isIntroUndoVisible: false,
      introUndoRemainingSeconds: 0,
      isOutroPromptVisible: false,
      outroRemainingSeconds: 0,
      isOutroCancelled: false,
      activeOutroSegment: null,
      pendingCompletionDecision: null,
    );
  }

  void _disposeSession() {
    _cancelTimers();
    state = IntroSkipState.initial().copyWith(
      sessionGeneration: state.sessionGeneration + 1,
    );
  }

  void _scheduleIntroUndoTick() {
    _introUndoTimer?.cancel();
    final capturedGeneration = state.sessionGeneration;
    _introUndoTimer = _timerFactory(const Duration(seconds: 1), () {
      dispatch(IntroUndoTicked(capturedGeneration));
    });
  }

  void _scheduleOutroCountdownTick() {
    _outroCountdownTimer?.cancel();
    if (!state.isOutroPromptVisible || !state.isPlaying) {
      return;
    }
    final capturedGeneration = state.sessionGeneration;
    _outroCountdownTimer = _timerFactory(const Duration(seconds: 1), () {
      dispatch(OutroCountdownTicked(capturedGeneration));
    });
  }

  void _cancelTimers() {
    _introUndoTimer?.cancel();
    _outroCountdownTimer?.cancel();
    _introUndoTimer = null;
    _outroCountdownTimer = null;
  }

  void _emitAction(PlayerSkipAction action) {
    if (!_actionsController.isClosed) {
      _actionsController.add(action);
    }
  }

  @override
  void dispose() {
    if (_isDisposed) {
      return;
    }
    _disposeSession();
    _isDisposed = true;
    _actionsController.close();
    super.dispose();
  }

  static Timer _defaultTimerFactory(
    Duration duration,
    void Function() callback,
  ) {
    return Timer(duration, callback);
  }
}
