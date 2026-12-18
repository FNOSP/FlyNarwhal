import 'dart:ui' show PointerDeviceKind;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart' show RendererBinding;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fly_narwhal/data/models/user_info.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/shared/metadata_dialog.dart';

import 'metadata_dialog_test.dart' as fixtures;

class _Admin extends UserInfoNotifier {
  _Admin(Ref ref)
    : super(
        ref.read(preferencesManagerProvider),
        ref.read(userRemoteDataSourceProvider),
        () async {},
      ) {
    state = AsyncValue.data(
      UserInfo(guid: 'admin', username: 'admin', isAdmin: 1),
    );
  }
}

void main() {
  testWidgets('more menu shows a hand across every metadata action', (
    tester,
  ) async {
    final controller = FlyoutController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesManagerProvider.overrideWithValue(
            fixtures.FakePreferences(),
          ),
          userInfoProvider.overrideWith(_Admin.new),
        ],
        child: FluentApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Center(
            child: Builder(
              builder: (page) => FlyoutTarget(
                controller: controller,
                child: Button(
                  onPressed: () => controller.showFlyout<void>(
                    builder: (menu) => MenuFlyout(
                      items: metadataActions(page, menu, 'fixture', 'Movie'),
                    ),
                  ),
                  child: const Text('More'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      pointer: 1,
    );
    await mouse.addPointer();
    for (final key in ['manual-match', 'metadata-refresh', 'metadata-edit']) {
      final rect = tester.getRect(find.byKey(ValueKey('$key-fixture')));
      for (final x in [rect.left + 16, rect.center.dx, rect.right - 8]) {
        await mouse.moveTo(Offset(x, rect.center.dy));
        await tester.pumpAndSettle();
        expect(
          tester.binding.mouseTracker.debugDeviceActiveCursor(1),
          SystemMouseCursors.click,
          reason: '$key at $x',
        );
      }
    }
    await mouse.removePointer();
    controller.close();
    await tester.pumpAndSettle();
  });
  testWidgets('metadata mouse cursors and hover visibility', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final source = fixtures.FakeMetadataSource();
    source.values['air_date'] = '2009-12-23';
    source.values['content_rating'] = 'PG';
    source.values['content_rating_opts'] = ['PG'];
    source.values['job_types_opts'] = ['Actor'];
    source.values['credits'] = [
      {
        'name': 'Alice',
        'person_guid': 'a',
        'job': 'Actor',
        'role': 'Hero',
        'order': 0,
      },
    ];
    await tester.pumpWidget(fixtures.QaApp(source: source));
    await tester.tap(find.byKey(const ValueKey('qa-edit')));
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      pointer: 1,
    );
    await mouse.addPointer(location: Offset.zero);
    Future<MouseCursor?> cursor(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(target));
      await tester.pumpAndSettle();
      return RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
    }

    Future<void> check(String name, Finder finder) async {
      final actual = await cursor(finder);
      expect(actual, SystemMouseCursors.click, reason: name);
    }

    final title = find.byKey(const ValueKey('metadata-title'));
    expect(await cursor(title), SystemMouseCursors.text);
    expect(find.byKey(const ValueKey('metadata-clear-title')), findsOneWidget);
    await check(
      'title clear',
      find.byKey(const ValueKey('metadata-clear-title')),
    );
    await tester.tap(title);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('metadata-clear-title')), findsOneWidget);
    await check(
      'title lock',
      find.byKey(const ValueKey('metadata-lock-title')),
    );
    await tester.tap(find.byKey(const ValueKey('metadata-lock-title')));
    FocusManager.instance.primaryFocus?.unfocus();
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('metadata-clear-title')), findsNothing);
    final date = find.byKey(const ValueKey('metadata-air_date'));
    await check('date', date);
    await check(
      'date clear',
      find.byKey(const ValueKey('metadata-clear-air_date')),
    );
    await check(
      'selector',
      find.byKey(const ValueKey('metadata-select-content_rating')),
    );
    await check(
      'selector clear',
      find.byKey(const ValueKey('metadata-clear-content_rating')),
    );
    await check('credit edit', find.byKey(const ValueKey('credit-edit-0')));
    await check('credit delete', find.byKey(const ValueKey('credit-delete-0')));
    await check('lock all', find.byKey(const ValueKey('metadata-lock-all')));
    await check('cancel', find.text('Cancel').last);
    await check('confirm', find.text('OK').last);
    await mouse.removePointer();
  });
}
