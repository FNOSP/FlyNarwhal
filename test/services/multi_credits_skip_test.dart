import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/episode_segments_response.dart';
import 'package:fly_narwhal/ui/features/player/controllers/intro_skip_controller.dart';
import 'package:fly_narwhal/ui/features/player/controllers/intro_skip_state.dart';
import 'package:fly_narwhal/ui/features/player/models/player_skip_action.dart';
import 'package:fly_narwhal/ui/features/player/models/resolved_skip_segments.dart';
import 'package:fly_narwhal/ui/features/player/services/skip_segment_resolver.dart';

EpisodeSegment segment(double start, double end, {bool valid = true}) =>
    EpisodeSegment(start: start, end: end, valid: valid);

ResolvedSkipSegments resolve(
  EpisodeSegmentsResponse response, {
  SkipSwitches switches = SkipSwitches.allEnabled,
}) => const SkipSegmentResolver().resolve(
  episodeGuid: 'episode',
  smartSegments: response,
  manualSkipOpeningSeconds: 0,
  manualSkipEndingSeconds: 20,
  durationMilliseconds: 300000,
  switches: switches,
);

List<(int, int)> ranges(ResolvedSkipSegments result) => result.segments
    .map((s) => (s.startMilliseconds, s.endMilliseconds))
    .toList();

void main() {
  test('creditsSegments JSON round trip preserves independent ranges', () {
    final json = <String, dynamic>{
      'credits': {'start': 280, 'end': 300, 'valid': true},
      'creditsSegments': [
        {'start': 200, 'end': 220, 'valid': true},
        {'start': '280', 'end': '300', 'valid': true},
      ],
    };
    final response = EpisodeSegmentsResponse.fromJson(json);
    expect(response.creditsSegments, hasLength(2));
    final restored = EpisodeSegmentsResponse.fromJson(response.toJson());
    expect(restored.creditsSegments.last.end, 300);
    expect(ranges(resolve(restored)), [(200000, 220000), (280000, 300000)]);
  });

  test('multiple credits override legacy range without bridging story', () {
    final result = resolve(
      EpisodeSegmentsResponse(
        credits: segment(190, 300),
        creditsSegments: [segment(280, 300), segment(200, 220)],
      ),
    );
    expect(ranges(result), [(200000, 220000), (280000, 300000)]);
    expect(result.allSegmentMarkers, hasLength(2));
  });

  test(
    'invalid list entries are ignored while valid ranges take precedence',
    () {
      final result = resolve(
        EpisodeSegmentsResponse(
          credits: segment(190, 300),
          creditsSegments: [
            segment(100, 120, valid: false),
            segment(200, 190),
            segment(double.nan, 240),
            segment(310, 330),
            segment(280, 320),
          ],
        ),
      );
      expect(ranges(result), [(280000, 300000)]);
    },
  );

  test('missing, empty and invalid lists fall back to legacy credits', () {
    for (final list in <List<EpisodeSegment>>[
      [],
      [segment(200, 190)],
      [segment(310, 330)],
    ]) {
      expect(
        ranges(
          resolve(
            EpisodeSegmentsResponse(
              credits: segment(250, 270),
              creditsSegments: list,
            ),
          ),
        ),
        [(250000, 270000)],
      );
    }
    final legacy = EpisodeSegmentsResponse.fromJson({
      'credits': {'start': 250, 'end': 270, 'valid': true},
    });
    expect(ranges(resolve(legacy)), [(250000, 270000)]);
  });

  test('no valid smart credits falls back to manual ending duration', () {
    expect(ranges(resolve(const EpisodeSegmentsResponse())), [
      (280000, 300000),
    ]);
  });

  test('credits switch disables all credits and the manual fallback', () {
    expect(
      resolve(
        EpisodeSegmentsResponse(
          credits: segment(250, 270),
          creditsSegments: [segment(200, 220), segment(280, 300)],
        ),
        switches: const SkipSwitches(credits: false),
      ).segments,
      isEmpty,
    );
  });

  test(
    'preview merges only with adjacent credits, preserving earlier story',
    () {
      final result = resolve(
        EpisodeSegmentsResponse(
          creditsSegments: [segment(200, 220), segment(260, 280)],
          preview: segment(280.5, 300),
        ),
      );
      expect(ranges(result), [(200000, 220000), (260000, 300000)]);
      expect(result.segments.last.kinds, {
        SkipSegmentKind.credits,
        SkipSegmentKind.preview,
      });
    },
  );

  test('cancelling one credits countdown does not suppress later credits', () {
    final controller = IntroSkipController();
    addTearDown(controller.dispose);
    controller.dispatch(
      EpisodeSessionStarted(
        episodeGuid: 'episode',
        effectiveStartPositionMilliseconds: 0,
        segments: resolve(
          EpisodeSegmentsResponse(
            creditsSegments: [segment(200, 220), segment(280, 300)],
          ),
        ),
        isAutoPlayEnabled: false,
        nextEpisodeLoadPhase: NextEpisodeLoadPhase.idle,
      ),
    );
    controller.dispatch(const MediaOpened());
    controller.dispatch(const PlayingChanged(true));
    controller.dispatch(const PositionChanged(199000));
    controller.dispatch(const PositionChanged(200100));
    expect(controller.state.isOutroPromptVisible, isTrue);
    controller.dispatch(const OutroCancelRequested());
    controller.dispatch(const PositionChanged(210000));
    expect(controller.state.isOutroCancelled, isTrue);
    controller.dispatch(const PositionChanged(220000));
    expect(controller.state.isOutroCancelled, isFalse);
    controller.dispatch(const PositionChanged(280100));
    expect(controller.state.isOutroPromptVisible, isTrue);
    expect(controller.state.activeOutroSegment?.startMilliseconds, 280000);
  });
}
