import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import '../../../shared/common/app_loading_progress_ring.dart';

/// Shows a non-blocking spinner when an active STRM clock stops advancing.
/// Mount only during playback: mpv may report buffering=false during a stall.
class StrmStallIndicator extends StatefulWidget {
  /// Creates a stall indicator for the current playback position.
  const StrmStallIndicator({super.key, required this.positionMs});

  /// Current media position in milliseconds.
  final int positionMs;

  @override
  State<StrmStallIndicator> createState() => _StrmStallIndicatorState();
}

class _StrmStallIndicatorState extends State<StrmStallIndicator> {
  Timer? _timer;
  bool _stalled = false;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(StrmStallIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.positionMs != widget.positionMs) _arm();
  }

  void _arm() {
    _timer?.cancel();
    _stalled = false;
    _timer = Timer(const Duration(seconds: 3), () {
      setState(() => _stalled = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _stalled
      ? const IgnorePointer(child: Center(child: AppLoadingProgressRing()))
      : const SizedBox.shrink();
}
