import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_narwhal/ui/shared/linux_window_corner_clip.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('window_manager');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  var fullscreen = false;
  var maximized = false;
  Completer<bool>? pendingFullscreen;

  setUp(() {
    fullscreen = false;
    maximized = false;
    pendingFullscreen = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'isFullScreen' => pendingFullscreen?.future ?? Future.value(fullscreen),
        'isMaximized' => maximized,
        _ => null,
      };
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> emit(String name) async {
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('onEvent', {'eventName': name}),
      ),
      (_) {},
    );
  }

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: LinuxWindowCornerClip(child: SizedBox.expand()),
      ),
    );
    await tester.pumpAndSettle();
  }

  BorderRadiusGeometry radius(WidgetTester tester) =>
      tester.widget<ClipRRect>(find.byType(ClipRRect)).borderRadius;

  testWidgets('normal window uses circular corners', (tester) async {
    await mount(tester);
    expect(radius(tester), BorderRadius.circular(8));
  });

  testWidgets('fullscreen and maximized transitions restore corners', (
    tester,
  ) async {
    await mount(tester);
    for (final events in [
      ('enter-full-screen', 'leave-full-screen'),
      ('maximize', 'unmaximize'),
    ]) {
      await emit(events.$1);
      await tester.pump();
      expect(radius(tester), BorderRadius.zero);
      await emit(events.$2);
      await tester.pump();
      expect(radius(tester), BorderRadius.circular(8));
    }
  });

  testWidgets('leaving fullscreen while maximized stays square', (
    tester,
  ) async {
    await mount(tester);
    await emit('maximize');
    await emit('enter-full-screen');
    await emit('leave-full-screen');
    await tester.pump();
    expect(radius(tester), BorderRadius.zero);
    await emit('unmaximize');
    await tester.pump();
    expect(radius(tester), BorderRadius.circular(8));
  });

  testWidgets('reads fullscreen state when mounted after startup', (
    tester,
  ) async {
    fullscreen = true;
    await mount(tester);
    expect(radius(tester), BorderRadius.zero);
  });

  testWidgets('reads maximized state when mounted after startup', (
    tester,
  ) async {
    maximized = true;
    await mount(tester);
    expect(radius(tester), BorderRadius.zero);
  });

  testWidgets('late initial query cannot overwrite native events', (
    tester,
  ) async {
    pendingFullscreen = Completer<bool>();
    await mount(tester);
    await emit('enter-full-screen');
    pendingFullscreen!.complete(false);
    await tester.pumpAndSettle();
    expect(radius(tester), BorderRadius.zero);
  });

  testWidgets('unmount removes listener and ignores pending query', (
    tester,
  ) async {
    pendingFullscreen = Completer<bool>();
    await mount(tester);
    await tester.pumpWidget(const SizedBox());
    await emit('maximize');
    pendingFullscreen!.complete(false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
