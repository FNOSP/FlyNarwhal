import 'package:fly_narwhal/ui/features/login/widgets/login_glass.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

void main() {
  group('loginGlassQuality', () {
    test('resolves to standard on Windows and premium elsewhere', () {
      expect(loginGlassQuality(isWindows: true), GlassQuality.standard);
      expect(loginGlassQuality(isWindows: false), GlassQuality.premium);
    });

    testWidgets('standard login layer skips the premium LiquidGlassLayer',
        (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: LoginGlassTheme(
            child: AdaptiveLiquidGlassLayer(
              quality: loginGlassQuality(isWindows: true),
              settings: loginCardGlassSettings,
              child: const SizedBox(width: 420, height: 480),
            ),
          ),
        ),
      );

      expect(find.byType(AdaptiveLiquidGlassLayer), findsOneWidget);
      expect(find.byType(LiquidGlassLayer), findsNothing);
      expect(
        tester
            .widget<AdaptiveLiquidGlassLayer>(
              find.byType(AdaptiveLiquidGlassLayer),
            )
            .quality,
        GlassQuality.standard,
      );
    });
  });
}
