import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/fly_narwhal_remote_data_source.dart';
import 'package:fly_narwhal/data/models/fly_narwhal/index.dart';
import 'package:fly_narwhal/data/storage/fly_narwhal_settings.dart';
import 'package:fly_narwhal/data/storage/thumbnail_sprite_cache.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/providers/thumbnail/player_thumbnail_controller.dart';
import 'package:mocktail/mocktail.dart';

class _Remote extends Mock implements FlyNarwhalRemoteDataSource {}

class _Settings extends Mock implements FlyNarwhalSettings {}

ui.Image _image(int size) {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xffabcdef), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(size, size);
  picture.dispose();
  return image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Remote remote;
  late _Settings settings;
  late ThumbnailDecodedSheetCache cache;
  setUp(() {
    remote = _Remote();
    settings = _Settings();
    cache = ThumbnailDecodedSheetCache();
    when(() => settings.enabled).thenReturn(true);
    when(
      () =>
          remote.getThumbnailStatus('movie', filePath: any(named: 'filePath')),
    ).thenAnswer(
      (_) async => const Success(
        SmartAnalysisResult(
          data: ThumbnailMetadata(
            guid: 'movie',
            status: ThumbnailTaskStatus.completed,
            intervalMs: 1000,
            thumbWidth: 8,
            thumbHeight: 8,
            tileCols: 1,
            tileRows: 1,
            sheetCount: 10,
            durationMs: 10000,
            generation: 1,
          ),
        ),
      ),
    );
  });
  tearDown(() => cache.clear());

  test('oversized entry evicts several sheets but leaves the current handle usable', () {
    cache = ThumbnailDecodedSheetCache(maxBytes: 512);
    final a = _image(8), b = _image(8), c = _image(16);
    final displayed = a.clone();
    cache.put('movie', 1, 0, a);
    cache.put('movie', 1, 1, b);
    cache.put('movie', 1, 2, c);
    expect(a.debugDisposed, isTrue);
    expect(b.debugDisposed, isTrue);
    expect(c.debugDisposed, isFalse);
    expect(cache.canPrefetch(c), isFalse);
    cache.clear();
    expect(c.debugDisposed, isTrue);
    expect(displayed.debugDisposed, isFalse);
    displayed.dispose();
  });

  test('the fifth sheet evicts the least recently used sheet', () {
    final images = List.generate(5, (_) => _image(8));
    for (var i = 0; i < 4; i++) {
      cache.put('movie', 1, i, images[i]);
    }
    cache.get('movie', 1, 0);
    cache.put('movie', 1, 4, images.last);
    expect(images[1].debugDisposed, isTrue);
    expect(images.first.debugDisposed, isFalse);
  });

  test(
    'last listener releases the family and a new session refreshes metadata',
    () async {
      final container = ProviderContainer(
        overrides: [
          flyNarwhalRemoteDataSourceProvider.overrideWithValue(remote),
          flyNarwhalSettingsProvider.overrideWithValue(settings),
        ],
      );
      addTearDown(container.dispose);
      final provider = playerThumbnailControllerProvider((
        guid: 'movie',
        filePath: '/movie',
      ));
      final first = container.listen(provider, (_, _) {});
      await container.pump();
      expect(first.read()?.isReady, isTrue);
      dropAllDecodedSpriteSheets(container);
      first.close();
      await container.pump();
      expect(container.exists(provider), isFalse);
      final second = container.listen(provider, (_, _) {});
      await container.pump();
      expect(second.read()?.isReady, isTrue);
      verify(() => remote.getThumbnailStatus('movie', filePath: '/movie'))
          .called(2);
      second.close();
    },
  );

  test(
    'clearing or disposing cannot repopulate a sheet from late fetches',
    () async {
      final response = Completer<ApiResult<Uint8List>>();
      final started = Completer<void>();
      when(
        () => remote.fetchSpriteBytes(guid: 'movie', index: 0, generation: 1),
      ).thenAnswer((_) {
        if (!started.isCompleted) started.complete();
        return response.future;
      });
      final controller = PlayerThumbnailController(
        remote,
        settings,
        ThumbnailSpriteCache(),
        cache,
        'movie',
      );
      await controller.init();
      final pending = controller.previewAt(Duration.zero);
      await started.future.timeout(const Duration(seconds: 3));
      controller.dropDecodedSheets();
      response.complete(Success(Uint8List.fromList([1])));
      expect(await pending, isNull);
      expect(cache.contains('movie', 1, 0), isFalse);
      final image = _image(8);
      cache.put('movie', 1, 0, image);
      final preview = await controller.previewAt(Duration.zero);
      controller.dispose();
      expect(image.debugDisposed, isTrue);
      expect(preview!.image.debugDisposed, isFalse);
      preview.image.dispose();
    },
  );

  test(
    'four 3200x1800 sheets release on exit even after a live cache reset',
    () async {
      final controller = PlayerThumbnailController(
        remote,
        settings,
        ThumbnailSpriteCache(),
        cache,
        'movie',
      );
      await controller.init();
      final sheets = List.generate(4, (i) {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder)
            .drawColor(const ui.Color(0xff113355), ui.BlendMode.src);
        final picture = recorder.endRecording();
        final image = picture.toImageSync(3200, 1800);
        picture.dispose();
        cache.put('movie', 1, i, image);
        return image;
      });
      final displayed = await controller.previewAt(const Duration(seconds: 1));
      expect(displayed!.image.isCloneOf(sheets[1]), isTrue);
      expect(sheets.every((image) => !image.debugDisposed), isTrue);
      controller.dropDecodedSheets();
      expect(sheets.every((image) => image.debugDisposed), isTrue);
      expect(displayed.image.debugDisposed, isFalse);
      displayed.image.dispose();
      final next = _image(8);
      cache.put('movie', 1, 0, next);
      controller.dispose();
      expect(next.debugDisposed, isTrue);
    },
  );

  test('rapid sweeps use two slots and skip obsolete waiting sheets', () async {
    final requests = <int>[];
    final started = Completer<void>();
    final pending = Completer<ApiResult<Uint8List>>();
    when(
      () => remote.fetchSpriteBytes(
        guid: 'movie',
        index: any(named: 'index'),
        generation: 1,
      ),
    ).thenAnswer((call) {
      requests.add(call.namedArguments[#index] as int);
      if (requests.length == 2) started.complete();
      return pending.future;
    });
    final controller = PlayerThumbnailController(
      remote,
      settings,
      ThumbnailSpriteCache(),
      cache,
      'movie',
    );
    addTearDown(controller.dispose);
    await controller.init();
    final previews = List.generate(
      10,
      (i) => controller.previewAt(Duration(seconds: i)),
    );
    await started.future.timeout(const Duration(seconds: 3));
    expect(requests, unorderedEquals([0, 1]));
    pending.complete(Success(Uint8List(0)));
    await Future.wait(previews);
    expect(requests, unorderedEquals([0, 1, 9]));
  });
}
