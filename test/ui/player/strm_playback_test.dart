import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/data/models/player_models.dart';
import 'package:fly_narwhal/ui/features/player/widgets/strm_stall_indicator.dart';
import 'package:fly_narwhal/ui/shared/common/app_loading_progress_ring.dart';
import 'package:fly_narwhal/ui/features/player/controllers/strm_playback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('STRM skips short opening seeks but preserves later resume points', () {
    expect(strmResumePosition(0), 0);
    expect(strmResumePosition(6000), 0);
    expect(strmResumePosition(10000), 0);
    expect(strmResumePosition(10001), 10001);
    expect(strmResumePosition(57000), 57000);
  });

  testWidgets('STRM stalls show a spinner until playback resumes or exits', (
    tester,
  ) async {
    Future<void> show(int position) => tester.pumpWidget(
      FluentTheme(
        data: FluentThemeData(),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: StrmStallIndicator(positionMs: position),
        ),
      ),
    );
    final ring = find.byType(AppLoadingProgressRing);
    await show(1000);
    await tester.pump(const Duration(seconds: 2));
    await show(2000);
    await tester.pump(const Duration(seconds: 2));
    expect(ring, findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(ring, findsOneWidget);
    await show(2200);
    expect(ring, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });

  test(
    'secondary decoder opens require multiple candidates and non-STRM media',
    () {
      StreamResponse stream(int type) => StreamResponse(
        cloudStorageInfo: CloudStorageInfo(cloudStorageType: type),
      );
      expect(allowsDecoderProbe(stream(4), candidateCount: 0), isFalse);
      expect(allowsDecoderProbe(stream(4), candidateCount: 1), isFalse);
      expect(allowsDecoderProbe(stream(9001), candidateCount: 2), isFalse);
      expect(allowsDecoderProbe(stream(4), candidateCount: 2), isTrue);
      expect(allowsDecoderProbe(StreamResponse(), candidateCount: 2), isTrue);
    },
  );

  test(
    'provider arrays preserve header semantics and case-insensitive keys',
    () {
      final headers = strmPlaybackHeaders({
        'Cookie': ['a=1', null, 'b=2'],
        'user-agent': ['player'],
        'User-Agent': 'duplicate',
        'Accept': ['video/*', '*/*'],
        'Referer': 'https://example.org/',
        'Empty': [],
        'Bad': 'x\r\ny',
      });
      expect(headers.length, 4);
      expect(headers['Cookie'], 'a=1; b=2');
      expect(headers['User-Agent'], 'player');
      expect(headers['Accept'], 'video/*, */*');
      expect(headers['Referer'], 'https://example.org/');
      expect(strmPlaybackHeaders(null), isEmpty);
    },
  );

  test('115 provider headers flatten the User-Agent list for mpv', () {
    final headers = strmPlaybackHeaders({
      'User-Agent': [
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      ],
    });
    expect(
      headers['User-Agent'],
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
    );
    expect(headers['User-Agent'], isNot(contains('[')));
  });

  test('a NAS path alone does not identify a NAS origin', () {
    const base = 'https://nas.example';
    const path = '/v/api/v1/media/range/movie';
    expect(isNasPlaybackOrigin(base, '$base:443$path'), isTrue);
    expect(isNasPlaybackOrigin(base, 'https://cdn.example$path'), isFalse);
    expect(isNasPlaybackOrigin(base, '$base:8443$path'), isFalse);
    expect(isNasPlaybackOrigin(base, 'http://nas.example:443$path'), isFalse);
  });
}
