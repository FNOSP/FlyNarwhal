import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/shared/manage_versions_dialog.dart';
import 'package:fly_narwhal/ui/shared/app_button.dart';

final strings = ManageVersionsStrings(
  title: '管理版本',
  versionCount: (n) => '共$n个版本',
  loading: '加载中',
  empty: '暂无版本',
  failed: '加载失败',
  retry: '重试',
  close: '关闭',
  delete: '删除',
  unmatch: '解除与当前影片的匹配',
  match: '匹配为其他影片',
  deleteTitle: (name, n) => '删除 《$name》 的 $n 个版本',
  deleteDescription: '从媒体库移除后，请确认是否同时删除关联的视频文件。',
  cancel: '取消',
  removeAndDeleteFile: '移除并删除文件',
  removeOnly: '仅移除',
  unmatchTitle: '解除影片匹配',
  unmatchDescription: '解除后视频将以文件形式展示。',
  confirmUnmatch: '确认解除',
);
const items = [
  ManageVersionItem(
    guid: 'a',
    filename: 'one.mkv',
    path: '/one.mkv',
    duration: '1:20',
    createTime: '2026-01-01',
    resolutions: ['4K'],
    colorRanges: ['HDR'],
    audioTypes: ['DTS'],
  ),
  ManageVersionItem(
    guid: 'b',
    filename: 'two.mkv',
    path: '/two.mkv',
    duration: '',
    createTime: '',
  ),
];

void main() {
  testWidgets('version unmatch refresh waits three seconds', (tester) async {
    var refreshed = false;
    final pending = refreshAfterVersionUnmatch(() async {
      refreshed = true;
    });
    await tester.pump(const Duration(milliseconds: 2999));
    expect(refreshed, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    await pending;
    expect(refreshed, isTrue);
  });

  testWidgets('unmatch succeeds before closing and refreshing the page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final events = <String>[];
    await tester.pumpWidget(
      FluentApp(
        home: ManageVersionsDialog(
          movieName: 'Movie',
          items: items,
          strings: strings,
          onDelete: (_, _) async {},
          onMatch: (_) async => false,
          onUnmatch: (ids) async {
            expect(ids, ['a']);
            events.add('unmatch');
          },
          onUnmatched: () async {
            events.add('close-and-refresh');
          },
          onRefresh: () async {
            events.add('reload-dialog');
          },
          onError: (_, _) => fail('unexpected failure'),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('manage-version-row-a')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('manage-versions-unmatch')).first,
    );
    await tester.pumpAndSettle();
    expect(events, isEmpty);
    await tester.tap(find.text('确认解除'));
    await tester.pumpAndSettle();
    expect(events, ['unmatch', 'close-and-refresh']);
  });

  testWidgets('selection, confirmation, refresh and action failure', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    List<String>? deleted;
    bool? deleteFile;
    var refreshed = 0;
    var errors = 0;
    await tester.pumpWidget(
      FluentApp(
        home: ScaffoldPage(
          content: ManageVersionsDialog(
            movieName: '影片',
            items: items,
            strings: strings,
            onDelete: (ids, file) async {
              deleted = ids;
              deleteFile = file;
            },
            onUnmatch: (_) async => throw StateError('failure'),
            onMatch: (_) async => false,
            onRefresh: () async {
              refreshed++;
            },
            onError: (_, _) {
              errors++;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('4K'), findsOneWidget);
    expect(
      tester
          .widget<AppButton>(
            find.byKey(const ValueKey('manage-versions-delete')).first,
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const ValueKey('manage-version-row-a')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('manage-versions-unmatch')).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认解除'));
    await tester.pumpAndSettle();
    expect(errors, 1);
    expect(
      tester
          .widget<Checkbox>(
            find.byKey(const ValueKey('manage-version-checkbox-a')),
          )
          .checked,
      isTrue,
    );
    await tester.tap(
      find.byKey(const ValueKey('manage-versions-delete')).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('删除 《影片》 的 1 个版本'), findsOneWidget);
    await tester.tap(find.text('移除并删除文件'));
    await tester.pumpAndSettle();
    expect(deleted, ['a']);
    expect(deleteFile, isTrue);
    expect(refreshed, 1);
    expect(
      tester
          .widget<Checkbox>(
            find.byKey(const ValueKey('manage-version-checkbox-a')),
          )
          .checked,
      isFalse,
    );
  });

  testWidgets('loading, error retry, empty and narrow viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var refreshes = 0;
    Widget build({bool loading = false, String? error}) => FluentApp(
      home: ScaffoldPage(
        content: ManageVersionsDialog(
          movieName: '影片',
          items: const [],
          strings: strings,
          loading: loading,
          error: error,
          onDelete: (_, _) async {},
          onUnmatch: (_) async {},
          onMatch: (_) async => false,
          onRefresh: () async {
            refreshes++;
          },
          onError: (_, _) {},
        ),
      ),
    );
    await tester.pumpWidget(build(loading: true));
    await tester.pump();
    expect(find.text('加载中'), findsOneWidget);
    await tester.pumpWidget(build(error: '错误'));
    await tester.pumpAndSettle();
    expect(find.text('错误'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(refreshes, 1);
    await tester.pumpWidget(build());
    await tester.pumpAndSettle();
    expect(find.text('暂无版本'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
