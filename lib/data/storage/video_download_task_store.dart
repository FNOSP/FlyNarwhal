import 'dart:convert';

import 'account_settings_store.dart';

/// Persisted snapshot of a single video download task.
///
/// The record is intentionally a plain value object: [VideoDownloads] owns the
/// live transfer and serializes its state here whenever it changes.
class VideoDownloadTaskRecord {
  /// Creates a persisted task snapshot.
  const VideoDownloadTaskRecord({
    required this.itemGuid,
    required this.mediaGuid,
    required this.title,
    required this.quality,
    required this.path,
    required this.status,
    this.posterPath,
    this.posterFile,
    this.danmakuFile,
    this.danmakuRequestJson,
    this.stagingPath,
    this.received = 0,
    this.total = -1,
    this.taskId,
    this.validator,
    this.length,
  });

  /// GUID of the item being downloaded (movie or episode).
  final String itemGuid;

  /// GUID of the media file being downloaded.
  final String mediaGuid;

  /// Title shown in the task list.
  final String title;

  /// Resolution selected on the detail page.
  final String quality;

  /// Final destination path of the published video file.
  final String path;

  /// Persisted lifecycle name (`preparing`, `downloading`, `paused`,
  /// `completed`, `failed` or `cancelled`).
  ///
  /// `preparing` and `downloading` are both resumable: a restored task in one
  /// of those states continues automatically. `paused` stays paused until the
  /// user resumes it.
  final String status;

  /// Remote NAS poster path used as the offline-cover fallback.
  final String? posterPath;

  /// Local cover file downloaded next to the video.
  final String? posterFile;

  /// Local danmaku JSON file downloaded next to the video.
  final String? danmakuFile;

  /// Serialized danmaku request for a server-side danmaku fallback.
  final String? danmakuRequestJson;

  /// Staging directory that holds the partial file of an unfinished task.
  final String? stagingPath;

  /// Number of bytes received so far.
  final int received;

  /// Expected number of bytes, or -1 for an unknown content length.
  final int total;

  /// Server task identifier used to resume a ranged transfer.
  final String? taskId;

  /// Strong validator (`ETag` or `Last-Modified`) for `If-Range`.
  final String? validator;

  /// Total representation length remembered by the download checkpoint.
  final int? length;

  /// Serializes the record for JSON storage.
  Map<String, Object?> toJson() => {
    'item_guid': itemGuid,
    'media_guid': mediaGuid,
    'title': title,
    'quality': quality,
    'path': path,
    'status': status,
    if (posterPath != null) 'poster_path': posterPath,
    if (posterFile != null) 'poster_file': posterFile,
    if (danmakuFile != null) 'danmaku_file': danmakuFile,
    if (danmakuRequestJson != null) 'danmaku_request': danmakuRequestJson,
    if (stagingPath != null) 'staging_path': stagingPath,
    'received': received,
    'total': total,
    if (taskId != null) 'task_id': taskId,
    if (validator != null) 'validator': validator,
    if (length != null) 'length': length,
  };

  /// Parses a record written by [toJson].
  factory VideoDownloadTaskRecord.fromJson(Map<String, dynamic> json) {
    String requiredString(String key) {
      final value = json[key];
      if (value is! String || value.isEmpty) {
        throw FormatException('Missing $key');
      }
      return value;
    }

    String? optionalString(String key) {
      final value = json[key];
      return value is String && value.isNotEmpty ? value : null;
    }

    int intOr(String key, int fallback) {
      final value = json[key];
      return value is int ? value : fallback;
    }

    return VideoDownloadTaskRecord(
      itemGuid: requiredString('item_guid'),
      mediaGuid: requiredString('media_guid'),
      title: requiredString('title'),
      quality: requiredString('quality'),
      path: requiredString('path'),
      status: requiredString('status'),
      posterPath: optionalString('poster_path'),
      posterFile: optionalString('poster_file'),
      danmakuFile: optionalString('danmaku_file'),
      danmakuRequestJson: optionalString('danmaku_request'),
      stagingPath: optionalString('staging_path'),
      received: intOr('received', 0),
      total: intOr('total', -1),
      taskId: optionalString('task_id'),
      validator: optionalString('validator'),
      length: json['length'] is int ? json['length'] as int : null,
    );
  }
}

/// Persistence contract for the download task list.
abstract interface class VideoDownloadTaskStore {
  /// Returns the stored tasks for [accountGuid], newest first.
  List<VideoDownloadTaskRecord> load(String accountGuid);

  /// Replaces the stored tasks for [accountGuid].
  Future<void> save(String accountGuid, List<VideoDownloadTaskRecord> records);
}

/// Stores download tasks in the account-scoped preferences namespace.
final class AccountVideoDownloadTaskStore implements VideoDownloadTaskStore {
  /// Creates a store on top of [settings].
  const AccountVideoDownloadTaskStore(this._settings);

  /// Account setting key holding the JSON task list.
  static const String setting = 'videoDownload.tasks';

  final AccountSettingsStore _settings;

  @override
  List<VideoDownloadTaskRecord> load(String accountGuid) {
    final raw = _settings.readAccount<String>(
      guid: accountGuid,
      setting: setting,
    );
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final records = <VideoDownloadTaskRecord>[];
      for (final item in decoded) {
        if (item is! Map<String, dynamic>) continue;
        try {
          records.add(VideoDownloadTaskRecord.fromJson(item));
        } on FormatException {
          // Skip an individual malformed task without losing the others.
        }
      }
      return records;
    } on FormatException {
      return const [];
    }
  }

  @override
  Future<void> save(String accountGuid, List<VideoDownloadTaskRecord> records) {
    if (records.isEmpty) {
      return _settings.removeAccount(guid: accountGuid, setting: setting);
    }
    return _settings.writeAccount(
      guid: accountGuid,
      setting: setting,
      value: jsonEncode([for (final record in records) record.toJson()]),
    );
  }
}
