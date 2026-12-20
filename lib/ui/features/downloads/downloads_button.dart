import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/file_utils.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/video_downloads.dart';
import '../../shared/app_button.dart';
import '../../shared/overlay_glass.dart';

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
                          child: child,
                        ),
                      ),
                  builder: (_) => const _DownloadList(),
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
  const _DownloadTransition({required this.animation, required this.child});

  final Animation<double> animation;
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
          alignment: Alignment.topLeft,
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
    return Container(
      key: const ValueKey('downloads-badge'),
      width: 16,
      height: 16,
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        color: Color(0xFFE81123),
        shape: BoxShape.circle,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '$count',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            height: 1,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _DownloadList extends ConsumerStatefulWidget {
  const _DownloadList();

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
            shape: RoundedRectangleBorder(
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

class _DownloadRow extends ConsumerWidget {
  const _DownloadRow({
    required this.task,
    required this.index,
    required this.selecting,
    required this.checked,
    required this.onCheck,
  });
  final int index;
  final bool selecting;
  final bool checked;
  final VoidCallback onCheck;
  final VideoTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
      VideoStatus.downloading => '${FileUtils.formatFileSize(task.speed)}/s',
      VideoStatus.completed => bytes,
      VideoStatus.failed => l10n.videoDownloadFailed,
      VideoStatus.cancelled => l10n.videoDownloadCancelled,
    };
    return Padding(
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
                Text('${task.quality}  ·  $state', style: text.caption),
                if (task.active || paused) ...[
                  const SizedBox(height: 6),
                  ProgressBar(value: paused ? progress ?? 0 : progress),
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
                  icon: Icon(
                    paused ? FluentIcons.play : FluentIcons.pause,
                    size: 14,
                  ),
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
              message: task.active || paused
                  ? l10n.updateActionCancelDownload
                  : l10n.videoDownloadRemove,
              child: AppIconButton(
                icon: Icon(
                  task.active || paused
                      ? FluentIcons.cancel
                      : FluentIcons.clear,
                  size: 14,
                ),
                onPressed: task.active || paused
                    ? () => ref.read(videoDownloadsProvider).cancel(task)
                    : () => ref.read(videoDownloadsProvider).remove(task),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
