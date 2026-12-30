import 'dart:async';
import 'dart:convert' show utf8;

import 'package:media_kit_video/media_kit_video.dart';

import '../../../../data/models/fly_narwhal/danmaku.dart';
import '../../../../data/models/player_models.dart';
import '../../../../providers/danmaku_controller.dart' show DanmakuSettings;
import '../widgets/player_danmaku_overlay.dart'
    show mapDanmakuType, parseDanmakuColor, PlayerDanmakuType;

/// Pure, testable danmaku window source shared by the texture and native
/// paths.
///
/// Upcoming items within `[positionUs, positionUs + windowUs)` are scanned
/// once from `_items` into a FIFO `_readyQueue` (`_scanIndex` only moves forward
/// unless [resetCursor] is called explicitly). Each batch packs up to
/// [maxBatchItems] items / [maxBatchBytes] UTF-8 bytes from the head of
/// `_readyQueue`; overflow stays queued for the next frame instead of being
/// skipped when `positionUs` advances. `batchId` is strictly monotonic for the
/// lifetime of the source (never reset on seek/replace), matching
/// `NativeCompositionController._batchCounter` semantics.
class DanmakuWindowSource {
  /// Default look-ahead window in microseconds.
  static const int defaultWindowUs = 5 * 1000 * 1000;

  /// Default minimum tail window: when less than this remains, extend the
  /// window so the native queue never starves right before a boundary.
  static const int defaultMinimumTailUs = 2 * 1000 * 1000;

  /// Maximum lookbehind accepted on entry (500 ms), matching
  /// `PlayerDanmakuOverlay._dispatchLookBehindMs`.
  static const int maxEntryLateUs = 500 * 1000;

  /// Maximum items in a single batch (protocol limit).
  static const int maxBatchItems = DanmakuBatch.maxItems;

  /// Maximum byte size for a batch (protocol budget).
  static const int maxBatchBytes = DanmakuBatch.maxEncodedBytes;

  List<DanmakuItem> _items = const <DanmakuItem>[];
  List<int> _startsUs = const <int>[];
  int _scanIndex = 0;
  final List<DanmakuItem> _readyQueue = <DanmakuItem>[];
  int _batchId = 0;
  int _lastPositionUs = 0;

  int get length => _items.length;

  /// The sorted items; exposed for tests and diagnostics.
  List<DanmakuItem> get items => _items;

  /// Diagnostics: next source index not yet copied to the ready queue.
  int get debugScannedIndex => _scanIndex;

  /// Diagnostics: items already scanned but not yet packed into a batch.
  int get debugReadyQueueLength => _readyQueue.length;

  /// Monotonic last-issued batch id (0 when none issued yet).
  int get debugLastBatchId => _batchId;

  /// Last position passed to [nextBatch] or [resetCursor] (diagnostics).
  int get lastPositionUs => _lastPositionUs;

  /// Replaces the source items. IDs are stable within a media generation and
  /// derived from the source list order. Does not reset `_batchId`.
  void replace(List<Danmaku> danmakuList) {
    final indexed = <({int index, DanmakuItem item})>[];
    for (var i = 0; i < danmakuList.length; i++) {
      final danmaku = danmakuList[i];
      final startUs = (danmaku.time * 1000000).round();
      final color = parseDanmakuColor(danmaku.color).toARGB32();
      final item = DanmakuItem(
        id: i,
        startUs: startUs,
        text: danmaku.text,
        argb: color,
        kind: switch (mapDanmakuType(danmaku.mode)) {
          PlayerDanmakuType.scroll => DanmakuKind.scroll,
          PlayerDanmakuType.top => DanmakuKind.top,
          PlayerDanmakuType.bottom => DanmakuKind.bottom,
        },
      );
      indexed.add((index: i, item: item));
    }
    indexed.sort((a, b) {
      final byTime = a.item.startUs.compareTo(b.item.startUs);
      return byTime != 0 ? byTime : a.index.compareTo(b.index);
    });
    _items = indexed.map((entry) => entry.item).toList(growable: false);
    _startsUs = _items.map((item) => item.startUs).toList(growable: false);
    _scanIndex = 0;
    _readyQueue.clear();
    _lastPositionUs = 0;
  }

  /// Resets the scan cursor to the first item at or after [positionUs] and
  /// clears any queued-but-unsent items. Never resets `batchId`.
  void resetCursor(int positionUs) {
    _scanIndex = _lowerBound(_startsUs, positionUs);
    _readyQueue.clear();
    _lastPositionUs = positionUs;
  }

  /// Resets the cursor to the first item at or after [positionUs].
  void seekTo(int positionUs) => resetCursor(positionUs);

  /// Re-queues items from a batch the native host rejected with `busy` at the
  /// front of the ready queue, preserving their relative order.
  void requeueFront(List<DanmakuItem> items) {
    if (items.isEmpty) return;
    _readyQueue.insertAll(0, items);
  }

  void clear() {
    _items = const <DanmakuItem>[];
    _startsUs = const <int>[];
    _scanIndex = 0;
    _readyQueue.clear();
    _lastPositionUs = 0;
  }

  /// Builds the next batch for `[positionUs, positionUs + windowUs)` (extended
  /// by `minimumTailUs` when applicable). Items left over from a previous
  /// 128-item or byte-budget truncation stay at the head of `_readyQueue` and
  /// are emitted first on the next call even as `positionUs` advances.
  DanmakuBatch? nextBatch(
    int positionUs, {
    int windowUs = defaultWindowUs,
    int minimumTailUs = defaultMinimumTailUs,
  }) {
    if (_items.isEmpty && _readyQueue.isEmpty) return null;
    _lastPositionUs = positionUs;

    // Anything older than the late-entry tolerance can never be displayed.
    _readyQueue.removeWhere(
      (item) => item.startUs + maxEntryLateUs < positionUs,
    );

    final toUs = windowUs < minimumTailUs
        ? positionUs + minimumTailUs
        : positionUs + windowUs;

    // Pull new items from the source into the ready queue once.
    while (_scanIndex < _items.length) {
      final item = _items[_scanIndex];
      if (item.startUs >= toUs) break;
      _scanIndex++;
      if (item.startUs + maxEntryLateUs < positionUs) {
        continue;
      }
      _readyQueue.add(item);
    }

    final collected = <DanmakuItem>[];
    var encodedBytes = 0;
    for (final item in _readyQueue) {
      final itemBytes = utf8.encode(item.text).length + 128;
      if (collected.isNotEmpty &&
          (collected.length >= maxBatchItems ||
              encodedBytes + itemBytes > maxBatchBytes)) {
        break;
      }
      collected.add(item);
      encodedBytes += itemBytes;
    }
    if (collected.isNotEmpty) {
      _readyQueue.removeRange(0, collected.length);
    }
    if (collected.isEmpty) return null;
    return DanmakuBatch(
      batchId: ++_batchId,
      fromUs: positionUs,
      toUs: toUs,
      items: List<DanmakuItem>.unmodifiable(collected),
    );
  }

  static int _lowerBound(List<int> values, int target) {
    var lower = 0;
    var upper = values.length;
    while (lower < upper) {
      final middle = lower + ((upper - lower) >> 1);
      if (values[middle] < target) {
        lower = middle + 1;
      } else {
        upper = middle;
      }
    }
    return lower;
  }
}

/// Computes the subtitle bottom inset the way [PlayerSubtitleOverlay] places
/// text on the Flutter path, so the native text layer lands at the same spot.
double computeSubtitleBottomInset({
  required SubtitleSettings settings,
  required double screenHeight,
  required int lineCount,
}) {
  const minBottomPadding = 40.0;
  const topSafeInset = 40.0;
  final fontSize = settings.fontSize * settings.fontScale;
  final effectiveLines = lineCount <= 0 ? 1 : lineCount;
  final estimatedTextHeight = effectiveLines * fontSize * 1.35 + 16.0;
  final maxBottomPadding = (screenHeight - topSafeInset - estimatedTextHeight)
      .clamp(minBottomPadding, screenHeight - topSafeInset);
  final fraction = settings.verticalPosition.clamp(0.0, 1.0);
  return minBottomPadding + (maxBottomPadding - minBottomPadding) * fraction;
}

/// Resolves the subtitle owner for the current player state.
///
/// * HLS overlay text is owned by the native text layer when native
///   composition is active (the Flutter `PlayerSubtitleOverlay` hides while
///   native draws), otherwise by Flutter.
/// * Everything else (embedded ASS/PGS and external tracks) is owned by mpv,
///   and the native path always asks for a headless layer.
SubtitleOwner resolveNativeSubtitleOwner({
  required bool useHlsSubtitleOverlay,
  required bool isNativeHost,
  required bool visible,
}) {
  if (useHlsSubtitleOverlay) {
    if (!visible) return SubtitleOwner.none;
    return isNativeHost ? SubtitleOwner.nativeText : SubtitleOwner.flutterText;
  }
  return isNativeHost ? SubtitleOwner.mpv : SubtitleOwner.none;
}

/// Bridges player-owned subtitle and danmaku progress to the native
/// composition host.
class PlaybackOverlayBridge {
  PlaybackOverlayBridge({
    required this.controller,
    required this.resetTimeline,
  });

  /// The plugin controller that owns the wire protocol and revisions.
  final NativeCompositionController controller;

  /// Delegates timeline resets to the session so the plugin's timeline
  /// generation stays in sync with the danmaku window cursor.
  final int Function(String reason, {required int targetUs}) resetTimeline;
  final DanmakuWindowSource _danmakuSource = DanmakuWindowSource();

  static const int _backwardJumpThresholdUs = 200 * 1000;
  static const int _forwardJumpThresholdUs = 3 * 1000 * 1000;
  static const Duration _explicitResetCooldown = Duration(milliseconds: 500);

  int _subtitleRevision = 0;
  int _subtitleTrackId = 0;
  bool? _lastDanmakuVisible;
  int? _lastGatedPositionUs;
  DateTime? _lastExplicitResetWall;
  int _cursorEpoch = 0;

  DanmakuWindowSource get danmakuSource => _danmakuSource;

  /// Diagnostics: last position fed to the jump guard.
  int? get debugLastGatedPositionUs => _lastGatedPositionUs;

  /// Replaces the danmaku list and resets the window cursor to [positionUs]
  /// (with the same 500 ms lookbehind as `PlayerDanmakuOverlay`).
  void setDanmakuList(List<Danmaku> danmakuList, {required int positionUs}) {
    _danmakuSource.replace(danmakuList);
    _danmakuSource.resetCursor(positionUs - DanmakuWindowSource.maxEntryLateUs);
    _cursorEpoch++;
  }

  /// Resets the danmaku window (with 500 ms lookbehind) and the plugin timeline
  /// after a seek. Returns the new timeline generation.
  int onTimelineReset({
    required int targetUs,
    String reason = 'seek',
    DateTime? now,
  }) {
    _cursorEpoch++;
    _danmakuSource.resetCursor(targetUs - DanmakuWindowSource.maxEntryLateUs);
    _lastGatedPositionUs = targetUs;
    _lastExplicitResetWall = now ?? DateTime.now();
    return resetTimeline(reason, targetUs: targetUs);
  }

  /// Master danmaku switch edge detector: on either hide or show transition,
  /// rewinds the send cursor by 500 ms and clears unsent queued items so
  /// re-enabling behaves exactly like Flutter's `isVisible` reset. Returns
  /// true when the visible state changed.
  bool handleDanmakuVisibilityChanged({
    required bool visible,
    required Duration position,
  }) {
    if (_lastDanmakuVisible == visible) return false;
    _lastDanmakuVisible = visible;
    _cursorEpoch++;
    _danmakuSource.resetCursor(
      position.inMicroseconds - DanmakuWindowSource.maxEntryLateUs,
    );
    return true;
  }

  /// Position jump gate matching `PlayerDanmakuOverlay._didPositionJump`
  /// (backward > 200 ms or forward > 3 s), suppressing echoes right after an
  /// explicit timeline reset.
  bool shouldAutoResetForPositionJump(Duration position, {DateTime? now}) {
    final nowWall = now ?? DateTime.now();
    final posUs = position.inMicroseconds;
    final lastUs = _lastGatedPositionUs;
    if (lastUs == null) {
      _lastGatedPositionUs = posUs;
      return false;
    }
    final lastReset = _lastExplicitResetWall;
    if (lastReset != null &&
        nowWall.difference(lastReset) < _explicitResetCooldown) {
      // Keep _lastGatedPositionUs anchored at the explicit reset target so
      // stale mpv echoes during cooldown never poison the baseline.
      return false;
    }
    final delta = posUs - lastUs;
    if (delta < -_backwardJumpThresholdUs || delta > _forwardJumpThresholdUs) {
      _lastGatedPositionUs = posUs;
      return true;
    }
    _lastGatedPositionUs = posUs;
    return false;
  }

  /// Pushes a full subtitle snapshot.
  NativeCompositionAck pushSubtitle({
    required SubtitleOwner owner,
    required List<String> lines,
    required SubtitleSettings settings,
    required double screenHeight,
    required String fontFamily,
    bool visible = true,
    int? trackId,
  }) {
    _subtitleRevision++;
    if (trackId != null && trackId != _subtitleTrackId) {
      _subtitleTrackId = trackId;
    }
    final effectiveLines = owner == SubtitleOwner.nativeText && visible
        ? lines
        : const <String>[];
    final joinedLines = effectiveLines.join('\n');
    final lineCount = joinedLines
        .split('\n')
        .where((line) => line.isNotEmpty)
        .length;
    final snapshot = SubtitleSnapshot(
      owner: owner,
      trackId: _subtitleTrackId,
      revision: _subtitleRevision,
      lines: effectiveLines,
      fontFamily: fontFamily,
      fontSize: settings.fontSize * settings.fontScale,
      lineHeight: 1.35,
      bottomInset: computeSubtitleBottomInset(
        settings: settings,
        screenHeight: screenHeight,
        lineCount: lineCount,
      ),
      horizontalInset: 24,
      visible: visible,
    );
    return controller.setSubtitle(snapshot);
  }

  /// Pushes overlay options (font size, opacity, area, durations, visibility).
  NativeCompositionAck pushOptions({
    required DanmakuSettings settings,
    required String fontFamily,
    required double playbackRate,
    bool visible = true,
  }) {
    return controller.setOptions(
      overlayOptionsForDanmakuSettings(
        settings: settings,
        fontFamily: fontFamily,
        playbackRate: playbackRate,
        visible: visible,
      ),
    );
  }

  /// Pushes the current overlay options with an explicit visibility flag.
  /// `visible` controls scheduling/clearing; `settings.opacity` is passed
  /// through as-is so opacity 0 never masquerades as a hidden switch.
  NativeCompositionAck pushOptionsForState({
    required DanmakuSettings settings,
    required String fontFamily,
    required double playbackRate,
    required bool visible,
  }) {
    return controller.setOptions(
      overlayOptionsForDanmakuSettings(
        settings: settings,
        fontFamily: fontFamily,
        playbackRate: playbackRate,
        visible: visible,
      ),
    );
  }

  /// Pushes the current clock anchor.
  NativeCompositionAck pushClock({
    required Duration position,
    required double rate,
    required bool playing,
    required bool buffering,
  }) {
    return controller.setClock(
      CompositionClock(
        positionUs: position.inMicroseconds,
        rate: rate,
        playing: playing,
        buffering: buffering,
      ),
    );
  }

  /// Sends the next danmaku batch window when the overlay is visible.
  ///
  /// Returns the sent batch, or null when hidden or the queue is exhausted.
  /// Sends via [NativeCompositionController.appendDanmakuAsync]; a `busy` ack
  /// re-queues the batch's items at the front of the source's ready queue so a
  /// subsequent tick retries them with a fresh monotonic batch id.
  DanmakuBatch? pushNextDanmakuBatch({
    required Duration position,
    required bool visible,
  }) {
    if (!visible) return null;
    final batch = _danmakuSource.nextBatch(position.inMicroseconds);
    if (batch == null) return null;
    final epoch = _cursorEpoch;
    unawaited(
      controller.appendDanmakuAsync(batch).then((ack) {
        if (ack == NativeCompositionAck.busy && epoch == _cursorEpoch) {
          _danmakuSource.requeueFront(batch.items);
        }
      }),
    );
    return batch;
  }
}

/// Computes the native overlay options for the current danmaku settings and
/// playback rate. Durations are wall-clock microseconds, identical to
/// `PlayerDanmakuOverlay._buildOptions()`.
CompositionOverlayOptions overlayOptionsForDanmakuSettings({
  required DanmakuSettings settings,
  required String fontFamily,
  required double playbackRate,
  bool visible = true,
}) {
  final effectivePlaybackRate = playbackRate.clamp(0.5, 16.0);
  final effectiveSpeed = settings.syncPlaybackSpeed
      ? settings.speed * effectivePlaybackRate
      : settings.speed;
  final durationSeconds = (10.0 / effectiveSpeed).clamp(2.5, 20.0);
  final staticDurationSeconds = settings.syncPlaybackSpeed
      ? 5.0 / effectivePlaybackRate
      : 5.0;
  return CompositionOverlayOptions(
    area: settings.area,
    opacity: settings.opacity,
    visible: visible,
    fontFamily: fontFamily,
    fontSize: 20.0 * settings.fontSizeScale,
    durationUs: (durationSeconds * 1000000).round(),
    staticDurationUs: (staticDurationSeconds * 1000000).round(),
  );
}
