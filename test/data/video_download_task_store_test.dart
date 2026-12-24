import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/data/storage/account_settings_store.dart';
import 'package:fly_narwhal/data/storage/video_download_task_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

VideoDownloadTaskRecord _record({
  String itemGuid = 'item',
  String status = 'downloading',
  int received = 4,
}) => VideoDownloadTaskRecord(
  itemGuid: itemGuid,
  mediaGuid: 'media-$itemGuid',
  title: 'Example',
  quality: '1080p',
  path: '/downloads/example/example - 1080p.mkv',
  status: status,
  posterPath: '/poster.jpg',
  posterFile: '/downloads/example/poster.jpg',
  danmakuFile: '/downloads/example/danmaku.json',
  danmakuRequestJson: '{"guid":"item"}',
  stagingPath: '/downloads/example/.video-abc',
  received: received,
  total: 100,
  taskId: 'task-1',
  validator: '"v1"',
  length: 100,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AccountSettingsStore settings;
  late AccountVideoDownloadTaskStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = AccountSettingsStore(await SharedPreferences.getInstance());
    store = AccountVideoDownloadTaskStore(settings);
  });

  test('round trips every task field', () async {
    final original = _record();
    await store.save('guid-a', [original]);
    final restored = store.load('guid-a').single;
    expect(restored.itemGuid, original.itemGuid);
    expect(restored.mediaGuid, original.mediaGuid);
    expect(restored.title, original.title);
    expect(restored.quality, original.quality);
    expect(restored.path, original.path);
    expect(restored.status, original.status);
    expect(restored.posterPath, original.posterPath);
    expect(restored.posterFile, original.posterFile);
    expect(restored.danmakuFile, original.danmakuFile);
    expect(restored.danmakuRequestJson, original.danmakuRequestJson);
    expect(restored.stagingPath, original.stagingPath);
    expect(restored.received, original.received);
    expect(restored.total, original.total);
    expect(restored.taskId, original.taskId);
    expect(restored.validator, original.validator);
    expect(restored.length, original.length);
  });

  test('isolates tasks by account GUID', () async {
    await store.save('guid-a', [_record(itemGuid: 'a')]);
    await store.save('guid-b', [_record(itemGuid: 'b')]);
    expect(store.load('guid-a').single.itemGuid, 'a');
    expect(store.load('guid-b').single.itemGuid, 'b');
    expect(store.load('guid-c'), isEmpty);
  });

  test('removes the setting when the task list becomes empty', () async {
    await store.save('guid-a', [_record()]);
    await store.save('guid-a', const []);
    expect(store.load('guid-a'), isEmpty);
    expect(
      settings.readAccount<String>(
        guid: 'guid-a',
        setting: AccountVideoDownloadTaskStore.setting,
      ),
      isNull,
    );
  });

  test('drops malformed entries and survives corrupted JSON', () async {
    await settings.writeAccount(
      guid: 'guid-a',
      setting: AccountVideoDownloadTaskStore.setting,
      value:
          '[{"item_guid":"broken"}, ${'{"item_guid":"g","media_guid":"m",'
              '"title":"T","quality":"4k","path":"/p","status":"paused"}'}]',
    );
    final records = store.load('guid-a');
    expect(records.single.itemGuid, 'g');
    expect(records.single.status, 'paused');
    expect(records.single.total, -1);

    await settings.writeAccount(
      guid: 'guid-a',
      setting: AccountVideoDownloadTaskStore.setting,
      value: 'not json',
    );
    expect(store.load('guid-a'), isEmpty);
  });
}
