import 'dart:collection';

import '../../../../data/models/player_models.dart';

/// A short opening offset can cost a remote index fetch and a second range
/// request. Replay at most ten seconds rather than seeking past the first GOP.
int strmResumePosition(int milliseconds) =>
    milliseconds <= 10000 ? 0 : milliseconds;

/// Decoder probing opens the same remote file once per backend.
/// A failed probe retains the candidate list, so a single option cannot change.
bool allowsDecoderProbe(
  StreamResponse? stream, {
  required int candidateCount,
}) => candidateCount > 1 && stream?.cloudStorageInfo?.isStrm != true;

/// Converts provider header lists without forwarding NAS session headers.
Map<String, String> strmPlaybackHeaders(Map<String, dynamic>? raw) {
  final result = LinkedHashMap<String, String>(
    equals: (a, b) => a.toLowerCase() == b.toLowerCase(),
    hashCode: (key) => key.toLowerCase().hashCode,
  );
  raw?.forEach((name, value) {
    if (name.isEmpty || name.contains(RegExp(r'[\s:]'))) return;
    final values = value is List ? value : [value];
    for (final item in values) {
      if (item == null) continue;
      final text = item.toString();
      if (text.trim().isEmpty || text.contains(RegExp(r'[\r\n]'))) continue;
      final previous = result[name];
      if (previous == null) {
        result[name] = text;
      } else {
        result[name] = switch (name.toLowerCase()) {
          'cookie' => '$previous; $text',
          'user-agent' || 'referer' || 'origin' || 'authorization' => previous,
          _ => '$previous, $text',
        };
      }
    }
  });
  return result;
}

/// A matching API path on a different origin is not a NAS endpoint.
bool isNasPlaybackOrigin(String? baseUrl, String playUri) {
  if (baseUrl == null || baseUrl.isEmpty) return false;
  final base = Uri.tryParse(baseUrl);
  final target = Uri.tryParse(playUri);
  return base != null &&
      target != null &&
      base.host.isNotEmpty &&
      base.scheme == target.scheme &&
      base.host == target.host &&
      base.port == target.port;
}
