import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;
import 'package:fly_narwhal/data/models/fly_narwhal/danmaku.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/settings_glass_controls.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/providers/video_downloads.dart';
import 'package:fly_narwhal/ui/features/downloads/download_list_poster.dart';
import 'package:fly_narwhal/ui/features/downloads/downloads_button.dart';
import 'package:fly_narwhal/ui/features/downloads/video_download_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Task extends Fake implements VideoTask {
  _Task(this.title, this.status);

  @override
  final String title;
  @override
  VideoStatus status;
  @override
  bool get active => const {
    VideoStatus.preparing,
    VideoStatus.waitingForTranscode,
    VideoStatus.transcoding,
    VideoStatus.downloading,
  }.contains(status);
  @override
  double? transcodePercent;
  @override
  String get path => '/Downloads/$title.mkv';
  @override
  String get quality => '4k';
  @override
  int received = 1024;
  @override
  int total = 2048;
  @override
  int get speed => 1024;
  @override
  String get itemGuid => 'item';
  @override
  String get mediaGuid => 'media';
  @override
  String? get posterPath => null;
  @override
  String? get posterFile => null;
  @override
  String? get danmakuFile => null;
  @override
  String? get danmakuRequestJson => null;
}

class _Manager extends ChangeNotifier implements VideoDownloads {
  _Manager({List<VideoTask>? tasks})
    : tasks =
          tasks ??
          <VideoTask>[
            for (var i = 0; i < 16; i++)
              _Task('Film $i', VideoStatus.downloading),
            _Task('Complete', VideoStatus.completed),
          ];

  int calls = 0;
  final removeCalls = <(VideoTask, bool)>[];
  final started = <Map<String, String>>[];
  @override
  final List<VideoTask> tasks;

  @override
  Future<List<String>> qualities(String itemGuid, String mediaGuid) async {
    expect((itemGuid, mediaGuid), ('movie', 'file'));
    calls++;
    return ['4k', '1080p', '720p', '480p', '360p'];
  }

  @override
  void remove(VideoTask task, {bool deleteFiles = false}) {
    removeCalls.add((task, deleteFiles));
    tasks.remove(task);
    notifyListeners();
  }

  void updateTask(_Task task, VideoStatus status, {double? percent}) {
    task.status = status;
    task.transcodePercent = percent;
    notifyListeners();
  }

  @override
  Future<void> pause(VideoTask task) async {
    (task as _Task).status = VideoStatus.paused;
    notifyListeners();
  }

  @override
  void resume(VideoTask task) {
    (task as _Task).status = VideoStatus.downloading;
    notifyListeners();
  }

  @override
  Future<void> removeAll(
    Iterable<VideoTask> selection, {
    bool deleteFiles = false,
  }) async {
    for (final task in selection) {
      removeCalls.add((task, deleteFiles));
    }
    tasks.removeWhere(selection.contains);
    notifyListeners();
  }

  @override
  void cancel(VideoTask task) => fail('Unexpected cancellation');

  @override
  bool start({
    required String itemGuid,
    required String mediaGuid,
    required String title,
    required String fileName,
    required String quality,
    required String directory,
    String? posterPath,
    String? posterFile,
    String? danmakuFile,
    String? danmakuRequestJson,
  }) {
    started.add(<String, String>{
      'title': title,
      'fileName': fileName,
      'quality': quality,
      'directory': directory,
    });
    return true;
  }
}

void main() {
  Future<_Manager> pump(
    WidgetTester tester, {
    bool agreed = false,
    Brightness brightness = Brightness.light,
    _Manager? manager,
    bool flyNarwhalServer = false,
    String? baseDirectory,
    String title = 'Title',
    bool compact = true,
  }) async {
    SharedPreferences.setMockInitialValues({
      if (agreed) 'video_download_disclaimer_accepted_v1': true,
      if (baseDirectory != null)
        'account.test-user.videoDownload.directory': baseDirectory
      else if (!agreed || flyNarwhalServer)
        'account.test-user.videoDownload.directory': Directory.systemTemp.path,
      'account.another-user.videoDownload.directory': 'other',
      if (flyNarwhalServer) ...{
        'test-user::fly_narwhal_server_enabled': true,
        'test-user::fly_narwhal_server_base_url': 'http://127.0.0.1:9',
        'test-user::fly_narwhal_server_auth_code': 'test-code',
      },
    });
    final prefs = await SharedPreferences.getInstance();
    manager ??= _Manager();
    final currentManager = manager;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          currentUserGuidProvider.overrideWithValue('test-user'),
          videoDownloadsProvider.overrideWith((_) => currentManager),
        ],
        child: FluentApp(
          locale: const Locale('zh'),
          theme: FluentThemeData(brightness: brightness),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DownloadsButton(compact: compact),
              Consumer(
                builder: (context, ref, _) => Button(
                  onPressed: () => showVideoDownloadDialog(
                    context,
                    ref,
                    itemGuid: 'movie',
                    mediaGuid: 'file',
                    title: title,
                    fileName: 'file.mkv',
                    danmakuRequest: flyNarwhalServer
                        ? const DanmakuRequest(
                            doubanId: '',
                            episodeNumber: 0,
                            episodeTitle: 'Title',
                            title: 'Title',
                            seasonNumber: 0,
                            season: true,
                            guid: 'movie',
                            parentGuid: '',
                          )
                        : null,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return currentManager;
  }

  Future<void> settleDownload(WidgetTester tester, _Manager manager) async {
    for (var i = 0; i < 10 && manager.started.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }
  }

  for (final interrupted in [false, true]) {
    testWidgets(
      'popover scales from top left and fades out (interrupted: $interrupted)',
      (tester) async {
        await pump(tester);
        await tester.tap(find.byType(DownloadsButton));
        await tester.pump();
        await tester.pump();
        final panel = find.byKey(const ValueKey('downloads-popover-scale'));
        double scale() => tester.widget<Transform>(panel).transform.entry(0, 0);
        double opacity() => tester
            .widget<FadeTransition>(
              find
                  .ancestor(of: panel, matching: find.byType(FadeTransition))
                  .first,
            )
            .opacity
            .value;
        expect(scale(), closeTo(.8, .001));
        expect(opacity(), 0);
        expect(tester.widget<Transform>(panel).alignment, Alignment.topLeft);
        final anchor = tester.getTopLeft(find.byType(FlyoutContent));
        await tester.pump(const Duration(milliseconds: 60));
        expect(scale(), inExclusiveRange(.8, 1));
        expect(opacity(), inExclusiveRange(0, 1));
        expect(tester.getTopLeft(find.byType(FlyoutContent)), anchor);
        if (!interrupted) {
          await tester.pump(const Duration(milliseconds: 120));
          expect(scale(), inExclusiveRange(1, 1.02));
          await tester.pumpAndSettle();
          expect(scale(), 1);
          expect(opacity(), 1);
        }
        final before = scale();
        final alpha = opacity();
        await tester.tapAt(const Offset(760, 540));
        await tester.pump();
        await tester.pump(Duration(milliseconds: interrupted ? 12 : 80));
        expect(opacity(), inExclusiveRange(0, alpha));
        expect(scale(), closeTo(before, .0001));
        await tester.pumpAndSettle();
        expect(panel, findsNothing);
      },
    );
  }

  testWidgets(
    'title-bar popover scales from top right toward bottom left',
    (tester) async {
      await pump(tester, compact: false);
      await tester.tap(find.byType(DownloadsButton));
      await tester.pump();
      await tester.pump();
      final panel = find.byKey(const ValueKey('downloads-popover-scale'));
      expect(tester.widget<Transform>(panel).alignment, Alignment.topRight);
      final anchor = tester.getTopRight(find.byType(FlyoutContent));
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getTopRight(find.byType(FlyoutContent)), anchor);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'directory picker fills the glass editor, cancel keeps its value and accounts stay isolated',
    (tester) async {
      final parent = Directory.systemTemp.absolute.path;
      final picked = Directory.current.absolute.path;
      final finalPicked = p.join(picked, 'Title');
      await pump(tester, agreed: true);
      final prefs = await SharedPreferences.getInstance();
      final field = find.byKey(const ValueKey('video-download-path'));
      String value() => tester.widget<TextBox>(field).controller!.text;
      const channel = MethodChannel('plugins.flutter.io/file_selector');
      final messenger = tester.binding.defaultBinaryMessenger;
      final initialPaths = <String?>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'getDirectoryPath');
        initialPaths.add(call.arguments['initialDirectory'] as String?);
        return initialPaths.length == 1 ? picked : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      Future<void> tap(Finder finder) async {
        await tester.runAsync(() async {
          await tester.tap(finder);
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();
      }

      await tap(find.text('Open'));
      expect(find.byType(SettingsGlassTextBox), findsOneWidget);
      expect(value(), isNot('other'));
      await tester.enterText(field, parent);
      expect(value(), parent);
      final browse = find.byKey(const ValueKey('video-download-browse'));
      await tap(browse);
      expect(value(), finalPicked);
      for (var i = 0; i < 100 && !tester.widget<TextBox>(field).enabled; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(tester.widget<TextBox>(field).enabled, isTrue);
      await tap(browse);
      await tester.runAsync(() async {
        for (var i = 0; i < 100 && initialPaths.length < 2; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
      expect(value(), finalPicked);
      expect(initialPaths, [parent, picked]);
      await tap(find.text('取消'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      });
      await tester.pumpAndSettle();
      expect(
        prefs.getString('account.test-user.videoDownload.directory'),
        picked,
      );
      expect(
        prefs.getString('account.another-user.videoDownload.directory'),
        'other',
      );
      await tap(find.text('Open'));
      expect(value(), finalPicked);
      await tester.enterText(field, 'relative/path');
      await tap(find.text('下载'));
      expect(find.textContaining('绝对目录'), findsOneWidget);
      await tap(find.text('取消'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      });
      await tester.pumpAndSettle();
      expect(
        prefs.getString('account.test-user.videoDownload.directory'),
        picked,
      );
    },
  );

  testWidgets(
    'dialog shows final folder path without video extension and downloads there',
    (tester) async {
      final base = Directory.systemTemp.createTempSync('download-dialog-test');
      addTearDown(() => base.deleteSync(recursive: true));
      final expected = p.join(base.path, 'BigBuckBunny');
      final manager = _Manager(tasks: const <VideoTask>[]);
      await pump(
        tester,
        agreed: true,
        baseDirectory: base.path,
        title: 'BigBuckBunny.mp4',
        manager: manager,
      );
      final field = find.byKey(const ValueKey('video-download-path'));
      String value() => tester.widget<TextBox>(field).controller!.text;

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(value(), expected);
      expect(value(), isNot(endsWith('.mp4')));

      await tester.runAsync(() async {
        await tester.tap(find.text('下载'));
        await Future<void>.delayed(const Duration(milliseconds: 80));
      });
      await tester.pumpAndSettle();
      await settleDownload(tester, manager);
      expect(manager.started, hasLength(1));
      expect(manager.started.single['directory'], expected);
      expect(Directory(expected).existsSync(), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('account.test-user.videoDownload.directory'),
        base.path,
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(value(), expected);
    },
  );

  testWidgets(
    'picker appends the movie folder and starts in the displayed directory',
    (tester) async {
      final base = Directory.systemTemp.createTempSync('download-picker-base');
      final picked = Directory.systemTemp.createTempSync(
        'download-picker-picked',
      );
      addTearDown(() {
        base.deleteSync(recursive: true);
        picked.deleteSync(recursive: true);
      });
      final manager = _Manager(tasks: const <VideoTask>[]);
      await pump(
        tester,
        agreed: true,
        baseDirectory: base.path,
        title: 'Serie.mkv',
        manager: manager,
      );
      final channel = MethodChannel('plugins.flutter.io/file_selector');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'getDirectoryPath');
        return picked.path;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      Future<void> tap(Finder finder) async {
        await tester.runAsync(() async {
          await tester.tap(finder);
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();
      }

      final expected = p.join(picked.path, 'Serie');
      await tap(find.text('Open'));
      final field = find.byKey(const ValueKey('video-download-path'));
      String value() => tester.widget<TextBox>(field).controller!.text;
      expect(value(), p.join(base.path, 'Serie'));

      await tap(find.byKey(const ValueKey('video-download-browse')));
      expect(value(), expected);

      await tap(find.text('下载'));
      await settleDownload(tester, manager);
      expect(manager.started, hasLength(1));
      expect(manager.started.single['directory'], expected);
      expect(Directory(expected).existsSync(), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('account.test-user.videoDownload.directory'),
        picked.path,
      );
    },
  );

  testWidgets(
    'consent precedes quality fetch and persists only after accepting',
    (tester) async {
      final manager = await pump(tester);
      Future<void> tap(String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      await tap('Open');
      expect(find.text('免责声明'), findsOneWidget);
      await tap('取消');
      expect(manager.calls, 0);
      await tap('Open');
      await tap('同意并继续');
      expect(manager.calls, 1);
      final poster = tester.getSize(
        find.byKey(const ValueKey('video-download-poster')),
      );
      expect(poster.aspectRatio, closeTo(16 / 9, .001));
      expect(find.text('Title'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('video-download-resolution')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('720p').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ComboBox<String>>(find.byType(ComboBox<String>)).value,
        '720p',
      );
      await tap('取消');
      await tap('Open');
      expect(manager.calls, 2);
      expect(find.text('免责声明'), findsNothing);
      expect(find.textContaining('原画'), findsOneWidget);
    },
  );

  testWidgets(
    'caption flyout shows speed, scrolls and separates completed items',
    (tester) async {
      final manager = await pump(tester);
      await tester.tap(find.byType(DownloadsButton));
      await tester.pumpAndSettle();
      expect(find.textContaining('1.00 KB/s'), findsWidgets);
      expect(find.text('Complete'), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, -1600));
      await tester.pumpAndSettle();
      expect(find.text('Film 15'), findsOneWidget);
      await tester.tap(find.text('已下载'));
      await tester.pumpAndSettle();
      expect(find.text('Complete'), findsOneWidget);
      manager.remove(manager.tasks.last);
      await tester.pumpAndSettle();
      expect(find.text('暂无已下载的视频'), findsOneWidget);
    },
  );
  testWidgets('danmaku option is a toggle switch above the save location', (
    tester,
  ) async {
    await pump(tester, agreed: true, flyNarwhalServer: true);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final toggle = find.byKey(const ValueKey('video-download-danmaku'));
    expect(toggle, findsOneWidget);
    expect(tester.widget<SettingsGlassSwitch>(toggle).value, isFalse);
    final danmakuLabel = find.text('同时下载弹幕');
    expect(danmakuLabel, findsOneWidget);
    final directoryLabel = find.text('保存位置');
    expect(directoryLabel, findsOneWidget);
    expect(
      tester.getTopLeft(toggle).dy,
      lessThan(tester.getTopLeft(directoryLabel).dy),
    );
    expect(
      (tester.getCenter(toggle).dy - tester.getCenter(danmakuLabel).dy).abs(),
      lessThan(4),
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SettingsGlassSwitch>(toggle).value, isTrue);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getBool('account.test-user.videoDownload.withDanmaku'),
      isTrue,
    );
    expect(
      prefs.getBool('account.another-user.videoDownload.withDanmaku'),
      isNull,
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(tester.widget<SettingsGlassSwitch>(toggle).value, isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(
      prefs.getBool('account.test-user.videoDownload.withDanmaku'),
      isFalse,
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(tester.widget<SettingsGlassSwitch>(toggle).value, isFalse);
  });

  testWidgets(
    'hovering the whole completed row shows poster overlay and hides badge',
    (tester) async {
      final manager = _Manager(
        tasks: [_Task('Complete', VideoStatus.completed)],
      );
      await pump(tester, manager: manager);
      await tester.tap(find.byType(DownloadsButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('已下载'));
      await tester.pumpAndSettle();

      final poster = find.byType(DownloadListPoster);
      expect(poster, findsOneWidget);
      final playIcon = find.byWidgetPredicate(
        (widget) =>
            widget is SvgPicture &&
            widget.bytesLoader is SvgAssetLoader &&
            (widget.bytesLoader as SvgAssetLoader).assetName ==
                'assets/images/play_circle.svg',
      );
      expect(playIcon, findsOneWidget);
      double playOpacity() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(of: playIcon, matching: find.byType(AnimatedOpacity))
                .first,
          )
          .opacity;
      double badgeOpacity() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.text('4k'),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;
      expect(playOpacity(), 0);
      expect(badgeOpacity(), 1);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      // Hover the task title to prove the overlay follows the whole row, not
      // just the poster itself.
      await mouse.moveTo(tester.getCenter(find.text('Complete')));
      await tester.pumpAndSettle();
      expect(playOpacity(), 1);
      expect(badgeOpacity(), 0);

      await mouse.moveTo(const Offset(760, 540));
      await tester.pumpAndSettle();
      expect(playOpacity(), 0);
      expect(badgeOpacity(), 1);
    },
  );

  testWidgets(
    'badge counts transfers, selection spans tabs and can be cleared',
    (tester) async {
      final manager = await pump(tester);
      Future<void> tap(String key) async {
        await tester.tap(find.byKey(ValueKey(key)).first);
        await tester.pumpAndSettle();
      }

      expect(find.text('16'), findsOneWidget);
      await tap('caption-downloads');
      await tap('downloads-pause-0');
      expect(find.text('15'), findsOneWidget);
      expect(find.textContaining('已暂停'), findsOneWidget);
      expect(find.byIcon(FluentIcons.play), findsNothing);
      final resumeSvg = find.byWidgetPredicate(
        (widget) =>
            widget is SvgPicture &&
            widget.bytesLoader is SvgAssetLoader &&
            (widget.bytesLoader as SvgAssetLoader).assetName ==
                'assets/images/play.svg',
      );
      expect(resumeSvg, findsOneWidget);
      await tap('downloads-resume-0');
      expect(find.text('16'), findsOneWidget);
      expect(resumeSvg, findsNothing);
      await tap('downloads-select');
      await tap('downloads-check-0');
      await tap('downloads-completed');
      await tap('downloads-check-0');
      expect(find.text('删除 (2)'), findsOneWidget);
      await tap('downloads-select-all');
      expect(find.text('删除 (17)'), findsOneWidget);
      await tap('downloads-select-all');
      expect(find.text('删除 (0)'), findsOneWidget);
      await tap('downloads-select-all');
      await tap('downloads-delete');
      expect(manager.tasks, hasLength(17));
      await tap('downloads-confirm');
      expect(manager.tasks, isEmpty);
      expect(find.byKey(const ValueKey('downloads-badge')), findsNothing);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('transcoding keeps an indeterminate bar in $brightness', (
      tester,
    ) async {
      final task = _Task('Transcoding film', VideoStatus.preparing)
        ..received = 0
        ..total = -1;
      final manager = _Manager(tasks: [task]);
      await pump(tester, manager: manager, brightness: brightness);
      await tester.tap(find.byType(DownloadsButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      ProgressBar bar() => tester.widget<ProgressBar>(
        find.byKey(const ValueKey('downloads-progress-0')),
      );
      expect(find.text('4k  ·  准备中'), findsOneWidget);
      expect(bar().value, isNull);
      manager.updateTask(task, VideoStatus.waitingForTranscode, percent: 0);
      await tester.pump();
      expect(find.text('4k  ·  等待转码'), findsOneWidget);
      expect(bar().value, isNull);
      expect(find.byKey(const ValueKey('downloads-pause-0')), findsOneWidget);

      manager.updateTask(task, VideoStatus.transcoding, percent: 37.8);
      await tester.pump();
      expect(find.text('4k  ·  转码中 37%'), findsOneWidget);
      expect(find.textContaining('/s'), findsNothing);
      expect(bar().value, isNull);
      await manager.pause(task);
      await tester.pump();
      expect(find.text('4k  ·  已暂停'), findsOneWidget);
      expect(bar().value, 0);

      task.received = 1024;
      task.total = 2048;
      manager.updateTask(task, VideoStatus.downloading);
      await tester.pump();
      expect(find.textContaining('转码'), findsNothing);
      expect(bar().value, 50);
      expect(find.textContaining('50.0%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('delete asks for confirmation and cancel keeps the task', (
    tester,
  ) async {
    final manager = await pump(tester);
    await tester.tap(find.byType(DownloadsButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('downloads-delete-0')).first);
    await tester.pumpAndSettle();
    expect(find.text('删除下载任务'), findsOneWidget);
    expect(find.text('确定要删除下载任务「Film 0」吗？'), findsOneWidget);
    expect(find.text('是否同时删除已下载的文件'), findsOneWidget);
    expect(
      tester
          .widget<Checkbox>(
            find.byKey(const ValueKey('downloads-delete-files')),
          )
          .checked,
      isFalse,
    );
    await tester.tap(find.byKey(const ValueKey('app-dialog-secondary')).first);
    await tester.pumpAndSettle();
    expect(find.text('删除下载任务'), findsNothing);
    expect(manager.removeCalls, isEmpty);
    expect(manager.tasks, hasLength(17));
  });

  testWidgets('confirm without checkbox removes the record only', (
    tester,
  ) async {
    final manager = await pump(tester);
    await tester.tap(find.byType(DownloadsButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('downloads-delete-0')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('app-dialog-primary')).first);
    await tester.pumpAndSettle();
    expect(find.text('删除下载任务'), findsNothing);
    expect(manager.removeCalls, hasLength(1));
    expect(manager.removeCalls.single.$2, isFalse);
    expect(manager.tasks.any((task) => task.title == 'Film 0'), isFalse);
  });

  testWidgets('checking the checkbox deletes files with the task', (
    tester,
  ) async {
    final manager = await pump(tester);
    await tester.tap(find.byType(DownloadsButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('downloads-delete-0')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('downloads-delete-files')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Checkbox>(
            find.byKey(const ValueKey('downloads-delete-files')),
          )
          .checked,
      isTrue,
    );
    await tester.tap(find.byKey(const ValueKey('app-dialog-primary')).first);
    await tester.pumpAndSettle();
    expect(manager.removeCalls, hasLength(1));
    expect(manager.removeCalls.single.$2, isTrue);
    expect(manager.tasks.any((task) => task.title == 'Film 0'), isFalse);
  });

  testWidgets('paused and failed tasks delete through the same dialog', (
    tester,
  ) async {
    final paused = _Task('Paused film', VideoStatus.paused);
    final failed = _Task('Failed film', VideoStatus.failed);
    final manager = _Manager(tasks: [paused, failed]);
    await pump(tester, manager: manager);
    await tester.tap(find.byType(DownloadsButton));
    await tester.pumpAndSettle();
    expect(find.byIcon(FluentIcons.delete), findsNWidgets(2));
    expect(find.byIcon(FluentIcons.cancel), findsNothing);
    await tester.tap(find.byKey(const ValueKey('downloads-delete-1')).first);
    await tester.pumpAndSettle();
    expect(find.text('确定要删除下载任务「Failed film」吗？'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('app-dialog-primary')).first);
    await tester.pumpAndSettle();
    expect(manager.removeCalls.single.$1.title, 'Failed film');
    expect(manager.tasks.map((task) => task.title), ['Paused film']);
  });

  for (final brightness in Brightness.values) {
    testWidgets('delete dialog adapts to $brightness theme', (tester) async {
      await pump(tester, brightness: brightness);
      await tester.tap(find.byType(DownloadsButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('downloads-delete-0')).first);
      await tester.pumpAndSettle();
      final dialog = tester.widget<ContentDialog>(find.byType(ContentDialog));
      expect(
        (dialog.style?.decoration as ShapeDecoration?)?.color,
        brightness == Brightness.dark
            ? const Color(0xFF202021)
            : const Color(0xFFFFFFFF),
      );
      final checkbox = find.byKey(const ValueKey('downloads-delete-files'));
      expect(checkbox, findsOneWidget);
      expect(tester.getSize(checkbox).width, greaterThan(0));
      expect(find.text('是否同时删除已下载的文件'), findsOneWidget);
    });
  }

  testWidgets(
    'local playback closes the downloads flyout before pushing the player',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final manager = _Manager(
        tasks: [_Task('Complete', VideoStatus.completed)],
      );
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => const Align(
              alignment: Alignment.topLeft,
              child: DownloadsButton(compact: true),
            ),
          ),
          GoRoute(
            path: '/player/local',
            pageBuilder: (context, state) => NoTransitionPage<void>(
              name: '/player/:guid',
              child: const Text('local-player'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            currentUserGuidProvider.overrideWithValue('test-user'),
            videoDownloadsProvider.overrideWith((_) => manager),
          ],
          child: FluentApp.router(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DownloadsButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('已下载'));
      await tester.pumpAndSettle();

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Complete')));
      await tester.pumpAndSettle();

      final playIcon = find.byWidgetPredicate(
        (widget) =>
            widget is SvgPicture &&
            widget.bytesLoader is SvgAssetLoader &&
            (widget.bytesLoader as SvgAssetLoader).assetName ==
                'assets/images/play_circle.svg',
      );
      await tester.tap(playIcon);
      await tester.pumpAndSettle();
      expect(find.text('local-player'), findsOneWidget);
      expect(find.text('Complete'), findsNothing);

      // Opening the player restores its own window geometry, which notifies
      // widgets of a metrics change. A flyout left open would react by
      // popping the topmost route — the freshly pushed player.
      tester.binding.handleMetricsChanged();
      await tester.pumpAndSettle();
      expect(find.text('local-player'), findsOneWidget);
    },
  );
}
