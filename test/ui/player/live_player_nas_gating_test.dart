import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/player/live_player_screen.dart';

void main() {
  group('buildLivePlaybackHttpHeaders', () {
    const nasHeaders = <String, String>{
      'Authorization': 'Bearer nas-token',
      'Cookie': 'session=secret',
    };

    test('attaches NAS headers when scheme, host, and port match baseUrl', () {
      const baseUrl = 'https://nas.example.com';

      expect(
        buildLivePlaybackHttpHeaders(
          baseUrl: baseUrl,
          playUri: 'https://nas.example.com/v/api/v1/wp/m3u8/live.m3u8',
          buildNasHeaders: () => nasHeaders,
        ),
        equals(nasHeaders),
      );
      expect(
        buildLivePlaybackHttpHeaders(
          baseUrl: baseUrl,
          playUri: 'https://nas.example.com:443/live/stream.m3u8',
          buildNasHeaders: () => nasHeaders,
        ),
        equals(nasHeaders),
      );
    });

    test('omits NAS headers when scheme, host, or port diverges from baseUrl', () {
      const baseUrl = 'https://nas.example.com';
      var called = false;
      Map<String, String> buildNasHeaders() {
        called = true;
        return nasHeaders;
      }

      const nonNasUrls = <String>[
        'http://iptv.external.example/live/channel.m3u8',
        // Same host+port but different scheme must match isNasPlaybackOrigin.
        'http://nas.example.com:443/live/channel.m3u8',
        // Different port on same host.
        'https://nas.example.com:8443/live/channel.m3u8',
        // External host spoofing NAS proxy API paths.
        'https://evil.example/v/api/v1/media/range/123',
        'https://evil.example/v/api/v1/wp/m3u8/123',
      ];

      for (final url in nonNasUrls) {
        expect(
          buildLivePlaybackHttpHeaders(
            baseUrl: baseUrl,
            playUri: url,
            buildNasHeaders: buildNasHeaders,
          ),
          isEmpty,
          reason: 'Expected no NAS credentials for $url',
        );
      }
      expect(called, isFalse);
    });

    test('omits NAS headers when baseUrl is null or empty', () {
      expect(
        buildLivePlaybackHttpHeaders(
          baseUrl: null,
          playUri: 'https://nas.example.com/live.m3u8',
          buildNasHeaders: () => nasHeaders,
        ),
        isEmpty,
      );
      expect(
        buildLivePlaybackHttpHeaders(
          baseUrl: '',
          playUri: 'https://nas.example.com/live.m3u8',
          buildNasHeaders: () => nasHeaders,
        ),
        isEmpty,
      );
    });
  });
}
