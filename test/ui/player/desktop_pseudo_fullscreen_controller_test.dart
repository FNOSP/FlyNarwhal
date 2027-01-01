import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_narwhal/ui/features/player/controllers/desktop_pseudo_fullscreen_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Windows pseudo fullscreen removes and restores native frame styles',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      const windowChannel = MethodChannel('window_manager');
      const displayChannel = MethodChannel('fly_narwhal/window_display_frame');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <String>[];
      addTearDown(() {
        messenger.setMockMethodCallHandler(windowChannel, null);
        messenger.setMockMethodCallHandler(displayChannel, null);
        debugDefaultTargetPlatformOverride = null;
      });
      messenger.setMockMethodCallHandler(windowChannel, (call) async {
        calls.add(call.method);
        switch (call.method) {
          case 'getBounds':
            return {'x': 100.0, 'y': 100.0, 'width': 960.0, 'height': 540.0};
          case 'isMaximized':
          case 'isFullScreen':
            return false;
        }
        return null;
      });
      messenger.setMockMethodCallHandler(displayChannel, (call) async {
        if (call.method == 'setWindowBorderless') {
          calls.add('borderless:${(call.arguments as Map)['borderless']}');
        } else if (call.method == 'setPseudoFullscreenDecorations') {
          calls.add('decorations:${call.arguments}');
        } else {
          calls.add(call.method);
        }
        switch (call.method) {
          case 'getCurrentDisplayFrame':
            return {'x': 0.0, 'y': 0.0, 'width': 1920.0, 'height': 1080.0};
          case 'getAllDisplays':
            return [];
        }
        return null;
      });

      final controller = DesktopPseudoFullscreenController();
      for (var cycle = 0; cycle < 2; cycle++) {
        calls.clear();
        await controller.enter();
        expect(await controller.syncState(), isTrue);
        expect(
          calls,
          containsAllInOrder([
            'setAsFrameless',
            'borderless:true',
            'getCurrentDisplayFrame',
            'setBounds',
            'decorations:true',
          ]),
        );

        calls.clear();
        await controller.exit();
        expect(await controller.syncState(), isFalse);
        expect(
          calls,
          containsAllInOrder([
            'setTitleBarStyle',
            'borderless:false',
            'decorations:false',
            'setBounds',
          ]),
        );
      }
    },
  );
}
