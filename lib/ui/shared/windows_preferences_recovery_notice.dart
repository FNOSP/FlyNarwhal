import 'package:fluent_ui/fluent_ui.dart';

/// A persistent, dismissible notice shown above the application after Windows
/// preferences recovery. It never displays configuration values.
class WindowsPreferencesRecoveryNotice extends StatelessWidget {
  const WindowsPreferencesRecoveryNotice({
    super.key,
    required this.temporary,
    required this.onDismiss,
    this.preservedPath,
    this.writeFailure = false,
  });

  final bool temporary;
  final bool writeFailure;
  final String? preservedPath;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(
        children: [
          const ModalBarrier(color: Color(0x99000000), dismissible: false),
          Center(
            child: ContentDialog(
              constraints: const BoxConstraints(maxWidth: 520),
              title: const Text('配置文件需要处理'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    writeFailure
                        ? '无法保存配置。当前更改可能不会保留，请检查配置目录权限和磁盘空间。'
                        : temporary
                        ? '无法安全读取或保存配置，本次使用临时配置。退出后新设置可能不会保留。'
                        : '检测到配置文件异常，已使用备份恢复。最近的设置可能有所回退。',
                  ),
                  if (preservedPath != null) ...[
                    const SizedBox(height: 12),
                    const Text('原配置已保留在：'),
                    SelectableText(preservedPath!),
                  ],
                ],
              ),
              actions: [
                FilledButton(onPressed: onDismiss, child: const Text('知道了')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
