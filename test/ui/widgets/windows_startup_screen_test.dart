import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/shared/windows_startup_screen.dart';

void main() {
  testWidgets('startup screen displays a progress indicator', (tester) async {
    await tester.pumpWidget(const WindowsStartupScreen());
    expect(find.text('飞鲸影视正在启动…'), findsOneWidget);
    expect(find.byType(ProgressRing), findsOneWidget);
  });

  testWidgets('startup failure screen explains how to proceed', (tester) async {
    await tester.pumpWidget(const WindowsStartupScreen(failed: true));
    expect(find.text('飞鲸影视启动失败'), findsOneWidget);
    expect(find.textContaining('请关闭窗口后重试'), findsOneWidget);
    expect(find.byType(ProgressRing), findsNothing);
  });
}
