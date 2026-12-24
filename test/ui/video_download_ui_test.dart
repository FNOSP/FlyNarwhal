import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:fly_narwhal/ui/features/settings/widgets/settings_glass_controls.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/providers/video_downloads.dart';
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
  bool get active => status == VideoStatus.downloading;
  @override
  String get path => '/Downloads/$title.mkv';
  @override
  String get quality => '4k';
  @override
  int get received => 1024;
  @override
  int get total => 2048;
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
  }) => fail('Unexpected task');
}

void main() {
  Future<_Manager> pump(
    WidgetTester tester, {
    bool agreed = false,
    Brightness brightness = Brightness.light,
    _Manager? manager,
  }) async {
    SharedPreferences.setMockInitialValues({
      if (agreed) 'video_download_disclaimer_accepted_v1': true,
      if (!agreed)
        'account.test-user.videoDownload.directory': Directory.systemTemp.path,
      'account.another-user.videoDownload.directory': 'other',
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
              const DownloadsButton(compact: true),
              Consumer(
                builder: (context, ref, _) => Button(
                  onPressed: () => showVideoDownloadDialog(
                    context,
                    ref,
                    itemGuid: 'movie',
                    mediaGuid: 'file',
                    title: 'Title',
                    fileName: 'file.mkv',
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
    'directory picker fills the glass editor, cancel keeps its value and accounts stay isolated',
    (tester) async {
      final parent = Directory.systemTemp.absolute.path;
      final picked = Directory.current.absolute.path;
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
      expect(value(), picked);
      await tap(browse);
      expect(value(), picked);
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
      expect(value(), picked);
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
}
