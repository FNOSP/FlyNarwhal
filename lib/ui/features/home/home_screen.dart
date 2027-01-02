import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'home_view_model.dart';
import '../../../providers/global_refresh.dart';
import '../../../providers/fly_narwhal_client_auth.dart';
import '../../../providers/providers.dart';
import 'widgets/media_lib_card_row.dart';
import 'widgets/media_lib_gallery.dart';
import 'widgets/recently_watched.dart';
import '../../../data/models/home_models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../shared/app_button.dart';
import '../../shared/toast.dart';
import '../../shared/dialogs/app_dialog.dart';
import '../../shared/common/app_load_error_view.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../settings/settings_section.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

/// Stand-in for the library row when `mediadb/list` fails: no error text, just
/// a clickable retry. The failure itself is reported by a toast.
class HomeMediaLibRetryPlaceholder extends ConsumerWidget {
  const HomeMediaLibRetryPlaceholder({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32.0),
      child: Center(
        child: AppButton(
          onPressed: () => ref.invalidate(mediaDbListNotifierProvider),
          child: Align(
            widthFactor: 1.0,
            child: Text(l10n.homeRetryLoad),
          ),
        ),
      ),
    );
  }
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const String _globalRefreshConsumerId = 'home-screen';

  /// 负 crossAxisMargin 把滚动条 thumb 往内容区右侧的留白带推，避免压住卡片。
  static const double _scrollbarOffset = 8;

  late final ScrollController _scrollController = ScrollController();

  // Pending callbacks for favorite/watched operations
  final Map<String, Function(bool success)> _pendingFavoriteCallbacks = {};
  final Map<String, Function(bool success)> _pendingWatchedCallbacks = {};

  // Track items to be removed from recently watched
  Set<String> _itemsToBeRemoved = {};

  @override
  void initState() {
    super.initState();

    // Load user info once when the home page enters, mirroring the KMP home screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(userInfoProvider.notifier).loadUserInfo();
      _maybeShowLegacyAuthPrompt();
    });
  }

  /// Once per app launch: when a legacy FN1 code is configured against a
  /// server that reports its legacy-authorization status, show a dismissible
  /// dialog pointing at Settings. Restricted servers get the "authorization
  /// system updated" copy; servers that still allow legacy mode (>= 2.1.0) get
  /// the deprecation-soon copy. The flag is process-lifetime (not persisted),
  /// so every launch shows it once while the condition holds; unconfigured
  /// users and old servers never see it.
  void _maybeShowLegacyAuthPrompt() {
    final notice = ref.read(legacyAuthNoticeProvider);
    if (notice == LegacyAuthNotice.none) return;
    if (ref.read(legacyAuthPromptShownProvider)) return;
    ref.read(legacyAuthPromptShownProvider.notifier).state = true;
    final l10n = AppLocalizations.of(context);
    final restricted = notice == LegacyAuthNotice.restricted;
    showAppDialog(
      context: context,
      title: restricted
          ? l10n.legacyAuthPromptTitle
          : l10n.legacyAuthDeprecatingPromptTitle,
      content: Text(
        key: const ValueKey('app-legacy-auth-dialog'),
        restricted
            ? l10n.legacyAuthPromptBody
            : l10n.legacyAuthDeprecatingPromptBody,
      ),
      secondaryButtonText: l10n.legacyAuthPromptDismiss,
      primaryButtonText: l10n.legacyAuthPromptGoSettings,
      onPrimaryPressed: () async {
        if (mounted) {
          context.go(
            '/settings?section=${SettingsSection.server.name}',
          );
        }
      },
      autoDismiss: true,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mediaDbListAsync = ref.watch(mediaDbListNotifierProvider);
    final playListAsync = ref.watch(playListNotifierProvider);
    final globalRefreshManager = ref.read(globalRefreshManagerProvider);

    // The notice condition can flip after the first frame (the status arrives
    // with the version probe's response header); the shown-flag keeps the
    // dialog to once per launch.
    ref.listen<LegacyAuthNotice>(legacyAuthNoticeProvider, (previous, next) {
      if (next != LegacyAuthNotice.none && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _maybeShowLegacyAuthPrompt();
        });
      }
    });

    // Consume each global refresh event once and keep the home data in sync.
    ref.listen<GlobalRefreshRequest?>(currentGlobalRefreshRequestProvider, (
      previous,
      next,
    ) {
      if (!globalRefreshManager.consumeOnce(
        consumerId: _globalRefreshConsumerId,
        request: next,
      )) {
        return;
      }
      unawaited(_handleGlobalRefresh(next!));
    });

    // Listen to favorite result changes
    ref.listen<FavoriteActionResult?>(favoriteNotifierProvider,
        (previous, next) {
      _handleFavoriteResult(next);
    });

    // Listen to watched result changes
    ref.listen<WatchedActionResult?>(watchedNotifierProvider, (previous, next) {
      _handleWatchedResult(next);
    });

    // Surface library-load failures as a toast. The page itself stays free of
    // error text; the failed slot only offers a retry.
    ref.listen<AsyncValue<List<MediaDbListResponse>>>(
      mediaDbListNotifierProvider,
      (previous, next) {
        // The two `when` blocks below both render from this provider, so listen
        // once here instead of toasting from each slot.
        final error = next.asError?.error;
        if (error == null) return;
        ref.read(toastManagerProvider.notifier).showToast(
              describeLoadError(error),
              type: ToastType.failed,
              duration: const Duration(seconds: 4),
              category: 'home-media-db-list',
            );
      },
    );

    return ScaffoldPage(
      header: PageHeader(title: Text(l10n.homeTitle)),
      content: Stack(
        children: [
          // macOS 下外层 ScrollBehavior 会自动给 CustomScrollView 套一层
          // CupertinoScrollbar，其 crossAxisMargin 固定为 3，thumb 直接压在
          // 右侧卡片上。这里先禁掉它，再用 fluent Scrollbar 的负
          // crossAxisMargin 把 thumb 推到内容区右侧的留白带里。
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              scrollbars: false,
            ),
            child: Scrollbar(
              controller: _scrollController,
              style: const ScrollbarThemeData(
                crossAxisMargin: -_scrollbarOffset,
                hoveringCrossAxisMargin: -_scrollbarOffset,
              ),
              child: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  mediaDbListAsync.when(
                    data: (data) => SliverToBoxAdapter(
                      child: MediaLibCardRow(
                        items: data,
                        onItemClick: (item) {
                          context.go('/library/${item.guid}');
                        },
                      ),
                    ),
                    loading: () => const SliverToBoxAdapter(
                        child: Center(child: AppLoadingProgressRing())),
                    error: (err, stack) => const SliverToBoxAdapter(
                        child: HomeMediaLibRetryPlaceholder()),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                  SliverToBoxAdapter(
                    child: playListAsync.when(
                      data: (data) {
                        final filteredData = data
                            .where(
                                (item) => !_itemsToBeRemoved.contains(item.guid))
                            .toList();
                        return RecentlyWatched(
                          title: l10n.homeContinueWatching,
                          items: filteredData,
                          onFavoriteToggle: _handleFavoriteToggle,
                          onWatchedToggle: _handleWatchedToggle,
                          onItemRemoved: _onItemRemoved,
                          onRemove: _removeFromContinueWatching,
                          onDelete: _confirmDeleteVideo,
                        );
                      },
                      loading: () => const SizedBox.shrink(),
                      error: (err, stack) => const SizedBox.shrink(),
                    ),
                  ),
                  mediaDbListAsync.when(
                    data: (data) {
                      if (data.isEmpty) {
                        return const SliverToBoxAdapter(
                            child: SizedBox.shrink());
                      }
                      return SliverList.builder(
                        itemCount: data.length,
                        itemBuilder: (context, index) {
                          final lib = data[index];
                          return MediaLibGallery(
                            title: lib.title,
                            guid: lib.guid,
                            onTitleTap: () =>
                                context.go('/library/${lib.guid}'),
                            onFavoriteToggle: _handleFavoriteToggle,
                            onWatchedToggle: _handleWatchedToggle,
                          );
                        },
                      );
                    },
                    loading: () =>
                        const SliverToBoxAdapter(child: SizedBox.shrink()),
                    error: (err, stack) => const SliverToBoxAdapter(
                        child: HomeMediaLibRetryPlaceholder()),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleGlobalRefresh(GlobalRefreshRequest request) async {
    if (request.metadata case final update?) {
      for (final library in ref.read(mediaDbListNotifierProvider).valueOrNull ?? const <MediaDbListResponse>[]) {
        final provider = itemListNotifierProvider(library.guid);
        if (update.fields == null) {
          ref.invalidate(provider);
        } else if (ref.exists(provider)) {
          ref.read(provider.notifier).applyMetadata(update);
        }
      }
      await ref.read(playListNotifierProvider.notifier).refresh();
      return;
    }
    // Run the shared media-library refresh before page-specific refresh work.
    await request.runBaseMediaLibraryRefresh();
    if (!mounted) {
      return;
    }
    final libraries = await ref.read(mediaDbListNotifierProvider.future);
    if (!mounted) {
      return;
    }

    // Clear local removal state so refreshed data reflects the source of truth.
    setState(() {
      _itemsToBeRemoved = {};
    });

    // 复位滚动条到顶部，使仅有顶部可视区域的 gallery 重建并自动重新请求。
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }

    // 使所有 gallery provider 失效但不主动全量重拉——仅顶部可视区域的 gallery 会因
    // SliverList.builder 重建而自动重新请求，屏幕外的等滚动到再拉。
    for (final library in libraries) {
      ref.invalidate(itemListNotifierProvider(library.guid));
    }

    await Future.wait([
      ref.read(playListNotifierProvider.notifier).refresh(),
      ref.read(userInfoProvider.notifier).loadUserInfo(force: true),
    ]);
  }

  // Handle favorite toggle
  void _handleFavoriteToggle(
      String guid, bool currentFavoriteState, Function(bool success) callback) {
    // Store the callback
    _pendingFavoriteCallbacks[guid] = callback;
    // Call the notifier
    ref
        .read(favoriteNotifierProvider.notifier)
        .toggleFavorite(guid, currentFavoriteState);
  }

  // Handle watched toggle
  void _handleWatchedToggle(
      String guid, bool currentWatchedState, Function(bool success) callback) {
    // Store the callback
    _pendingWatchedCallbacks[guid] = callback;
    // Call the notifier
    ref
        .read(watchedNotifierProvider.notifier)
        .toggleWatched(guid, currentWatchedState);
  }

  // Handle favorite result
  void _handleFavoriteResult(FavoriteActionResult? result) {
    if (result == null) return;

    // Show toast
    ref.read(toastManagerProvider.notifier).showToast(
          result.message,
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'favorite:${result.guid}',
        );

    // Call the pending callback
    _pendingFavoriteCallbacks[result.guid]?.call(result.success);
    _pendingFavoriteCallbacks.remove(result.guid);

    // Clear the state after delay
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        ref.read(favoriteNotifierProvider.notifier).clear();
      }
    });
  }

  // Handle watched result
  void _handleWatchedResult(WatchedActionResult? result) {
    if (result == null) return;

    // Show toast
    ref.read(toastManagerProvider.notifier).showToast(
          result.message,
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'watched:${result.guid}',
        );

    // Call the pending callback
    _pendingWatchedCallbacks[result.guid]?.call(result.success);
    _pendingWatchedCallbacks.remove(result.guid);

    // Refresh play list if marked as watched
    if (result.success && result.isWatched) {
      ref.read(playListNotifierProvider.notifier).refresh();
    }

    // Clear the state after delay
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        ref.read(watchedNotifierProvider.notifier).clear();
      }
    });
  }

  // Handle item removed from recently watched
  void _onItemRemoved(String guid) {
    setState(() {
      _itemsToBeRemoved.add(guid);
    });
  }

  Future<void> _removeFromContinueWatching(PlayDetailResponse item) async {
    final l10n = AppLocalizations.of(context);
    final guid = item.guid.trim();
    if (guid.isEmpty) return;
    final dataSource = ref.read(mediaRemoteDataSourceProvider);
    try {
      final result = await dataSource.deletePlayRecord(guid);
      final ok = result.isSuccess && result.dataOrNull == true;
      ref.read(toastManagerProvider.notifier).showToast(
            ok ? l10n.homeContinueRemoved : l10n.homeContinueRemoveFailed,
            type: ok ? ToastType.success : ToastType.failed,
            category: 'continue-remove:$guid',
          );
      if (ok && mounted) {
        _onItemRemoved(guid);
        unawaited(ref.read(playListNotifierProvider.notifier).refresh());
      }
    } catch (e) {
      ref.read(toastManagerProvider.notifier).showToast(
            l10n.homeContinueRemoveError('$e'),
            type: ToastType.failed,
            category: 'continue-remove:$guid',
          );
    }
  }

  Future<void> _confirmDeleteVideo(PlayDetailResponse item) async {
    final l10n = AppLocalizations.of(context);
    final guid = item.guid.trim();
    if (guid.isEmpty) return;
    final title = buildPlayDetailTitle(item);
    // Web offers both paths side by side: remove the library entry only, or
    // also delete the underlying file from disk.
    final deleteFile = await showAppDialog<bool>(
      context: context,
      title: l10n.homeDeleteDialogTitle(title),
      content: Text(l10n.homeDeleteDialogBody),
      tertiaryButtonText: l10n.commonCancel,
      tertiaryResult: null,
      secondaryButtonText: l10n.homeDeleteRemoveAndDeleteFile,
      secondaryButtonType: AppDialogButtonType.danger,
      secondaryResult: true,
      primaryButtonText: l10n.homeDeleteRemoveOnly,
      primaryResult: false,
    );
    if (deleteFile == null || !mounted) return;

    final dataSource = ref.read(mediaRemoteDataSourceProvider);
    try {
      final result = await dataSource.deleteItem(guid, deleteFile: deleteFile);
      final ok = result.isSuccess && result.dataOrNull == true;
      ref.read(toastManagerProvider.notifier).showToast(
            ok ? l10n.homeDeleted : l10n.homeDeleteFailed,
            type: ok ? ToastType.success : ToastType.failed,
            category: 'continue-delete:$guid',
          );
      if (ok && mounted) {
        _onItemRemoved(guid);
        unawaited(ref.read(playListNotifierProvider.notifier).refresh());
      }
    } catch (e) {
      ref.read(toastManagerProvider.notifier).showToast(
            l10n.homeDeleteFailedWithError('$e'),
            type: ToastType.failed,
            category: 'continue-delete:$guid',
          );
    }
  }
}
