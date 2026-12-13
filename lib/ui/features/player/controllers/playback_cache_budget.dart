import 'dart:io';

import '../../../../data/models/player_models.dart';
import 'strm_playback.dart';

/// Forward packet budget for mpv. Only size a known NAS transcode by bitrate;
/// original streams, remote origins and cloud proxies retain the full budget.
int playbackCacheBytes({
  required String? baseUrl,
  required String playUri,
  required PlayingInfoCache? session,
}) {
  const mib = 1024 * 1024;
  const full = 256 * mib;
  final quality = session?.currentQuality;
  final original = session?.currentQualities.firstOrNull;
  if (session == null ||
      session.isUseDirectLink ||
      session.streamInfo == null ||
      (session.streamInfo?.cloudStorageInfo?.cloudStorageType ?? 0) != 0 ||
      quality == null ||
      original == null ||
      quality.bitrate <= 0 ||
      quality.bitrate >= original.bitrate ||
      !isNasPlaybackOrigin(baseUrl, playUri)) {
    return full;
  }
  final host = Uri.parse(playUri).host;
  final ip = InternetAddress.tryParse(host)?.rawAddress;
  if (ip == null || ip.length != 4) return full;
  final private =
      ip[0] == 10 ||
      (ip[0] == 172 && ip[1] >= 16 && ip[1] <= 31) ||
      (ip[0] == 192 && ip[1] == 168);
  if (!private) return full;

  // Preserve 120 seconds of target video plus 50% for audio, VBR and overhead.
  if (quality.bitrate >= 12000000) return full;
  return (quality.bitrate * 180 ~/ 8).clamp(64 * mib, full);
}
