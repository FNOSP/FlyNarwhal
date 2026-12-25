import 'package:fluent_ui/fluent_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../../domain/entities/tag_entity.dart';
import '../../l10n/generated/app_localizations.dart';
import 'overlay_glass.dart';
import 'semi_icons.dart';
import 'g2_corner.dart';

class FilterItem {
  final String label;
  final dynamic value;
  const FilterItem(this.label, this.value);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FilterItem && other.label == label && other.value == value;
  }

  @override
  int get hashCode => Object.hash(label, value);
}

class FilterGroup {
  /// Stable identifier for the row. Callers match on this — never on [title],
  /// which is user-visible text that changes with the active language.
  final String key;

  /// Localized label shown as the row's leading text.
  final String title;
  final List<FilterItem> options;

  const FilterGroup(this.key, this.title, this.options);
}

class FilterButton extends StatefulWidget {
  final bool isSelected;
  final Map<String, FilterItem> selectedFilters;
  final ValueChanged<String> onFilterClear;
  final VoidCallback onClick;

  const FilterButton({
    super.key,
    required this.isSelected,
    required this.selectedFilters,
    required this.onFilterClear,
    required this.onClick,
  });

  @override
  State<FilterButton> createState() => _FilterButtonState();
}

class _FilterButtonState extends State<FilterButton> {
  bool _hovered = false;

  bool get _hasNonDefaultFilters {
    // "All" rows carry a null value, so the value alone identifies them.
    return widget.selectedFilters.entries.any(
      (entry) => entry.value.value != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final backgroundColor = (_hovered || widget.isSelected)
        ? theme.resources.controlStrokeColorDefault
        : Colors.transparent;
    final textColor = theme.typography.body?.color;
    final chipVisible = _hasNonDefaultFilters && !widget.isSelected;
    final chipContent = Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        ...widget.selectedFilters.entries
            .where((entry) => entry.value.value != null)
            .map(
              (entry) => FilterChip(
                label: entry.value.label,
                onClear: () => widget.onFilterClear(entry.key),
              ),
            ),
        FilterChip(
          label: l10n.filterReset,
          icon: FluentIcons.refresh,
          onClear: () => widget.onFilterClear('all'),
        ),
      ],
    );

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.filterTitle,
              style: theme.typography.body?.copyWith(
                fontSize: 16,
                color: textColor,
              ),
            ),
            const SizedBox(width: 6),
            AnimatedRotation(
              turns: widget.isSelected ? 0.5 : 0.0,
              duration: const Duration(milliseconds: 200),
              child: SemiIcons.chevronDown(size: 16, color: textColor),
            ),
          ],
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder: (child, animation) {
            return SizeTransition(
              sizeFactor: animation,
              axis: Axis.horizontal,
              child: FadeTransition(opacity: animation, child: child),
            );
          },
          child: chipVisible
              ? Padding(
                  key: const ValueKey('filter-chips'),
                  padding: const EdgeInsets.only(left: 8),
                  child: chipContent,
                )
              : const SizedBox(
                  key: ValueKey('filter-chips-empty'),
                ),
        ),
      ],
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onClick,
        child: OverlayGlass.of(context)
            ? PaintingGlassCapsule(
                active: _hovered || widget.isSelected,
                child: Padding(
                  padding: const EdgeInsets.only(left: 16, right: 12),
                  child: content,
                ),
              )
            : AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 36,
                padding: const EdgeInsets.only(left: 16, right: 12),
                decoration: g2Decoration(
                  color: backgroundColor,
                  borderRadius: BorderRadius.circular(999),
                  side: BorderSide(
                    color: (textColor ?? Colors.white).withValues(alpha: 0.1),
                  ),
                ),
                child: content,
              ),
      ),
    );
  }
}

class FilterChip extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onClear;

  const FilterChip({
    super.key,
    required this.label,
    this.icon = FluentIcons.clear,
    required this.onClear,
  });

  @override
  State<FilterChip> createState() => _FilterChipState();
}

class _FilterChipState extends State<FilterChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onClear,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: g2Decoration(
            color: theme.resources.controlStrokeColorSecondary,
            borderRadius: BorderRadius.circular(999),
            side: BorderSide(
              color: Colors.grey[120].withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                style: theme.typography.body?.copyWith(
                  fontSize: 12,
                  color: theme.typography.body?.color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                widget.icon,
                size: 12,
                color: _hovered
                    ? theme.typography.body?.color
                    : theme.typography.caption?.color?.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FilterBox extends StatefulWidget {
  final TagListEntity? tagList;
  final List<GenreEntity>? genres;
  final Map<String, String>? iso3166;
  final Map<String, FilterItem> initialSelectedFilters;
  final ValueChanged<Map<String, FilterItem>> onFilterChanged;
  final VoidCallback? onCollapse;

  /// 直播库（IPTV）页只展示“类型”一行，与 Web 端一致。
  final bool liveOnly;

  /// 文件夹视图只展示 Web `/v/folder/:guid` 支持的 4 行筛选：
  /// 分辨率、视频动态范围、音频规格、是否已观看。
  final bool folderOnly;

  /// 当指定时，筛选内容超过该高度可滚动，避免在窄窗口中撑破布局。
  final double? maxHeight;

  /// 媒体库分类页（`/category/:type`）传当前分类：Web `/v/list/other`
  /// 隐藏“影视类型、国家和地区、发行年份”三行。
  final String? categoryType;

  const FilterBox({
    super.key,
    this.tagList,
    this.genres,
    this.iso3166,
    this.initialSelectedFilters = const {},
    required this.onFilterChanged,
    this.onCollapse,
    this.liveOnly = false,
    this.folderOnly = false,
    this.maxHeight,
    this.categoryType,
  });

  @override
  State<FilterBox> createState() => _FilterBoxState();
}

class _FilterBoxState extends State<FilterBox> {
  late Map<String, FilterItem> _selectedOptions;

  @override
  void initState() {
    super.initState();
    _selectedOptions =
        Map<String, FilterItem>.from(widget.initialSelectedFilters);
  }

  @override
  void didUpdateWidget(covariant FilterBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Rebuild local selections when KMP-equivalent filter metadata changes.
    if (oldWidget.initialSelectedFilters != widget.initialSelectedFilters ||
        oldWidget.tagList != widget.tagList ||
        oldWidget.genres != widget.genres ||
        oldWidget.iso3166 != widget.iso3166) {
      _selectedOptions =
          Map<String, FilterItem>.from(widget.initialSelectedFilters);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final groups = _buildFilterGroups(
      l10n: l10n,
      tagList: widget.tagList,
      genres: widget.genres,
      iso3166: widget.iso3166,
      liveOnly: widget.liveOnly,
      folderOnly: widget.folderOnly,
      categoryType: widget.categoryType,
    );
    for (final group in groups) {
      // 与 Web 一致：每一类默认选中“全部”。清除筛选会留下 label 为空的
      // 占位项，标签重新加载后旧选项对象也会失配；两者都按 value 归一化，
      // 匹配不到时回落到该行首项（“全部”）。
      final current = _selectedOptions[group.key];
      FilterItem? resolved;
      if (current != null) {
        for (final option in group.options) {
          if (option.value == current.value) {
            resolved = option;
            break;
          }
        }
      }
      _selectedOptions[group.key] = resolved ?? group.options.first;
    }

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...groups.expand((group) {
          final selected =
              _selectedOptions[group.key] ?? group.options.first;
          return [
            FilterRow(
              title: group.title,
              options: group.options,
              selected: selected,
              onSelected: (item) {
                setState(() {
                  _selectedOptions[group.key] = item;
                });
                widget.onFilterChanged(_selectedOptions);
              },
            ),
            const SizedBox(height: 16),
          ];
        }),
        if (widget.onCollapse != null)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: HoverButton(
              onPressed: widget.onCollapse,
              builder: (context, states) {
                final color = states.isHovered
                    ? theme.typography.body?.color
                    : theme.typography.caption?.color;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.filterCollapse,
                      style: TextStyle(color: color, fontSize: 14),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      FluentIcons.chevron_up,
                      size: 14,
                      color: color,
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );

    final panel = widget.maxHeight != null
        ? ConstrainedBox(
            constraints: BoxConstraints(maxHeight: widget.maxHeight!),
            child: SingleChildScrollView(child: content),
          )
        : content;
    if (OverlayGlass.of(context)) {
      return GlassContainer(
        useOwnLayer: true,
        quality: GlassQuality.premium,
        shape: const LiquidRoundedSuperellipse(borderRadius: 8),
        padding: const EdgeInsets.all(16),
        settings: paintingPanelSettings(context),
        child: panel,
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: g2Decoration(
        color: theme.resources.controlStrokeColorDefault,
        borderRadius: BorderRadius.circular(8),
      ),
      child: panel,
    );
  }
}

class FilterRow extends StatelessWidget {
  final String title;
  final List<FilterItem> options;
  final FilterItem selected;
  final ValueChanged<FilterItem> onSelected;

  const FilterRow({
    super.key,
    required this.title,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 90,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              title,
              style: theme.typography.body?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.typography.caption?.color,
                fontSize: 14,
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Wrap(
            spacing: 24,
            runSpacing: 8,
            children: options.map((option) {
              final isSelected = option == selected;
              return MouseRegion(
                cursor: SystemMouseCursors.click,
                child: HoverButton(
                  onPressed: () => onSelected(option),
                  builder: (context, states) {
                    final color = isSelected
                        ? const Color(0xFF2073DF)
                        : states.isHovered
                            ? theme.typography.body?.color
                            : theme.typography.caption?.color;
                    return Text(
                      option.label,
                      style: theme.typography.body?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    );
                  },
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class FilterRowKey {
  const FilterRowKey._();

  static const String mediaType = 'media_type';
  static const String genre = 'genre';
  static const String resolution = 'resolution';
  static const String colorRange = 'color_range';
  static const String audioType = 'audio_type';
  static const String location = 'location';
  static const String decade = 'decade';
  static const String recognitionStatus = 'recognition_status';
  static const String watched = 'watched';
}

List<FilterGroup> _buildFilterGroups({
  required AppLocalizations l10n,
  TagListEntity? tagList,
  List<GenreEntity>? genres,
  Map<String, String>? iso3166,
  bool liveOnly = false,
  bool folderOnly = false,
  String? categoryType,
}) {
  // 与 Web `/v/list/other` 一致：目录/散装视频隐藏“影视类型、
  // 国家和地区、发行年份”三行；“类型”保留。
  final otherOnly = !liveOnly && !folderOnly && categoryType == 'video';
  final groups = <FilterGroup>[];
  if (!liveOnly && !folderOnly && !otherOnly) {
    groups.add(
      FilterGroup(
        FilterRowKey.mediaType,
        l10n.filterRowMediaType,
        [
          FilterItem(l10n.filterOptionAll, null),
          FilterItem(l10n.filterOptionMovie, 'Movie'),
          FilterItem(l10n.filterOptionTv, 'TV'),
        ],
      ),
    );
  }

  if (folderOnly) {
    // 文件夹视图仅显示 Web `/v/folder/:guid` 暴露的 4 行筛选。
    if (tagList != null) {
      groups.add(
        FilterGroup(
          FilterRowKey.resolution,
          l10n.filterRowResolution,
          [
            FilterItem(l10n.filterOptionAll, null),
            ...tagList.resolutions.map((r) => FilterItem(r, r)),
          ],
        ),
      );
      groups.add(
        FilterGroup(
          FilterRowKey.colorRange,
          l10n.filterRowColorRange,
          [
            FilterItem(l10n.filterOptionAll, null),
            ...tagList.colorRanges.map((r) {
              final label = r == 'DolbyVision' ? l10n.filterOptionDolbyVision : r;
              return FilterItem(label, r);
            }),
          ],
        ),
      );
      groups.add(
        FilterGroup(
          FilterRowKey.audioType,
          l10n.filterRowAudioType,
          [
            FilterItem(l10n.filterOptionAll, null),
            ...tagList.audioTypes.map((r) {
              final label = switch (r) {
                'DolbySurround' => l10n.filterOptionDolbySurround,
                'DolbyAtmos' => l10n.filterOptionDolbyAtmos,
                'Stereo' => l10n.filterOptionStereo,
                'Others' => l10n.filterOptionOthers,
                _ => r,
              };
              return FilterItem(label, r);
            }),
          ],
        ),
      );
    } else {
      groups.add(
        FilterGroup(
          FilterRowKey.resolution,
          l10n.filterRowResolution,
          [FilterItem(l10n.filterOptionAll, null)],
        ),
      );
      groups.add(
        FilterGroup(
          FilterRowKey.colorRange,
          l10n.filterRowColorRange,
          [FilterItem(l10n.filterOptionAll, null)],
        ),
      );
      groups.add(
        FilterGroup(
          FilterRowKey.audioType,
          l10n.filterRowAudioType,
          [FilterItem(l10n.filterOptionAll, null)],
        ),
      );
    }
    groups.add(
      FilterGroup(
        FilterRowKey.watched,
        l10n.filterRowWatched,
        [
          FilterItem(l10n.filterOptionAll, null),
          FilterItem(l10n.filterOptionWatched, '1'),
          FilterItem(l10n.filterOptionUnwatched, '0'),
        ],
      ),
    );
    return groups;
  }

  if (tagList != null && genres != null) {
    final genreMap = {for (final g in genres) g.id: g};
    final options = <FilterItem>[FilterItem(l10n.filterOptionAll, null)];
    for (final id in tagList.genres) {
      final genre = genreMap[id];
      if (genre != null) {
        options.add(FilterItem(genre.name, id));
      }
    }
    groups.add(FilterGroup(FilterRowKey.genre, l10n.filterRowGenre, options));
  } else {
    groups.add(
      FilterGroup(
        FilterRowKey.genre,
        l10n.filterRowGenre,
        [FilterItem(l10n.filterOptionAll, null)],
      ),
    );
  }

  if (liveOnly) {
    return groups;
  }

  if (tagList != null) {
    groups.add(
      FilterGroup(
        FilterRowKey.resolution,
        l10n.filterRowResolution,
        [
          FilterItem(l10n.filterOptionAll, null),
          ...tagList.resolutions.map((r) => FilterItem(r, r)),
        ],
      ),
    );
    groups.add(
      FilterGroup(
        FilterRowKey.colorRange,
        l10n.filterRowColorRange,
        [
          FilterItem(l10n.filterOptionAll, null),
          ...tagList.colorRanges.map((r) {
            final label = r == 'DolbyVision' ? l10n.filterOptionDolbyVision : r;
            return FilterItem(label, r);
          }),
        ],
      ),
    );
    groups.add(
      FilterGroup(
        FilterRowKey.audioType,
        l10n.filterRowAudioType,
        [
          FilterItem(l10n.filterOptionAll, null),
          ...tagList.audioTypes.map((r) {
            final label = switch (r) {
              'DolbySurround' => l10n.filterOptionDolbySurround,
              'DolbyAtmos' => l10n.filterOptionDolbyAtmos,
              'Stereo' => l10n.filterOptionStereo,
              'Others' => l10n.filterOptionOthers,
              _ => r,
            };
            return FilterItem(label, r);
          }),
        ],
      ),
    );
  } else {
    groups.add(
      FilterGroup(
        FilterRowKey.resolution,
        l10n.filterRowResolution,
        [FilterItem(l10n.filterOptionAll, null)],
      ),
    );
    groups.add(
      FilterGroup(
        FilterRowKey.colorRange,
        l10n.filterRowColorRange,
        [FilterItem(l10n.filterOptionAll, null)],
      ),
    );
    groups.add(
      FilterGroup(
        FilterRowKey.audioType,
        l10n.filterRowAudioType,
        [FilterItem(l10n.filterOptionAll, null)],
      ),
    );
  }

  if (tagList != null && iso3166 != null && !otherOnly) {
    final isoMap = iso3166;
    final options = <FilterItem>[FilterItem(l10n.filterOptionAll, null)];
    for (final code in tagList.locations) {
      options.add(FilterItem(isoMap[code] ?? code, code));
    }
    groups.add(FilterGroup(FilterRowKey.location, l10n.filterRowLocation, options));
  } else if (!otherOnly) {
    groups.add(
      FilterGroup(
        FilterRowKey.location,
        l10n.filterRowLocation,
        [FilterItem(l10n.filterOptionAll, null)],
      ),
    );
  }

  if (tagList != null && !otherOnly) {
    final options = <FilterItem>[FilterItem(l10n.filterOptionAll, null)];
    for (final decade in tagList.decades) {
      final label = switch (decade) {
        'Recent' => l10n.filterOptionThisYear,
        'Others' => l10n.filterOptionOthers,
        _ when decade.endsWith('s') =>
          l10n.filterOptionDecade(decade.substring(0, decade.length - 1)),
        _ => decade,
      };
      options.add(FilterItem(label, decade));
    }
    groups.add(FilterGroup(FilterRowKey.decade, l10n.filterRowDecade, options));
  } else if (!otherOnly) {
    groups.add(
      FilterGroup(
        FilterRowKey.decade,
        l10n.filterRowDecade,
        [FilterItem(l10n.filterOptionAll, null)],
      ),
    );
  }

  if (tagList != null) {
    final options = <FilterItem>[FilterItem(l10n.filterOptionAll, null)];
    for (final status in tagList.recognitionStatuses) {
      final label = switch (status) {
        1 => l10n.filterOptionUnmatched,
        2 => l10n.filterOptionMatched,
        3 => l10n.filterOptionNfoMatched,
        _ => status.toString(),
      };
      options.add(FilterItem(label, status));
    }
    groups.add(
      FilterGroup(
        FilterRowKey.recognitionStatus,
        l10n.filterRowRecognitionStatus,
        options,
      ),
    );
  } else {
    groups.add(
      FilterGroup(
        FilterRowKey.recognitionStatus,
        l10n.filterRowRecognitionStatus,
        [FilterItem(l10n.filterOptionAll, null)],
      ),
    );
  }

  groups.add(
    FilterGroup(
      FilterRowKey.watched,
      l10n.filterRowWatched,
      [
        FilterItem(l10n.filterOptionAll, null),
        FilterItem(l10n.filterOptionWatched, '1'),
        FilterItem(l10n.filterOptionUnwatched, '0'),
      ],
    ),
  );

  return groups;
}
