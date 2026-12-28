import 'package:media_kit_video/media_kit_video.dart';

import '../../../../data/models/fly_narwhal/danmaku.dart';
import '../../../../data/models/player_models.dart';
import '../../../../providers/danmaku_controller.dart' show DanmakuSettings;
import '../widgets/player_danmaku_overlay.dart'
    show mapDanmakuType, parseDanmakuColor, PlayerDanmakuType;

/// Pure, testable danmaku window source shared by the texture and native
/// paths.
///
/// The existing `PlayerDanmakuOverlay` pushes items to `canvas_danmaku` one by
/// one as the position advances. The native path instead needs batches of
/// upcoming items with absolute start times so it can schedule them around
/// seeks and pauses. This source holds the sorted list, binary-searches a
/// `[fromUs, toUs)` window, and tracks the cursor so overlapping windows do
/// not drop same-timestamp items.
class DanmakuWindowSource {
  /// Default look-ahead window in microseconds.
  static const int defaultWindowUs = 5 * 1000 * 1000;

  /// Default minimum tail window: when less than this remains, extend the
  /// window so the native queue never starves right before a boundary.
  static const int defaultMinimumTailUs = 2 * 1000 * 1000;

  /// Maximum items in a single batch (protocol limit).
  static const int maxBatchItems = DanmakuBatch.maxItems;

  /// Maximum encoded payload size for a batch (protocol limit).
  static const int maxBatchBytes = DanmakuBatch.maxEncodedBytes;

  List<DanmakuItem> _items = const <DanmakuItem>[];
  List<int> _startsUs = const <int>[];
  int _cursor = 0;
  int _batchId = 0;
  int _lastPositionUs = 0;

  int get length => _items.length;

  /// The sorted items; exposed for tests and diagnostics.
  List<DanmakuItem> get items => _items;

  /// Replaces the source items. IDs are stable within a media generation and
  /// derived from the source list order.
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
    _cursor = 0;
    _batchId = 0;
    _lastPositionUs = 0;
  }

  /// Resets the cursor to the first item at or after [positionUs].
  void seekTo(int positionUs) {
    _cursor = _lowerBound(_startsUs, positionUs);
    _batchId = 0;
    _lastPositionUs = positionUs;
  }

  void clear() {
    _items = const <DanmakuItem>[];
    _startsUs = const <int>[];
    _cursor = 0;
    _batchId = 0;
    _lastPositionUs = 0;
  }

  /// Builds the next batch for `[positionUs, positionUs + windowUs)`.
  ///
  /// Returns null when there is nothing left to send. Automatically seeks to
  /// the start when [positionUs] moved backwards without a reset.
  DanmakuBatch? nextBatch(
    int positionUs, {
    int windowUs = defaultWindowUs,
    int minimumTailUs = defaultMinimumTailUs,
  }) {
    if (_items.isEmpty) return null;
    if (positionUs < _lastPositionUs) {
      seekTo(positionUs);
    }
    _lastPositionUs = positionUs;
    if (_cursor >= _items.length) return null;
    final fromUs = positionUs;
    var toUs = positionUs + windowUs;
    if (windowUs < minimumTailUs) {
      toUs = positionUs + minimumTailUs;
    }
    final collected = <DanmakuItem>[];
    var encodedBytes = 0;
    var scan = _cursor;
    while (scan < _items.length) {
      final item = _items[scan];
      if (item.startUs >= toUs) break;
      if (item.startUs < fromUs) {
        scan++;
        continue;
      }
      final itemBytes = item.text.length * 2 + 96;
      if (collected.length >= maxBatchItems ||
          encodedBytes + itemBytes > maxBatchBytes) {
        break;
      }
      collected.add(item);
      encodedBytes += itemBytes;
      scan++;
    }
    _cursor = scan;
    if (collected.isEmpty) return null;
    return DanmakuBatch(
      batchId: ++_batchId,
      fromUs: fromUs,
      toUs: toUs,
      items: collected,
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

  int _subtitleRevision = 0;
  int _subtitleTrackId = 0;

  DanmakuWindowSource get danmakuSource => _danmakuSource;

  /// Replaces the danmaku list and resets the window cursor to [positionUs].
  void setDanmakuList(List<Danmaku> danmakuList, {required int positionUs}) {
    _danmakuSource.replace(danmakuList);
    _danmakuSource.seekTo(positionUs);
  }

  /// Resets the danmaku window and the plugin timeline after a seek. Returns
  /// the new timeline generation.
  int onTimelineReset({required int targetUs, String reason = 'seek'}) {
    _danmakuSource.seekTo(targetUs);
    return resetTimeline(reason, targetUs: targetUs);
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

  /// Pushes overlay options (font size, opacity, area, durations).
  NativeCompositionAck pushOptions({
    required DanmakuSettings settings,
    required String fontFamily,
    required double playbackRate,
  }) {
    return controller.setOptions(
      overlayOptionsForDanmakuSettings(
        settings: settings,
        fontFamily: fontFamily,
        playbackRate: playbackRate,
        visible: settings.opacity > 0,
      ),
    );
  }

  /// Pushes the current overlay options with an explicit visibility flag so a
  /// hidden danmaku switch is represented by opacity 0 on the native host.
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
  DanmakuBatch? pushNextDanmakuBatch({
    required Duration position,
    required bool visible,
  }) {
    if (!visible) return null;
    final batch = _danmakuSource.nextBatch(position.inMicroseconds);
    if (batch == null) return null;
    controller.appendDanmaku(batch);
    return batch;
  }
}

/// Computes the native overlay options for the current danmaku settings and
/// playback rate. Exposed for the player's change detection.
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
    opacity: visible ? settings.opacity : 0,
    fontFamily: fontFamily,
    fontSize: 20.0 * settings.fontSizeScale,
    durationUs: (durationSeconds * 1000000).round(),
    staticDurationUs: (staticDurationSeconds * 1000000).round(),
  );
}
