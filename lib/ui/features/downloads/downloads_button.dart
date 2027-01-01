import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/file_utils.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/video_downloads.dart';
import '../../shared/app_button.dart';
import '../../shared/dialogs/app_dialog.dart';
import '../../shared/overlay_glass.dart';
import '../../navigation/poster_transition.dart';
import 'download_list_poster.dart';

/// Title-bar entry for this session's video downloads.
class DownloadsButton extends StatefulWidget {
  /// Uses the smaller macOS caption dimensions when [compact] is true.
  const DownloadsButton({super.key, this.compact = false});

  /// Whether this sits alongside the macOS traffic lights.
  final bool compact;

  @override
  State<DownloadsButton> createState() => _DownloadsButtonState();
}

class _DownloadsButtonState extends State<DownloadsButton> {
  final _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FlyoutTarget(
      controller: _controller,
      child: Tooltip(
        message: AppLocalizations.of(context).videoDownloadTasks,
        child: SizedBox(
          width: widget.compact ? 20 : 46,
          height: widget.compact ? 20 : 48,
          child: Stack(
            key: const ValueKey('caption-downloads'),
            clipBehavior: Clip.none,
            fit: StackFit.expand,
            children: [
              AppIconButton(
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(EdgeInsets.zero),
                ),
                icon: const Icon(FluentIcons.download, size: 13),
                onPressed: () => _controller.showFlyout<void>(
                  placementMode: widget.compact
                      ? FlyoutPlacementMode.bottomLeft
                      : FlyoutPlacementMode.bottomRight,
                  transitionDuration: const Duration(milliseconds: 300),
                  reverseTransitionDuration: const Duration(milliseconds: 160),
                  // Fluent already fades the entire route; keep overshoot out of opacity.
                  transitionCurve: Curves.linear,
                  additionalOffset: 0,
                  transitionBuilder: (context, animation, placement, child) =>
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _DownloadTransition(
                          animation: animation,
                          alignment: widget.compact
                              ? Alignment.topLeft
                              : Alignment.topRight,
                          child: child,
                        ),
                      ),
                  builder: (_) => _DownloadList(
                    onBeforeLocalPlay: () {
                      if (_controller.isAttached && _controller.isOpen) {
                        _controller.forceClose();
                      }
                    },
                  ),
                ),
              ),
              Positioned(
                right: widget.compact ? -6 : 2,
                top: widget.compact ? -6 : 3,
                child: const IgnorePointer(child: _DownloadCount()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DownloadTransition extends StatefulWidget {
  const _DownloadTransition({
    required this.animation,
    required this.alignment,
    required this.child,
  });

  final Animation<double> animation;
  final Alignment alignment;
  final Widget child;

  @override
  State<_DownloadTransition> createState() => _DownloadTransitionState();
}

class _DownloadTransitionState extends State<_DownloadTransition> {
  static final _scale = Tween<double>(
    begin: .8,
    end: 1,
  ).chain(CurveTween(curve: const Cubic(.22, .85, .35, 1.22)));

  // Freeze the last visible scale even when dismissed halfway through opening.
  double _lastScale = .8;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: widget.animation,
      child: widget.child,
      builder: (context, child) {
        if (widget.animation.status != AnimationStatus.reverse &&
            widget.animation.status != AnimationStatus.dismissed) {
          _lastScale = _scale.evaluate(widget.animation);
        }
        return Transform.scale(
          key: const ValueKey('downloads-popover-scale'),
          alignment: widget.alignment,
          scale: _lastScale,
          child: child,
        );
      },
    );
  }
}

class _DownloadCount extends ConsumerWidget {
  const _DownloadCount();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(
      videoDownloadsProvider.select(
        (manager) => manager.tasks.where((task) => task.active).length,
      ),
    );
    if (count == 0) return const SizedBox.shrink();
    final accentColor = FluentTheme.of(context).accentColor;
    return Container(
      key: const ValueKey('downloads-badge'),
      width: 16,
      height: 16,
      decoration: BoxDecoration(color: accentColor, shape: BoxShape.circle),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$count',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _DownloadList extends ConsumerStatefulWidget {
  const _DownloadList({required this.onBeforeLocalPlay});

  /// Closes the flyout route before pushing the local player.
  ///
  /// The player restores its own window geometry on open, which fires
  /// `didChangeMetrics`; an open [FlyoutController] reacts by calling
  /// `maybePop()`, which would pop the freshly pushed player route instead of
  /// the flyout.
  final VoidCallback onBeforeLocalPlay;

  @override
  ConsumerState<_DownloadList> createState() => _DownloadListState();
}

class _DownloadListState extends ConsumerState<_DownloadList> {
  bool _completed = false;
  bool _selecting = false;
  bool _confirming = false;
  final _selection = <VideoTask>{};

  void _endSelection() {
    _selection.clear();
    _selecting = false;
    _confirming = false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final window = MediaQuery.sizeOf(context);
    final all = ref.watch(videoDownloadsProvider).tasks;
    final selected = _selection.intersection(all.toSet());
    final allChecked = all.isNotEmpty && selected.length == all.length;
    final tasks = all
        .where((task) => (task.status == VideoStatus.completed) == _completed)
        .toList();
    final glass = OverlayGlass.of(context);
    Widget surface(Widget child) => glass
        ? PopoverGlass(
            radius: 12,
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          )
        : FlyoutContent(
            padding: const EdgeInsets.all(16),
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: child,
          );
    return surface(
      SizedBox(
        width: math.min(384, window.width * .8),
        height: math.min(410, window.height * .73),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.videoDownloadTasks,
                    style: theme.typography.subtitle,
                  ),
                ),
                if (_selecting || all.isNotEmpty)
                  AppHyperlinkButton(
                    key: const ValueKey('downloads-select'),
                    onPressed: () => setState(() {
                      if (_selecting) {
                        _endSelection();
                      } else {
                        _selecting = true;
                      }
                    }),
                    child: Text(
                      _selecting ? l10n.commonCancel : l10n.videoDownloadSelect,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  key: const ValueKey('downloads-active'),
                  child: AppToggleButton(
                    checked: !_completed,
                    onChanged: (_) => setState(() => _completed = false),
                    child: Text(l10n.videoDownloadActive),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  key: const ValueKey('downloads-completed'),
                  child: AppToggleButton(
                    checked: _completed,
                    onChanged: (_) => setState(() => _completed = true),
                    child: Text(l10n.videoDownloadCompleted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: tasks.isEmpty
                  ? Center(
                      child: Text(
                        _completed
                            ? l10n.videoDownloadEmptyCompleted
                            : l10n.videoDownloadEmpty,
                      ),
                    )
                  : ListView.separated(
                      key: PageStorageKey(_completed),
                      itemCount: tasks.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, index) => _DownloadRow(
                        task: tasks[index],
                        index: index,
                        selecting: _selecting,
                        checked: selected.contains(tasks[index]),
                        onBeforeLocalPlay: widget.onBeforeLocalPlay,
                        onCheck: () => setState(() {
                          _confirming = false;
                          final task = tasks[index];
                          if (!_selection.remove(task)) _selection.add(task);
                        }),
                      ),
                    ),
            ),
            if (_selecting) ...[
              const Divider(),
              if (_confirming)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    l10n.videoDownloadRemoveHint,
                    style: theme.typography.caption,
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      key: const ValueKey('downloads-select-all'),
                      onPressed: all.isEmpty
                          ? null
                          : () => setState(() {
                              _confirming = false;
                              _selection.clear();
                              if (!allChecked) _selection.addAll(all);
                            }),
                      child: Text(
                        allChecked
                            ? l10n.videoDownloadUnselect
                            : l10n.videoDownloadSelectAll,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    key: ValueKey(
                      _confirming ? 'downloads-confirm' : 'downloads-delete',
                    ),
                    child: AppFilledButton(
                      onPressed: selected.isEmpty
                          ? null
                          : () {
                              if (!_confirming) {
                                setState(() => _confirming = true);
                                return;
                              }
                              ref
                                  .read(videoDownloadsProvider)
                                  .removeAll(selected);
                              setState(_endSelection);
                            },
                      child: Text(
                        '${_confirming ? l10n.videoDownloadConfirm : l10n.commonDelete} (${selected.length})',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DownloadRow extends ConsumerStatefulWidget {
  const _DownloadRow({
    required this.task,
    required this.index,
    required this.selecting,
    required this.checked,
    required this.onCheck,
    required this.onBeforeLocalPlay,
  });
  final int index;
  final bool selecting;
  final bool checked;
  final VoidCallback onCheck;
  final VoidCallback onBeforeLocalPlay;
  final VideoTask task;

  @override
  ConsumerState<_DownloadRow> createState() => _DownloadRowState();
}

class _DownloadRowState extends ConsumerState<_DownloadRow> {
  bool _hovered = false;

  VideoTask get task => widget.task;
  int get index => widget.index;
  bool get selecting => widget.selecting;
  bool get checked => widget.checked;
  VoidCallback get onCheck => widget.onCheck;

  void _playLocal(BuildContext context, PosterOrigin? origin) {
    final router = GoRouter.of(context);
    widget.onBeforeLocalPlay();
    final query = <String, String>{
      'path': task.path,
      'item_guid': task.itemGuid,
      'media_guid': task.mediaGuid,
      if (task.posterFile != null) 'poster': task.posterFile!,
      if (task.danmakuFile != null) 'danmaku': task.danmakuFile!,
      if (task.danmakuRequestJson != null) 'request': task.danmakuRequestJson!,
    };
    router.push(
      Uri(path: '/player/local', queryParameters: query).toString(),
      extra: origin,
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    var deleteFiles = false;
    final confirmed = await showAppDialog<bool>(
      context: context,
      type: AppDialogType.danger,
      title: l10n.videoDownloadDeleteTitle,
      content: StatefulBuilder(
        builder: (context, setDialogState) {
          final typography = FluentTheme.of(context).typography;
          void toggle() => setDialogState(() => deleteFiles = !deleteFiles);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.videoDownloadDeleteBody(task.title)),
              const SizedBox(height: 16),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: toggle,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        key: const ValueKey('downloads-delete-files'),
                        checked: deleteFiles,
                        onChanged: (value) =>
                            setDialogState(() => deleteFiles = value ?? false),
                      ),
                      const SizedBox(width: 8),
                      Text(l10n.videoDownloadDeleteFiles),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 28),
                child: Text(
                  l10n.videoDownloadDeleteFilesHint,
                  style: typography.caption,
                ),
              ),
            ],
          );
        },
      ),
      secondaryButtonText: l10n.commonCancel,
      secondaryResult: false,
      primaryButtonText: l10n.commonDelete,
      primaryButtonType: AppDialogButtonType.danger,
      primaryResult: true,
      autoDismiss: true,
    );
    if (confirmed != true || !context.mounted) return;
    ref.read(videoDownloadsProvider).remove(task, deleteFiles: deleteFiles);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = FluentTheme.of(context).typography;
    final progress = task.total > 0
        ? (task.received * 100 / task.total).clamp(0.0, 100.0)
        : null;
    final bytes = FileUtils.formatFileSize(task.received);
    final paused = task.status == VideoStatus.paused;
    final state = switch (task.status) {
      VideoStatus.paused => l10n.videoDownloadPaused,
      VideoStatus.preparing => l10n.videoDownloadPreparing,
      VideoStatus.waitingForTranscode => l10n.videoDownloadWaitingForTranscode,
      VideoStatus.transcoding => l10n.videoDownloadTranscoding(
        (task.transcodePercent ?? 0).floor(),
      ),
      VideoStatus.downloading => '${FileUtils.formatFileSize(task.speed)}/s',
      VideoStatus.completed => bytes,
      VideoStatus.failed => l10n.videoDownloadFailed,
      VideoStatus.cancelled => l10n.videoDownloadCancelled,
    };
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            if (selecting) ...[
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Checkbox(
                  key: ValueKey('downloads-check-$index'),
                  checked: checked,
                  onChanged: (_) => onCheck(),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Tooltip(
              message: task.path,
              child: DownloadListPoster(
                localPosterPath: task.posterFile,
                remotePosterPath: task.posterPath,
                quality: task.quality,
                semanticLabel: task.title,
                showHoverOverlay: _hovered,
                onPlayTap: task.status == VideoStatus.completed
                    ? (origin) => _playLocal(context, origin)
                    : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyStrong,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${task.quality}  ·  $state',
                    key: ValueKey('downloads-status-$index'),
                    style: text.caption,
                  ),
                  if (task.active || paused) ...[
                    const SizedBox(height: 6),
                    // This bar measures downloaded bytes, not transcoding.
                    ProgressBar(
                      key: ValueKey('downloads-progress-$index'),
                      value: paused ? progress ?? 0 : progress,
                    ),
                    if (task.status == VideoStatus.downloading || paused)
                      Text(
                        progress == null
                            ? bytes
                            : '$bytes / ${FileUtils.formatFileSize(task.total)}  ·  ${progress.toStringAsFixed(1)}%',
                        style: text.caption,
                      ),
                  ],
                  if (task.status == VideoStatus.completed)
                    Tooltip(
                      message: task.path,
                      child: Text(
                        task.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.caption,
                      ),
                    ),
                ],
              ),
            ),
            if (!selecting) ...[
              const SizedBox(width: 8),
              if (task.active || paused)
                Tooltip(
                  message: paused ? l10n.videoDownloadResume : l10n.playerPause,
                  key: ValueKey(
                    'downloads-${paused ? 'resume' : 'pause'}-$index',
                  ),
                  child: AppIconButton(
                    icon: paused
                        ? Builder(
                            builder: (context) {
                              final color = IconTheme.of(context).color;
                              return SvgPicture.asset(
                                'assets/images/play.svg',
                                width: 14,
                                height: 14,
                                colorFilter: color == null
                                    ? null
                                    : ColorFilter.mode(color, BlendMode.srcIn),
                              );
                            },
                          )
                        : const Icon(FluentIcons.pause, size: 14),
                    onPressed: () {
                      final manager = ref.read(videoDownloadsProvider);
                      if (paused) {
                        manager.resume(task);
                      } else {
                        manager.pause(task);
                      }
                    },
                  ),
                ),
              Tooltip(
                message: l10n.videoDownloadRemove,
                child: AppIconButton(
                  key: ValueKey('downloads-delete-$index'),
                  icon: const Icon(FluentIcons.delete, size: 14),
                  onPressed: () => _confirmDelete(context, ref),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
