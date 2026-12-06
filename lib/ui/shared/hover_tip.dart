import 'package:fluent_ui/fluent_ui.dart';

import 'tip_box.dart';

/// 圆形 “?” 悬浮提示图标，复刻 KMP 版 HoverTip。
/// 悬停时在上方弹出提示文本（无需点击，鼠标移开即消失）。
class HoverTip extends StatelessWidget {
  const HoverTip({
    super.key,
    this.tipText,
    this.richMessage,
    this.maxWidth = 300,
  }) : assert(tipText != null || richMessage != null);

  final String? tipText;

  /// 富文本提示内容（如含可点击链接）；提供时优先于 [tipText]。
  final InlineSpan? richMessage;

  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final textColor = theme.typography.body?.color ?? Colors.white;
    final captionColor = theme.typography.caption?.color ?? textColor;

    return TipBox(
      message: tipText ?? '',
      richMessage: richMessage,
      maxWidth: maxWidth,
      // 触发控件是 12px 的小圆点（命中区 20px），间距按圆心计算即可避开控件本身。
      verticalOffset: 14,
      // 可见圆点仍是 12px，但命中区扩到 20px，避免鼠标必须精确压在圆点上。
      child: SizedBox(
        width: 20,
        height: 20,
        child: Center(
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: textColor.withValues(alpha: 0.25)),
            ),
            child: Center(
              child: Padding(
                // 让问号视觉重心在圆心；默认基线居中会导致它略微偏上。
                padding: const EdgeInsets.only(top: 1),
                child: Text(
                  '?',
                  style: theme.typography.caption?.copyWith(
                    fontSize: 8,
                    height: 1,
                    color: captionColor,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}