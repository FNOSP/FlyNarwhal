import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/shared/metadata_images.dart';

void main() {
  testWidgets('image lock reports changes and respects disabled state', (
    tester,
  ) async {
    final changes = <String, Object?>{};
    Widget build(bool disabled) => ProviderScope(
      child: FluentApp(
        home: Center(
          child: SizedBox(
            width: 500,
            child: MetadataImages(
              values: const {'posters': '', 'posters_locked': false},
              fields: const ['posters'],
              onChanged: (field, value) => changes[field] = value,
              disabled: disabled,
              guid: 'test',
              type: 'Movie',
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(build(false));
    await tester.tap(find.byIcon(FluentIcons.unlock));
    expect(changes['posters_locked'], true);
    changes.clear();
    await tester.pumpWidget(build(true));
    await tester.tap(find.byIcon(FluentIcons.unlock));
    expect(changes, isEmpty);
    await tester.pump(const Duration(milliseconds: 200));
  });
}
