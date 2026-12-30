import 'package:fluent_ui/fluent_ui.dart';

/// Minimal Windows startup UI. It deliberately has no configuration, logging,
/// providers or application-localization dependencies, so it can also be shown
/// when one of those services cannot initialize.
class WindowsStartupScreen extends StatelessWidget {
  const WindowsStartupScreen({super.key, this.failed = false});

  final bool failed;

  @override
  Widget build(BuildContext context) {
    return FluentApp(
      title: '飞鲸影视',
      home: ScaffoldPage(
        content: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!failed) const ProgressRing(),
              if (!failed) const SizedBox(height: 16),
              Text(failed ? '飞鲸影视启动失败' : '飞鲸影视正在启动…'),
              if (failed) ...[
                const SizedBox(height: 12),
                const Text('请关闭窗口后重试。如果问题仍然存在，请联系技术支持。'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
