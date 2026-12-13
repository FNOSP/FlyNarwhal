import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/models/player_models.dart';
import 'package:fly_narwhal/ui/features/player/controllers/playback_cache_budget.dart';

void main() {
  const full = 256 * 1024 * 1024;
  const local = 'https://192.168.1.3:5667';
  int budget({
    String base = local,
    String? origin,
    int bitrate = 4000000,
    bool direct = false,
    int cloud = 0,
    bool original = false,
  }) {
    final quality = QualityResponse(bitrate: bitrate, resolution: '540');
    return playbackCacheBytes(
      baseUrl: base,
      playUri: '${origin ?? base}/v/media/preset.m3u8',
      session: PlayingInfoCache(
        isUseDirectLink: direct,
        streamInfo: StreamResponse(
          cloudStorageInfo: CloudStorageInfo(cloudStorageType: cloud),
        ),
        currentQuality: quality,
        currentQualities: [
          if (!original) QualityResponse(bitrate: 24000000, resolution: '1080'),
          quality,
        ],
      ),
    );
  }

  test('private NAS transcodes reserve two minutes with headroom', () {
    expect(budget(), 90000000);
    expect(
      budget(base: 'http://172.16.1.1', bitrate: 500000),
      64 * 1024 * 1024,
    );
    expect(budget(base: 'http://10.1.1.1', bitrate: 8000000), 180000000);
    expect(budget(bitrate: 16000000), full);
  });
  test(
    'unknown, remote, cloud, direct and original sources stay unchanged',
    () {
      expect(budget(bitrate: 0), full);
      expect(budget(base: 'https://172.32.0.1'), full);
      expect(budget(base: 'https://nas.example'), full);
      expect(budget(origin: 'https://192.168.1.3:8000'), full);
      expect(budget(cloud: 4), full);
      expect(budget(cloud: 9001), full);
      expect(budget(direct: true), full);
      expect(budget(original: true), full);
      expect(
        playbackCacheBytes(baseUrl: local, playUri: local, session: null),
        full,
      );
    },
  );
}
