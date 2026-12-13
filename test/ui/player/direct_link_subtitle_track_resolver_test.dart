import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

import 'package:fly_narwhal/data/models/movie_detail_models.dart';
import 'package:fly_narwhal/ui/features/player/services/direct_link_subtitle_track_resolver.dart';

void main() {
  const resolver = DirectLinkSubtitleTrackResolver();

  group('DirectLinkSubtitleTrackResolver.embeddedTracksOf', () {
    test(
      'Given placeholder and external subtitle entries, When collecting embedded tracks, Then it keeps only real embedded tracks',
      () {
        final result = resolver.embeddedTracksOf(<SubtitleTrack>[
          const SubtitleTrack('auto', null, null),
          const SubtitleTrack('no', null, null),
          SubtitleTrack.uri('https://example.com/subtitle.vtt'),
          SubtitleTrack.data('WEBVTT'),
          const SubtitleTrack('100', '简体', 'chi'),
          const SubtitleTrack('101', '繁體', 'chi'),
        ]);

        expect(
          result,
          equals(const <SubtitleTrack>[
            SubtitleTrack('100', '简体', 'chi'),
            SubtitleTrack('101', '繁體', 'chi'),
          ]),
        );
      },
    );
  });

  group('DirectLinkSubtitleTrackResolver.resolve', () {
    test(
      'Given unique title and language match, When resolving embedded subtitle, Then it returns the matching media_kit track',
      () {
        final result = resolver.resolve(
          subtitleStreams: <SubtitleStream>[
            _buildSubtitleStream(
              guid: 'sub-1',
              title: '简体',
              language: 'chi',
              index: 2,
            ),
          ],
          subtitleTracks: const <SubtitleTrack>[
            SubtitleTrack('auto', null, null),
            SubtitleTrack('100', '简体', 'chi'),
          ],
          targetSubtitle: _buildSubtitleStream(
            guid: 'sub-1',
            title: '简体',
            language: 'chi',
            index: 2,
          ),
        );

        expect(result, equals(const SubtitleTrack('100', '简体', 'chi')));
      },
    );

    test(
      'Given ambiguous titles, When resolving embedded subtitle, Then it falls back to embedded subtitle ordinal order',
      () {
        final subtitleStreams = <SubtitleStream>[
          _buildSubtitleStream(
            guid: 'sub-1',
            title: '',
            language: 'chi',
            index: 2,
          ),
          _buildSubtitleStream(
            guid: 'sub-2',
            title: '',
            language: 'chi',
            index: 4,
          ),
        ];

        final result = resolver.resolve(
          subtitleStreams: subtitleStreams,
          subtitleTracks: const <SubtitleTrack>[
            SubtitleTrack('auto', null, null),
            SubtitleTrack('100', 'Track A', 'chi'),
            SubtitleTrack('101', 'Track B', 'chi'),
          ],
          targetSubtitle: subtitleStreams.last,
        );

        expect(result, equals(const SubtitleTrack('101', 'Track B', 'chi')));
      },
    );

    test(
      'Given external subtitle or missing embedded track, When resolving, Then it returns null',
      () {
        final externalResult = resolver.resolve(
          subtitleStreams: <SubtitleStream>[
            _buildSubtitleStream(
              guid: 'ext',
              title: '外挂',
              language: 'chi',
              index: 0,
              isExternal: 1,
            ),
          ],
          subtitleTracks: const <SubtitleTrack>[
            SubtitleTrack('100', '简体', 'chi'),
          ],
          targetSubtitle: _buildSubtitleStream(
            guid: 'ext',
            title: '外挂',
            language: 'chi',
            index: 0,
            isExternal: 1,
          ),
        );
        final missingResult = resolver.resolve(
          subtitleStreams: <SubtitleStream>[
            _buildSubtitleStream(
              guid: 'sub-1',
              title: 'English',
              language: 'eng',
              index: 2,
            ),
          ],
          subtitleTracks: const <SubtitleTrack>[
            SubtitleTrack('auto', null, null),
          ],
          targetSubtitle: _buildSubtitleStream(
            guid: 'sub-1',
            title: 'English',
            language: 'eng',
            index: 2,
          ),
        );

        expect(externalResult, isNull);
        expect(missingResult, isNull);
      },
    );
  });
}

SubtitleStream _buildSubtitleStream({
  required String guid,
  required String title,
  required String language,
  required int index,
  int isExternal = 0,
}) {
  return SubtitleStream(
    mediaGuid: 'media-guid',
    title: title,
    guid: guid,
    codecName: 'srt',
    codecType: 'subtitle',
    language: language,
    forced: 0,
    index: index,
    isDefault: 0,
    isExternal: isExternal,
    format: 'srt',
    trimId: '',
    sourceId: '',
    source: '',
    createTime: 0,
    updateTime: 0,
    extraFile: 0,
    isBitmap: 0,
    fileSize: 0,
  );
}
