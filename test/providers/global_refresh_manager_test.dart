import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/media_remote_data_source.dart';
import 'package:fly_narwhal/data/models/home_models.dart';
import 'package:fly_narwhal/providers/global_refresh.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/player/controllers/player_manager.dart';
import 'package:fly_narwhal/ui/features/home/home_view_model.dart';

class MockMediaRemoteDataSource extends Mock implements MediaRemoteDataSource {}

void main() {
  late MockMediaRemoteDataSource mockDataSource;

  ProviderContainer createContainer() {
    final container = ProviderContainer(
      overrides: [
        mediaRemoteDataSourceProvider.overrideWithValue(mockDataSource),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    mockDataSource = MockMediaRemoteDataSource();
  });

  test('consumes each refresh request only once per consumer', () async {
    final container = createContainer();
    final manager = container.read(globalRefreshManagerProvider);

    final firstRequest = await manager.requestRefresh();

    expect(
      manager.consumeOnce(consumerId: 'home-screen', request: firstRequest),
      isTrue,
    );
    expect(
      manager.consumeOnce(consumerId: 'home-screen', request: firstRequest),
      isFalse,
    );

    final secondRequest = await manager.requestRefresh();

    expect(
      manager.consumeOnce(consumerId: 'home-screen', request: secondRequest),
      isTrue,
    );
  });

  test(
    'runs base media library refresh callback against shared providers',
    () async {
      final container = createContainer();

      when(() => mockDataSource.getMediaDbList()).thenAnswer(
        (_) async => Success([
          MediaDbListResponse(
            guid: 'library-1',
            title: 'Library',
            category: 'Movie',
          ),
        ]),
      );
      when(() => mockDataSource.getMediaSum())
          .thenAnswer((_) async => const Success({'total': 1}));

      await container.read(mediaDbListNotifierProvider.future);
      await container.read(mediaSumNotifierProvider.future);

      final manager = container.read(globalRefreshManagerProvider);
      final request = await manager.requestRefresh();

      await request.runBaseMediaLibraryRefresh();

      verify(() => mockDataSource.getMediaDbList()).called(2);
      verify(() => mockDataSource.getMediaSum()).called(2);
      expect(
        container.read(currentGlobalRefreshRequestProvider)?.id,
        request.id,
      );
    },
  );

  test(
    'derives title bar refresh visibility from route and player state',
    () async {
      final container = createContainer();
      final manager = container.read(globalRefreshManagerProvider);

      manager.updateCurrentRoutePath('/home');
      expect(
        container
            .read(titleBarRefreshVisibilityProvider)
            .shouldShowRefreshAction,
        isTrue,
      );

      container
          .read(playerManagerProvider.notifier)
          .showPlayer(itemGuid: 'item-1', mediaTitle: 'Player');
      expect(
        container
            .read(titleBarRefreshVisibilityProvider)
            .shouldHideRefreshAction,
        isTrue,
      );

      container.read(playerManagerProvider.notifier).hidePlayer();
      manager.updateCurrentRoutePath('/player/item-1');
      expect(
        container
            .read(titleBarRefreshVisibilityProvider)
            .shouldHideRefreshAction,
        isTrue,
      );
    },
  );

  test(
    'runs base media library refresh before page-specific refresh callback',
    () async {
      final container = createContainer();
      final manager = container.read(globalRefreshManagerProvider);
      final events = <String>[];
      final request = GlobalRefreshRequest(
        id: 1,
        onBaseMediaLibraryRefresh: () async {
          events.add('base');
        },
      );

      final handled = await manager.handleRefresh(
        consumerId: 'movie-detail:item-1',
        request: request,
        onRefresh: () async {
          events.add('page');
        },
      );

      expect(handled, isTrue);
      expect(events, ['base', 'page']);
    },
  );

  test('skips base media library refresh for login webview reload', () async {
    final container = createContainer();
    final manager = container.read(globalRefreshManagerProvider);
    final events = <String>[];
    final request = GlobalRefreshRequest(
      id: 2,
      onBaseMediaLibraryRefresh: () async {
        events.add('base');
      },
    );

    final handled = await manager.handleRefresh(
      consumerId: 'login-webview',
      request: request,
      refreshBaseMediaLibrary: false,
      onRefresh: () async {
        events.add('reload');
      },
    );

    expect(handled, isTrue);
    expect(events, ['reload']);
  });

  test(
    'handles each refresh request only once through page refresh helper',
    () async {
      final container = createContainer();
      final manager = container.read(globalRefreshManagerProvider);
      var refreshCount = 0;
      final request = GlobalRefreshRequest(
        id: 3,
        onBaseMediaLibraryRefresh: () async {},
      );

      final firstHandled = await manager.handleRefresh(
        consumerId: 'tv-detail:item-1',
        request: request,
        onRefresh: () async {
          refreshCount += 1;
        },
      );
      final secondHandled = await manager.handleRefresh(
        consumerId: 'tv-detail:item-1',
        request: request,
        onRefresh: () async {
          refreshCount += 1;
        },
      );

      expect(firstHandled, isTrue);
      expect(secondHandled, isFalse);
      expect(refreshCount, 1);
    },
  );
}
