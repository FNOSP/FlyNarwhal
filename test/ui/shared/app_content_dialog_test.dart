import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/shared/app_button.dart';
import 'package:fly_narwhal/ui/shared/dialogs/app_dialog.dart';

const _primary = ValueKey('app-dialog-primary');
const _secondary = ValueKey('app-dialog-secondary');
const _tertiary = ValueKey('app-dialog-tertiary');
const _close = ValueKey('app-dialog-close');

Future<void> _show(
  WidgetTester tester,
  Widget dialog, {
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    FluentApp(
      theme: FluentThemeData(brightness: brightness),
      home: Builder(
        builder: (context) => Button(
          child: const Text('Open'),
          onPressed: () =>
              showDialog<void>(context: context, builder: (_) => dialog),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders arbitrary list content and action leading', (
    tester,
  ) async {
    await _show(
      tester,
      AppContentDialog<void>(
        title: 'Files',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final name in ['alpha', 'beta', 'gamma']) Text(name),
          ],
        ),
        actionLeading: const Text('Selected: 3'),
        primaryButtonText: 'Save',
        onPrimaryPressed: () {},
      ),
    );
    for (final text in [
      'Files',
      'alpha',
      'beta',
      'gamma',
      'Selected: 3',
      'Save',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('each action can be disabled and enabled independently', (
    tester,
  ) async {
    final calls = <String>[];
    var enabled = false;
    late StateSetter update;
    await _show(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          update = setState;
          return AppContentDialog<void>(
            title: 'Actions',
            content: const Text('Body'),
            primaryButtonText: 'Primary',
            secondaryButtonText: 'Secondary',
            tertiaryButtonText: 'Tertiary',
            primaryEnabled: enabled,
            secondaryEnabled: enabled,
            tertiaryEnabled: enabled,
            onPrimaryPressed: () => calls.add('primary'),
            onSecondaryPressed: () => calls.add('secondary'),
            onTertiaryPressed: () => calls.add('tertiary'),
          );
        },
      ),
    );
    expect(
      tester.widget<AppFilledButton>(find.byKey(_primary).first).onPressed,
      isNull,
    );
    final primaryStyle = tester
        .widget<AppFilledButton>(find.byKey(_primary).first)
        .style!;
    expect(
      primaryStyle.backgroundColor!.resolve({WidgetState.disabled}),
      isNot(appDialogPrimaryColor),
    );
    expect(tester.widget<AppButton>(find.byKey(_secondary)).onPressed, isNull);
    expect(tester.widget<AppButton>(find.byKey(_tertiary)).onPressed, isNull);
    for (final key in [_primary, _secondary, _tertiary]) {
      await tester.tap(find.byKey(key).first);
    }
    expect(calls, isEmpty);
    update(() => enabled = true);
    await tester.pumpAndSettle();
    expect(
      tester.widget<AppFilledButton>(find.byKey(_primary).first).onPressed,
      isNotNull,
    );
    expect(
      tester.widget<AppButton>(find.byKey(_secondary)).onPressed,
      isNotNull,
    );
    expect(
      tester.widget<AppButton>(find.byKey(_tertiary)).onPressed,
      isNotNull,
    );
    for (final key in [_primary, _secondary, _tertiary]) {
      await tester.tap(find.byKey(key).first);
      await tester.pumpAndSettle();
      expect(find.text('Actions'), findsOneWidget);
    }
    expect(calls, ['primary', 'secondary', 'tertiary']);
  });

  for (final entry in {
    _primary: 'primary',
    _secondary: 'secondary',
    _tertiary: 'tertiary',
  }.entries) {
    testWidgets(
      'autoDismiss waits for ${entry.value} callback and returns its result',
      (tester) async {
        final gate = Completer<void>();
        String? result;
        var called = false;
        Future<void> callback() async {
          called = true;
          await gate.future;
        }

        await tester.pumpWidget(
          FluentApp(
            home: Builder(
              builder: (context) => Button(
                child: const Text('Open'),
                onPressed: () async {
                  result = await showDialog<String>(
                    context: context,
                    builder: (_) => AppContentDialog<String>(
                      title: 'Async',
                      content: const Text('Body'),
                      autoDismiss: true,
                      primaryButtonText: 'Primary',
                      secondaryButtonText: 'Secondary',
                      tertiaryButtonText: 'Tertiary',
                      onPrimaryPressed: callback,
                      onSecondaryPressed: callback,
                      onTertiaryPressed: callback,
                      primaryResult: 'primary',
                      secondaryResult: 'secondary',
                      tertiaryResult: 'tertiary',
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(entry.key).first);
        await tester.pump();
        expect(called, isTrue);
        expect(find.text('Async'), findsOneWidget);
        expect(result, isNull);
        gate.complete();
        await tester.pumpAndSettle();
        expect(find.text('Async'), findsNothing);
        expect(result, entry.value);
      },
    );
  }

  testWidgets('tertiary can keep an auto-dismiss dialog open', (tester) async {
    var calls = 0;
    await _show(
      tester,
      AppContentDialog<void>(
        title: 'Keep open',
        content: const Text('Body'),
        tertiaryButtonText: 'Run',
        tertiaryKeepsOpen: true,
        autoDismiss: true,
        onTertiaryPressed: () => calls++,
      ),
    );
    await tester.tap(find.byKey(_tertiary));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Keep open'), findsOneWidget);
  });

  testWidgets(
    'close can be disabled, then waits for callback before dismissal',
    (tester) async {
      final gate = Completer<void>();
      var enabled = false;
      var calls = 0;
      late StateSetter update;
      await _show(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return AppContentDialog<void>(
              title: 'Closable',
              content: const Text('Body'),
              closeEnabled: enabled,
              autoDismiss: true,
              onClose: () async {
                calls++;
                await gate.future;
              },
            );
          },
        ),
      );
      expect(
        tester.widget<AppIconButton>(find.byKey(_close).first).onPressed,
        isNull,
      );
      await tester.tap(find.byKey(_close).first);
      expect(calls, 0);
      update(() => enabled = true);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_close).first);
      await tester.pump();
      expect(calls, 1);
      expect(find.text('Closable'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Closable'), findsNothing);
    },
  );

  testWidgets('narrow dialog wraps three actions without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(380, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _show(
      tester,
      AppContentDialog<void>(
        title: 'Narrow',
        content: const Text('Body'),
        constraints: const BoxConstraints(
          minWidth: 0,
          maxWidth: 340,
          maxHeight: 600,
        ),
        primaryButtonText: 'Primary action',
        secondaryButtonText: 'Secondary action',
        tertiaryButtonText: 'Tertiary action',
        onPrimaryPressed: () {},
        onSecondaryPressed: () {},
        onTertiaryPressed: () {},
      ),
    );
    expect(
      find.descendant(
        of: find.byType(AppContentDialog<void>),
        matching: find.byType(Wrap),
      ),
      findsWidgets,
    );
    for (final key in [_primary, _secondary, _tertiary]) {
      expect(find.byKey(key).first, findsOneWidget);
      expect(
        tester.getRect(find.byKey(key).first).right,
        lessThanOrEqualTo(380),
      );
    }
    expect(tester.takeException(), isNull);
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('dialog and standalone action buttons work in $brightness', (
      tester,
    ) async {
      var filled = 0;
      var outlined = 0;
      await _show(
        tester,
        AppContentDialog<void>(
          title: 'Theme',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppDialogActionButton(
                text: 'Filled',
                filled: true,
                type: AppDialogButtonType.danger,
                onPressed: () => filled++,
              ),
              AppDialogActionButton(
                text: 'Outlined',
                onPressed: () => outlined++,
              ),
              const AppDialogActionButton(text: 'Disabled', onPressed: null),
            ],
          ),
        ),
        brightness: brightness,
      );
      final dialog = tester.widget<ContentDialog>(find.byType(ContentDialog));
      final decoration = dialog.style!.decoration as ShapeDecoration;
      expect(
        decoration.color,
        brightness == Brightness.dark
            ? appDialogDarkSurfaceColor
            : const Color(0xFFFFFFFF),
      );
      expect(
        tester
            .widget<AppButton>(
              find
                  .ancestor(
                    of: find.text('Disabled'),
                    matching: find.byType(AppButton),
                  )
                  .first,
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Filled'));
      await tester.tap(find.text('Outlined'));
      await tester.pumpAndSettle();
      expect(filled, 1);
      expect(outlined, 1);
      expect(find.text('Theme'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
