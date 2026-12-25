import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fly_narwhal/core/constants/app_constants.dart';
import 'package:fly_narwhal/core/network/dio_client.dart';
import 'package:fly_narwhal/data/datasources/remote/media_remote_data_source.dart';
import 'package:fly_narwhal/data/models/home_models.dart';
import 'package:fly_narwhal/data/models/media_library_cover.dart';
import 'package:fly_narwhal/data/models/user_info.dart';
import 'package:fly_narwhal/ui/features/home/home_view_model.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/features/home/widgets/media_lib_card_row.dart';

import 'package:fly_narwhal/ui/features/settings/widgets/settings_glass_controls.dart';

void main() {
  testWidgets('admin can open cover menu when hovering library', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryCoverProvider('library')
              .overrideWith((ref) async => const MediaLibraryCover()),
          userInfoProvider.overrideWith((ref) => _AdminNotifier(ref)),
        ],
        child: FluentApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaLibCardRow(
            items: [
              MediaDbListResponse(
                guid: 'library',
                title: 'Sample',
                category: 'Others',
              ),
            ],
            onItemClick: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final menu = find.byKey(const ValueKey('library-cover-menu-library'));
    expect(menu, findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('media-lib-card-Sample'))),
    );
    await tester.pumpAndSettle();
    final opacity = tester.widget<AnimatedOpacity>(
      find.ancestor(of: menu, matching: find.byType(AnimatedOpacity)).first,
    );
    expect(opacity.opacity, 1);
    final icon = tester.widget<Icon>(
      find.descendant(of: menu, matching: find.byIcon(FluentIcons.more)),
    );
    expect(icon.color, Colors.white);
    final tooltip = tester.widget<Tooltip>(
      find.ancestor(of: menu, matching: find.byType(Tooltip)).first,
    );
    expect(tooltip.message, 'More');
    final button = tester.widget<IconButton>(menu);
    expect(button.style?.backgroundColor?.resolve({}), isNotNull);
    await mouse.moveTo(tester.getCenter(menu));
    await tester.pumpAndSettle();
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.click,
    );
    await tester.tap(menu);
    await tester.pumpAndSettle();
    final edit = find.byKey(const ValueKey('library-cover-edit'));
    expect(edit, findsOneWidget);
    await mouse.moveTo(tester.getCenter(edit));
    await tester.pumpAndSettle();
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.click,
    );
    final toggle = find.byKey(const ValueKey('library-cover-title-below'));
    final cards = find.byType(MediaLibraryCard);
    final frames = find.descendant(
      of: cards,
      matching: find.byType(AspectRatio),
    );
    final homeSize = tester.getSize(frames.first);
    for (final action in ['Cancel', 'OK']) {
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(tester.widget<SettingsGlassSwitch>(toggle).value, isFalse);
      final switchPosition = tester.getCenter(toggle);
      final previewFrames = find.descendant(
        of: find.byKey(const ValueKey('library-cover-dialog')),
        matching: frames,
      );
      expect(previewFrames, findsNWidgets(2));
      final bounds = [
        for (final frame in [previewFrames.first, previewFrames.last])
          tester.getRect(frame),
      ];
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.getCenter(toggle), switchPosition);
      expect(tester.getRect(previewFrames.first), bounds.first);
      expect(tester.getRect(previewFrames.last), bounds.last);
      expect(
        tester
            .widgetList<MediaLibraryCard>(cards)
            .where((card) => card.titleBelow),
        hasLength(2),
      );
      expect(prefs.getBool('libraryTitleBelow::library::admin'), isNull);
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(tester.widget<MediaLibraryCard>(cards).titleBelow, action == 'OK');
      expect(tester.getSize(frames.first), homeSize);
      if (action == 'Cancel') {
        await tester.tap(menu);
        await tester.pumpAndSettle();
      }
    }
    expect(prefs.getBool('libraryTitleBelow::library::admin'), isTrue);
  });

  test('library list preserves custom cover metadata and older payloads', () {
    final json = <String, dynamic>{
      'guid': 'library',
      'title': 'Sample',
      'category': 'Others',
    };
    expect(MediaDbListResponse.fromJson(json).posterType, 0);
    final library = MediaDbListResponse.fromJson({
      ...json,
      'poster': '/custom.webp',
      'poster_type': 1,
    });
    expect(library.posterType, 1);
    expect(library.toJson()['poster'], '/custom.webp');
  });

  test(
    'uploads poster multipart and switches to default retaining the path',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            handler.resolve(
              Response<dynamic>(
                requestOptions: request,
                data: {
                  'code': 0,
                  'msg': '',
                  if (request.path == ApiEndpoints.imageTempUpload)
                    'data': {'hash_path': '/custom.webp'},
                },
              ),
            );
          },
        ),
      );
      final remote = MediaRemoteDataSource(
        DioClient.withCallbacks(
          getToken: null,
          getCookie: null,
          getBaseUrl: null,
          dio: dio,
        ),
      );
      final path = (await remote.uploadLibraryCover(
        Uint8List.fromList([1, 2, 3]),
      )).getOrThrow();
      final form = requests.single.data as FormData;
      expect(Map.fromEntries(form.fields), {'image_type': 'poster'});
      expect(form.files.single.key, 'file');
      expect(form.files.single.value.contentType.toString(), 'image/png');
      expect(
        (await remote.setLibraryCover(
          guid: 'library',
          isCustom: false,
          poster: path,
        )).getOrThrow(),
        isTrue,
      );
      expect(requests.last.path, ApiEndpoints.mediaDbSetPoster);
      expect(requests.last.data, {
        'guid': 'library',
        'poster_type': 0,
        'poster': '/custom.webp',
      });
    },
  );

  testWidgets('custom cover fills a 16:9 region and mirrors beneath title', (
    tester,
  ) async {
    await tester.pumpWidget(
      FluentApp(
        home: Center(
          child: MediaLibraryCard(
            title: 'Sample',
            posters: const ['/default.webp'],
            category: 'Others',
            customPoster: '/custom.webp',
            baseUrl: 'http://localhost',
            httpHeaders: null,
            scaleFactor: 1,
            isHovered: false,
            cacheManager: DefaultCacheManager(),
          ),
        ),
      ),
    );
    final main = find.byKey(const ValueKey('media-library-custom-cover'));
    expect(main, findsOneWidget);
    final size = tester.getSize(main);
    expect(size.width / size.height, closeTo(16 / 9, .03));
    final images = tester.widgetList<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(images.map((image) => image.memCacheWidth), [400, 400]);
    expect(images.map((image) => image.imageUrl), [
      'http://localhost/v/api/v1/sys/img/custom.webp?w=400',
      'http://localhost/v/api/v1/sys/img/custom.webp?w=400',
    ]);
    expect(
      tester.getRect(find.text('Sample')).center.dy,
      greaterThan(tester.getRect(main).bottom),
    );
  });
}

class _AdminNotifier extends UserInfoNotifier {
  _AdminNotifier(Ref ref)
    : super(
        ref.read(preferencesManagerProvider),
        ref.read(userRemoteDataSourceProvider),
        () async {},
      ) {
    state = AsyncValue.data(
      UserInfo(guid: 'admin', username: 'admin', isAdmin: 1),
    );
  }
}
