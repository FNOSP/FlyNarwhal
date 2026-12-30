import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/shared/windows_preferences_recovery_notice.dart';

void main() {
  testWidgets('temporary mode warns settings may not be saved', (tester) async {
    var dismissed = false;
    await tester.pumpWidget(
      FluentApp(
        home: Stack(
          children: [
            WindowsPreferencesRecoveryNotice(
              temporary: true,
              preservedPath: r'C:\\safe\\preferences.corrupt.json',
              onDismiss: () => dismissed = true,
            ),
          ],
        ),
      ),
    );
    expect(find.textContaining('临时配置'), findsOneWidget);
    expect(find.textContaining('原配置已保留'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(dismissed, isTrue);
  });

  testWidgets('write failure is not mislabeled as temporary mode', (
    tester,
  ) async {
    await tester.pumpWidget(
      FluentApp(
        home: Stack(
          children: [
            WindowsPreferencesRecoveryNotice(
              temporary: true,
              writeFailure: true,
              onDismiss: () {},
            ),
          ],
        ),
      ),
    );
    expect(find.textContaining('无法保存配置'), findsOneWidget);
    expect(find.textContaining('本次使用临时配置'), findsNothing);
  });

  testWidgets('backup restoration reports possible rollback', (tester) async {
    await tester.pumpWidget(
      FluentApp(
        home: Stack(
          children: [
            WindowsPreferencesRecoveryNotice(
              temporary: false,
              onDismiss: () {},
            ),
          ],
        ),
      ),
    );
    expect(find.textContaining('已使用备份恢复'), findsOneWidget);
    expect(find.textContaining('最近的设置可能有所回退'), findsOneWidget);
  });
}
