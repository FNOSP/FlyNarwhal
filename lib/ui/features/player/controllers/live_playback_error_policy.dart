/// Classification of raw libmpv error strings emitted by `player.stream.error`
/// during IPTV / live stream playback.
enum LivePlaybackErrorKind {
  /// Fatal open, network, HTTP, or container error that prevents the stream
  /// from playing.
  fatal,

  /// Potentially recoverable decoder or stream error (for example,
  /// `Could not open codec.` emitted by `vd`/`ad` when libmpv falls back from
  /// a hardware decoder or skips an unsupported auxiliary elementary stream in
  /// an IPTV MPEG-TS broadcast while the main video/audio tracks still play).
  nonFatal,
}

/// Classifies a libmpv `player.stream.error` message for live playback.
///
/// `media_kit` forwards every `MPV_LOG_LEVEL_ERROR` message from `vd`, `ad`,
/// `cplayer`, `stream`, `file`, and `ffmpeg (tcp:)` onto `player.stream.error`.
/// Treating all of them as fatal covers working IPTV streams with an error
/// overlay whenever libmpv skips an auxiliary elementary stream or falls back
/// from one codec/hwdec to another.
LivePlaybackErrorKind classifyLivePlaybackError(String rawError) {
  final normalized = rawError.trim().toLowerCase();
  if (normalized.isEmpty) {
    return LivePlaybackErrorKind.nonFatal;
  }

  const nonFatalDecoderMarkers = <String>[
    'could not open codec',
    'failed to open codec',
    'error initializing decoder',
    'failed to initialize a decoder',
    'decoder init failed',
    'hardware decoding',
    'cannot load libcuda',
  ];

  for (final marker in nonFatalDecoderMarkers) {
    if (normalized.contains(marker)) {
      return LivePlaybackErrorKind.nonFatal;
    }
  }

  const fatalMarkers = <String>[
    'failed to open',
    'cannot open file',
    'no such file',
    'permission denied',
    'failed to recognize file format',
    'no stream found',
    'protocol not found',
    'http error',
    'server returned 4',
    'server returned 5',
    'tcp:',
    'connection refused',
    'connection timed out',
    'operation timed out',
    'name or service not known',
    'no route to host',
    'network is unreachable',
    'failed to resolve hostname',
    'input/output error',
    'invalid data found when processing input',
  ];

  for (final marker in fatalMarkers) {
    if (normalized.contains(marker)) {
      return LivePlaybackErrorKind.fatal;
    }
  }

  return LivePlaybackErrorKind.nonFatal;
}
