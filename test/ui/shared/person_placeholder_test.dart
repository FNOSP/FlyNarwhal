import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/ui/shared/person_placeholder.dart';

Future<void> _pumpPlaceholder(
  WidgetTester tester, {
  required Brightness brightness,
}) async {
  await tester.pumpWidget(
    FluentApp(
      theme: FluentThemeData(brightness: brightness),
      home: const Center(child: PersonPlaceholder(iconSize: 34)),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('light theme uses the Web light surface and silhouette', (
    tester,
  ) async {
    await _pumpPlaceholder(tester, brightness: Brightness.light);

    final box = tester.widget<ColoredBox>(
      find.descendant(
        of: find.byType(PersonPlaceholder),
        matching: find.byType(ColoredBox),
      ),
    );
    expect(box.color, const Color(0xFFE5E6E6));

    final image = tester.widget<Image>(find.byType(Image));
    expect(
      (image.image as AssetImage).assetName,
      'assets/images/person_placeholder_light.png',
    );
  });

  testWidgets('dark theme uses the Web dark surface and silhouette', (
    tester,
  ) async {
    await _pumpPlaceholder(tester, brightness: Brightness.dark);

    final box = tester.widget<ColoredBox>(
      find.descendant(
        of: find.byType(PersonPlaceholder),
        matching: find.byType(ColoredBox),
      ),
    );
    expect(box.color, const Color(0xCC202021));

    final image = tester.widget<Image>(find.byType(Image));
    expect(
      (image.image as AssetImage).assetName,
      'assets/images/person_placeholder_dark.png',
    );
  });
}
