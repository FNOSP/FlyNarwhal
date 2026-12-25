import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/utils/log/app_talker.dart';
import '../models/fly_narwhal/danmaku.dart';

/// Persists danmaku fetched from the FlyNarwhal server so a later offline
/// playback of the same work can still show danmaku. Keyed by the item guid,
/// which is unique per movie and per episode.
class DanmakuCacheStore {
  DanmakuCacheStore([Directory? baseDir]) : _baseDir = baseDir;

  final Directory? _baseDir;
  Directory? _resolvedDir;

  static const String _extension = '.json';

  Future<Directory> _dir() async {
    final resolved = _resolvedDir;
    if (resolved != null) return resolved;
    final base = _baseDir ?? Directory(
      p.join((await getApplicationSupportDirectory()).path, 'danmaku_cache'),
    );
    await base.create(recursive: true);
    _resolvedDir = base;
    return base;
  }

  Future<void> save(String key, List<Danmaku> danmakuList) async {    if (danmakuList.isEmpty) return;
    try {
      final dir = await _dir();
      final file = File(p.join(dir.path, '$key$_extension'));
      await file.writeAsString(
        jsonEncode(danmakuList.map((d) => d.toJson()).toList()),
        flush: true,
      );
    } catch (error) {
      AppTalker.warning('Danmaku', 'Failed to cache danmaku for $key: $error');
    }
  }

  Future<List<Danmaku>?> load(String key) async {
    try {
      final dir = await _dir();
      final file = File(p.join(dir.path, '$key$_extension'));
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return null;
      final list = decoded
          .whereType<Map>()
          .map((item) => Danmaku.fromJson(Map<String, dynamic>.from(item)))
          .toList();
      return list.isEmpty ? null : list;
    } catch (error) {
      AppTalker.warning('Danmaku', 'Failed to read cached danmaku for $key: $error');
      return null;
    }
  }

  Future<void> delete(String key) async {
    try {
      final dir = await _dir();
      final file = File(p.join(dir.path, '$key$_extension'));
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // A missing or locked cache file must not block the caller.
    }
  }
}

