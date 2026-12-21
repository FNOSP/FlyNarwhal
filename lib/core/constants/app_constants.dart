/// App-wide constants
class AppConstants {
  const AppConstants._();

  // API
  static const String defaultApiKey = "NDzZTVxnRKP8Z0jXg1VAMonaG8akvh";
  static const String defaultFlyNarwhalApiSecret =
      "16CCEB3D-AB42-077D-36A1-F355324E4237";
  static const String flyNarwhalApiSecret =
      String.fromEnvironment('FLY_NARWHAL_API_SECRET');

  // User Agent
  static const String userAgent =
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36";

  // Build
  /// Full pubspec version injected via `--dart-define=APP_FULL_VERSION=<v>`.
  /// flutter_tools strips prerelease suffixes from CFBundleShortVersionString
  /// on Apple platforms, so PackageInfo alone cannot recover the suffix.
  static const String appFullVersion =
      String.fromEnvironment('APP_FULL_VERSION');

  /// Minimum FlyNarwhal server version this client expects. When the NAS
  /// server reports an older version, the client triggers a server self-update.
  static const String flyNarwhalServerVersion =
      String.fromEnvironment('FLY_NARWHAL_SERVER_VERSION',
          defaultValue: '0.6.4');

  // Timeouts
  static const Duration defaultConnectTimeout = Duration(seconds: 10);
  static const Duration defaultReceiveTimeout = Duration(seconds: 10);
  static const Duration defaultSendTimeout = Duration(seconds: 10);

  // Cache
  static const int maxCacheBytes = 300 * 1024 * 1024; // 300 MB
  static const int maxCacheObjects = 100;
  static const String cacheKey = 'fly_narwhal_memory_cache';

  // Navigation
  static const int maxNavigationStackSize = 20;
}

/// API endpoint constants
class ApiEndpoints {
  const ApiEndpoints._();

  // Base
  static const String apiBase = '/v/api/v1';

  // User
  static const String userInfo = '/v/api/v1/user/info';
  static const String userLogout = '/v/api/v1/user/logout';
  static const String userGetData = '/v/api/v1/user/getData';
  static const String userSetData = '/v/api/v1/user/setData';

  // Media
  static const String mediaDbList = '/v/api/v1/mediadb/list';
  /// Library metadata configuration, including the scraper language.
  static String mediaDbDetails(String guid) => '$apiBase/mdb/$guid';

  /// Remote artwork served by the media server.
  static const scrapPosterPrefix = '$apiBase/sys/rimg/';

  /// Proxied metadata-search poster, using the opaque path from the response.
  static String scrapPoster(String path) =>
      '$scrapPosterPrefix${path.startsWith('/') ? path.substring(1) : path}?w=200';
  static const String mediaDbGetPoster = '$apiBase/mdb/getPoster';
  static const String mediaDbSetPoster = '$apiBase/mdb/setPoster';
  static const String metadataImageSearch = '$apiBase/image/temp/getFromCloud';
  static const String metadataImageScreenshot =
      '$apiBase/image/temp/genScreenshot';
  static String metadataImagePreview(String filename) =>
      '$apiBase/image/temp/${Uri.encodeComponent(filename)}';
  static const String imageTempUpload = '$apiBase/image/temp/upload';
  static const String mediaDbSum = '/v/api/v1/mediadb/sum';
  static const String playList = '/v/api/v1/play/list';
  static const String playInfo = '/v/api/v1/play/info';
  static const String playPlay = '/v/api/v1/play/play';
  static const String playRecord = '/v/api/v1/play/record';
  static const String mediaP = '/v/api/v1/media/p';
  static const String itemList = '/v/api/v1/item/list';
  static const String favoriteList = '/v/api/v1/favorite/list';
  static const String searchList = '/v/api/v1/search/list';
  static const String itemDetail = '/v/api/v1/item/detail';
  static const String itemPrefix = '/v/api/v1/item';
  // 文件夹页“更多”菜单：刷新元数据 / 重新识别（对齐 Web item/refresh、scrap/rescrap）。
  /// Editable metadata and field locks for one media item.
  static const itemEditDetail = '$itemPrefix/getEditDetail';
  /// Saves metadata and field locks in one request.
  static const itemSaveDetail = '$itemPrefix/saveEditDetail';
  static const String itemRefresh = '/v/api/v1/item/refresh';
  static const String scrapRescrap = '/v/api/v1/scrap/rescrap';
  static const String scrapSearch = '$apiBase/scrap/search';
  static String scrapByGuid(String guid) => '$apiBase/scrap/$guid';
  static String mediaItemFileByGuid(String guid) => '$apiBase/media/itemfile/$guid';
  static const String stream = '/v/api/v1/stream';
  /// Quality choices for the selected video.
  static String downloadResolutions(String guid) => '/v/api/v1/download/resolution/$guid';

  /// Creates a server-side download task.
  static const downloadTask = '/v/api/v1/download/task';

  /// Polls preparation of a download.
  static const downloadProgress = '/v/api/v1/download/taskProgress';

  /// Streams a prepared download.
  static String downloadFile(String id) => '$downloadTask/$id';

  static const String streamListPrefix = '/v/api/v1/stream/list';
  static const String personListPrefix = '/v/api/v1/person/list';
  static const String personPrefix = '/v/api/v1/person';
  /// Person lookup and creation for the credits editor.
  static const metadataPersonSearch = '$personPrefix/search';
  static const metadataPersonCreate = '$personPrefix/create';
  static const customGenresBatch = '$apiBase/tag/custom/genres/batch';
  static const String personItemList = '/v/api/v1/person/item/list';
  /// Person metadata actions (Web `/person/refresh`, `getEditDetail`, `saveEditDetail`).
  static const String personRefresh = '$personPrefix/refresh';
  static const String personEditDetail = '$personPrefix/getEditDetail';
  static const String personSaveDetail = '$personPrefix/saveEditDetail';
  static const String seasonListPrefix = '/v/api/v1/season/list';
  static const String episodeListPrefix = '/v/api/v1/episode/list';
  static const String configSetByItem = '/v/api/v1/play/setConfigByItem';

  // FlyNarwhal Server
  static const String flyNarwhalVersion = '/api/config/version';
  static const String flyNarwhalClientActivate = '/api/client/activate';
  static const String flyNarwhalClientMe = '/api/client/me';
  static const String flyNarwhalUpdateStart = '/api/config/update/start';
  static const String flyNarwhalAnalyze = '/api/analysis/analyze';
  static const String flyNarwhalSeasonStatus = '/api/analysis/season/status';
  static const String flyNarwhalAnalysisStatus = '/api/analysis/status';
  static const String flyNarwhalSegments = '/api/analysis/segments';
  static const String flyNarwhalSmartSkipConfig =
      '/api/analysis/smart-skip-config';
  static const String flyNarwhalHardwareAcceleration =
      '/api/analysis/hardware-acceleration';
  static const String flyNarwhalThumbnailGenerate =
      '/api/analysis/thumbnails/generate';
  static const String flyNarwhalThumbnailStatus =
      '/api/analysis/thumbnails/status';
  static const String flyNarwhalThumbnailSprite =
      '/api/analysis/thumbnails/sprite';
  static const String flyNarwhalThumbnailScanConfig =
      '/api/analysis/thumbnails/scan/config';
  /// Saves only the scan folders; the schedule and its cron stay unchanged.
  static const String flyNarwhalThumbnailScanDirsConfig =
      '/api/analysis/thumbnails/scan/config/dirs';
  /// Server-wide GPU decode setting (server >= 2.1.0).
  static const String flyNarwhalGpuDecodeConfig = '/api/analysis/gpu-config';
  /// Status of one scan run, polled by id after a trigger.
  static String flyNarwhalThumbnailScanRun(int id) =>
      '/api/analysis/thumbnails/scan/runs/$id';

  /// Every failure of one scan run: failed files and inaccessible directories.
  static String flyNarwhalThumbnailScanRunFailures(int id) =>
      '/api/analysis/thumbnails/scan/runs/$id/failures';

  static const String flyNarwhalThumbnailScanTrigger =
      '/api/analysis/thumbnails/scan/trigger';
  static const String flyNarwhalThumbnailScanCronPreview =
      '/api/analysis/thumbnails/scan/cron/preview';
  static const String flyNarwhalFnBaseUrl = '/api/config/fn-base-url';
  static const String flyNarwhalDanmaku = '/api/danmu/get';
  static const String flyNarwhalDanmuSourceConfig = '/api/danmu/source-config';
  static const String flyNarwhalDanmuSourceConfigDandan =
      '/api/danmu/source-config/dandan';
  static const String flyNarwhalDanmuSourceConfigFallback =
      '/api/danmu/source-config/fallback';
  static const String flyNarwhalDanmuSourceConfigDandanAccount =
      '/api/danmu/source-config/dandan-account';
  static const String flyNarwhalDanmuSourceConfigDandanPreferred =
      '/api/danmu/source-config/dandan-preferred';
  static const String flyNarwhalDanmuSourceConfigDandanAccountTest =
      '/api/danmu/source-config/dandan-account/test';

  // Favorite & Watched
  static const String favorite = '/v/api/v1/item/favorite';
  static const String watched = '/v/api/v1/item/watched';

  // Tags
  static const String tagGenres = '/v/api/v1/tag/genres';
  static const String tagList = '/v/api/v1/tag/list';

  // App
  static const String authorizedDir = '/v/api/v1/server/getAppAuthorizedDir';

  // Server file browsing
  static const String serverPath = '/v/api/v1/server/path';

  // Subtitle
  static const String subtitleSearch = '/v/api/v1/subtitle/search';
  static const String subtitleDownload = '/v/api/v1/subtitle/download';
  static const String subtitleMark = '/v/api/v1/subtitle/mark';
  static const String subtitlePredownload = '/v/api/v1/subtitle/predownload';
  static const String subtitleDelete = '/v/api/v1/subtitle/del';
  static const String subtitleUploadPrefix = '/v/api/v1/subtitle/upload';

  static String itemByGuid(String guid) => '$itemPrefix/$guid';

  static String streamListByGuid(String guid) => '$streamListPrefix/$guid';

  static String personListByGuid(String guid) => '$personListPrefix/$guid';

  static String personByGuid(String guid) => '$personPrefix/$guid';

  static String seasonListByGuid(String guid) => '$seasonListPrefix/$guid';

  static String episodeListByGuid(String guid) => '$episodeListPrefix/$guid';

  static String subtitleDownloadByGuid(String guid) =>
      '$apiBase/subtitle/dl/$guid';

  static String subtitleUploadByMediaGuid(String mediaGuid) =>
      '$subtitleUploadPrefix/$mediaGuid';

  static String tagByName(String tag) => '$apiBase/tag/$tag';
}

/// Response code constants
class ResponseCodes {
  const ResponseCodes._();

  static const int success = 0;
  static const int unauthorized = 401;
  static const int forbidden = 403;
  static const int notFound = 404;
  static const int serverError = 500;

  /// Business code from /v/api/v1/subtitle/mark: every submitted file is
  /// already registered as a subtitle, so nothing new was added.
  static const int subtitleAlreadyMarked = -50;

  /// Business code returned when the requested resource does not exist
  /// (e.g. GET /v/api/v1/person/{guid} for a person with no stored record).
  static const int notFoundBusiness = -6;

  /// Per-client authorization code failures (server ResultCodes 4101–4107).
  static const int authCodeInvalid = 4101;
  static const int authCodeExpired = 4102;
  static const int authCodeDisabled = 4103;
  static const int authCodeDeviceMismatch = 4104;
  static const int authCodeRateLimited = 4105;
  static const int authCodeReplayed = 4106;
  static const int authCodeReadOnly = 4107;

  /// Legacy authorization disabled server-side (server ResultCodes 4109): the
  /// old code no longer unlocks server features; a new per-client code is needed.
  static const int authCodeLegacyDisabled = 4109;
}

/// Storage keys
class StorageKeys {
  const StorageKeys._();

  static const String authToken = 'auth_token';
  static const String baseUrl = 'base_url';
  static const String cookieState = 'cookie_state';
  static const String loginHistory = 'login_history';
  static const String followSystemTheme = 'follow_system_theme';
  static const String darkMode = 'dark_mode';
  static const String navigationDisplayMode = 'navigation_display_mode';
}
