import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/tag_remote_data_source.dart';
import 'package:fly_narwhal/data/models/tag_models.dart';
import 'package:fly_narwhal/data/repositories/tag_repository_impl.dart';

class MockTagRemoteDataSource extends Mock implements TagRemoteDataSource {}

void main() {
  late MockTagRemoteDataSource mockRemoteDataSource;
  late TagRepositoryImpl repository;

  setUp(() {
    mockRemoteDataSource = MockTagRemoteDataSource();
    repository = TagRepositoryImpl(mockRemoteDataSource);
  });

  group('TagRepositoryImpl', () {
    test(
      'Given remote genres, When getGenres executes, Then it maps models into domain entities',
      () async {
        when(
          () => mockRemoteDataSource.getGenres(
            language: 'zh-CN',
            force: false,
          ),
        ).thenAnswer(
          (_) async => Success([
            GenresResponse(id: 1, value: 'Action'),
          ]),
        );

        final result = await repository.getGenres(language: 'zh-CN');

        expect(result.isSuccess, isTrue);
        expect(result.dataOrNull?.single.id, 1);
        expect(result.dataOrNull?.single.name, 'Action');
      },
    );

    test(
      'Given remote tag filters, When getTagList executes, Then it maps response fields into the domain entity',
      () async {
        when(
          () => mockRemoteDataSource.getTagList(
            ancestorGuid: 'root',
            isFavorite: 1,
            type: 'Movie',
          ),
        ).thenAnswer(
          (_) async => Success(
            TagListResponse(
              genres: const [1],
              resolutions: const ['1080p'],
              colorRange: const ['DolbyVision'],
              audioType: const ['DolbyAtmos'],
              locate: const ['US'],
              decades: const ['1990s'],
              recognitionStatus: const [2],
            ),
          ),
        );

        final result = await repository.getTagList(
          ancestorGuid: 'root',
          isFavorite: 1,
          type: 'Movie',
        );

        expect(result.isSuccess, isTrue);
        expect(result.dataOrNull?.genres, equals([1]));
        expect(result.dataOrNull?.resolutions, equals(['1080p']));
        expect(result.dataOrNull?.colorRanges, equals(['DolbyVision']));
        expect(result.dataOrNull?.audioTypes, equals(['DolbyAtmos']));
        expect(result.dataOrNull?.locations, equals(['US']));
        expect(result.dataOrNull?.recognitionStatuses, equals([2]));
      },
    );

    test(
      'Given a remote failure, When getGenres executes, Then it forwards the failure unchanged',
      () async {
        const failure = ResultFailure<List<GenresResponse>>(
          FailureInfo(
            message: 'network down',
            displayMessage: 'network down',
          ),
        );

        when(
          () => mockRemoteDataSource.getGenres(
            language: 'zh-CN',
            force: false,
          ),
        ).thenAnswer((_) async => failure);

        final result = await repository.getGenres();

        expect(result.isFailure, isTrue);
        expect(result.failureOrNull?.message, 'network down');
        expect(result.failureOrNull?.displayMessage, 'network down');
      },
    );

    test(
      'Given no language, When getTag executes, Then it keeps the KMP zh-CN default',
      () async {
        when(
          () => mockRemoteDataSource.getTag(
            'iso3166',
            language: 'zh-CN',
            force: false,
          ),
        ).thenAnswer((_) async => const Success({'US': '美国'}));

        final result = await repository.getTag('iso3166');

        expect(result.isSuccess, isTrue);
        expect(result.dataOrNull, equals({'US': '美国'}));
      },
    );
  });
}
