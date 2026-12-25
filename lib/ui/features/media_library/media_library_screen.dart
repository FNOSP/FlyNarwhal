import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../../../domain/entities/media_type.dart';
import '../../../domain/entities/tag_entity.dart';
import '../../../domain/entities/live_library_settings.dart';
import '../../../data/models/home_models.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../data/models/media_request_models.dart';
import '../../../data/models/user_data_models.dart';
import '../../../providers/global_refresh.dart';
import '../../../providers/providers.dart';
import '../../../providers/smart_analysis_controller.dart';
import '../../shared/common/app_load_error_view.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../shared/common/fn_cached_image.dart';
import '../../shared/common/media_poster_placeholder.dart';
import '../../shared/movie_poster.dart';
import '../../shared/responsive_poster_grid_delegate.dart';
import '../../shared/filter_box.dart';
import '../../shared/layout_flyout.dart';
import '../../shared/sort_flyout.dart';
import '../../shared/toast.dart';
import '../home/home_view_model.dart';
import 'media_library_view_model.dart';
import '../../shared/g2_corner.dart';

class MediaLibraryScreen extends ConsumerStatefulWidget {
  final String? id;
  final String? categoryType;
  const MediaLibraryScreen({super.key, this.id, this.categoryType});

  @override
  ConsumerState<MediaLibraryScreen> createState() => _MediaLibraryScreenState();
}

class _MediaLibraryScreenState extends ConsumerState<MediaLibraryScreen> {
  static const String _globalRefreshConsumerId = 'media-library-screen';
  bool _isFilterOpen = false;
  Map<String, FilterItem> _selectedFilters = {};
  String _sortColumn = 'create_time';
  String _sortOrder = 'DESC';

  // 直播库（IPTV）页的浏览偏好，镜像 Web 端三个工具按钮的持久化状态。
  LiveLibrarySettings _liveSettings = const LiveLibrarySettings();

  TagListEntity? _tagList;
  List<GenreEntity>? _genres;
  Map<String, String>? _iso3166;

  late final ScrollController _scrollController = ScrollController();
  final Map<String, Function(bool success)> _pendingFavoriteCallbacks = {};
  final Map<String, Function(bool success)> _pendingWatchedCallbacks = {};

  @override
  void initState() {
    super.initState();
    // Tag labels are language-dependent; reload them on a language switch.
    ref.listenManual(
      settingsProvider.select((s) => s.language),
      (previous, next) {
        if (previous != next) {
          _loadStaticTags(
            type: _tagListType,
          );
        }
      },
    );
    _loadStaticTags(
      type: _tagListType,
    );
    _bootstrapLibrarySettings();
  }

  @override
  void didUpdateWidget(covariant MediaLibraryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id ||
        oldWidget.categoryType != widget.categoryType) {
      setState(() {
        _isFilterOpen = false;
        _selectedFilters = {};
        _sortColumn = _defaultSortColumn();
        _sortOrder = _defaultSortOrder();
        _liveSettings = const LiveLibrarySettings();
        _tagList = null;
        _genres = null;
        _iso3166 = null;
      });
      _loadStaticTags(
        type: _tagListType,
      );
      _bootstrapLibrarySettings();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  String get _providerGuid => widget.id ?? 'category:${widget.categoryType!}';

  // 文件夹视图（Web /v/folder/:guid）：guid 以 fv_ 前缀标识目录项。
  bool get _isFolder => widget.id?.startsWith('fv_') ?? false;

  String _resolveTitle(AppLocalizations l10n) {
    switch (widget.categoryType) {
      case 'total':
        return l10n.searchTabAll;
      case 'tv':
        return l10n.mediaTypeTv;
      case 'movie':
        return l10n.mediaTypeMovie;
      case 'video':
        return l10n.mediaTypeOther;
      case 'live':
        return l10n.mediaTypeLive;
      default:
        return l10n.homeMediaLibrary;
    }
  }

  // 文件夹视图默认标题升序（与 Web 文件夹视图一致），其余页面沿用创建时间降序。
  String _defaultSortColumn() => _isFolder ? 'sort_title' : 'create_time';
  String _defaultSortOrder() => _isFolder ? 'ASC' : 'DESC';

  String? _resolveMediaDbTitle(List<MediaDbListResponse> list) {
    if (widget.id == null) return null;
    for (final item in list) {
      if (item.guid == widget.id) {
        return item.title;
      }
    }
    return null;
  }

  List<String> _categoryTypes(String? category) {
    return MediaType.valuesFromCategory(category);
  }

  /// tag/list 的 type 参数：与 Web 一致，以逗号分隔的类型串下发。
  /// 直播库传 LiveChannel；“其他”页（/v/list/other）传 Directory,Video；
  /// 其余分类不传。
  String? get _tagListType {
    switch (widget.categoryType) {
      case 'live':
        return MediaType.liveChannel.value;
      case 'video':
        return '${MediaType.directory.value},${MediaType.video.value}';
      default:
        return null;
    }
  }

  Future<void> _loadStaticTags({String? type}) async {
    final repo = ref.read(iTagRepositoryProvider);
    try {
      // Match the KMP metadata request and keep tag list type unset here;
      // live and other pages scope the tags to their own media types so the
      // filter rows mirror web.
      final tagListResult = await repo.getTagList(
        ancestorGuid: widget.id,
        isFavorite: 0,
        type: type,
      );
      final genresResult = await repo.getGenres();
      final iso3166Result = await repo.getTag('iso3166');
      await repo.getTag('iso6391');
      if (!mounted) {
        return;
      }
      setState(() {
        _tagList = tagListResult.dataOrNull;
        _genres = genresResult.dataOrNull;
        _iso3166 = iso3166Result.dataOrNull;
      });
    } catch (_) {}
  }

  Tags _buildTags(Map<String, FilterItem> filters) {
    final types = List<String>.from(
      widget.id == null
          ? _categoryTypes(widget.categoryType)
          : MediaType.libraryBrowseValues,
    );
    int? genres;
    String? resolution;
    String? colorRange;
    String? audioType;
    String? locate;
    String? decade;
    String? recognitionStatus;
    String? watched;
    filters.forEach((title, item) {
      switch (title) {
        case FilterRowKey.mediaType:
          if (item.value != null) {
            types
              ..clear()
              ..add(item.value.toString());
          }
          break;
        case FilterRowKey.genre:
          genres = item.value as int?;
          break;
        case FilterRowKey.resolution:
          resolution = item.value as String?;
          break;
        case FilterRowKey.colorRange:
          colorRange = item.value as String?;
          break;
        case FilterRowKey.audioType:
          audioType = item.value as String?;
          break;
        case FilterRowKey.location:
          locate = item.value as String?;
          break;
        case FilterRowKey.decade:
          decade = item.value as String?;
          break;
        case FilterRowKey.recognitionStatus:
          final v = item.value as int?;
          recognitionStatus = v?.toString();
          break;
        case FilterRowKey.watched:
          watched = item.value as String?;
          break;
      }
    });
    return Tags(
      type: types,
      genres: genres,
      resolution: resolution,
      colorRange: colorRange,
      locate: locate,
      decade: decade,
      recognitionStatus: recognitionStatus,
      watched: watched,
      audioType: audioType,
    );
  }

  bool get _isLiveLibrary => widget.categoryType == 'live' || _isIptvLibrary;

  bool get _isIptvLibrary {
    final mediaDbList =
        ref.read(mediaDbListNotifierProvider).asData?.value ?? const [];
    for (final item in mediaDbList) {
      if (item.guid == widget.id) {
        return item.category == 'IPTV';
      }
    }
    return false;
  }

  // Web 端设置键：具体库（/library/:id，含 IPTV 与普通库）按库隔离存
  // `mdb:list:setting`；分类直播页（无 id）全局共享 `iptv:list:setting`。
  String _settingsKeyFor() =>
      widget.id != null ? 'mdb:list:setting' : 'iptv:list:setting';

  // 是否持久化布局/排序：直播库（含分类页）或有 id 的具体库都持久化；
  // 普通分类页（无 id 且非直播）不持久化，保持现状。
  bool get _supportsLibrarySettings => widget.id != null;

  Future<void> _bootstrapLibrarySettings() async {
    if (!_isLiveLibrary && !_supportsLibrarySettings) {
      return;
    }
    final dataSource = ref.read(userRemoteDataSourceProvider);
    try {
      final result = await dataSource.getUserData(UserDataGetRequest(
        key: _settingsKeyFor(),
        mdbGuid: widget.id,
      ));
      final raw = result.getOrThrow().value;
      final settings = LiveLibrarySettings.fromJsonString(raw);
      // 仅在确有存值时套用其排序字段；无存值沿用各库默认排序
      //（直播库标题升序，普通库当前组件默认 create_time 降序）。
      final hasStored = raw != null && raw.isNotEmpty;
      if (!mounted) {
        return;
      }
      setState(() {
        _liveSettings = settings;
        if (hasStored) {
          _sortColumn = settings.sortField;
          _sortOrder = settings.sortType;
        } else if (_isLiveLibrary) {
          _sortColumn = settings.sortField;
          _sortOrder = settings.sortType;
        } else {
          _sortColumn = _defaultSortColumn();
          _sortOrder = _defaultSortOrder();
        }
      });
      await ref
          .read(mediaLibraryNotifierProvider(_providerGuid).notifier)
          .refreshWithQuery(_buildBrowseRequest());
    } catch (_) {
      // 读取失败时沿用各库默认：直播库标题升序，普通库保持桌面默认。
      if (mounted) {
        setState(() {
          if (_isLiveLibrary) {
            _sortColumn = _liveSettings.sortField;
            _sortOrder = _liveSettings.sortType;
          } else {
            _sortColumn = _defaultSortColumn();
            _sortOrder = _defaultSortOrder();
          }
        });
        await ref
            .read(mediaLibraryNotifierProvider(_providerGuid).notifier)
            .refreshWithQuery(_buildBrowseRequest());
      }
    }
  }

  /// 把当前布局/排序写入 user data（镜像 Web `/library/:id` 的 mdb:list:setting）。
  /// [viewType] 传 null 表示仅排序变更（布局不变）。
  Future<void> _saveLibrarySettings({LiveViewType? viewType}) async {
    final next = _liveSettings.copyWith(
      sortType: _sortOrder,
      sortField: _sortColumn,
      viewType: viewType,
    );
    setState(() {
      _liveSettings = next;
    });
    final dataSource = ref.read(userRemoteDataSourceProvider);
    try {
      await dataSource.setUserData(UserDataSetRequest(
        key: _settingsKeyFor(),
        mdbGuid: widget.id,
        value: next.toJsonString(),
      ));
    } catch (_) {}
    await _refresh();
  }

  void _toggleLiveSortOrder(String order) {
    setState(() => _sortOrder = order);
    _saveLibrarySettings();
  }

  void _selectLibraryLayout(LiveViewType viewType) {
    _saveLibrarySettings(viewType: viewType);
  }

  MediaLibraryBrowseRequest _buildBrowseRequest() {
    return MediaLibraryBrowseRequest(
      ancestorGuid: _isFolder ? null : widget.id,
      parentGuid: _isFolder ? widget.id : null,
      excludeGroupedVideo: _isFolder ? 0 : 1,
      categoryType: widget.categoryType,
      page: 1,
      pageSize: 50,
      sortColumn: _sortColumn,
      sortType: _sortOrder,
      tags: _buildTags(_selectedFilters),
    );
  }

  Future<void> _refresh() async {
    await ref
        .read(mediaLibraryNotifierProvider(_providerGuid).notifier)
        .refreshWithQuery(_buildBrowseRequest());
  }

  Future<void> _scrollToTop() async {
    if (!_scrollController.hasClients) {
      return;
    }
    await _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  Future<void> _handleGlobalRefresh(GlobalRefreshRequest request) async {
    if (request.metadata case final update?) {
      final notifier = ref.read(mediaLibraryNotifierProvider(_providerGuid).notifier);
      if (update.fields != null) {
        notifier.applyMetadata(update);
      } else {
        await notifier.refreshWithQuery(_buildBrowseRequest());
      }
      return;
    }
    // Run the shared media-library refresh before updating this page.
    await request.runBaseMediaLibraryRefresh();
    if (!mounted) {
      return;
    }

    // Reset local browse state so the refreshed query matches the default filters.
    setState(() {
      _isFilterOpen = false;
      _selectedFilters = {};
    });
    await _scrollToTop();

    // Reload page-specific data after the shared metadata has completed.
    await Future.wait([
      _loadStaticTags(
        type: _tagListType,
      ),
      ref
          .read(mediaLibraryNotifierProvider(_providerGuid).notifier)
          .refreshWithQuery(_buildBrowseRequest()),
    ]);
  }

  void _onClearFilter(String title) {
    if (_selectedFilters.containsKey(title)) {
      setState(() {
        // Placeholder whose label is replaced by FilterBox on rebuild;
        // only the null value matters here.
        _selectedFilters[title] = const FilterItem('', null);
      });
    } else {
      setState(() {
        _selectedFilters = {
          for (final e in _selectedFilters.entries)
            e.key: const FilterItem('', null),
        };
      });
    }
    _refresh();
  }

  // 直播库“列表”布局：小方图 + 标题 + 收藏心，镜像 Web 端列表行。
  Widget _buildLiveListView(List<MediaItem> items, double scaleFactor) {
    final theme = FluentTheme.of(context);
    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsets.symmetric(
          horizontal: 24 * scaleFactor, vertical: 8 * scaleFactor),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final hasPoster = item.poster?.trim().isNotEmpty == true;
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
                ref.read(navigationStackProvider.notifier).playerSourcePath =
                    GoRouterState.of(context).uri.toString();
                context.push('/live/${item.guid}');
              },
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 8 * scaleFactor),
              child: Row(
                children: [
                  G2ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      width: 56 * scaleFactor,
                      height: 56 * scaleFactor,
                      child: hasPoster
                          ? FnCachedImage(posterPath: item.poster!)
                          : Container(
                              color:
                                  theme.resources.controlStrokeColorSecondary,
                              child: Center(
                                child: MediaPosterPlaceholder(
                                  type: MediaType.liveChannel,
                                  size: 28 * scaleFactor,
                                ),
                              ),
                            ),
                    ),
                  ),
                  SizedBox(width: 16 * scaleFactor),
                  Expanded(
                    child: Text(
                      item.title,
                      style: theme.typography.body?.copyWith(fontSize: 15),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: HoverButton(
                      onPressed: () => _handleFavoriteToggle(
                        item.guid,
                        item.isFavorite == 1,
                        (_) {},
                      ),
                      builder: (context, states) {
                        final favorite = item.isFavorite == 1;
                        return SvgPicture.asset(
                          favorite
                              ? 'assets/images/favorite_fill.svg'
                              : 'assets/images/favorite.svg',
                          width: 18 * scaleFactor,
                          height: 18 * scaleFactor,
                          colorFilter: ColorFilter.mode(
                            favorite
                                ? kDangerDefaultColor
                                : (theme.typography.caption?.color ??
                                        Colors.white)
                                    .withValues(alpha: 0.8),
                            BlendMode.srcIn,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // 直播库“横幅海报”布局：16:9 横幅卡 + 标题，镜像 Web 端。
  Widget _buildLiveHorizontalGrid(List<MediaItem> items, double scaleFactor) {
    final theme = FluentTheme.of(context);
    return GridView.builder(
      controller: _scrollController,
      padding: EdgeInsets.all(16 * scaleFactor),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 320 * scaleFactor,
        mainAxisSpacing: 24,
        crossAxisSpacing: 16,
        childAspectRatio: 16 / 11,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: BannerPoster(
                posterPath: item.effectivePoster,
                type: item.type,
                guid: item.guid,
                trimId: item.trimId,
                title: item.title,
                isFavorite: item.isFavorite == 1,
                scaleFactor: scaleFactor,
                contentPadding: 12 * scaleFactor,
                onTap: () {
                ref.read(navigationStackProvider.notifier).playerSourcePath =
                    GoRouterState.of(context).uri.toString();
                context.push('/live/${item.guid}');
              },
                onPlayTap: (_) {
                  ref.read(navigationStackProvider.notifier).playerSourcePath =
                      GoRouterState.of(context).uri.toString();
                  context.push('/live/${item.guid}');
                },
                onFavoriteToggle: _handleFavoriteToggle,
                // 直播台无“已观看”/智能分析状态，故不传 onWatchedToggle /
                // onMoreTap → 遮罩上仅显示播放按钮与收藏按钮（与 Web 一致）。
              ),
            ),
            SizedBox(height: 8 * scaleFactor),
            // 标题居中对齐（与 Web 端一致）。
            Center(
              child: Text(
                item.title,
                textAlign: TextAlign.center,
                style: theme.typography.body?.copyWith(fontSize: 15),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      },
    );
  }

  // 普通媒体库“横幅海报”布局：16:10 横幅卡 + 居中标题，镜像 Web `/library/:id`。
  Widget _buildGeneralHorizontalGrid(
      List<MediaItem> items, double scaleFactor) {
    final theme = FluentTheme.of(context);
    return GridView.builder(
      controller: _scrollController,
      padding: EdgeInsets.all(16 * scaleFactor),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 264 * scaleFactor,
        mainAxisSpacing: 24,
        crossAxisSpacing: 16,
        // 格高须容纳 16:9 图 + 8px 间距 + 单行标题。标题用 body.copyWith(15)，
        // 继承 fluent body 的 line-height(20/14→15pt≈21.4px)，旧 16/11 在列宽
        // <235px 时会 RenderFlex 溢出；16/13(=0.8125) 安全下限放宽到 ~118px，
        // 即便窄列/缩放/高 DPI 也留足余量。
        childAspectRatio: 16 / 13,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final smartAnalysisEnabled =
            ref.watch(settingsProvider).flyNarwhalServerEnabled;
        final isDirectory =
            MediaType.tryParse(item.type) == MediaType.directory;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: BannerPoster(
                posterPath: item.effectivePoster,
                score: item.voteAverage,
                type: item.type,
                guid: item.guid,
                trimId: item.trimId,
                title: item.title,
                isFavorite: item.isFavorite == 1,
                isWatched: (item.watched ?? 0) == 1,
                scaleFactor: scaleFactor,
                onTap: () => _navigateGeneralLibraryItem(item),
                onPlayTap: isDirectory
                    ? null
                    : (origin) {
                        // Record the source page for the player's back
                        // button (VOD and live).
                        ref
                            .read(navigationStackProvider.notifier)
                            .playerSourcePath =
                            GoRouterState.of(context).uri.toString();
                        if (item.type == MediaType.liveChannel.value) {
                          context.push('/live/${item.guid}');
                        } else {
                          context.push(
                            '/player/${item.guid}',
                            extra: origin,
                          );
                        }
                      },
                onFavoriteToggle: _handleFavoriteToggle,
                onWatchedToggle: _handleWatchedToggle,
                extraAction: smartAnalysisEnabled &&
                        (item.type == 'Season' || item.type == 'TV')
                    ? (menu) => _smartAnalysisAction(menu, item)
                    : null,
              ),
            ),
            SizedBox(height: 8 * scaleFactor),
            Center(
              child: Text(
                item.title,
                textAlign: TextAlign.center,
                style: theme.typography.body?.copyWith(fontSize: 15),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      },
    );
  }

  void _navigateGeneralLibraryItem(MediaItem item) {
    // Push (instead of go) so the library page stays mounted underneath and
    // keeps its scroll position on return.
    switch (MediaType.tryParse(item.type)) {
      case MediaType.tv:
        context.push('/tv/${item.guid}');
        break;
      case MediaType.season:
        context.push('/tv/season/${item.guid}');
        break;
      case MediaType.directory:
        context.push('/folder/${item.guid}');
        break;
      case MediaType.liveChannel:
        // 直播频道没有可进的内容详情页：与播放按钮一致，点击非播放区域
        // 也直接进直播播放器。
        ref.read(navigationStackProvider.notifier).playerSourcePath =
            GoRouterState.of(context).uri.toString();
        context.push('/live/${item.guid}');
        break;
      default:
        context.push('/movie/${item.guid}');
    }
  }

  // Handle favorite toggle
  void _handleFavoriteToggle(
      String guid, bool currentFavoriteState, Function(bool success) callback) {
    _pendingFavoriteCallbacks[guid] = callback;
    ref
        .read(favoriteNotifierProvider.notifier)
        .toggleFavorite(guid, currentFavoriteState);
  }

  // Handle watched toggle
  void _handleWatchedToggle(
      String guid, bool currentWatchedState, Function(bool success) callback) {
    _pendingWatchedCallbacks[guid] = callback;
    ref
        .read(watchedNotifierProvider.notifier)
        .toggleWatched(guid, currentWatchedState);
  }

  // Handle favorite result
  void _handleFavoriteResult(FavoriteActionResult? result) {
    if (result == null) return;

    ref.read(toastManagerProvider.notifier).showToast(
          result.message,
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'favorite:${result.guid}',
        );

    _pendingFavoriteCallbacks[result.guid]?.call(result.success);
    _pendingFavoriteCallbacks.remove(result.guid);

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        ref.read(favoriteNotifierProvider.notifier).clear();
      }
    });
  }

  // Handle watched result
  void _handleWatchedResult(WatchedActionResult? result) {
    if (result == null) return;

    ref.read(toastManagerProvider.notifier).showToast(
          result.message,
          type: result.success ? ToastType.success : ToastType.failed,
          category: 'watched:${result.guid}',
        );

    _pendingWatchedCallbacks[result.guid]?.call(result.success);
    _pendingWatchedCallbacks.remove(result.guid);

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        ref.read(watchedNotifierProvider.notifier).clear();
      }
    });
  }

  MenuFlyoutItem _smartAnalysisAction(BuildContext menu, MediaItem item) {
    final isSeason = MediaType.tryParse(item.type) == MediaType.season;
    final isSubmitting = ref.read(smartAnalysisControllerProvider).isSubmitting(
          isSeason
              ? SmartAnalysisTargetType.season
              : SmartAnalysisTargetType.tv,
          item.guid,
        );
    return MenuFlyoutItem(
      key: ValueKey('smart-analysis-${item.guid}'),
      text: Text(AppLocalizations.of(menu).tvDetailSmartAnalysis),
      onPressed: isSubmitting ? null : () {
        Flyout.of(menu).close();
        _handleSmartAnalysis(item);
      },
    );
  }

  // Trigger smart analysis for a Season or TV item
  Future<void> _handleSmartAnalysis(MediaItem item) async {
    final settings = ref.read(settingsProvider);
    // Guard: require full FlyNarwhal config before triggering analysis
    if (!settings.isFlyNarwhalServerAvailable) {
      ref.read(toastManagerProvider.notifier).showToast(
            buildFlyNarwhalConfigWarning(
              AppLocalizations.of(context),
              missingUrl: settings.flyNarwhalServerBaseUrl.isEmpty,
              missingAuthCode: !settings.hasFlyNarwhalAuthCode,
            ),
            type: ToastType.warning,
            category: 'fly-narwhal-config',
          );
      return;
    }
    if (MediaType.tryParse(item.type) == MediaType.season) {
      // Use ancestorName as the TV title for Season items
      final tvTitle = (item.ancestorName?.isNotEmpty == true)
          ? item.ancestorName!
          : item.title;
      await ref
          .read(smartAnalysisControllerProvider.notifier)
          .analyzeSeason(item.guid, tvTitle, item.seasonNumber);
    } else {
      await ref
          .read(smartAnalysisControllerProvider.notifier)
          .analyzeTv(item.guid, item.title);
    }
  }

  // Show toast for smart analysis submission result
  void _showAnalysisToast(
    AppLocalizations l10n,
    SmartAnalysisTargetType targetType,
    String targetGuid,
    AsyncValue<String>? previous,
    AsyncValue<String>? next,
  ) {
    if (next == null || identical(previous, next)) return;
    final baseCategory = 'smart-analysis:${targetType.name}:$targetGuid';
    if (next.isLoading) {
      // Immediate feedback while the slow collection/submit runs (KMP parity).
      ref.read(toastManagerProvider.notifier).showToast(
            l10n.smartAnalysisQueuedLoading,
            type: ToastType.success,
            category: baseCategory,
          );
      return;
    }
    next.when(
      data: (message) {
        ref.read(toastManagerProvider.notifier).showToast(
              message,
              type: ToastType.success,
              category: '$baseCategory:result',
            );
      },
      loading: () {},
      error: (error, stackTrace) {
        final isSubmissionFailure =
            error is SmartAnalysisSubmissionException &&
                error.preparingStarted;
        ref.read(toastManagerProvider.notifier).showToast(
              isSubmissionFailure
                  ? l10n.smartSkipAnalysisFailedRetry
                  : error is SmartAnalysisUserMessageException
                      ? error.message
                      : error.toString(),
              type: ToastType.failed,
              category: '$baseCategory:result',
            );
      },
    );
  }

  // 文件夹视图头部：面包屑（上级路径）+ 大标题 + 分隔线，镜像 Web /v/folder/:guid。
  Widget _buildFolderHeader(String title, MediaLibraryState? libraryData) {
    final theme = FluentTheme.of(context);
    final scaleFactor = resolveWindowScaleFactor(context);
    final jumpList = libraryData?.jumpList ?? const <JumpItem>[];
    // jump_list 末项是当前文件夹自身，面包屑只展示其祖先链。
    final crumbs = jumpList.length > 1 ? jumpList.sublist(0, jumpList.length - 1) : const <JumpItem>[];
    final mutedColor = theme.typography.body?.color?.withValues(alpha: 0.7);

    void goCrumb(JumpItem crumb) {
      if (crumb.fvGuid.isNotEmpty) {
        context.go('/folder/${crumb.fvGuid}');
        return;
      }
      // 面包屑根项是媒体库（fv_guid 为空），用列表项上的 ancestor_guid 定位。
      String? ancestorGuid;
      for (final e in libraryData?.items ?? const <MediaItem>[]) {
        if (e.ancestorGuid?.isNotEmpty == true) {
          ancestorGuid = e.ancestorGuid;
          break;
        }
      }
      if (ancestorGuid?.isNotEmpty == true) {
        context.go('/library/$ancestorGuid');
      }
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
          24 * scaleFactor, 16 * scaleFactor, 24 * scaleFactor, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (crumbs.isNotEmpty)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  FluentIcons.folder_open,
                  size: 16 * scaleFactor,
                  color: mutedColor,
                ),
                const SizedBox(width: 6),
                for (var i = 0; i < crumbs.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(FluentIcons.chevron_right,
                          size: 10 * scaleFactor, color: mutedColor),
                    ),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => goCrumb(crumbs[i]),
                      child: Text(
                        crumbs[i].baseName,
                        style: theme.typography.body?.copyWith(
                          fontSize: 14 * scaleFactor,
                          color: mutedColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          if (crumbs.isNotEmpty) SizedBox(height: 12 * scaleFactor),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.typography.title?.copyWith(
              fontSize: 36 * scaleFactor,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 16 * scaleFactor),
          Container(
            height: 1,
            color: theme.resources.cardStrokeColorDefault,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.id == null && widget.categoryType == null) {
      return const Center(child: Text("Invalid Library ID"));
    }

    final l10n = AppLocalizations.of(context);
    final globalRefreshManager = ref.read(globalRefreshManagerProvider);

    // Consume each global refresh event once for the current media-library page.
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

    final scaleFactor = resolveWindowScaleFactor(context);
    final mediaDbList =
        ref.watch(mediaDbListNotifierProvider).asData?.value ?? const [];
    final mediaLibraryState =
        ref.watch(mediaLibraryNotifierProvider(_providerGuid));
    final libraryData = mediaLibraryState.asData?.value;
    final items = libraryData?.items ?? const <MediaItem>[];

    // Listen to smart analysis submission results for Season/TV items
    final smartAnalysisEnabled =
        ref.watch(settingsProvider).flyNarwhalServerEnabled;
    for (final item in items) {
      final mediaType = MediaType.tryParse(item.type);
      if (mediaType != MediaType.season && mediaType != MediaType.tv) {
        continue;
      }
      final targetType = mediaType == MediaType.season
          ? SmartAnalysisTargetType.season
          : SmartAnalysisTargetType.tv;
      ref.listen<AsyncValue<String>?>(
        smartAnalysisControllerProvider.select(
          (state) => state.submissionFor(targetType, item.guid),
        ),
        (previous, next) =>
            _showAnalysisToast(l10n, targetType, item.guid, previous, next),
      );
    }
    final mediaDbTitle = _resolveMediaDbTitle(mediaDbList);
    // 文件夹视图标题取 jump_list 末项（当前文件夹名），缺失时回退到所属库名。
    final folderTitle = libraryData?.jumpList.isNotEmpty == true
        ? libraryData!.jumpList.last.baseName
        : null;
    final title = widget.id != null
        ? (_isFolder
            ? (folderTitle ?? libraryData?.mdbName ?? l10n.folderFallbackName)
            : (libraryData?.mdbName ?? mediaDbTitle ?? l10n.homeMediaLibrary))
        : _resolveTitle(l10n);

    return ScaffoldPage(
      header: _isFolder ? null : PageHeader(title: Text(title)),
      content: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (scrollInfo) {
              if (scrollInfo.metrics.pixels >=
                  scrollInfo.metrics.maxScrollExtent - 200) {
                ref
                    .read(mediaLibraryNotifierProvider(_providerGuid).notifier)
                    .loadMore();
              }
              return false;
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_isFolder) _buildFolderHeader(title, libraryData),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  // The filter / sort / layout capsules share one Impeller backdrop read.
                  child: GlassBackdropGroup(
                    child: Row(
                      children: [
                        FilterButton(
                          isSelected: _isFilterOpen,
                          selectedFilters: _selectedFilters,
                          onFilterClear: _onClearFilter,
                          onClick: () =>
                              setState(() => _isFilterOpen = !_isFilterOpen),
                        ),
                        const SizedBox(width: 8),
                        if (_isLiveLibrary) ...[
                          SortFlyout(
                            key: ValueKey(
                                'sort-$_providerGuid-${_liveSettings.sortType}'),
                            hideSortMenu: true,
                            initialSortColumn: _liveSettings.sortField,
                            initialSortOrder: _liveSettings.sortType,
                            onSortTypeSelected: (_) {},
                            onSortOrderSelected: _toggleLiveSortOrder,
                          ),
                          const SizedBox(width: 8),
                          LayoutFlyout(
                            key: ValueKey(
                                'layout-$_providerGuid-${_liveSettings.viewType.value}'),
                            viewType: _liveSettings.viewType,
                            onLayoutSelected: _selectLibraryLayout,
                          ),
                        ] else ...[
                          SortFlyout(
                            // key 含排序状态：文件夹视图的默认排序（标题升序）
                            // 在异步读取偏好后才确定，需让胶囊随之重建。
                            key: ValueKey(
                                'sort-$_providerGuid-$_sortColumn-$_sortOrder'),
                            initialSortColumn: _sortColumn,
                            initialSortOrder: _sortOrder,
                            onSortTypeSelected: (type) {
                              setState(() => _sortColumn = type);
                              if (_supportsLibrarySettings) {
                                _saveLibrarySettings();
                              } else {
                                _refresh();
                              }
                            },
                            onSortOrderSelected: (order) {
                              setState(() => _sortOrder = order);
                              if (_supportsLibrarySettings) {
                                _saveLibrarySettings();
                              } else {
                                _refresh();
                              }
                            },
                          ),
                          // 普通媒体库也复刻 Web 的「布局」按钮（仅 竖幅/横幅 两项）。
                          if (_supportsLibrarySettings) ...[
                            const SizedBox(width: 8),
                            LayoutFlyout(
                              key: ValueKey(
                                  'layout-$_providerGuid-${_liveSettings.viewType.value}'),
                              variant: LayoutMenuVariant.compact,
                              viewType: _liveSettings.viewType,
                              onLayoutSelected: _selectLibraryLayout,
                            ),
                          ],
                        ],
                        if (_isFolder) ...[
                          const Spacer(),
                          Text(
                            l10n.folderItemCount('${libraryData?.total ?? 0}'),
                            style: FluentTheme.of(context)
                                .typography
                                .body
                                ?.copyWith(
                                  color: FluentTheme.of(context)
                                      .typography
                                      .body
                                      ?.color
                                      ?.withValues(alpha: 0.6),
                                ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) {
                    return ClipRect(
                      child: SizeTransition(
                        sizeFactor: animation,
                        alignment: Alignment.topCenter,
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                    );
                  },
                  child: _isFilterOpen
                      ? Padding(
                          key: const ValueKey('filter-box'),
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: FilterBox(
                            tagList: _tagList,
                            genres: _genres,
                            iso3166: _iso3166,
                            liveOnly: _isLiveLibrary,
                            categoryType: widget.categoryType,
                            initialSelectedFilters: _selectedFilters,
                            onFilterChanged: (filters) {
                              _selectedFilters =
                                  Map<String, FilterItem>.from(filters);
                              _refresh();
                            },
                            onCollapse: () =>
                                setState(() => _isFilterOpen = false),
                          ),
                        )
                      : const SizedBox(
                          key: ValueKey('filter-box-empty'),
                        ),
                ),
                Expanded(
                  child: mediaLibraryState.isLoading && items.isEmpty
                      ? const Center(child: AppLoadingProgressRing())
                      : mediaLibraryState.hasError
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(32.0),
                                child: Text(
                                  '${l10n.loadFailedTitle}：${describeLoadError(mediaLibraryState.error, l10n)}',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            )
                          : _isLiveLibrary &&
                              _liveSettings.viewType == LiveViewType.list
                          ? _buildLiveListView(items, scaleFactor)
                          : _isLiveLibrary &&
                                  _liveSettings.viewType ==
                                      LiveViewType.horizontalPoster
                              ? _buildLiveHorizontalGrid(items, scaleFactor)
                              : (widget.id != null) &&
                                      _liveSettings.viewType ==
                                          LiveViewType.horizontalPoster
                                  ? _buildGeneralHorizontalGrid(
                                      items, scaleFactor)
                                  : GridView.builder(
                                      controller: _scrollController,
                                      padding: EdgeInsets.all(16 * scaleFactor),
                                      // 复刻 Web 竖幅网格响应式规则：列数随
                                      // 可用宽度变化，海报填满列宽，横向间距
                                      // 固定 20px（与 Web 一致）。
                                      gridDelegate: ResponsivePosterGridDelegate(
                                        textBlockExtent: 64 * scaleFactor,
                                      ),
                                      itemCount: items.length,
                                      itemBuilder: (context, index) {
                                        final item = items[index];
                                        final itemMediaType =
                                            MediaType.tryParse(item.type);
                                        final isDirectory =
                                            itemMediaType ==
                                                MediaType.directory;
                                        return LayoutBuilder(
                                            builder: (context, constraints) {
                                          final l10n =
                                              AppLocalizations.of(context);
                                          return MoviePoster(
                                          title: item.title,
                                          // 文件夹卡片仅显示标题（与 Web 一致）。
                                          subtitle:
                                              isDirectory ? null : buildPosterSubtitle(item, l10n),
                                          posterPath: item.effectivePoster,
                                          score: item.voteAverage,
                                          resolutions:
                                              item.mediaStream?.resolutions,
                                          isFavorite: item.isFavorite == 1,
                                          isWatched: (item.watched ?? 0) == 1,
                                          width: constraints.maxWidth,
                                          height: constraints.maxWidth * 3 / 2,
                                          scaleFactor: scaleFactor,
                                          type: item.type,
                                          guid: item.guid,
                                          trimId: item.trimId,
                                          onTap: () {
                                            // Push (instead of go) so the
                                            // library page keeps its scroll
                                            // position on return.
                                            switch (itemMediaType) {
                                              case MediaType.tv:
                                                context.push(
                                                    '/tv/${item.guid}');
                                                break;
                                              case MediaType.season:
                                                context.push(
                                                    '/tv/season/${item.guid}');
                                                break;
                                              case MediaType.directory:
                                                context.push(
                                                    '/folder/${item.guid}');
                                                break;
                                              case MediaType.liveChannel:
                                                // 直播频道没有可进的内容详情页：
                                                // 与播放按钮一致，点击非播放区域
                                                // 也直接进直播播放器。
                                                ref
                                                    .read(
                                                        navigationStackProvider
                                                            .notifier)
                                                    .playerSourcePath =
                                                    GoRouterState.of(context)
                                                        .uri
                                                        .toString();
                                                context.push(
                                                    '/live/${item.guid}');
                                                break;
                                              default:
                                                context
                                                    .push('/movie/${item.guid}');
                                            }
                                          },
                                          onPlayTap: isDirectory
                                              ? null
                                              : (origin) {
                                                  // Record the source page
                                                  // for the player's back
                                                  // button (VOD and live).
                                                  ref
                                                      .read(
                                                          navigationStackProvider
                                                              .notifier)
                                                      .playerSourcePath =
                                                      GoRouterState.of(
                                                              context)
                                                          .uri
                                                          .toString();
                                                  if (item.type ==
                                                      MediaType
                                                          .liveChannel.value) {
                                                    context.push(
                                                        '/live/${item.guid}');
                                                  } else {
                                                    context.push(
                                                      '/player/${item.guid}',
                                                      extra: origin,
                                                    );
                                                  }
                                                },
                                          onFavoriteToggle:
                                              _handleFavoriteToggle,
                                          onWatchedToggle: _handleWatchedToggle,
                                          extraAction: smartAnalysisEnabled &&
                                                  (item.type == 'Season' ||
                                                      item.type == 'TV')
                                              ? (menu) =>
                                                  _smartAnalysisAction(menu, item)
                                              : null,
                                        );
                                        });
                                      },
                                    ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
