import '../../shared/metadata_dialog.dart';
import '../../shared/manage_versions_dialog.dart';

import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:crypto/crypto.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/ui/shared/glass_menu_flyout.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'movie_detail_view_model.dart';
import '../../../core/utils/log/app_talker.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_result.dart';
import '../../../data/models/movie_detail_models.dart';
import '../../../data/models/file_models.dart';
import '../../../data/models/fly_narwhal/index.dart';
import '../../../data/models/player_models.dart';
import '../../../data/models/cloud_storage_type.dart';
import '../../../data/utils/fn_data_convertor.dart';
import '../../../domain/entities/media_type.dart';
import '../../../l10n/generated/app_localizations.dart';

import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    as cache_manager;

import '../../../providers/global_refresh.dart';
import '../../../providers/fly_narwhal_client_auth.dart';
import '../../../providers/providers.dart';
import '../../../providers/file_providers.dart';
import '../../../providers/thumbnail/thumbnail_error_humanizer.dart';
import '../../../providers/thumbnail/thumbnail_menu_controller.dart';
import '../../shared/common/app_load_error_view.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../shared/common/fn_cached_image.dart';
import '../../shared/semi_icons.dart';
import 'detail_components.dart';
import '../../shared/nas/add_nas_subtitle_dialog.dart';
import '../../shared/dialogs/app_dialog.dart';
import '../../shared/dialogs/file_media_info_dialog.dart';
import '../../shared/local_subtitle_upload.dart';
import '../downloads/video_download_dialog.dart';
import '../player/widgets/subtitle_search_dialog.dart';
import '../../shared/cast_scroll_row.dart';
import '../../shared/toast.dart';
import '../../shared/painting_glass.dart';
import '../settings/widgets/settings_glass_controls.dart';
import '../../../core/config/appearance_theme.dart';

import 'package:fly_narwhal/ui/shared/app_button.dart';

String _buildImageUrl(String baseUrl, String path) {
  final trimmedPath = path.trim();
  if (baseUrl.isEmpty || trimmedPath.isEmpty) return '';

  final lowerPath = trimmedPath.toLowerCase();
  if (lowerPath.startsWith('http://') || lowerPath.startsWith('https://')) {
    return trimmedPath;
  }

  final normalizedBaseUrl = baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;

  if (trimmedPath.startsWith('/v/api/v1/sys/img')) {
    return '$normalizedBaseUrl$trimmedPath';
  }
  if (trimmedPath.startsWith('v/api/v1/sys/img')) {
    return '$normalizedBaseUrl/$trimmedPath';
  }

  final normalizedPath = trimmedPath.startsWith('/')
      ? trimmedPath
      : '/$trimmedPath';
  return '$normalizedBaseUrl/v/api/v1/sys/img$normalizedPath';
}

String _formatAudioTypeLabel(BuildContext context, String audioType) {
  return switch (audioType.trim().toLowerCase()) {
    'stereo' => AppLocalizations.of(context).movieDetailAudioStereo,
    _ => audioType,
  };
}

class MovieDetailScreen extends ConsumerWidget {
  final String guid;

  const MovieDetailScreen({super.key, required this.guid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Consume each global refresh request once for the current detail page.
    ref.listen<GlobalRefreshRequest?>(currentGlobalRefreshRequestProvider, (
      _,
      next,
    ) {
      unawaited(
        ref
            .read(globalRefreshManagerProvider)
            .handleRefresh(
              consumerId: 'movie-detail:$guid',
              request: next,
              onRefresh: () => ref
                  .read(movieDetailNotifierProvider(guid).notifier)
                  .refresh(),
            ),
      );
    });
    final detailState = ref.watch(movieDetailNotifierProvider(guid));
    final prefsManager = ref.watch(preferencesManagerProvider);
    final baseUrl = prefsManager.getBaseUrl() ?? '';
    final token = prefsManager.getToken();
    final cookie = prefsManager.getCookie();
    final httpHeaders = token != null || (cookie != null && cookie.isNotEmpty)
        ? {
            'Authorization': ?token,
            if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
          }
        : null;
    final cacheManager = ref.watch(imageCacheManagerProvider);

    final theme = FluentTheme.of(context);
    final scaffoldBackgroundColor = theme.brightness == Brightness.dark
        ? const Color(0xFF282828)
        : theme.scaffoldBackgroundColor;

    return FluentTheme(
      data: theme.copyWith(scaffoldBackgroundColor: scaffoldBackgroundColor),
      child: ScaffoldPage(
        padding: EdgeInsets.zero,
        content: detailState.when(
          data: (state) => _MovieDetailContent(
            state: state,
            baseUrl: baseUrl,
            guid: guid,
            httpHeaders: httpHeaders,
            cacheManager: cacheManager,
          ),
          loading: () => const Center(child: AppLoadingProgressRing()),
          error: (error, stack) => AppLoadErrorView(
            error: error,
            onRetry: () =>
                ref.read(movieDetailNotifierProvider(guid).notifier).refresh(),
          ),
        ),
      ),
    );
  }
}

class _MovieDetailContent extends ConsumerStatefulWidget {
  final MovieDetailState state;
  final String baseUrl;
  final String guid;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;

  const _MovieDetailContent({
    required this.state,
    required this.baseUrl,
    required this.guid,
    required this.httpHeaders,
    required this.cacheManager,
  });

  @override
  ConsumerState<_MovieDetailContent> createState() =>
      _MovieDetailContentState();
}

class _MovieDetailContentState extends ConsumerState<_MovieDetailContent> {
  int _selectedVideoStreamIndex = 0;
  String _currentMediaGuid = '';

  String? _selectedAudioGuid;
  String? _selectedSubtitleGuid;

  // Maps to track selection per media guid
  final Map<String, String> _mediaGuidAudioGuidMap = {};
  final Map<String, String> _mediaGuidSubtitleGuidMap = {};

  bool _showSubtitleSearchDialog = false;
  bool _isUploadingLocalSubtitle = false;

  final ScrollController _castScrollController = ScrollController();
  bool _castScrollRestoreDone = false;

  final _moreFlyoutController = FlyoutController();
  bool _thumbnailActionLoading = false;

  /// Set when this page session starts a generation, so the completion toast
  /// only fires for a run the user asked for — opening a detail page whose
  /// sprites are already done must not announce it.
  bool _thumbnailTriggeredHere = false;

  /// Captured while the element is alive so teardown can stop the chain without
  /// touching `ref` (see dispose). Re-captured whenever the media guid changes.
  ThumbnailMenuController? _thumbnailMenuNotifier;
  String _thumbnailMenuNotifierGuid = '';

  /// The notifier for [guid], captured for teardown. Safe to call from build
  /// paths and callbacks; the result outlives the element.
  ThumbnailMenuController _thumbnailNotifierFor(String guid) {
    if (_thumbnailMenuNotifierGuid != guid || _thumbnailMenuNotifier == null) {
      _thumbnailMenuNotifier = ref.read(
        thumbnailMenuControllerProvider(guid).notifier,
      );
      _thumbnailMenuNotifierGuid = guid;
    }
    return _thumbnailMenuNotifier!;
  }

  /// Read-only lookup that never re-points the teardown capture, for a guid
  /// that is not (or no longer) the page's current media.
  ThumbnailMenuController _thumbnailNotifier(String guid) =>
      ref.read(thumbnailMenuControllerProvider(guid).notifier);

  @override
  void initState() {
    super.initState();
    _initializeSelection();
  }

  /// Stops this guid's thumbnail poll chain so the family provider does not keep
  /// polling for a page that is gone. State survives (the provider is not
  /// autoDispose), so re-entering the page resumes via refresh().
  ///
  /// Uses the notifier captured in initState rather than `ref.read`: `dispose`
  /// runs after Riverpod has torn this element's `ref` down, so reading a
  /// provider there throws. `notifyListeners: false` is equally essential —
  /// teardown is a lifecycle phase where Riverpod forbids modifying providers,
  /// and writing `state` there trips `_debugCanModifyProviders`.
  @override
  void dispose() {
    _thumbnailMenuNotifier?.stopPolling(notifyListeners: false);
    _castScrollController.dispose();
    _moreFlyoutController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _MovieDetailContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      _initializeSelection();
    }
  }

  void _initializeSelection() {
    final playInfo = widget.state.playInfo;
    final streamList = widget.state.streamList;

    if (streamList == null) return;

    _mediaGuidAudioGuidMap.clear();
    _mediaGuidSubtitleGuidMap.clear();

    final playInfoAudioGuid = playInfo?.audioGuid;
    final playInfoSubtitleGuid = playInfo?.subtitleGuid;

    for (var audio in streamList.audioStreams) {
      if (playInfoAudioGuid != null &&
          playInfoAudioGuid.isNotEmpty &&
          audio.guid == playInfoAudioGuid) {
        _mediaGuidAudioGuidMap[audio.mediaGuid] = audio.guid;
      } else if (audio.isDefault == 1 &&
          !_mediaGuidAudioGuidMap.containsKey(audio.mediaGuid)) {
        _mediaGuidAudioGuidMap[audio.mediaGuid] = audio.guid;
      }
    }

    for (var subtitle in streamList.subtitleStreams) {
      if (playInfoSubtitleGuid == '_no_display_') {
        _mediaGuidSubtitleGuidMap[subtitle.mediaGuid] = '_no_display_';
      } else if (playInfoSubtitleGuid != null &&
          playInfoSubtitleGuid.isNotEmpty &&
          subtitle.guid == playInfoSubtitleGuid) {
        _mediaGuidSubtitleGuidMap[subtitle.mediaGuid] = subtitle.guid;
      } else if (subtitle.isDefault == 1 &&
          !_mediaGuidSubtitleGuidMap.containsKey(subtitle.mediaGuid)) {
        _mediaGuidSubtitleGuidMap[subtitle.mediaGuid] = subtitle.guid;
      }
    }

    if (playInfo?.mediaGuid != null && playInfo!.mediaGuid.isNotEmpty) {
      _currentMediaGuid = playInfo.mediaGuid;
    } else if (streamList.videoStreams.isNotEmpty) {
      _currentMediaGuid = streamList.videoStreams[0].mediaGuid;
    }

    final index = streamList.videoStreams.indexWhere(
      (s) => s.mediaGuid == _currentMediaGuid,
    );
    if (index != -1) {
      _selectedVideoStreamIndex = index;
    } else if (streamList.videoStreams.isNotEmpty) {
      _selectedVideoStreamIndex = 0;
      _currentMediaGuid = streamList.videoStreams[0].mediaGuid;
    }

    _updateCurrentStreamSelections();
    _refreshThumbnailMenuState();
  }

  /// Load the sprite task state for the current media so the 更多 menu can show
  /// 已生成/重新生成 before the user triggers anything, and so re-entering the
  /// page picks up a generation that is still running. Movies only for now.
  void _refreshThumbnailMenuState() {
    final item = widget.state.item;
    final guid = _currentMediaGuid;
    if (item == null || item.type == 'Episode' || guid.isEmpty) return;
    // Deliberately not deduped on the guid: refresh() is idempotent and is the
    // only thing that resumes a chain after the page was left and re-entered.
    final notifier = _thumbnailNotifierFor(guid);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      notifier.refresh(filePath: _resolveCurrentFilePath());
    });
  }

  void _updateCurrentStreamSelections() {
    _selectedAudioGuid = _mediaGuidAudioGuidMap[_currentMediaGuid];
    _selectedSubtitleGuid = _mediaGuidSubtitleGuidMap[_currentMediaGuid];

    if (_selectedAudioGuid == null) {
      final audios =
          widget.state.streamList?.audioStreams
              .where((s) => s.mediaGuid == _currentMediaGuid)
              .toList() ??
          [];
      if (audios.isNotEmpty) {
        _selectedAudioGuid = audios
            .firstWhere((s) => s.isDefault == 1, orElse: () => audios.first)
            .guid;
        _mediaGuidAudioGuidMap[_currentMediaGuid] = _selectedAudioGuid!;
      }
    }

    if (_selectedSubtitleGuid == null) {
      final subtitles =
          widget.state.streamList?.subtitleStreams
              .where((s) => s.mediaGuid == _currentMediaGuid)
              .toList() ??
          [];
      if (subtitles.isNotEmpty) {
        final defaultSub = subtitles.firstWhere(
          (s) => s.isDefault == 1,
          orElse: () => subtitles.first,
        );
        _selectedSubtitleGuid = defaultSub.guid;
        _mediaGuidSubtitleGuidMap[_currentMediaGuid] = _selectedSubtitleGuid!;
      } else {
        _selectedSubtitleGuid = '_no_display_';
        _mediaGuidSubtitleGuidMap[_currentMediaGuid] = '_no_display_';
      }
    }
  }

  String _resolveCurrentFilePath() {
    final files = widget.state.streamList?.files ?? [];
    for (final file in files) {
      if (file.guid == _currentMediaGuid) {
        return file.path;
      }
    }
    if (files.isNotEmpty) {
      return files.first.path;
    }
    return '';
  }

  // ── 「更多」菜单:生成缩略图 ─────────────────────────────────────

  /// Liquid glass variant of the "more" menu: the trigger button morphs into
  /// the menu panel through the package's two-blob liquid morph.
  Widget _buildGlassMoreMenu(AppLocalizations l10n) {
    final palette = OverlayGlass.paletteOf(context) ?? PaintingGlass.rhone;
    final tint = OverlayGlass.tintOf(context);
    final isDark = FluentTheme.of(context).brightness == Brightness.dark;
    final iconColor = FluentTheme.of(context).typography.body?.color;
    return SettingsGlassTheme(
      child: Consumer(
        builder: (_, ref, _) {
          final guid = _currentMediaGuid;
          final item = widget.state.item;
          final thumbState = guid.isNotEmpty
              ? ref.watch(thumbnailMenuControllerProvider(guid))
              : const ThumbnailMenuState();
          final isAdmin =
              ref.watch(userInfoProvider).valueOrNull?.isAdmin == 1;
          final legacyRestricted = ref.watch(legacyAuthRestrictedProvider);
          final running =
              thumbState.status == ThumbnailTaskStatus.pending ||
              thumbState.status == ThumbnailTaskStatus.inProgress;
          final generated = thumbState.status == ThumbnailTaskStatus.completed;
          final label = running
              ? (thumbState.status == ThumbnailTaskStatus.pending
                    ? l10n.movieDetailThumbnailQueued
                    : l10n.movieDetailThumbnailGenerating)
              : (generated
                    ? l10n.movieDetailThumbnailRegenerate
                    : l10n.movieDetailGenerateThumbnails);
          final enabled =
              !running &&
              !_thumbnailActionLoading &&
              guid.isNotEmpty &&
              _resolveCurrentFilePath().isNotEmpty &&
              !legacyRestricted;
          final trimId = item?.trimId;
          return GlassMenu(
            triggerBuilder: (_, toggle) => CircleIconButton(
              icon: FluentIcons.more,
              tooltip: l10n.actionMore,
              onPressed: toggle,
            ),
            menuAlignment: GlassMenuAlignment.topLeft,
            menuWidth: 220,
            quality: GlassQuality.premium,
            settings: LiquidGlassSettings(
              glassColor: LiquidGlassTint.apply(
                isDark
                    ? palette.dialogTint
                    : Colors.white.withValues(alpha: .42),
                tint: tint,
              ),
              thickness: 28,
              blur: palette.blur,
              refractiveIndex: 1.24,
              lensModel: GlassLensModel.paraxial,
              saturation: 1.15,
              chromaticAberration: .015,
              lightIntensity: .42,
              ambientStrength: .1,
              fresnelStrength: .55,
              rimLight: 1.0,
              rimShade: .28,
              rimShadeEnds: .45,
              whitenStrength: .05,
            ),
            items: [
              if ((item?.type == 'Movie' || item?.type == 'Episode') &&
                  trimId != null &&
                  trimId.isNotEmpty &&
                  isAdmin)
                GlassMenuItem(
                  key: ValueKey('manage-versions-${widget.guid}'),
                  icon: SemiIcons.manageVersions(color: iconColor),
                  title: l10n.manageVersionsTitle,
                  onTap: () => openManageVersions(
                    context,
                    widget.guid,
                    item?.title ?? '',
                  ),
                ),
              ...metadataGlassActions(context, widget.guid, item?.type),
              GlassMenuItem(
                key: ValueKey('movie-detail-thumbnails-$guid'),
                icon: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: SemiIcons.thumbnails(size: 14, color: iconColor),
                ),
                title: label,
                enabled: enabled,
                onTap: _generateThumbnails,
              ),
            ],
          );
        },
      ),
    );
  }

  void _showMoreMenu() {
    final l10n = AppLocalizations.of(context);
    if (_moreFlyoutController.isOpen) {
      _moreFlyoutController.close();
      return;
    }
    final guid = _currentMediaGuid;
    final thumbState = guid.isNotEmpty
        ? ref.read(thumbnailMenuControllerProvider(guid))
        : const ThumbnailMenuState();

    final running =
        thumbState.status == ThumbnailTaskStatus.pending ||
        thumbState.status == ThumbnailTaskStatus.inProgress;
    final generated = thumbState.status == ThumbnailTaskStatus.completed;

    String label;
    if (running) {
      label = thumbState.status == ThumbnailTaskStatus.pending
          ? l10n.movieDetailThumbnailQueued
          : l10n.movieDetailThumbnailGenerating;
    } else if (generated) {
      label = l10n.movieDetailThumbnailRegenerate;
    } else {
      label = l10n.movieDetailGenerateThumbnails;
    }

    final enabled =
        !running &&
        !_thumbnailActionLoading &&
        guid.isNotEmpty &&
        _resolveCurrentFilePath().isNotEmpty &&
        // Legacy code on a new-authorization server: generation is off until
        // the user regenerates the code (existing sprites still display).
        !ref.read(legacyAuthRestrictedProvider);

    _moreFlyoutController.showFlyout<void>(
      placementMode: FlyoutPlacementMode.bottomRight,
      builder: (flyoutContext) => GlassMenuFlyout(
        items: [
          if ((widget.state.item?.type == 'Movie' ||
                  widget.state.item?.type == 'Episode') &&
              widget.state.item?.trimId?.isNotEmpty == true &&
              ref.read(userInfoProvider).valueOrNull?.isAdmin == 1)
            MenuFlyoutItem(
              key: ValueKey('manage-versions-${widget.guid}'),
              leading: SemiIcons.manageVersions(
                color: FluentTheme.of(context).typography.body?.color,
              ),
              text: Text(l10n.manageVersionsTitle),
              onPressed: () {
                Flyout.of(flyoutContext).close();
                openManageVersions(
                  context,
                  widget.guid,
                  widget.state.item?.title ?? '',
                );
              },
            ),
          ...metadataActions(
            context,
            flyoutContext,
            widget.guid,
            widget.state.item?.type,
          ),
          MenuFlyoutItem(
            key: ValueKey('movie-detail-thumbnails-$guid'),
            leading: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: SemiIcons.thumbnails(
                size: 14,
                color: FluentTheme.of(context).typography.body?.color,
              ),
            ),
            text: Text(label),
            onPressed: enabled
                ? () {
                    Flyout.of(flyoutContext).close();
                    _generateThumbnails();
                  }
                : null,
          ),
        ],
      ),
    );
  }

  /// True when the menu is offering 重新生成, i.e. a completed generation is
  /// already on the server. Such a trigger must be forced: the server skips an
  /// unchanged file, so without it the request is a no-op that still reports
  /// success and the user never sees a new generation.
  bool _thumbnailRegenerate(String guid) {
    if (guid.isEmpty) return false;
    final thumbState = ref.read(thumbnailMenuControllerProvider(guid));
    return thumbState.status == ThumbnailTaskStatus.completed;
  }

  Future<void> _generateThumbnails() async {
    final l10n = AppLocalizations.of(context);
    final settings = ref.read(settingsProvider);
    if (!settings.isFlyNarwhalServerAvailable) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            buildFlyNarwhalConfigWarning(
              l10n,
              missingUrl: settings.flyNarwhalServerBaseUrl.isEmpty,
              missingAuthCode: !settings.hasFlyNarwhalAuthCode,
            ),
            type: ToastType.warning,
            category: 'fly-narwhal-config',
          );
      return;
    }
    final guid = _currentMediaGuid;
    final filePath = _resolveCurrentFilePath();
    if (guid.isEmpty || filePath.isEmpty) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(l10n.movieDetailThumbnailNoFile, type: ToastType.failed);
      return;
    }
    // Optimistic feedback the moment the user clicks (same as smart analysis);
    // the status listener coalesces the real "queued" toast into this one.
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          l10n.movieDetailThumbnailQueuedToast,
          type: ToastType.success,
          category: 'movie-thumbnails:$guid:queued',
          coalesce: true,
        );
    setState(() => _thumbnailActionLoading = true);
    try {
      if (await _isCloudOrStrmMedia(guid)) {
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              l10n.smartAnalysisCloudOrStrmRejected,
              type: ToastType.warning,
            );
        return;
      }
      await _thumbnailNotifierFor(guid)
          .trigger(filePath: filePath, force: _thumbnailRegenerate(guid));
      _thumbnailTriggeredHere = true;
    } finally {
      if (mounted) {
        setState(() => _thumbnailActionLoading = false);
      }
    }
  }

  /// Cloud/STRM media cannot be sprite-generated server-side (same rule as
  /// smart analysis). Failures answer false so the trigger still runs and the
  /// server reports the real error.
  void _showThumbnailStatusToast(
    AppLocalizations l10n,
    String guid,
    ThumbnailMenuState? previous,
    ThumbnailMenuState next,
  ) {
    final category = 'movie-thumbnails:$guid';
    // A trigger that fails before reaching the queue (server unreachable,
    // bad signature, …): surface the transport error once per new failure.
    if (next.actionError != null && next.actionError != previous?.actionError) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            next.actionError!,
            type: ToastType.failed,
            category: '$category:action',
          );
      return;
    }
    if (previous?.status == next.status) return;
    switch (next.status) {
      case ThumbnailTaskStatus.pending:
        // Only toast when the task enters the queue from a terminal state (a
        // fresh trigger); opening the page while a task already runs must not
        // re-announce it every poll.
        if (previous == null ||
            previous.status == ThumbnailTaskStatus.none ||
            previous.status.isTerminal) {
          ref
              .read(toastManagerProvider.notifier)
              .showToast(
                l10n.movieDetailThumbnailQueuedToast,
                type: ToastType.success,
                category: '$category:queued',
                coalesce: true,
              );
        }
      case ThumbnailTaskStatus.completed:
        // A task already finished when the page opened reports its first state
        // as completed; only announce a run started from here.
        if (!_thumbnailTriggeredHere &&
            previous?.status != ThumbnailTaskStatus.pending &&
            previous?.status != ThumbnailTaskStatus.inProgress) {
          break;
        }
        _thumbnailTriggeredHere = false;
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              l10n.movieDetailThumbnailCompletedToast,
              type: ToastType.success,
              category: '$category:done',
            );
      case ThumbnailTaskStatus.failed:
        ref
            .read(toastManagerProvider.notifier)
            .showToast(
              l10n.movieDetailThumbnailFailed(
                humanizeThumbnailError(
                  next.serverErrorCode,
                  next.serverError,
                  l10n,
                ),
              ),
              type: ToastType.failed,
              category: '$category:failed',
            );
      case ThumbnailTaskStatus.inProgress:
      case ThumbnailTaskStatus.none:
        break;
    }
  }

  String _thumbnailStatusText(
    AppLocalizations l10n,
    ThumbnailMenuState thumbState,
  ) {
    switch (thumbState.status) {
      case ThumbnailTaskStatus.pending:
        return l10n.movieDetailThumbnailQueued;
      case ThumbnailTaskStatus.inProgress:
        return l10n.movieDetailThumbnailGenerating;
      case ThumbnailTaskStatus.completed:
        return thumbState.stale
            ? l10n.movieDetailThumbnailStale
            : l10n.movieDetailThumbnailCompletedShort;
      case ThumbnailTaskStatus.failed:
        return l10n.movieDetailThumbnailFailedShort;
      case ThumbnailTaskStatus.none:
        return '';
    }
  }

  /// Failure detail: the localized reason plus the server's raw wording, which
  /// is selectable so it can be copied into a bug report. Same shape as the
  /// scan-run failure popup in settings.
  Future<void> _showThumbnailFailureDetail(
    AppLocalizations l10n,
    ThumbnailMenuState thumbState,
  ) async {
    final theme = FluentTheme.of(context);
    final raw = thumbState.serverError?.trim() ?? '';
    await showAppDialog<void>(
      context: context,
      title: l10n.movieDetailThumbnailFailureDialogTitle,
      constraints: const BoxConstraints(minWidth: 480, maxWidth: 560),
      primaryButtonText: l10n.commonGotIt,
      autoDismiss: true,
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              humanizeThumbnailError(
                thumbState.serverErrorCode,
                thumbState.serverError,
                l10n,
              ),
              style: theme.typography.body,
            ),
            if (raw.isNotEmpty) ...[
              const SizedBox(height: 8),
              SelectableText(
                l10n.thumbnailScanFailuresRawErrorLabel(raw),
                style: theme.typography.caption?.copyWith(
                  color: theme.inactiveColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<bool> _isCloudOrStrmMedia(String mediaGuid) async {
    try {
      final token = ref.read(preferencesManagerProvider).getToken() ?? '';
      final streamInfo =
          (await ref
                  .read(mediaRemoteDataSourceProvider)
                  .getStreamInfo(
                    StreamRequest(
                      mediaGuid: mediaGuid,
                      ip: md5.convert(utf8.encode(token)).toString(),
                      header: Header(userAgent: [AppConstants.userAgent]),
                    ),
                  ))
              .getOrThrow();
      return CloudStorageType.fromValue(
        streamInfo.cloudStorageInfo?.cloudStorageType,
      ).isKnown;
    } catch (_) {
      return false;
    }
  }

  void _showAddNasSubtitleDialog(String mediaGuid) {
    showDialog(
      context: context,
      builder: (dialogContext) => AddNasSubtitleDialog(
        title: AppLocalizations.of(context).movieDetailSubtitleAddTitle,
        currentPath: _resolveCurrentFilePath(),
        onConfirm: (paths) async {
          try {
            final markResult = await ref
                .read(fileRepositoryProvider)
                .markSubtitle(mediaGuid, paths);
            if (!mounted) return;
            try {
              await ref
                  .read(movieDetailNotifierProvider(widget.guid).notifier)
                  .refresh();
            } catch (error) {
              AppTalker.warning(
                'MovieDetailScreen',
                'refresh after NAS subtitle mark failed: $error',
              );
            }
            if (!mounted) return;
            // Sync the selection to the subtitle registered by the mark API
            // so the next playback starts with it.
            setState(() {
              _mediaGuidSubtitleGuidMap[_currentMediaGuid] = markResult.guid;
              if (_currentMediaGuid == mediaGuid) {
                _selectedSubtitleGuid = markResult.guid;
              }
            });
          } catch (error) {
            if (!mounted) return;
            if (error is FailureInfo &&
                error.code == ResponseCodes.subtitleAlreadyMarked) {
              ref
                  .read(toastManagerProvider.notifier)
                  .showToast(
                    AppLocalizations.of(context)
                        .movieDetailSubtitleAlreadyAdded,
                    type: ToastType.info,
                    category: 'nas-subtitle:$mediaGuid',
                  );
              return;
            }
            final l10n = AppLocalizations.of(context);
            showDialog(
              context: context,
              builder: (errorContext) => ContentDialog(
                title: Text(l10n.movieDetailSubtitleAddFailed),
                content: Text(l10n.movieDetailSubtitleRetry('$error')),
                actions: [
                  AppButton(
                    child: Text(l10n.commonConfirm),
                    onPressed: () => Navigator.of(errorContext).pop(),
                  ),
                ],
              ).withOverlayGlass(),
            );
          }
        },
      ),
    );
  }

  /// 字幕变更（下载/上传/标记）后刷新详情，并把选中状态同步到新字幕。
  Future<void> _refreshDetailAndSelectSubtitle(String guid) async {
    try {
      await ref
          .read(movieDetailNotifierProvider(widget.guid).notifier)
          .refresh();
    } catch (error) {
      AppTalker.warning(
        'MovieDetailScreen',
        'refresh after subtitle change failed: $error',
      );
    }
    if (!mounted) return;
    setState(() {
      _mediaGuidSubtitleGuidMap[_currentMediaGuid] = guid;
      _selectedSubtitleGuid = guid;
    });
  }

  Future<void> _openSubtitleSearchDialog() async {
    if (_showSubtitleSearchDialog) return;
    final files = widget.state.streamList?.files ?? [];
    final currentFile =
        files.where((f) => f.guid == _currentMediaGuid).firstOrNull ??
        files.firstOrNull;
    if (currentFile == null || currentFile.guid.isEmpty) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            AppLocalizations.of(context).movieDetailSubtitleSearchMissingFile,
            type: ToastType.info,
            category: 'subtitle-search:${widget.guid}',
          );
      return;
    }
    final mediaGuid = currentFile.guid;
    // Only episodes of a series have sibling episodes to fetch subtitles for.
    final isPlayingEpisode =
        MediaType.tryParse(widget.state.item?.type) == MediaType.episode;

    setState(() => _showSubtitleSearchDialog = true);
    try {
      await showDialog<void>(
        context: context,
        barrierColor: subtitleSearchScrimColor,
        barrierDismissible: true,
        builder: (_) => SubtitleSearchDialog(
          mediaFileName: currentFile.fileName,
          canDownloadForOtherEpisodes: isPlayingEpisode,
          initialSubtitleGuidByTrimId: {
            for (final subtitle
                in widget.state.streamList?.subtitleStreams ??
                    const <SubtitleStream>[])
              if (subtitle.mediaGuid == mediaGuid &&
                  subtitle.trimId.isNotEmpty &&
                  subtitle.guid.isNotEmpty)
                subtitle.trimId: subtitle.guid,
          },
          onSearch: (language) {
            return ref
                .read(fileRepositoryProvider)
                .searchSubtitles(mediaGuid: mediaGuid, language: language);
          },
          onDownload: (item) async {
            try {
              final subtitleStream = await ref
                  .read(fileRepositoryProvider)
                  .downloadSubtitle(mediaGuid: mediaGuid, trimId: item.trimId);
              if (!mounted) return subtitleStream.guid;
              ref
                  .read(toastManagerProvider.notifier)
                  .showToast(
                    AppLocalizations.of(context)
                        .movieDetailSubtitleDownloadSuccess,
                    type: ToastType.success,
                    category: 'subtitle-download:${item.trimId}',
                  );
              unawaited(_refreshDetailAndSelectSubtitle(subtitleStream.guid));
              return subtitleStream.guid;
            } catch (error) {
              if (mounted) {
                ref
                    .read(toastManagerProvider.notifier)
                    .showToast(
                      AppLocalizations.of(context)
                          .movieDetailSubtitleDownloadFailed('$error'),
                      type: ToastType.failed,
                      category: 'subtitle-download:${item.trimId}',
                    );
              }
              rethrow;
            }
          },
          onDownloadSimilar: (item, subtitleGuid) async {
            try {
              await ref
                  .read(fileRepositoryProvider)
                  .predownloadSimilarSubtitle(
                    mediaGuid: mediaGuid,
                    subtitleGuid: subtitleGuid,
                  );
              if (!mounted) return;
              ref
                  .read(toastManagerProvider.notifier)
                  .showToast(
                    AppLocalizations.of(context).movieDetailSubtitleTaskCreated,
                    type: ToastType.success,
                    category: 'subtitle-predownload:${item.trimId}',
                  );
            } catch (error) {
              if (mounted) {
                ref
                    .read(toastManagerProvider.notifier)
                    .showToast(
                      AppLocalizations.of(context)
                          .movieDetailSubtitleTaskFailed,
                      type: ToastType.failed,
                      category: 'subtitle-predownload:${item.trimId}',
                    );
              }
            }
          },
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _showSubtitleSearchDialog = false);
      }
    }
  }

  Future<void> _pickAndUploadLocalSubtitle() async {
    if (_isUploadingLocalSubtitle) return;
    if (_currentMediaGuid.isEmpty) {
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            AppLocalizations.of(context).movieDetailSubtitleUploadMissingFile,
            type: ToastType.info,
            category: 'local-subtitle:${widget.guid}',
          );
      return;
    }

    _isUploadingLocalSubtitle = true;
    try {
      final uploaded = await pickAndUploadLocalSubtitles(
        ref: ref,
        context: context,
        mediaGuid: _currentMediaGuid,
      );
      if (!mounted || uploaded == null) return;
      await _refreshDetailAndSelectSubtitle(uploaded.guid);
    } finally {
      _isUploadingLocalSubtitle = false;
    }
  }

  Future<void> _handleDeleteSubtitle(SubtitleStream subtitle) async {
    final languageName = FnDataConvertor.getLanguageName(
      subtitle.language,
      widget.state.iso6391,
      widget.state.iso6392,
    );
    final l10n = AppLocalizations.of(context);
    final displayName = StringBuffer(languageName);
    if (subtitle.isExternal == 1) {
      displayName.write(l10n.movieDetailSubtitleExternalSuffix);
    }
    if (subtitle.isDefault == 1) {
      displayName.write(l10n.movieDetailSubtitleDefaultSuffix);
    }

    final confirmed = await showAppDialog<bool>(
      context: context,
      type: AppDialogType.danger,
      title: l10n.movieDetailSubtitleDeleteTitle,
      content: Text(l10n.movieDetailSubtitleDeleteConfirm('$displayName')),
      primaryButtonText: l10n.commonDelete,
      secondaryButtonText: l10n.commonCancel,
      primaryResult: true,
      secondaryResult: false,
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(fileRepositoryProvider).deleteSubtitle(subtitle.guid);
      if (!mounted) return;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            l10n.movieDetailSubtitleDeleteSuccess,
            type: ToastType.success,
            category: 'subtitle-delete:${subtitle.guid}',
          );
      try {
        await ref
            .read(movieDetailNotifierProvider(widget.guid).notifier)
            .refresh();
      } catch (error) {
        AppTalker.warning(
          'MovieDetailScreen',
          'refresh after subtitle delete failed: $error',
        );
      }
    } catch (error) {
      if (!mounted) return;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            l10n.movieDetailSubtitleDeleteFailed('$error'),
            type: ToastType.failed,
            category: 'subtitle-delete:${subtitle.guid}',
          );
    }
  }

  Future<void> _handlePredownloadSimilarSubtitle(
    SubtitleStream subtitle,
  ) async {
    if (_currentMediaGuid.isEmpty) return;
    try {
      await ref
          .read(fileRepositoryProvider)
          .predownloadSimilarSubtitle(
            mediaGuid: _currentMediaGuid,
            subtitleGuid: subtitle.guid,
          );
      if (!mounted) return;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            AppLocalizations.of(context).movieDetailSubtitleTaskCreated,
            type: ToastType.success,
            category: 'subtitle-predownload-flyout:${subtitle.guid}',
          );
    } catch (error) {
      if (!mounted) return;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            AppLocalizations.of(context).movieDetailSubtitleTaskFailed,
            type: ToastType.failed,
            category: 'subtitle-predownload-flyout:${subtitle.guid}',
          );
    }
  }

  void _onVideoStreamSelected(int index) {
    final previousGuid = _currentMediaGuid;
    setState(() {
      _selectedVideoStreamIndex = index;
      if (widget.state.streamList != null &&
          widget.state.streamList!.videoStreams.length > index) {
        _currentMediaGuid =
            widget.state.streamList!.videoStreams[index].mediaGuid;
        _updateCurrentStreamSelections();
      }
    });
    // Switching streams switches media, so the old guid's chain must stop and
    // the new one must have its menu state loaded (it may already be running).
    if (previousGuid != _currentMediaGuid) {
      if (previousGuid.isNotEmpty) {
        _thumbnailNotifier(previousGuid).stopPolling();
      }
      _refreshThumbnailMenuState();
    }
  }

  Future<void> _handleToggleFavorite() async {
    final result = await ref
        .read(movieDetailNotifierProvider(widget.guid).notifier)
        .toggleFavorite();
    if (!mounted) return;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          result.success
              ? result.message
              : AppLocalizations.of(context)
                    .toastOperationFailedReason(result.message),
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'favorite:${widget.guid}',
        );
  }

  Future<void> _handleToggleWatched() async {
    final result = await ref
        .read(movieDetailNotifierProvider(widget.guid).notifier)
        .toggleWatched();
    if (!mounted) return;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          result.success
              ? result.message
              : AppLocalizations.of(context)
                    .toastOperationFailedReason(result.message),
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'watched:${widget.guid}',
        );
  }

  /// When this page is re-entered by going back from a cast member's person
  /// detail page, scroll the cast row so that member is positioned at the
  /// leading edge again — mirroring the fnOS Web behavior (instant jump,
  /// item aligned to the content start).
  void _maybeRestoreCastScroll() {
    if (_castScrollRestoreDone) return;
    final target = ref.read(castScrollReturnTargetProvider);
    if (target == null) return;
    if (Uri.parse(target.mediaPath).path != '/movie/${widget.guid}') return;
    final index = widget.state.personList.indexWhere(
      (p) => p.personGuid == target.personGuid,
    );
    _castScrollRestoreDone = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(castScrollReturnTargetProvider.notifier).state = null;
      if (index < 0 || !_castScrollController.hasClients) return;
      final position = _castScrollController.position;
      final offset =
          index * (CastScrollRow.itemWidth + CastScrollRow.defaultItemSpacing);
      _castScrollController.jumpTo(
        offset.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final item = widget.state.item;
    if (item == null) {
      return Center(child: Text(l10n.movieDetailNotFound));
    }

    _maybeRestoreCastScroll();

    final authDirs =
        ref.watch(authorizedDirsProvider).valueOrNull ?? const <AuthDir>[];

    final windowHeight = MediaQuery.of(context).size.height;
    final pixelRatio = MediaQuery.of(context).devicePixelRatio;
    // Align backdrop height to an integer number of physical pixels to prevent
    // a 1px seam caused by drawRect (gradient) and drawImageRect (image) using
    // different sub-pixel rounding rules at fractional DPI boundaries.
    final backdropHeight =
        (windowHeight * 0.5 * pixelRatio).roundToDouble() / pixelRatio;
    // Also snap the width so the backdrop Stack has integer-physical-pixel
    // dimensions on both axes, preventing a 1px seam on the left/right edges.
    final backdropWidth =
        (MediaQuery.of(context).size.width * pixelRatio).roundToDouble() /
        pixelRatio;

    final backdropPath = (item.backdrops?.isNotEmpty ?? false)
        ? item.backdrops!
        : item.posters;
    final backdropUrl = _buildImageUrl(widget.baseUrl, backdropPath);
    final logoUrl = item.logos != null
        ? _buildImageUrl(widget.baseUrl, item.logos!)
        : '';

    final iso3166Map = widget.state.iso3166;
    final textColor = FluentTheme.of(context).typography.body?.color;
    final resolvedTextColor = textColor ?? Colors.white;
    final accentColor = overlayAccentColor(context, fallback: kAccentColor);
    final isFavorite = item.isFavorite == 1;
    final isWatched = item.isWatched == 1;
    // 剧集详情页（Web /v/tv/episode/:guid）复用本页面：识别 Episode 类型，
    // 渲染「剧名 · 季 · 集」面包屑 + 集标题的头部，并隐藏演职人员行。
    final isEpisode = item.type == 'Episode';

    // Thumbnail sprite status feedback, mirroring the smart-analysis flow:
    // toasts on queue/completion/failure so a background generation never
    // runs silently. Movies only for now.
    if (!isEpisode && _currentMediaGuid.isNotEmpty) {
      ref.listen(thumbnailMenuControllerProvider(_currentMediaGuid), (
        previous,
        next,
      ) {
        _showThumbnailStatusToast(l10n, _currentMediaGuid, previous, next);
      });
    }

    // Thumbnail status tag, appended to the metadata row (score / rating / …)
    // as its last "/"-separated item; hidden for episodes, missing config, or
    // when no task exists yet.
    String? thumbnailStatusText;
    ThumbnailMenuState? thumbnailFailureState;
    if (!isEpisode &&
        _currentMediaGuid.isNotEmpty &&
        ref.watch(settingsProvider).isFlyNarwhalServerAvailable) {
      final thumbState = ref.watch(
        thumbnailMenuControllerProvider(_currentMediaGuid),
      );
      if (thumbState.status != ThumbnailTaskStatus.none) {
        thumbnailStatusText = _thumbnailStatusText(l10n, thumbState);
      }
      // Only a failure has a reason worth opening; the raw text is what the
      // dialog adds over the localized wording already in the toast.
      if (thumbState.status == ThumbnailTaskStatus.failed &&
          (thumbState.serverError?.trim().isNotEmpty ?? false)) {
        thumbnailFailureState = thumbState;
      }
    }

    // Calculate total duration for progress bar
    final totalDuration =
        widget.state.streamList?.videoStreams
            .elementAtOrNull(_selectedVideoStreamIndex)
            ?.duration ??
        0;
    // 与 Web 一致：时长为 0（如 STRM 占位流）时不显示时长标签。
    final formatedTotalDuration = totalDuration > 0
        ? FnDataConvertor.formatSecondsToCNDateTime(totalDuration)
        : null;

    // —— 复刻 Web：STRM 等占位流（仅空流且 ext1 == -1）的可见性逻辑 ——
    // Web: isNotExist = videoStream.ext1 === -1
    final streamList = widget.state.streamList;
    final currentVideoStream = streamList?.videoStreams.elementAtOrNull(
      _selectedVideoStreamIndex,
    );
    final isStreamNotExist = currentVideoStream?.isNotExist ?? false;
    final downloadFile = streamList?.files
        ?.where(
          (file) => file.guid.isNotEmpty && file.guid == _currentMediaGuid,
        )
        .firstOrNull;
    final hasAudioForCurrentMedia =
        streamList?.audioStreams.any((s) => s.mediaGuid == _currentMediaGuid) ??
        false;
    final hasSubtitleForCurrentMedia =
        streamList?.subtitleStreams.any(
          (s) => s.mediaGuid == _currentMediaGuid,
        ) ??
        false;
    // Web: audioVisible = isNotExist ? false : hasAudio
    final audioSelectorVisible = isStreamNotExist
        ? false
        : hasAudioForCurrentMedia;
    // Web: streamVisible = isNotExist ? (hasSubtitle || audioVisible) : true
    final streamSelectorVisible = isStreamNotExist
        ? (hasSubtitleForCurrentMedia || audioSelectorVisible)
        : true;

    Widget? qualityAndSelectorRow;
    if (streamList != null) {
      final rowChildren = <Widget>[];
      if (streamSelectorVisible) {
        final subtitleStreams = streamList.subtitleStreams
            .where((s) => s.mediaGuid == _currentMediaGuid)
            .toList();
        final currentSubtitle = subtitleStreams
            .where((s) => s.guid == _selectedSubtitleGuid)
            .firstOrNull;
        final subtitleLabel = _selectedSubtitleGuid == '_no_display_'
            ? l10n.movieDetailSubtitleNone
            : l10n.movieDetailSubtitleLanguageLabel(
                FnDataConvertor.getLanguageName(
                  currentSubtitle?.language ?? '',
                  widget.state.iso6391,
                  widget.state.iso6392,
                ),
              );
        rowChildren.add(
          SubtitleStreamSelector(
            selectedLabel: subtitleLabel,
            subtitles: subtitleStreams,
            selectedSubtitleGuid: _selectedSubtitleGuid == '_no_display_'
                ? null
                : _selectedSubtitleGuid,
            iso6391Map: widget.state.iso6391,
            iso6392Map: widget.state.iso6392,
            onChanged: (guid) {
              final value = guid ?? '_no_display_';
              setState(() {
                _selectedSubtitleGuid = value;
                _mediaGuidSubtitleGuidMap[_currentMediaGuid] = value;
              });
            },
            onAddNasSubtitle: () =>
                _showAddNasSubtitleDialog(_currentMediaGuid),
            onSearchSubtitle: _openSubtitleSearchDialog,
            onAddLocalSubtitle: _pickAndUploadLocalSubtitle,
            onRequestDelete: _handleDeleteSubtitle,
            onPredownloadSimilar: _handlePredownloadSimilarSubtitle,
            isEpisode:
                MediaType.tryParse(widget.state.item?.type) ==
                MediaType.episode,
          ),
        );
      }
      if (audioSelectorVisible) {
        final audioStreams = streamList.audioStreams
            .where((s) => s.mediaGuid == _currentMediaGuid)
            .toList();
        final currentAudio = audioStreams
            .where((s) => s.guid == _selectedAudioGuid)
            .firstOrNull;
        final audioLabel = currentAudio == null
            ? l10n.movieDetailAudioLabel
            : l10n.movieDetailAudioLanguageLabel(
                FnDataConvertor.getLanguageName(
                  currentAudio.language,
                  widget.state.iso6391,
                  widget.state.iso6392,
                ),
              );
        final audioItems = audioStreams.map((s) {
          final lang = FnDataConvertor.getLanguageName(
            s.language,
            widget.state.iso6391,
            widget.state.iso6392,
          );
          return StreamOptionItem<String>(
            title: lang,
            value: s.guid,
            subtitle1: s.codecName,
            subtitle2: s.channelLayout,
            subtitle3: s.title,
            isDefault: s.isDefault == 1,
          );
        }).toList();
        if (rowChildren.isNotEmpty) rowChildren.add(const SizedBox(width: 12));
        rowChildren.add(
          StreamSelector<String>(
            placeholder: l10n.movieDetailAudioLabel,
            selectedLabel: audioLabel,
            selectedValue: _selectedAudioGuid,
            items: audioItems,
            onChanged: (val) {
              setState(() {
                _selectedAudioGuid = val;
                _mediaGuidAudioGuidMap[_currentMediaGuid] = val;
              });
            },
          ),
        );
      }
      // 质量标签：仅在有值时显示（与 Web 一致；STRM 占位流三者均为空）。
      final audioTypeLabel = _formatAudioTypeLabel(
        context,
        streamList.audioStreams
                .where((s) => s.guid == _selectedAudioGuid)
                .firstOrNull
                ?.audioType ??
            '',
      );
      final qualityTags = <String>[
        if ((currentVideoStream?.resolutionType ?? '').isNotEmpty)
          currentVideoStream!.resolutionType.toUpperCase(),
        if ((currentVideoStream?.colorRangeType ?? '').isNotEmpty)
          currentVideoStream!.colorRangeType,
        if (audioTypeLabel.isNotEmpty) audioTypeLabel,
      ];
      if (qualityTags.isNotEmpty) {
        if (rowChildren.isNotEmpty) rowChildren.add(const SizedBox(width: 12));
        for (var i = 0; i < qualityTags.length; i++) {
          if (i > 0) rowChildren.add(const SizedBox(width: 8));
          rowChildren.add(MediaQualityTag(text: qualityTags[i]));
        }
      }
      if (rowChildren.isNotEmpty) {
        qualityAndSelectorRow = Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: rowChildren,
        );
      }
    }

    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SizedBox(
                width: backdropWidth,
                height: backdropHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (backdropUrl.isNotEmpty)
                      FadingBackdrop(
                        child: Image(
                          image: fnCachedImageProvider(ref, backdropUrl),
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(48, 0, 48, 24),
                        child: isEpisode
                            ? _EpisodeTitleBlock(item: item)
                            : logoUrl.isNotEmpty
                            ? _LogoTitle(
                                url: logoUrl,
                                title: item.title,
                                httpHeaders: widget.httpHeaders,
                                cacheManager: widget.cacheManager,
                              )
                            : Text(
                                item.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: FluentTheme.of(context)
                                    .typography
                                    .titleLarge
                                    ?.copyWith(
                                      fontSize: 60,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                      height: 1.1,
                                    ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 48,
                  vertical: 24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Progress Bar
                    if (item.watchedTs > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: _ProgressBar(
                          watchedTs: item.watchedTs,
                          totalDuration: totalDuration,
                        ),
                      ),

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            DetailPlayButton(
                              key: const ValueKey('movie-detail-play'),
                              text: item.watchedTs > 0
                                  ? l10n.actionContinuePlay
                                  : l10n.actionPlay,
                              onPressed: _playMedia,
                            ),
                            const SizedBox(width: 16),
                            CircleIconButton(
                              icon: item.isFavorite == 1
                                  ? FluentIcons.heart_fill
                                  : FluentIcons.heart,
                              iconColor: textColor,
                              iconWidget: SvgPicture.asset(
                                isFavorite
                                    ? 'assets/images/favorite_fill.svg'
                                    : 'assets/images/favorite.svg',
                                width: 22,
                                height: 22,
                                colorFilter: ColorFilter.mode(
                                  isFavorite
                                      ? const Color(0xFFFF0420)
                                      : resolvedTextColor,
                                  BlendMode.srcIn,
                                ),
                              ),
                              tooltip: item.isFavorite == 1
                                  ? l10n.actionFavoriteRemove
                                  : l10n.actionFavoriteAdd,
                              onPressed: _handleToggleFavorite,
                            ),
                            const SizedBox(width: 16),
                            if (downloadFile != null && !isStreamNotExist) ...[
                              CircleIconButton(
                                key: const ValueKey('movie-detail-download'),
                                icon: FluentIcons.download,
                                iconColor: textColor,
                                tooltip: l10n.videoDownloadAction,
                                onPressed: () => showVideoDownloadDialog(
                                  context,
                                  ref,
                                  itemGuid: widget.guid,
                                  mediaGuid: downloadFile.guid,
                                  title: item.title,
                                  poster: backdropUrl.isEmpty
                                      ? null
                                      : fnCachedImageProvider(ref, backdropUrl),
                                  fileName: downloadFile.fileName,
                                ),
                              ),
                              const SizedBox(width: 16),
                            ],
                            CircleIconButton(
                              icon: FluentIcons.check_mark,
                              iconColor: isWatched ? accentColor : textColor,
                              iconWidget: SvgPicture.asset(
                                item.isWatched == 1
                                    ? 'assets/images/watched_fill.svg'
                                    : 'assets/images/watched.svg',
                                width: 22,
                                height: 22,
                                colorFilter: ColorFilter.mode(
                                  isWatched ? accentColor : resolvedTextColor,
                                  BlendMode.srcIn,
                                ),
                              ),
                              tooltip: item.isWatched == 1
                                  ? l10n.actionMarkUnwatched
                                  : l10n.actionMarkWatched,
                              onPressed: _handleToggleWatched,
                            ),
                            const SizedBox(width: 16),
                            if (OverlayGlass.of(context))
                              _buildGlassMoreMenu(l10n)
                            else
                              FlyoutTarget(
                                controller: _moreFlyoutController,
                                child: CircleIconButton(
                                  icon: FluentIcons.more,
                                  tooltip: l10n.actionMore,
                                  onPressed: _showMoreMenu,
                                ),
                              ),
                          ],
                        ),
                        SizedBox(width: downloadFile == null ? 96 : 24),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              DetailTags(
                                item: item,
                                formatedTotalDuration: formatedTotalDuration,
                                iso3166Map: iso3166Map,
                                genresMap: widget.state.genres,
                                isEpisode: isEpisode,
                                thumbnailStatusText: thumbnailStatusText,
                                onThumbnailStatusTap:
                                    thumbnailFailureState == null
                                    ? null
                                    : () => _showThumbnailFailureDetail(
                                        l10n,
                                        thumbnailFailureState!,
                                      ),
                              ),
                              if (qualityAndSelectorRow != null) ...[
                                const SizedBox(height: 8),
                                qualityAndSelectorRow,
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),

                    // Video Stream Source Boxes
                    if (widget.state.streamList != null &&
                        widget.state.streamList!.videoStreams.length > 1) ...[
                      const SizedBox(height: 16),
                      _MediaSourceBoxes(
                        videoStreams: widget.state.streamList!.videoStreams,
                        selectedIndex: _selectedVideoStreamIndex,
                        onChanged: _onVideoStreamSelected,
                      ),
                    ],

                    // Overview
                    if (item.overview != null && item.overview!.isNotEmpty) ...[
                      const SizedBox(height: 32),
                      MediaDescription(
                        overview: item.overview!,
                        onMore: () => showDialog(
                          context: context,
                          builder: (_) => MediaDescriptionDialog(
                            title: isEpisode
                                ? l10n.movieDetailEpisodeDescriptionTitle
                                : l10n.movieDetailDescriptionTitle,
                            content: item.overview!,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Cast List（剧集详情页不展示演职人员，与 Web 一致）
            if (!isEpisode && widget.state.personList.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: CastScrollRow(
                    persons: widget.state.personList,
                    baseUrl: widget.baseUrl,
                    httpHeaders: widget.httpHeaders,
                    cacheManager: widget.cacheManager,
                    controller: _castScrollController,
                  ),
                ),
              ),

            // Media Info
            if (widget.state.streamList != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(48, 0, 48, 48),
                  child: _MediaInfoSection(
                    state: widget.state,
                    authDirs: authDirs,
                    selectedVideoStreamIndex: _selectedVideoStreamIndex,
                    currentMediaGuid: _currentMediaGuid,
                    currentAudioGuid: _selectedAudioGuid,
                    currentSubtitleGuid: _selectedSubtitleGuid,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _playMedia() async {
    final isEpisode = widget.state.item?.type == 'Episode';
    // Navigate to player screen
    ref.read(navigationStackProvider.notifier).playerSourcePath = isEpisode
        ? '/tv/episode/${widget.guid}'
        : '/movie/${widget.guid}';
    context.push(
      '/player/${widget.guid}'
      '?media_guid=$_currentMediaGuid'
      '&audio_guid=${_selectedAudioGuid ?? ''}'
      '&subtitle_guid=${_selectedSubtitleGuid ?? ''}',
    );
  }
}

class _LogoTitle extends StatefulWidget {
  final String url;
  final String title;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;

  const _LogoTitle({
    required this.url,
    required this.title,
    required this.httpHeaders,
    required this.cacheManager,
  });

  @override
  State<_LogoTitle> createState() => _LogoTitleState();
}

class _LogoTitleState extends State<_LogoTitle> {
  double _width = 280.0;
  double _height = 90.0;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void initState() {
    super.initState();
    _resolveImageSize();
  }

  @override
  void didUpdateWidget(covariant _LogoTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _resolveImageSize();
    }
  }

  @override
  void dispose() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    super.dispose();
  }

  void _resolveImageSize() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    final provider = CachedNetworkImageProvider(
      widget.url,
      headers: widget.httpHeaders,
      cacheManager: widget.cacheManager,
    );
    final stream = provider.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((info, _) {
      final imgWidth = info.image.width.toDouble();
      final imgHeight = info.image.height.toDouble();
      // Determine height based on aspect ratio
      final aspectRatio = imgHeight > 0 ? imgWidth / imgHeight : 1.0;
      final nextHeight = aspectRatio > 0 && aspectRatio < 280.0 / 90.0
          ? 150.0
          : 90.0;
      // Calculate width based on aspect ratio and height
      final nextWidth = aspectRatio * nextHeight;
      if (mounted) {
        setState(() {
          _height = nextHeight;
          _width = nextWidth;
        });
      }
    });
    stream.addListener(listener);
    _stream = stream;
    _listener = listener;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _width,
      height: _height,
      child: CachedNetworkImage(
        imageUrl: widget.url,
        httpHeaders: widget.httpHeaders,
        cacheManager: widget.cacheManager,
        height: _height,
        fit: BoxFit.fitHeight,
        errorWidget: (context, url, error) => Text(
          widget.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: FluentTheme.of(context).typography.titleLarge?.copyWith(
            fontSize: 60,
            fontWeight: FontWeight.w600,
            color: Colors.white,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}

/// 剧集详情页头部标题块：复刻 Web 的「剧名 · 季 · 集」面包屑 + 集标题。
/// 面包屑 16px 加粗 60% 白；集标题 32px 常规白（与 Web 实测一致）。
class _EpisodeTitleBlock extends StatelessWidget {
  final ItemResponse item;

  const _EpisodeTitleBlock({required this.item});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final parts = <String>[
      if (item.tvTitle.trim().isNotEmpty) item.tvTitle.trim(),
      if (item.parentTitle.trim().isNotEmpty) item.parentTitle.trim(),
      if (item.episodeNumber > 0)
        l10n.tvDetailEpisodeNumber('${item.episodeNumber}'),
    ];
    final breadcrumb = parts.join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (breadcrumb.isNotEmpty) ...[
          Text(
            breadcrumb,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Color(0x99FFFFFF),
            ),
          ),
          const SizedBox(height: 4),
        ],
        Text(
          item.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w400,
            color: Colors.white,
            height: 1.25,
          ),
        ),
      ],
    );
  }
}

class _ProgressBar extends StatelessWidget {
  final int watchedTs;
  final int totalDuration;

  const _ProgressBar({required this.watchedTs, required this.totalDuration});

  @override
  Widget build(BuildContext context) {
    if (totalDuration <= 0) return const SizedBox.shrink();
    final progress = (watchedTs / totalDuration).clamp(0.0, 1.0);
    final remaining = totalDuration - watchedTs;

    return Row(
      children: [
        SizedBox(
          width: 300,
          child: ProgressBar(
            value: progress * 100,
            backgroundColor: Colors.white.withValues(alpha: 0.1),
            activeColor: overlayAccentColor(context, fallback: kAccentColor),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          AppLocalizations.of(context).movieDetailRemaining(
            FnDataConvertor.formatSecondsToCNDateTime(remaining),
          ),
          style: FluentTheme.of(context).typography.caption?.copyWith(
            color: FluentTheme.of(context).typography.caption?.color
                ?.withValues(alpha: 0.6),
          ),
        ),
      ],
    );
  }
}

class _MediaSourceBoxes extends StatelessWidget {
  final List<VideoStream> videoStreams;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  const _MediaSourceBoxes({
    required this.videoStreams,
    required this.selectedIndex,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: List.generate(videoStreams.length, (index) {
        final stream = videoStreams[index];
        final isSelected = index == selectedIndex;
        final colorRangeType = stream.colorRangeType == 'DolbyVision'
            ? AppLocalizations.of(context).movieDetailDolbyVision
            : stream.colorRangeType;
        final label = '${stream.resolutionType.toUpperCase()} $colorRangeType';

        return VideoSelectionBox(
          text: label,
          isSelected: isSelected,
          onClick: () => onChanged(index),
        );
      }),
    );
  }
}

class _MediaInfoSection extends StatelessWidget {
  final MovieDetailState state;
  final List<AuthDir> authDirs;
  final int selectedVideoStreamIndex;
  final String currentMediaGuid;
  final String? currentAudioGuid;
  final String? currentSubtitleGuid;

  const _MediaInfoSection({
    required this.state,
    this.authDirs = const [],
    required this.selectedVideoStreamIndex,
    required this.currentMediaGuid,
    this.currentAudioGuid,
    this.currentSubtitleGuid,
  });

  @override
  Widget build(BuildContext context) {
    final videoStreams = state.streamList?.videoStreams ?? [];

    final videoStream =
        videoStreams.isNotEmpty &&
            selectedVideoStreamIndex < videoStreams.length
        ? videoStreams[selectedVideoStreamIndex]
        : null;

    // 复刻 Web：占位视频流（如 STRM）且该媒体没有字幕/音频流时，
    // 不展示「视频/音频信息」区（只保留文件信息与链接）。
    final hideStreamInfo = _shouldHideStreamInfo(videoStream);

    final fileInfo = (state.streamList?.files ?? []).firstWhere(
      (f) => f.guid == currentMediaGuid,
      orElse: () => FileInfo(
        guid: '',
        path: '',
        fileName: '',
        size: 0,
        timestamp: 0,
        type: 0,
        canPlay: 0,
        playError: '',
        createTime: 0,
        updateTime: 0,
        fileBirthTime: 0,
        progressThumbHashDir: '',
      ),
    );

    final audioStream = (state.streamList?.audioStreams ?? []).firstWhere(
      (s) => s.guid == currentAudioGuid,
      orElse: () => AudioStream(
        guid: '',
        mediaGuid: '',
        title: '',
        audioType: '',
        codecName: '',
        codecType: '',
        language: '',
        channels: 0,
        profile: '',
        sampleRate: '',
        isDefault: 0,
        channelLayout: '',
        duration: 0,
        index: 0,
        bitsPerRawSample: '',
        bps: 0,
        createTime: 0,
        updateTime: 0,
        isFake: false,
      ),
    );

    final subtitleStream = (state.streamList?.subtitleStreams ?? []).firstWhere(
      (s) => s.guid == currentSubtitleGuid,
      orElse: () => SubtitleStream(
        guid: '',
        mediaGuid: '',
        title: '',
        codecName: '',
        codecType: '',
        language: '',
        forced: 0,
        index: 0,
        isDefault: 0,
        isExternal: 0,
        format: '',
        trimId: '',
        sourceId: '',
        source: '',
        createTime: 0,
        updateTime: 0,
        extraFile: 0,
        isBitmap: 0,
        fileSize: 0,
      ),
    );

    final iso6391Map = state.iso6391;
    final l10n = AppLocalizations.of(context);

    final mediaDetails = FnDataConvertor.convertToMediaDetails(
      fileInfo: fileInfo.guid.isNotEmpty ? fileInfo : null,
      videoStream: videoStream,
      audioStream: audioStream.guid.isNotEmpty ? audioStream : null,
      subtitleStream: subtitleStream.guid.isNotEmpty ? subtitleStream : null,
      imdbId: state.item?.imdbId,
      authDirs: authDirs,
      iso6391Map: iso6391Map,
      iso6392Map: state.iso6392,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.mediaInfoTitle,
          style: FluentTheme.of(context).typography.subtitle
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 24),

        // File Info Section
        _InfoSection(
          title: l10n.mediaInfoFileInfo,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _InfoRow(
                label: l10n.mediaInfoFileLocation,
                value: mediaDetails.fileInfo.location,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _InfoRow(
                      label: l10n.mediaInfoFileSize,
                      value: mediaDetails.fileInfo.size,
                    ),
                  ),
                  Expanded(
                    child: _InfoRow(
                      label: l10n.mediaInfoCreatedDate,
                      value: mediaDetails.fileInfo.createdDate,
                    ),
                  ),
                  Expanded(
                    child: _InfoRow(
                      label: l10n.mediaInfoAddedDate,
                      value: mediaDetails.fileInfo.addedDate,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Video/Audio Info Section
        if (!hideStreamInfo) ...[
          const SizedBox(height: 24),
          _InfoSection(
            title: l10n.mediaInfoStreamSection,
            trailing: videoStream != null
                ? _ViewAllMediaInfoButton(
                    key: const ValueKey('file-media-info-view-all'),
                    onPressed: () => _showFileMediaInfoDialog(
                      context: context,
                      state: state,
                      videoStream: videoStream,
                    ),
                  )
                : null,
            child: Row(
              children: [
                Expanded(
                  child: _TrackItem(
                    info: mediaDetails.videoTrack,
                    iconAssetPath: 'assets/images/vedio.svg',
                  ),
                ),
                Expanded(
                  child: _TrackItem(
                    info: mediaDetails.audioTrack,
                    iconAssetPath: 'assets/images/audio.svg',
                  ),
                ),
                Expanded(
                  child: _TrackItem(
                    info: mediaDetails.subtitleTrack,
                    iconAssetPath: 'assets/images/vedio.svg',
                  ),
                ),
              ],
            ),
          ),
        ],

        if (mediaDetails.imdbLink.isNotEmpty) ...[
          const SizedBox(height: 24),
          ImdbLink(imdbId: state.item?.imdbId ?? ''),
        ],
      ],
    );
  }

  /// 复刻 Web 详情页的隐藏判定：
  /// - 当前视频流为占位流（`ext1 == -1`，如 STRM）且该媒体没有字幕/音频流；
  /// - 或无当前视频流且不存在任何真实视频流。
  bool _shouldHideStreamInfo(VideoStream? currentVideoStream) {
    final videoStreams =
        state.streamList?.videoStreams ?? const <VideoStream>[];
    if (currentVideoStream == null) {
      return !videoStreams.any((s) => !s.isNotExist);
    }
    if (!currentVideoStream.isNotExist) return false;
    final mediaGuid = currentVideoStream.mediaGuid;
    final hasSubtitle =
        (state.streamList?.subtitleStreams ?? const <SubtitleStream>[]).any(
          (s) => s.mediaGuid == mediaGuid,
        );
    final hasAudio = (state.streamList?.audioStreams ?? const <AudioStream>[])
        .any((s) => s.mediaGuid == mediaGuid);
    return !hasSubtitle && !hasAudio;
  }

  void _showFileMediaInfoDialog({
    required BuildContext context,
    required MovieDetailState state,
    required VideoStream videoStream,
  }) {
    final mediaGuid = currentMediaGuid;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => FileMediaInfoDialog(
        videoStream: videoStream,
        audioStreams: (state.streamList?.audioStreams ?? const [])
            .where((s) => s.mediaGuid == mediaGuid)
            .toList(),
        subtitleStreams: (state.streamList?.subtitleStreams ?? const [])
            .where((s) => s.mediaGuid == mediaGuid)
            .toList(),
        iso6391Map: state.iso6391,
        iso6392Map: state.iso6392,
      ),
    );
  }
}

class _InfoSection extends StatelessWidget {
  final String title;
  final Widget child;

  /// 标题行右侧的可选控件（如"查看全部"入口）。
  final Widget? trailing;

  const _InfoSection({required this.title, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: FluentTheme.of(context).typography.bodyStrong
                    ?.copyWith(fontSize: 14),
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: child,
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: FluentTheme.of(context).typography.caption?.copyWith(
            color: FluentTheme.of(context).typography.caption?.color
                ?.withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(height: 4),
        Text(value, style: FluentTheme.of(context).typography.body),
      ],
    );
  }
}

class _TrackItem extends StatelessWidget {
  final MediaTrackInfo info;
  final String iconAssetPath;

  const _TrackItem({required this.info, required this.iconAssetPath});

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final primaryColor = theme.typography.body?.color ?? Colors.white;
    final secondaryColor =
        theme.typography.caption?.color?.withValues(alpha: 0.8) ??
        primaryColor.withValues(alpha: 0.8);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SvgPicture.asset(
              iconAssetPath,
              width: 18,
              height: 18,
              colorFilter: ColorFilter.mode(secondaryColor, BlendMode.srcIn),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                info.type,
                style: theme.typography.body?.copyWith(
                  fontSize: 14,
                  color: secondaryColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          info.details.isNotEmpty
              ? info.details
              : AppLocalizations.of(context).mediaInfoNoInfo,
          style: theme.typography.body?.copyWith(
            fontSize: 13,
            color: primaryColor,
          ),
        ),
      ],
    );
  }
}

class _ViewAllMediaInfoButton extends StatefulWidget {
  const _ViewAllMediaInfoButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  State<_ViewAllMediaInfoButton> createState() =>
      _ViewAllMediaInfoButtonState();
}

class _ViewAllMediaInfoButtonState extends State<_ViewAllMediaInfoButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    // 复刻飞牛影视 web：--semi-color-text-2 (白 60%)，hover 时 --semi-color-text-0 (白)。
    final color = _hovered ? const Color(0xFFFFFFFF) : const Color(0x99FFFFFF);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: SizedBox(
          height: 22,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(width: 4),
              Text(
                AppLocalizations.of(context).actionViewAll,
                style: TextStyle(color: color, fontSize: 12),
              ),
              const SizedBox(width: 8),
              Icon(FluentIcons.chevron_right, size: 10, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
