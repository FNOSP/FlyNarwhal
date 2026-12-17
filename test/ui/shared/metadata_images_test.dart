import 'package:fly_narwhal/ui/shared/metadata_icon.dart';

import 'dart:ui' show PointerDeviceKind;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/core/network/api_result.dart';
import 'package:fly_narwhal/data/datasources/remote/metadata_image_remote_data_source.dart';
import 'package:fly_narwhal/data/storage/preferences_manager.dart';
import 'package:fly_narwhal/l10n/generated/app_localizations.dart';
import 'package:fly_narwhal/providers/metadata_image_providers.dart';
import 'package:fly_narwhal/providers/providers.dart';
import 'package:fly_narwhal/ui/shared/dialogs/app_dialog.dart';
import 'package:fly_narwhal/ui/shared/metadata_images.dart';

class _Preferences implements PreferencesManager {
  @override
  String? getBaseUrl() => null;
  @override
  String? getToken() => null;
  @override
  String? getCookie() => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Images implements MetadataImageRemoteDataSource {
  int screenshots = 0;
  String? searchedCategory;
  String? searchedType;

  @override
  Future<ApiResult<List<MetadataImageResult>>> search({
    required String guid,
    required String category,
    required String photoType,
  }) async {
    searchedCategory = category;
    searchedType = photoType;
    return const Success([
      MetadataImageResult(filename: '', hashPath: '/selected'),
    ]);
  }

  @override
  Future<ApiResult<MetadataImageResult>> screenshot(String guid) async {
    screenshots++;
    return const Success(
      MetadataImageResult(filename: '', hashPath: '/poster-generated'),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app({
  required Map<String, dynamic> values,
  required void Function(String, Object?) onChanged,
  String type = 'Movie',
  bool disabled = false,
  double width = 500,
  List<String> fields = const ['posters'],
  _Images? images,
  Locale locale = const Locale('en'),
}) => ProviderScope(
  overrides: [
    preferencesManagerProvider.overrideWithValue(_Preferences()),
    if (images != null)
      metadataImageRemoteDataSourceProvider.overrideWithValue(images),
  ],
  child: FluentApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: locale,
    home: Center(
      child: SizedBox(
        width: width,
        child: MetadataImages(
          values: values,
          fields: fields,
          onChanged: onChanged,
          disabled: disabled,
          guid: 'test',
          type: type,
        ),
      ),
    ),
  ),
);

Future<TestGesture> _hover(WidgetTester tester, String field) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.addPointer(
    location: tester.getCenter(find.byKey(ValueKey('metadata-image-$field'))),
  );
  await tester.pumpAndSettle();
  return gesture;
}

void main() {
  testWidgets('lock uses primary blue, toggles, and respects disabled', (
    tester,
  ) async {
    final changes = <String, Object?>{};
    await tester.pumpWidget(
      _app(
        values: const {'posters': '', 'posters_locked': true},
        onChanged: (k, v) => changes[k] = v,
      ),
    );
    final icon = tester.widget<MetadataIcon>(
      find.byWidgetPredicate(
        (w) => w is MetadataIcon && w.icon == FluentIcons.lock,
      ),
    );
    expect(icon.color, appDialogPrimaryColor);
    await tester.tap(find.byKey(const ValueKey('metadata-lock-posters')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(changes['posters_locked'], false);
    changes.clear();
    await tester.pumpWidget(
      _app(
        values: const {'posters': '', 'posters_locked': true},
        disabled: true,
        onChanged: (k, v) => changes[k] = v,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('metadata-lock-posters')));
    expect(changes, isEmpty);
  });

  testWidgets('actions appear on hover with tooltips and hide on exit', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        values: const {'posters': '', 'is_official': false},
        onChanged: (_, _) {},
      ),
    );
    final action = find.byKey(const ValueKey('metadata-upload-posters'));
    final opacity = find
        .ancestor(of: action, matching: find.byType(AnimatedOpacity))
        .first;
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    final mouse = await _hover(tester, 'posters');
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    expect(
      find.ancestor(of: action, matching: find.byType(Tooltip)),
      findsOneWidget,
    );
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('metadata-delete-posters')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('metadata-search-posters')),
          )
          .onPressed,
      isNull,
    );
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    await mouse.removePointer();
  });

  testWidgets('hover guides describe per-field crop ratios', (tester) async {
    await tester.pumpWidget(
      _app(
        values: const {},
        fields: const ['posters', 'backdrops', 'logos'],
        locale: const Locale('zh'),
        width: 674,
        onChanged: (_, _) {},
      ),
    );
    for (final entry in {
      'posters': '2:3 / 16:9',
      'backdrops': '16:9',
      'logos': '16:9 / 不限制',
    }.entries) {
      final mouse = await _hover(tester, entry.key);
      final guide = find.text(
        '支持 JPG、JPEG、PNG、\nWEBP 格式，大小 ≤ 5MB，\n宽高比 ${entry.value}',
      );
      expect(guide, findsOneWidget);
      expect(tester.widget<Text>(guide).style?.fontSize, 12);
      await mouse.removePointer();
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(
      _app(
        values: const {},
        type: 'Episode',
        locale: const Locale('zh'),
        onChanged: (_, _) {},
      ),
    );
    expect(
      find.text('支持 JPG、JPEG、PNG、\nWEBP 格式，大小 ≤ 5MB，\n宽高比 16:9'),
      findsOneWidget,
    );
  });

  testWidgets(
    'enabled controls use click cursor but disabled controls do not',
    (tester) async {
      await tester.pumpWidget(
        _app(values: const {'posters': ''}, onChanged: (_, _) {}),
      );
      final mouse = await _hover(tester, 'posters');
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('metadata-upload-posters'))),
      );
      await tester.pumpAndSettle();
      expect(
        tester.binding.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.click,
      );
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('metadata-delete-posters'))),
      );
      await tester.pumpAndSettle();
      expect(
        tester.binding.mouseTracker.debugDeviceActiveCursor(1),
        isNot(SystemMouseCursors.click),
      );
      await mouse.moveTo(
        tester.getCenter(find.byKey(const ValueKey('metadata-lock-posters'))),
      );
      await tester.pumpAndSettle();
      expect(
        tester.binding.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.click,
      );
      await mouse.removePointer();
    },
  );

  testWidgets('keyboard focus reveals actions and activates remove', (
    tester,
  ) async {
    final changes = <String, Object?>{};
    await tester.pumpWidget(
      _app(
        values: const {'posters': '/old'},
        onChanged: (k, v) => changes[k] = v,
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final action = find.byKey(const ValueKey('metadata-delete-posters'));
    final opacity = find
        .ancestor(of: action, matching: find.byType(AnimatedOpacity))
        .first;
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(changes['posters'], '');
    expect(changes['posters_locked'], true);
  });

  testWidgets('episode search selects a still and locks the image', (
    tester,
  ) async {
    final images = _Images();
    final changes = <String, Object?>{};
    await tester.pumpWidget(
      _app(
        values: const {'posters': '', 'is_official': true},
        type: 'Episode',
        images: images,
        onChanged: (k, v) => changes[k] = v,
      ),
    );
    final mouse = await _hover(tester, 'posters');
    await tester.tap(find.byKey(const ValueKey('metadata-search-posters')));
    await tester.pumpAndSettle();
    expect(images.searchedCategory, 'episode');
    expect(images.searchedType, 'stills');
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('metadata-choice-stills-0'))),
    );
    await tester.pumpAndSettle();
    expect(
      tester.binding.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.click,
    );
    await tester.tap(find.byKey(const ValueKey('metadata-choice-stills-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    expect(changes['posters'], '/selected');
    expect(changes['posters_locked'], true);
    await mouse.removePointer();
  });

  testWidgets('folder remove and reset restore original poster list', (
    tester,
  ) async {
    final values = <String, dynamic>{
      'posters': '',
      'poster_type': 0,
      'poster_list': <String>['a', 'b'],
    };
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _app(
          values: values,
          type: 'Directory',
          onChanged: (k, v) => setState(() => values[k] = v),
        ),
      ),
    );
    final mouse = await _hover(tester, 'posters');
    final reset = find.byKey(const ValueKey('metadata-refresh-posters'));
    expect(tester.widget<IconButton>(reset).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('metadata-delete-posters')));
    await tester.pumpAndSettle();
    expect(values['poster_list'], isEmpty);
    expect(values['poster_type'], 1);
    expect(values['posters_locked'], true);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(values['poster_type'], 0);
    expect(values['poster_list'], ['a', 'b']);
    expect(tester.widget<IconButton>(reset).onPressed, isNull);
    await mouse.removePointer();
  });

  testWidgets(
    'video reset requests screenshot once and disables reset for it',
    (tester) async {
      final images = _Images();
      final values = <String, dynamic>{'posters': '/old'};
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _app(
            values: values,
            type: 'Video',
            images: images,
            onChanged: (k, v) => setState(() => values[k] = v),
          ),
        ),
      );
      final mouse = await _hover(tester, 'posters');
      final reset = find.byKey(const ValueKey('metadata-refresh-posters'));
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(images.screenshots, 1);
      expect(values['posters'], '/poster-generated');
      expect(values['posters_locked'], true);
      expect(tester.widget<IconButton>(reset).onPressed, isNull);
      await mouse.removePointer();
    },
  );

  testWidgets('cards use three, two and one columns at available widths', (
    tester,
  ) async {
    for (final entry in {600.0: 3, 320.0: 2, 240.0: 1}.entries) {
      await tester.pumpWidget(
        _app(
          values: const {},
          fields: const ['posters', 'backdrops', 'logos'],
          width: entry.key,
          onChanged: (_, _) {},
        ),
      );
      final first = tester.getTopLeft(
        find.byKey(const ValueKey('metadata-image-posters')),
      );
      final second = tester.getTopLeft(
        find.byKey(const ValueKey('metadata-image-backdrops')),
      );
      final third = tester.getTopLeft(
        find.byKey(const ValueKey('metadata-image-logos')),
      );
      expect(second.dy == first.dy, entry.value > 1);
      expect(third.dy == first.dy, entry.value == 3);
      expect(tester.takeException(), isNull);
    }
  });
}
