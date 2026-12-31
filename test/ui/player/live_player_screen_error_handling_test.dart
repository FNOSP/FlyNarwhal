import 'dart:async';
import 'dart:ui';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fly_narwhal/data/models/media_request_models.dart';
import 'package:fly_narwhal/data/models/movie_detail_models.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/player/controllers/player_session_coordinator.dart';
import 'package:fly_narwhal/ui/features/player/live_player_screen.dart';
import 'package:fly_narwhal/ui/features/player/services/player_service.dart';

class _FakePlayerStream extends Fake implements PlayerStream {
  final playingController = StreamController<bool>.broadcast(sync: true);
  final bufferingController = StreamController<bool>.broadcast(sync: true);
  final completedController = StreamController<bool>.broadcast(sync: true);
  final errorController = StreamController<String>.broadcast(sync: true);
  final videoParamsController =
      StreamController<VideoParams>.broadcast(sync: true);

  @override
  Stream<bool> get playing => playingController.stream;

  @override
  Stream<bool> get buffering => bufferingController.stream;

  @override
  Stream<bool> get completed => completedController.stream;

  @override
  Stream<String> get error => errorController.stream;

  @override
  Stream<VideoParams> get videoParams => videoParamsController.stream;

  Future<void> close() async {
    await playingController.close();
    await bufferingController.close();
    await completedController.close();
    await errorController.close();
    await videoParamsController.close();
  }
}

class _FakePlayerState extends Fake implements PlayerState {
  @override
  bool playing = false;

  @override
  int? width;

  @override
  int? height;
}

class _FakePlayer extends Fake implements Player {
  final _FakePlayerStream fakeStream = _FakePlayerStream();
  final _FakePlayerState fakeState = _FakePlayerState();

  final List<Media> openedMedia = <Media>[];
  Future<void> Function(Media media)? onOpen;
  bool disposed = false;

  @override
  PlayerStream get stream => fakeStream;

  @override
  PlayerState get state => fakeState;

  @override
  PlatformPlayer? get platform => null;

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    final media = playable as Media;
    openedMedia.add(media);
    if (onOpen != null) {
      await onOpen!(media);
    }
  }

  @override
  Future<void> play() async {
    fakeState.playing = true;
    fakeStream.playingController.add(true);
  }

  @override
  Future<void> pause() async {
    fakeState.playing = false;
    fakeStream.playingController.add(false);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await fakeStream.close();
  }

  void emitPlaying(bool value) {
    fakeState.playing = value;
    fakeStream.playingController.add(value);
  }

  void emitError(String message) {
    fakeStream.errorController.add(message);
  }

  void emitCompleted(bool completed) {
    fakeStream.completedController.add(completed);
  }

  void emitVideoParams({int w = 1920, int h = 1080}) {
    fakeState.width = w;
    fakeState.height = h;
    fakeStream.videoParamsController.add(VideoParams(w: w, h: h));
  }
}

class _FakePlayerService extends Fake implements PlayerService {
  final PlayInfoResponse playInfo;

  _FakePlayerService(this.playInfo);

  @override
  Future<PlayInfoResponse> getPlayInfo(
    String guid, {
    String? mediaGuid,
  }) async {
    return playInfo;
  }

  @override
  Future<void> updateLivePlayRecord(LivePlayRecordRequest request) async {}
}

class _FakePlayerSessionCoordinator extends Fake
    implements PlayerSessionCoordinator {
  Future<PreparedPlaySource> Function(String playUri)? onPrepare;

  @override
  Future<PreparedPlaySource> preparePlaySourceForMediaKit({
    bool isStrm = false,
    required String playUri,
    required SubtitleStream? currentSubtitleStream,
  }) async {
    if (onPrepare != null) {
      return onPrepare!(playUri);
    }
    return PreparedPlaySource(
      playUri: playUri,
      useHlsSubtitleOverlay: false,
    );
  }

  @override
  Map<String, String> buildPlayerHeaders() => const <String, String>{};
}

PlayInfoResponse _buildLivePlayInfo({
  List<LiveChannelSource>? channels,
}) {
  return PlayInfoResponse(
    grandGuid: 'live-grand',
    guid: 'live-guid',
    parentGuid: 'live-parent',
    ts: 0,
    type: 'LiveChannel',
    videoGuid: '',
    audioGuid: '',
    subtitleGuid: '',
    mediaGuid: 'live-media',
    item: ItemResponse(
      guid: 'live-guid',
      trimId: 'trim-live',
      tvTitle: '',
      parentTitle: '',
      title: 'CCTV-1',
      posters: '',
      posterWidth: 0,
      posterHeight: 0,
      voteAverage: '0',
      isFavorite: 0,
      isWatched: 0,
      watchedTs: 0,
      seasonNumber: 0,
      numberOfSeasons: 0,
      numberOfEpisodes: 0,
      localNumberOfEpisodes: 0,
      localNumberOfSeasons: 0,
      canPlay: 1,
      type: 'LiveChannel',
      playError: '',
      parentGuid: 'live-parent',
      ancestorName: '',
      playItemGuid: 'live-guid',
      duration: 0,
      logicType: 0,
      episodeNumber: 0,
    ),
    liveChannels: channels ??
        <LiveChannelSource>[
          LiveChannelSource(
            guid: 'ch-1',
            path: 'http://iptv.example.com/live/ch1.m3u8',
            fileName: '线路 1',
            sortNum: 0,
          ),
          LiveChannelSource(
            guid: 'ch-2',
            path: 'http://iptv.example.com/live/ch2.m3u8',
            fileName: '线路 2',
            sortNum: 1,
          ),
        ],
    directLinkAudioIndex: -1,
  );
}

void main() {
  const windowManagerChannel = MethodChannel('window_manager');

  late SharedPreferences prefs;
  late _FakePlayer fakePlayer;
  late _FakePlayerService fakePlayerService;
  late _FakePlayerSessionCoordinator fakeCoordinator;

  Future<void> pumpLiveScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          playerServiceProvider.overrideWithValue(fakePlayerService),
          playerSessionCoordinatorProvider.overrideWithValue(fakeCoordinator),
        ],
        child: FluentApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...FluentLocalizations.localizationsDelegates,
          ],
          supportedLocales: const [Locale('zh'), Locale('en')],
          locale: const Locale('zh'),
          home: LivePlayerScreen(
            guid: 'live-guid',
            playerFactory: () => fakePlayer,
            videoViewBuilder: (_, _) => const SizedBox.expand(
              key: ValueKey('fake-live-video-surface'),
            ),
          ),
        ),
      ),
    );
    // Let initState -> _initializePlayer -> _loadPlayInfo -> _openChannel settle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 150));
  }

  Future<void> unmountLiveScreen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 150));
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'base_url': 'https://nas.example.com',
    });
    prefs = await SharedPreferences.getInstance();
    fakePlayer = _FakePlayer();
    fakePlayerService = _FakePlayerService(_buildLivePlayInfo());
    fakeCoordinator = _FakePlayerSessionCoordinator();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(windowManagerChannel, (call) async {
      switch (call.method) {
        case 'isFullScreen':
        case 'isMaximized':
        case 'isAlwaysOnTop':
          return false;
        case 'getBounds':
          return <String, double>{
            'x': 0.0,
            'y': 0.0,
            'width': 1280.0,
            'height': 720.0,
          };
        case 'getAllDisplays':
          return const <Object>[];
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(windowManagerChannel, null);
  });

  group('LivePlayerScreen error handling', () {
    testWidgets(
      'Given an active live channel, When a fatal mpv error arrives, Then error overlay appears immediately',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await pumpLiveScreen(tester);
        expect(fakePlayer.openedMedia, hasLength(1));
        expect(find.byKey(const ValueKey('live-error')), findsNothing);

        fakePlayer.emitError(
          'Failed to open http://iptv.example.com/live/ch1.m3u8.',
        );
        await tester.pump();

        expect(find.byKey(const ValueKey('live-error')), findsOneWidget);

        await unmountLiveScreen(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );

    testWidgets(
      'Given no video output yet, When a non-fatal decoder error arrives, Then error overlay waits for the 5-second grace period',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await pumpLiveScreen(tester);
        fakePlayer.emitError('Could not open codec.');
        await tester.pump();

        // Suppressed during the 5-second grace period.
        expect(find.byKey(const ValueKey('live-error')), findsNothing);
        await tester.pump(const Duration(seconds: 4));
        expect(find.byKey(const ValueKey('live-error')), findsNothing);

        // Surfaces after the 5-second grace period expires without video output.
        await tester.pump(const Duration(seconds: 1));
        expect(find.byKey(const ValueKey('live-error')), findsOneWidget);

        await unmountLiveScreen(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );

    testWidgets(
      'Given a pending non-fatal grace timer, When videoParams arrive within 5 seconds, Then error overlay never appears',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await pumpLiveScreen(tester);
        fakePlayer.emitError('Could not open codec.');
        await tester.pump(const Duration(seconds: 2));
        expect(find.byKey(const ValueKey('live-error')), findsNothing);

        fakePlayer.emitVideoParams(w: 1920, h: 1080);
        fakePlayer.emitPlaying(true);
        await tester.pump();

        // Advance well past the 5-second grace period.
        await tester.pump(const Duration(seconds: 6));
        expect(find.byKey(const ValueKey('live-error')), findsNothing);

        // Subsequent non-fatal decoder errors while video output exists are ignored.
        fakePlayer.emitError('Cannot load libcuda.so.1');
        await tester.pump(const Duration(seconds: 6));
        expect(find.byKey(const ValueKey('live-error')), findsNothing);

        await unmountLiveScreen(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );

    testWidgets(
      'Given an existing error overlay, When videoParams arrive with valid dimensions, Then the error overlay is cleared',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await pumpLiveScreen(tester);
        fakePlayer.emitError('tcp: Connection refused');
        await tester.pump();
        expect(find.byKey(const ValueKey('live-error')), findsOneWidget);

        // Zero dimensions are ignored.
        fakePlayer.emitVideoParams(w: 0, h: 0);
        await tester.pump();
        expect(find.byKey(const ValueKey('live-error')), findsOneWidget);

        // Valid video output clears the error overlay.
        fakePlayer.emitVideoParams(w: 1280, h: 720);
        await tester.pump();
        expect(find.byKey(const ValueKey('live-error')), findsNothing);

        await unmountLiveScreen(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );

    testWidgets(
      'Given completed event, When video output is absent vs present, Then error overlay only shows when video never appeared',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await pumpLiveScreen(tester);
        fakePlayer.emitCompleted(true);
        await tester.pump();
        expect(find.byKey(const ValueKey('live-error')), findsOneWidget);

        // Once video output appears, error clears and subsequent completed is ignored.
        fakePlayer.emitVideoParams(w: 1920, h: 1080);
        await tester.pump();
        expect(find.byKey(const ValueKey('live-error')), findsNothing);

        fakePlayer.emitCompleted(true);
        await tester.pump();
        expect(find.byKey(const ValueKey('live-error')), findsNothing);

        await unmountLiveScreen(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );

    testWidgets(
      'Given channel switch in progress, When previous stream emits completed, videoParams, or grace timer expires, Then new channel is unaffected',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await pumpLiveScreen(tester);
        expect(fakePlayer.openedMedia, hasLength(1));

        // Start a non-fatal error grace timer on channel 1.
        fakePlayer.emitError('Could not open codec.');
        await tester.pump(const Duration(seconds: 2));
        expect(find.byKey(const ValueKey('live-error')), findsNothing);

        // Suspend opening channel 2 so we can inject stale events mid-switch.
        final channel2OpenCompleter = Completer<void>();
        fakePlayer.onOpen = (media) async {
          if (media.uri.contains('ch2.m3u8')) {
            await channel2OpenCompleter.future;
          }
        };

        // Hover to reveal overlay and open the channel selector flyout.
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);

        await mouse.moveTo(
          tester.getCenter(find.byKey(const ValueKey('live-channel-button'))),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(
          find.byKey(const ValueKey('live-channel-item-1')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('live-channel-item-1')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Channel 2 open is now in flight; emit stale events from channel 1.
        expect(fakePlayer.openedMedia, hasLength(2));
        fakePlayer.emitCompleted(true);
        fakePlayer.emitVideoParams(w: 1920, h: 1080);
        fakePlayer.emitError('tcp: Connection refused');
        // Advance past channel 1's original 5-second grace timer.
        await tester.pump(const Duration(seconds: 5));

        expect(find.byKey(const ValueKey('live-error')), findsNothing);

        // Complete channel 2 open.
        channel2OpenCompleter.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));

        // Channel 2 opens cleanly with no stale error.
        expect(find.byKey(const ValueKey('live-error')), findsNothing);

        // Because stale videoParams from channel 1 were ignored, a genuine
        // completed event on channel 2 (without channel 2 video output) still
        // surfaces the error overlay.
        fakePlayer.emitCompleted(true);
        await tester.pump();
        expect(find.byKey(const ValueKey('live-error')), findsOneWidget);

        await unmountLiveScreen(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );
  });
}
