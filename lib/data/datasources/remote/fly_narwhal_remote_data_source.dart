import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config/runtime_configuration.dart';
import '../../../core/config/wb_signer_bridge_ffi.dart';
import '../../../core/config/wb_signer_selector.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_result.dart';
import '../../../core/network/fly_narwhal_auth_helper.dart';
import '../../../core/network/fly_narwhal_client_code.dart';
import '../../../core/network/fly_narwhal_response_crypto.dart';
import '../../../core/network/fly_narwhal_wb_helper.dart';
import '../../../core/network/interceptors/logging_interceptor.dart';
import '../../../core/network/ssl/ssl_trust_configurator.dart';
import '../../../core/network/ssl/ssl_trust_persistence.dart';
import '../../../core/network/sse_event_parser.dart';
import '../../../core/utils/log/app_talker.dart';
import '../../models/fly_narwhal/index.dart';
import '../../../providers/danmaku_controller.dart' show danmakuWholeWorkKey;

class FlyNarwhalRemoteDataSource {
  static const String _kServerUnreachable = '飞鲸服务端无法访问';

  static const Duration _connectTimeout = Duration(seconds: 15);
  static const Duration _requestReceiveTimeout = Duration(seconds: 30);
  static const Duration _sseReceiveTimeout = Duration(seconds: 240);

  final String Function() getToken;
  final String Function() getCookie;
  final String Function() getFnBaseUrl;
  final String Function() getFlyNarwhalBaseUrl;
  final bool Function() getFlyNarwhalServerEnabled;
  final String Function() getAuthCode;
  final String Function()? getClientVersion;
  final String Function()? getInstanceId;
  final void Function(String message)? onClientVersionTooLow;

  /// Called with the business code when a per-client code request is rejected
  /// (4101–4107); the provider layer maps it to a localized toast.
  final void Function(int code, String message)? onAuthCodeRejected;

  /// Called when a response carries X-Fn-Auth-Mode: legacy — the combination
  /// "old FN1 code on a new server" that triggers the deprecation warning.
  final void Function()? onLegacyAuthMode;

  /// Called with the parsed X-Fn-Auth-Status header when a response carries
  /// one (the version probe does): 0 = legacy authorization fully available,
  /// 1 = disabled server-side. An absent header makes no call, so old servers
  /// leave the provider's state untouched.
  final void Function(int? status)? onLegacyAuthStatus;
  final RuntimeConfiguration? _runtimeConfiguration;
  final WbSigner? _wbSigner;
  final FlyNarwhalResponseCrypto _crypto;
  final Dio _dio;

  /// Cached FNK2 derivations for the currently configured code.
  FlyNarwhalClientCode? _fnk2Code;
  List<int>? _fnk2SignKey;

  /// Server-side business code meaning the client version is below the
  /// server's configured minimum (ResultCodes.CLIENT_VERSION_TOO_LOW).
  static const int clientVersionTooLowCode = 4001;

  FlyNarwhalRemoteDataSource({
    required this.getToken,
    required this.getCookie,
    required this.getFnBaseUrl,
    required this.getFlyNarwhalBaseUrl,
    bool Function()? getFlyNarwhalServerEnabled,
    required this.getAuthCode,
    this.getClientVersion,
    this.getInstanceId,
    this.onClientVersionTooLow,
    this.onAuthCodeRejected,
    this.onLegacyAuthMode,
    this.onLegacyAuthStatus,
    this._runtimeConfiguration,
    WbSigner? wbSigner,
    Dio? dio,
    FlyNarwhalResponseCrypto? crypto,
  })  : _wbSigner = wbSigner ?? tryLoadWbSigner(),
        getFlyNarwhalServerEnabled = getFlyNarwhalServerEnabled ?? (() => true),
        _dio = _createDio(dio),
        _crypto = crypto ?? FlyNarwhalResponseCrypto.instance;

  static Dio _createDio(Dio? dio) {
    final client = dio ??
        Dio(BaseOptions(
          connectTimeout: _connectTimeout,
          receiveTimeout: _requestReceiveTimeout,
          sendTimeout: _requestReceiveTimeout,
          responseType: ResponseType.plain,
          followRedirects: true,
          validateStatus: (status) => true,
        ));
    // This client talks to the user's own fly-narwhal server, which may present
    // a self-signed certificate. Persistence is wired in by the provider via
    // [SslTrustPersistence.install].
    configureSslTrust(client, persistEntry: SslTrustPersistence.persist);
    final hasLoggingInterceptor = client.interceptors
        .any((interceptor) => interceptor is LoggingInterceptor);
    if (!hasLoggingInterceptor) {
      client.interceptors.add(LoggingInterceptor(
        printRequestBody: true,
        printResponseBody: true,
        printError: true,
      ));
    }
    return client;
  }

  Future<ApiResult<SmartAnalysisResult<String>>> getVersion({
    String? baseUrl,
  }) {
    return _get(
      ApiEndpoints.flyNarwhalVersion,
      baseUrl: baseUrl,
      fromJsonT: (json) => json?.toString() ?? '',
    );
  }

  /// Activates the configured FNK2 code: proves possession via the Fnauth
  /// signature, binds this device on first use, and returns the code metadata.
  Future<ApiResult<SmartAnalysisResult<ClientCodeInfo>>> activateClientCode({
    required String deviceLabel,
    required String platform,
  }) {
    return _post(
      ApiEndpoints.flyNarwhalClientActivate,
      data: <String, dynamic>{
        'instanceId': getInstanceId?.call() ?? '',
        'deviceLabel': deviceLabel,
        'clientVersion': getClientVersion?.call() ?? '',
        'platform': platform,
      },
      fromJsonT: (json) => ClientCodeInfo.fromJson(
        Map<String, dynamic>.from(json as Map),
      ),
    );
  }

  /// Refreshes the configured code's metadata (name/expiry/scope/status).
  Future<ApiResult<SmartAnalysisResult<ClientCodeInfo>>> getClientCodeInfo() {
    return _get(
      ApiEndpoints.flyNarwhalClientMe,
      fromJsonT: (json) => ClientCodeInfo.fromJson(
        Map<String, dynamic>.from(json as Map),
      ),
    );
  }

  Stream<String> startUpdate({
    required String downloadUrl,
    String? hash,
    String? proxyUrl,
  }) async* {
    final data = <String, dynamic>{
      'downloadUrl': downloadUrl,
      if (hash != null && hash.isNotEmpty) 'hash': hash,
      if (proxyUrl != null && proxyUrl.isNotEmpty) 'proxyUrl': proxyUrl,
    };
    final events =
        await _ssePost(ApiEndpoints.flyNarwhalUpdateStart, data: data);
    await for (final event in events) {
      if (event.name == 'error') {
        throw Exception(event.data);
      }
      if (event.name == 'update_start' || event.name == 'update_status') {
        yield event.data;
      }
    }
  }

  Future<ApiResult<SmartAnalysisResult<String>>> analyze(
      AnalyzeRequest request) {
    return _post(ApiEndpoints.flyNarwhalAnalyze,
        data: request.toJson(), fromJsonT: (json) => json?.toString() ?? '');
  }

  Future<ApiResult<SmartAnalysisResult<String>>> updateSeasonStatus(
      UpdateSeasonStatusRequest request) {
    return _post(ApiEndpoints.flyNarwhalSeasonStatus,
        data: request.toJson(), fromJsonT: (json) => json?.toString() ?? '');
  }

  Future<ApiResult<SmartAnalysisResult<AnalysisStatus>>> getStatus(
      {required String type, required String guid}) {
    return _get(ApiEndpoints.flyNarwhalAnalysisStatus,
        parameters: <String, dynamic>{'type': type, 'guid': guid},
        fromJsonT: (json) => AnalysisStatus.fromString(json?.toString()));
  }

  Future<ApiResult<SmartAnalysisResult<EpisodeSegmentsResponse>>> getSegments(
      String episodeGuid) {
    return _get(ApiEndpoints.flyNarwhalSegments,
        parameters: <String, dynamic>{'episodeGuid': episodeGuid},
        fromJsonT: (json) => EpisodeSegmentsResponse.fromJson(
            Map<String, dynamic>.from(json as Map)));
  }

  Future<ApiResult<SmartAnalysisResult<SmartSkipConfig>>> getSmartSkipConfig({
    required String userGuid,
  }) {
    return _get(ApiEndpoints.flyNarwhalSmartSkipConfig,
        parameters: <String, dynamic>{'user_guid': userGuid},
        fromJsonT: (json) =>
            SmartSkipConfig.fromJson(Map<String, dynamic>.from(json as Map)));
  }

  Future<ApiResult<SmartAnalysisResult<HardwareAccelerationInfo>>>
      getHardwareAcceleration() {
    return _get(ApiEndpoints.flyNarwhalHardwareAcceleration,
        fromJsonT: (json) => HardwareAccelerationInfo.fromJson(
            Map<String, dynamic>.from(json as Map)));
  }

  Future<ApiResult<SmartAnalysisResult<ThumbnailMetadata>>> generateThumbnails(
      ThumbnailGenerateRequest request) {
    return _post(ApiEndpoints.flyNarwhalThumbnailGenerate,
        data: request.toJson(),
        fromJsonT: (json) =>
            ThumbnailMetadata.fromJson(Map<String, dynamic>.from(json as Map)));
  }

  /// Task state for [guid]. Pass [filePath] (the local NAS path of the media)
  /// when known: on server >= 2.1.0 it lets a status query adopt sprites the
  /// scheduled scan generated for the same file under a synthetic guid, so
  /// playback shows previews the client never explicitly requested.
  Future<ApiResult<SmartAnalysisResult<ThumbnailMetadata>>> getThumbnailStatus(
      String guid,
      {String? filePath}) {
    return _get(ApiEndpoints.flyNarwhalThumbnailStatus,
        parameters: <String, dynamic>{
          'guid': guid,
          if (filePath != null && filePath.isNotEmpty) 'file_path': filePath,
        },
        fromJsonT: (json) =>
            ThumbnailMetadata.fromJson(Map<String, dynamic>.from(json as Map)));
  }

  /// Scheduled thumbnail scan configuration plus live scan state.
  /// Requires server >= 2.1.0.
  Future<ApiResult<SmartAnalysisResult<ThumbnailScanConfig>>>
      getThumbnailScanConfig() {
    return _get(ApiEndpoints.flyNarwhalThumbnailScanConfig,
        fromJsonT: (json) => ThumbnailScanConfig.fromJson(
            Map<String, dynamic>.from(json as Map)));
  }

  /// Saves the scan configuration; the server is the authoritative cron
  /// validator and rejects an unparsable expression or an enabled schedule
  /// without directories.
  Future<ApiResult<SmartAnalysisResult<ThumbnailScanConfig>>>
      saveThumbnailScanConfig({
    required bool enabled,
    required String cron,
    required List<String> dirs,
  }) {
    return _post(ApiEndpoints.flyNarwhalThumbnailScanConfig,
        data: <String, dynamic>{
          'enabled': enabled,
          'cron': cron,
          'dirs': dirs,
        },
        fromJsonT: (json) => ThumbnailScanConfig.fromJson(
            Map<String, dynamic>.from(json as Map)));
  }

  /// Saves only the scan folders for a manual scan. The stored schedule
  /// (enabled flag and cron expression) is left untouched, so an incomplete
  /// schedule never blocks a manual run.
  Future<ApiResult<SmartAnalysisResult<ThumbnailScanConfig>>>
      saveThumbnailScanDirs({required List<String> dirs}) {
    return _post(ApiEndpoints.flyNarwhalThumbnailScanDirsConfig,
        data: <String, dynamic>{'dirs': dirs},
        fromJsonT: (json) => ThumbnailScanConfig.fromJson(
            Map<String, dynamic>.from(json as Map)));
  }

  /// Server-wide GPU decode setting (server >= 2.1.0). It governs every
  /// server ffmpeg use: analysis scans and thumbnail generation.
  Future<ApiResult<SmartAnalysisResult<GpuDecodeConfig>>>
      getGpuDecodeConfig() {
    return _get(ApiEndpoints.flyNarwhalGpuDecodeConfig,
        fromJsonT: (json) =>
            GpuDecodeConfig.fromJson(Map<String, dynamic>.from(json as Map)));
  }

  /// Saves the server-wide GPU decode setting. An unknown device id is
  /// rejected by the server with a user-presentable message.
  Future<ApiResult<SmartAnalysisResult<GpuDecodeConfig>>> saveGpuDecodeConfig({
    required String hwAccel,
    required bool hwAccelEnabled,
    required bool hwAccelCpuFallback,
  }) {
    return _post(ApiEndpoints.flyNarwhalGpuDecodeConfig,
        data: <String, dynamic>{
          'hw_accel': hwAccel,
          'hw_accel_enabled': hwAccelEnabled,
          'hw_accel_cpu_fallback': hwAccelCpuFallback,
        },
        fromJsonT: (json) =>
            GpuDecodeConfig.fromJson(Map<String, dynamic>.from(json as Map)));
  }

  /// Queues a scan now. Idempotent server-side: a scan already queued or  /// running answers with its current state instead of starting a second one.
  /// [dirs] are the folders the dialog is showing: only the saved subset is
  /// accepted, so unsaved edits are never scanned.
  Future<ApiResult<SmartAnalysisResult<ThumbnailScanConfig>>>
      triggerThumbnailScan({List<String> dirs = const []}) {
    return _post(ApiEndpoints.flyNarwhalThumbnailScanTrigger,
        data: <String, dynamic>{'dirs': dirs},
        fromJsonT: (json) => ThumbnailScanConfig.fromJson(
            Map<String, dynamic>.from(json as Map)));
  }

  /// Status of one scan run, polled by the id the trigger answered with.
  /// Requires server >= 2.1.0.
  Future<ApiResult<SmartAnalysisResult<ThumbnailScanConfig>>>
      getThumbnailScanRun(int runId) {
    return _get(ApiEndpoints.flyNarwhalThumbnailScanRun(runId),
        fromJsonT: (json) => ThumbnailScanConfig.fromJson(
            Map<String, dynamic>.from(json as Map)));
  }

  /// Every failure of one scan run: files whose generation failed and
  /// directories the run could not open. Requires server >= 2.1.3.
  Future<ApiResult<SmartAnalysisResult<List<ThumbnailScanFailure>>>>
      getThumbnailScanRunFailures(int runId) {
    return _get(ApiEndpoints.flyNarwhalThumbnailScanRunFailures(runId),
        fromJsonT: (json) => (json as List<dynamic>? ?? const [])
            .map((item) => ThumbnailScanFailure.fromJson(
                Map<String, dynamic>.from(item as Map)))
            .toList(growable: false));
  }

  /// Stateless cron validation + the next [count] fire times (server clock).
  Future<ApiResult<SmartAnalysisResult<CronPreviewResult>>>
      previewThumbnailCron({required String cron, int count = 8}) {
    return _post(ApiEndpoints.flyNarwhalThumbnailScanCronPreview,
        data: <String, dynamic>{'cron': cron, 'count': count},
        fromJsonT: (json) =>
            CronPreviewResult.fromJson(Map<String, dynamic>.from(json as Map)));
  }

  /// Raw sprite sheet bytes. The server answers plain JPEG (not a Result
  /// envelope), so this bypasses the SmartAnalysisResult decode path entirely;
  /// a non-200 (404 guards) maps to a failure the caller treats as "no preview".
  Future<ApiResult<Uint8List>> fetchSpriteBytes({
    required String guid,
    required int index,
    required int generation,
  }) async {
    const path = ApiEndpoints.flyNarwhalThumbnailSprite;
    try {
      final url = _buildFullUrl(path);
      final parameters = <String, dynamic>{
        'guid': guid,
        'index': index,
        'generation': generation,
      };
      final response = await _dio.get<List<int>>(url,
          queryParameters: parameters,
          options: Options(
              headers: await _buildHeaders(
                signaturePath: path,
                parameters: parameters,
              ),
              responseType: ResponseType.bytes));
      if (response.statusCode == 200 && response.data != null) {
        return Success(Uint8List.fromList(response.data!));
      }
      return ResultFailure(FailureInfo(
        message: 'sprite HTTP ${response.statusCode}',
        code: response.statusCode ?? 0,
        displayMessage: 'sprite HTTP ${response.statusCode}',
      ));
    } catch (error, stackTrace) {
      AppTalker.error(
        'FlyNarwhal',
        error: error,
        stackTrace: stackTrace,
        message: 'GET sprite 失败: $path',
      );
      return ResultFailure(_wrapFailureInfo(error));
    }
  }

  Future<ApiResult<SmartAnalysisResult<String>>> saveSmartSkipConfig({
    required SaveSmartSkipConfigRequest request,
  }) {
    return _post(ApiEndpoints.flyNarwhalSmartSkipConfig,
        data: request.toJson(), fromJsonT: (json) => json?.toString() ?? '');
  }

  Future<ApiResult<SmartAnalysisResult<String>>> setFnBaseUrl(
      SetFnBaseUrlRequest request) {
    return _post(ApiEndpoints.flyNarwhalFnBaseUrl,
        data: request.toJson(), fromJsonT: (json) => json?.toString() ?? '');
  }

  /// Reads the runtime-editable danmu source config (dandanplay relay +
  /// fallback servers). Requires server >= 2.0.0.
  Future<ApiResult<SmartAnalysisResult<DanmuSourceConfig>>>
      getDanmuSourceConfig() {
    return _get(ApiEndpoints.flyNarwhalDanmuSourceConfig,
        fromJsonT: (json) =>
            DanmuSourceConfig.fromJson(Map<String, dynamic>.from(json as Map)));
  }

  /// Upserts the single dandanplay relay. [enabled] is the switch; a blank
  /// [url] with it on just leaves the source without an address.
  Future<ApiResult<SmartAnalysisResult<String>>> saveDandanRelay({
    required DanmuDandanConfig dandan,
  }) {
    return _post(ApiEndpoints.flyNarwhalDanmuSourceConfigDandan,
        data: dandan.toJson(), fromJsonT: (json) => json?.toString() ?? '');
  }

  /// Inserts (no id) or updates (with id) one fallback server; the same call
  /// carries the enable/disable toggle.
  Future<ApiResult<SmartAnalysisResult<String>>> saveFallbackServer({
    required DanmuFallbackServer server,
  }) {
    return _post(ApiEndpoints.flyNarwhalDanmuSourceConfigFallback,
        data: server.toJson(), fromJsonT: (json) => json?.toString() ?? '');
  }

  /// Upserts the dandanplay open-network credentials and their enable switch.
  Future<ApiResult<SmartAnalysisResult<String>>> saveDandanAccount({
    required DandanAccount account,
  }) {
    return _post(ApiEndpoints.flyNarwhalDanmuSourceConfigDandanAccount,
        data: account.toJson(), fromJsonT: (json) => json?.toString() ?? '');
  }

  /// Picks which dandan channel is tried first; the server writes both rows so
  /// exactly one of them holds priority 0.
  Future<ApiResult<SmartAnalysisResult<String>>> setDandanPreferred({
    required bool officialPreferred,
  }) {
    return _post(ApiEndpoints.flyNarwhalDanmuSourceConfigDandanPreferred,
        data: <String, dynamic>{'official_preferred': officialPreferred},
        fromJsonT: (json) => json?.toString() ?? '');
  }

  /// Probes the official open API with [account]'s credentials (or the stored
  /// ones when a field is blank). Returns the server-side result as
  /// `{ok, detail}` — the signature can only be computed server-side.
  Future<ApiResult<SmartAnalysisResult<Map<String, dynamic>>>>
      testDandanAccount({required DandanAccount account}) {
    return _post(ApiEndpoints.flyNarwhalDanmuSourceConfigDandanAccountTest,
        data: account.toJson(),
        fromJsonT: (json) => json is Map
            ? Map<String, dynamic>.from(json)
            : <String, dynamic>{});
  }

  Future<ApiResult<SmartAnalysisResult<String>>> deleteFallbackServer(int id) {
    return _delete('${ApiEndpoints.flyNarwhalDanmuSourceConfigFallback}/$id',
        fromJsonT: (json) => json?.toString() ?? '');
  }

  Future<ApiResult<Map<String, List<Danmaku>>>> getDanmaku(
      DanmakuRequest request) async {
    try {
      _ensureDanmakuRequestConfigured();
      final events = await _sseGet(ApiEndpoints.flyNarwhalDanmaku,
          parameters: request.toQueryParameters());
      await for (final event in events) {
        if (event.name == 'error') {
          throw Exception(event.data);
        }
        if (event.name == 'danmu') {
          return Success(_parseDanmakuPayload(event.data));
        }
      }
      return const Success(<String, List<Danmaku>>{});
    } catch (error) {
      return ResultFailure(_wrapFailureInfo(error));
    }
  }

  Future<ApiResult<SmartAnalysisResult<T>>> _get<T>(String path,
      {String? baseUrl,
      Map<String, dynamic>? parameters,
      required T Function(Object? json) fromJsonT}) async {
    try {
      final url = _buildFullUrl(path, baseUrl: baseUrl);
      final response = await _dio.get<String>(url,
          queryParameters: parameters,
          options: Options(
              headers: await _buildHeaders(
                signaturePath: path,
                parameters: parameters,
              ),
              responseType: ResponseType.plain));
      _noteAuthMode(response.headers);
      return Success(await _decodeSmartResult(
        response.data ?? '',
        fromJsonT,
        requestPath: path,
      ));
    } catch (error, stackTrace) {
      AppTalker.error(
        'FlyNarwhal',
        error: error,
        stackTrace: stackTrace,
        message: 'GET 请求失败: $path',
      );
      return ResultFailure(_wrapFailureInfo(error));
    }
  }

  Future<ApiResult<SmartAnalysisResult<T>>> _post<T>(String path,
      {dynamic data, required T Function(Object? json) fromJsonT}) async {
    try {
      final url = _buildFullUrl(path);
      final response = await _dio.post<String>(url,
          data: data,
          options: Options(
              headers: await _buildHeaders(
                signaturePath: path,
                data: data,
                isPost: true,
                method: 'POST',
              ),
              responseType: ResponseType.plain));
      _noteAuthMode(response.headers);
      return Success(await _decodeSmartResult(
        response.data ?? '',
        fromJsonT,
        requestPath: path,
      ));
    } catch (error, stackTrace) {
      AppTalker.error(
        'FlyNarwhal',
        error: error,
        stackTrace: stackTrace,
        message: 'POST 请求失败: $path',
      );
      return ResultFailure(_wrapFailureInfo(error));
    }
  }

  Future<ApiResult<SmartAnalysisResult<T>>> _delete<T>(String path,
      {required T Function(Object? json) fromJsonT}) async {
    try {
      final url = _buildFullUrl(path);
      final response = await _dio.delete<String>(url,
          options: Options(
              headers:
                  await _buildHeaders(signaturePath: path, method: 'DELETE'),
              responseType: ResponseType.plain));
      _noteAuthMode(response.headers);
      return Success(await _decodeSmartResult(
        response.data ?? '',
        fromJsonT,
        requestPath: path,
      ));
    } catch (error, stackTrace) {
      AppTalker.error(
        'FlyNarwhal',
        error: error,
        stackTrace: stackTrace,
        message: 'DELETE 请求失败: $path',
      );
      return ResultFailure(_wrapFailureInfo(error));
    }
  }

  Future<Stream<SseEvent>> _sseGet(String path,
      {Map<String, dynamic>? parameters}) async {
    final url = _buildFullUrl(path);
    final requestStopwatch = Stopwatch()..start();
    AppTalker.info('FlyNarwhal', '建立 SSE GET 连接: $path');
    try {
      final response = await _dio.get<ResponseBody>(url,
          queryParameters: parameters,
          options: Options(
              headers: await _buildHeaders(
                signaturePath: path,
                parameters: parameters,
                isSse: true,
              ),
              responseType: ResponseType.stream,
              receiveTimeout: _sseReceiveTimeout));
      _noteAuthMode(response.headers);
      AppTalker.info(
        'FlyNarwhal',
        'SSE GET 已连接: $path，状态码 ${response.statusCode}，耗时 ${requestStopwatch.elapsedMilliseconds}ms',
      );
      return _logSseEvents(path, _parseResponseBodyEvents(response.data!));
    } catch (error, stackTrace) {
      AppTalker.error(
        'FlyNarwhal',
        error: error,
        stackTrace: stackTrace,
        message:
            'SSE GET 连接失败: $path，耗时 ${requestStopwatch.elapsedMilliseconds}ms',
      );
      rethrow;
    }
  }

  Future<Stream<SseEvent>> _ssePost(String path, {dynamic data}) async {
    final url = _buildFullUrl(path);
    final requestStopwatch = Stopwatch()..start();
    AppTalker.info('FlyNarwhal', '建立 SSE POST 连接: $path');
    try {
      final response = await _dio.post<ResponseBody>(url,
          data: data,
          options: Options(
              headers: await _buildHeaders(
                signaturePath: path,
                data: data,
                isPost: true,
                isSse: true,
                method: 'POST',
              ),
              responseType: ResponseType.stream,
              receiveTimeout: _sseReceiveTimeout));
      _noteAuthMode(response.headers);
      AppTalker.info(
        'FlyNarwhal',
        'SSE POST 已连接: $path，状态码 ${response.statusCode}，耗时 ${requestStopwatch.elapsedMilliseconds}ms',
      );
      return _logSseEvents(path, _parseResponseBodyEvents(response.data!));
    } catch (error, stackTrace) {
      AppTalker.error(
        'FlyNarwhal',
        error: error,
        stackTrace: stackTrace,
        message:
            'SSE POST 连接失败: $path，耗时 ${requestStopwatch.elapsedMilliseconds}ms',
      );
      rethrow;
    }
  }

  Stream<SseEvent> _logSseEvents(String path, Stream<SseEvent> events) async* {
    try {
      await for (final event in events) {
        AppTalker.info('FlyNarwhal', 'SSE 事件: $path，类型 ${event.name}');
        yield event;
      }
      AppTalker.info('FlyNarwhal', 'SSE 流已结束: $path');
    } catch (error, stackTrace) {
      AppTalker.error(
        'FlyNarwhal',
        error: error,
        stackTrace: stackTrace,
        message: 'SSE 流发生错误: $path',
      );
      rethrow;
    }
  }

  void _ensureDanmakuRequestConfigured() {
    if (!getFlyNarwhalServerEnabled()) {
      throw StateError('FlyNarwhal 服务端未启用');
    }
    if (getFlyNarwhalBaseUrl().trim().isEmpty) {
      throw StateError('请填写飞鲸服务端地址');
    }
    if (getAuthCode().trim().isEmpty) {
      throw StateError('请填写飞鲸服务端授权码');
    }
  }

  String _buildFullUrl(String path, {String? baseUrl}) {
    var normalizedBaseUrl = (baseUrl ?? getFlyNarwhalBaseUrl()).trim();
    if (normalizedBaseUrl.isEmpty) {
      throw Exception('FlyNarwhal server base url is empty');
    }
    while (normalizedBaseUrl.endsWith('/')) {
      normalizedBaseUrl =
          normalizedBaseUrl.substring(0, normalizedBaseUrl.length - 1);
    }
    var normalizedPath = path;
    while (normalizedPath.startsWith('/')) {
      normalizedPath = normalizedPath.substring(1);
    }
    return '$normalizedBaseUrl/$normalizedPath';
  }

  FailureInfo _wrapFailureInfo(Object? error) {
    if (error is FailureInfo) return error;
    if (error is DioException && _isServerUnreachable(error)) {
      return const FailureInfo(
        message: _kServerUnreachable,
        displayMessage: _kServerUnreachable,
      );
    }
    // The server reports business errors (4109 etc.) as a JSON envelope on a
    // non-2xx status, so Dio throws before _decodeSmartResult ever runs. Keep
    // the envelope's code and message instead of the English Dio wrapper.
    if (error is DioException) {
      final business = _businessErrorFromResponse(error.response?.data);
      if (business != null) return business;
    }
    if (error is Exception) return FailureInfo.fromMessage(error.toString());
    return FailureInfo.fromMessage(error?.toString() ?? 'Unknown error');
  }

  /// Exposes [FailureInfo] mapping for tests.
  @visibleForTesting
  FailureInfo debugWrapFailureInfo(Object? error) => _wrapFailureInfo(error);

  /// [FailureInfo] mapping shared with tests that build their own responses.
  @visibleForTesting
  static FailureInfo debugParseBusinessFailure(Object? error) =>
      _businessErrorFromResponse(
        error is DioException ? error.response?.data : null,
      ) ??
      FailureInfo.fromMessage(error.toString());

  /// Parses the server's `{"code": .., "msg": ..}` envelope from an error
  /// response body; null when the body is not such an envelope.
  static FailureInfo? _businessErrorFromResponse(Object? data) {
    Object? decoded = data;
    if (decoded is String) {
      try {
        decoded = jsonDecode(decoded);
      } catch (_) {
        return null;
      }
    }
    if (decoded is! Map) return null;
    final code = decoded['code'];
    final msg = decoded['msg'];
    if (code is! int || msg is! String) return null;
    return FailureInfo.fromResponse(code: code, msg: msg);
  }

  /// Returns true when the error indicates the server cannot be reached at all
  /// (connection refused, DNS failure, timeout), as opposed to a server that
  /// responded with an error.
  static bool _isServerUnreachable(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
        return true;
      case DioExceptionType.badResponse:
      case DioExceptionType.cancel:
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return false;
    }
  }

  Future<String> _generateAuthx({
    required String signaturePath,
    Map<String, dynamic>? parameters,
    dynamic data,
  }) async {
    final configuredApiSecret = AppConstants.flyNarwhalApiSecret.trim();
    if (configuredApiSecret.isNotEmpty) {
      return FlyNarwhalAuthHelper.generateAuthx(
        signaturePath,
        parameters: parameters,
        data: data,
        apiSecret: configuredApiSecret,
      );
    }

    final runtimeConfiguration = _runtimeConfiguration;
    if (runtimeConfiguration != null) {
      try {
        final secretBytes = await runtimeConfiguration.resolveRequiredSecret(
          RuntimeSecret.flyNarwhalApiSecret,
        );
        try {
          final runtimeApiSecret = utf8.decode(
            secretBytes,
            allowMalformed: false,
          );
          if (runtimeApiSecret.isNotEmpty) {
            return FlyNarwhalAuthHelper.generateAuthx(
              signaturePath,
              parameters: parameters,
              data: data,
              apiSecret: runtimeApiSecret,
            );
          }
        } finally {
          await runtimeConfiguration.zeroize(secretBytes);
        }
      } on StateError {
        // Fall back to the server-compatible default secret.
      }
    }

    return FlyNarwhalAuthHelper.generateAuthx(
      signaturePath,
      parameters: parameters,
      data: data,
      apiSecret: AppConstants.defaultFlyNarwhalApiSecret,
    );
  }

  Future<Map<String, String>> _buildHeaders({
    required String signaturePath,
    Map<String, dynamic>? parameters,
    dynamic data,
    bool isPost = false,
    bool isSse = false,
    String method = 'GET',
  }) async {
    final authCode = getAuthCode();

    // FNK2 per-client code path: HMAC signature keyed by the code itself; the
    // shared API secret is never touched.
    final fnk2 = FlyNarwhalClientCode.tryParse(authCode);
    if (fnk2 != null) {
      if (_fnk2Code?.fullCode != fnk2.fullCode || _fnk2SignKey == null) {
        _fnk2Code = fnk2;
        _fnk2SignKey = await fnk2.deriveSignKey().then((k) => k.extractBytes());
      }
      final instanceId = getInstanceId?.call() ?? '';
      final fnauth = FlyNarwhalAuthHelper.generateFnauth(
        method: method,
        url: signaturePath,
        keyIdHex: fnk2.keyIdHex,
        signKey: _fnk2SignKey!,
        instanceId: instanceId,
        parameters: parameters,
        data: data,
      );
      final headers = <String, String>{
        'Accept': isSse ? 'text/event-stream' : 'application/json',
        'User-Agent': AppConstants.userAgent,
        'Fnauth': fnauth,
        'X-Fn-Instance-Id': instanceId,
        'Keyx': _crypto.fnk2KeyxBase64Url(),
      };
      final wbSigner = _wbSigner;
      if (wbSigner != null) {
        // Release bundles ship the white-box signer; a signing failure must
        // fail the request rather than silently drop the build proof.
        final fnauthParts = FlyNarwhalWbHelper.parseFnauth(fnauth);
        final message = FlyNarwhalWbHelper.buildFnwbMessage(
          method: method,
          url: signaturePath,
          ts: fnauthParts['ts'] ?? '',
          nonce: fnauthParts['nonce'] ?? '',
          dataJsonMd5: FlyNarwhalAuthHelper.buildDataJsonMd5(
            parameters: parameters,
            data: data,
          ),
          instanceId: instanceId,
          fnauthSig: fnauthParts['sig'] ?? '',
        );
        headers['Fnwb'] = 'v=2&sig=${wbSigner.sign(message)}';
      }
      final clientVersion = getClientVersion?.call() ?? '';
      if (clientVersion.isNotEmpty) {
        headers['X-Client-Version'] = clientVersion;
      }
      final token = getToken();
      final cookie = getCookie();
      if (token.isNotEmpty) {
        headers['Authorization'] = token;
      }
      if (cookie.isNotEmpty) {
        headers['Cookie'] = cookie;
      }
      return headers;
    }

    final authx = await _generateAuthx(
      signaturePath: signaturePath,
      parameters: parameters,
      data: data,
    );
    final headers = <String, String>{
      'Accept': isSse ? 'text/event-stream' : 'application/json',
      'User-Agent': AppConstants.userAgent,
      'Authx': authx,
      'Signx': FlyNarwhalAuthHelper.generateSignx(
        url: signaturePath,
        authx: authx,
        parameters: parameters,
        data: data,
        authCode: authCode,
      ),
    };
    // The server enforces a minimum client version via this header on all
    // /api/** endpoints except /api/config/**; omitting it keeps legacy
    // behavior (always allowed).
    final clientVersion = getClientVersion?.call() ?? '';
    if (clientVersion.isNotEmpty) {
      headers['X-Client-Version'] = clientVersion;
    }
    final token = getToken();
    final cookie = getCookie();
    if (token.isNotEmpty) {
      headers['Authorization'] = token;
    }
    if (cookie.isNotEmpty) {
      headers['Cookie'] = cookie;
    }
    if (isPost || isSse || authCode.startsWith('FN1_')) {
      headers['Keyx'] = await _crypto.clientKeyxBase64Url();
    }
    return headers;
  }

  /// Observes the passive legacy-auth marker the new server adds to old-path
  /// responses; released clients ignore unknown headers, new clients use it to
  /// detect "old FN1 code on a new server".
  void _noteAuthMode(Headers headers) {
    final mode = headers.value('X-Fn-Auth-Mode');
    if (mode == 'legacy') {
      onLegacyAuthMode?.call();
    }
    final status = headers.value('X-Fn-Auth-Status');
    if (status != null) {
      onLegacyAuthStatus?.call(int.tryParse(status));
    }
  }

  Future<SmartAnalysisResult<T>> _decodeSmartResult<T>(
    String raw,
    T Function(Object? json) fromJsonT, {
    required String requestPath,
  }) async {
    final decoded = jsonDecode(raw);
    final result = SmartAnalysisResult<dynamic>.fromJson(
      Map<String, dynamic>.from(decoded as Map),
      (json) => json,
    );
    if (!result.isSuccess()) {
      if (result.code == clientVersionTooLowCode) {
        // The server rejected this client version; surface its message once
        // (the category keeps fast polling loops from stacking duplicates).
        onClientVersionTooLow?.call(result.msg);
      }
      if ((result.code >= ResponseCodes.authCodeInvalid &&
              result.code <= ResponseCodes.authCodeReadOnly) ||
          result.code == ResponseCodes.authCodeLegacyDisabled) {
        onAuthCodeRejected?.call(result.code, result.msg);
      }
      throw FailureInfo(
        message: result.msg,
        code: result.code,
        displayMessage: result.msg,
      );
    }

    final rawData = result.data;
    final isEncrypted = result.encrypted == true && rawData is String;
    final resolvedData = isEncrypted
        ? jsonDecode(
            await _crypto.decryptAesGcmBase64Url(rawData, getAuthCode()),
          )
        : rawData;

    // Log only decoded smart-analysis payloads after credential sanitization.
    if (isEncrypted &&
        (requestPath == ApiEndpoints.flyNarwhalAnalysisStatus ||
            requestPath == ApiEndpoints.flyNarwhalSegments)) {
      AppTalker.info(
        'FlyNarwhal',
        'decrypted smart-analysis response: $requestPath，data=${jsonEncode(resolvedData)}',
      );
    }

    return SmartAnalysisResult<T>(
      code: result.code,
      msg: result.msg,
      data: resolvedData == null ? null : fromJsonT(resolvedData),
      success: result.success,
      encrypted: result.encrypted,
    );
  }

  Stream<SseEvent> _parseResponseBodyEvents(ResponseBody responseBody) {
    final byteStream = responseBody.stream.map<List<int>>((chunk) => chunk);
    final lines =
        byteStream.transform(utf8.decoder).transform(const LineSplitter());
    return SseEventParser.parse(lines);
  }

  Map<String, List<Danmaku>> _parseDanmakuPayload(String data) {
    final decoded = jsonDecode(data);
    if (decoded is List) {
      return <String, List<Danmaku>>{
        danmakuWholeWorkKey: _parseDanmakuList(decoded)
      };
    }
    if (decoded is Map) {
      return decoded.map((key, value) {
        final rawList = value is List ? value : const <dynamic>[];
        return MapEntry(key.toString(), _parseDanmakuList(rawList));
      });
    }
    return <String, List<Danmaku>>{};
  }

  List<Danmaku> _parseDanmakuList(List<dynamic> rawList) {
    return rawList
        .map((item) => Danmaku.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }
}
