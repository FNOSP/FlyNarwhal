import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:fly_narwhal/core/config/native_composition_config.dart';
import 'package:fly_narwhal/ui/features/player/services/native_composition_options.dart';

void main() {
  group('optionsForNativeCompositionMode', () {
    test('off stays on the texture path', () {
      final options = optionsForNativeCompositionMode(
        NativeCompositionMode.off,
      );
      expect(options.presentation, NativeCompositionPresentation.textureOnly);
      expect(options.allowGpuRendererRetry, isFalse);
    });

    test('probe prefers native without fallback so failures surface', () {
      final options = optionsForNativeCompositionMode(
        NativeCompositionMode.probe,
      );
      expect(
        options.presentation,
        NativeCompositionPresentation.nativePreferred,
      );
      expect(options.renderer, NativeCompositionRenderer.gpuNext);
      expect(options.graphics, NativeCompositionGraphics.openGL);
      expect(options.allowTextureFallback, isFalse);
      expect(options.allowGpuRendererRetry, isFalse);
    });

    test('auto enables fallback and a GPU renderer retry', () {
      final options = optionsForNativeCompositionMode(
        NativeCompositionMode.auto,
      );
      expect(options.presentation, NativeCompositionPresentation.auto);
      expect(options.renderer, NativeCompositionRenderer.auto);
      expect(options.graphics, NativeCompositionGraphics.openGL);
      expect(options.allowTextureFallback, isTrue);
      expect(options.allowGpuRendererRetry, isTrue);
    });

    test('wire map carries booleans and stable enum names', () {
      final wire = optionsForNativeCompositionMode(NativeCompositionMode.auto)
          .toWire();
      expect(wire['presentation'], 'auto');
      expect(wire['renderer'], 'auto');
      expect(wire['graphics'], 'openGL');
      expect(wire['range'], 'auto');
      expect(wire['allowTextureFallback'], isTrue);
      expect(wire['allowGpuRendererRetry'], isTrue);
    });

    group('windows', () {
      setUp(() {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      });

      tearDown(() {
        debugDefaultTargetPlatformOverride = null;
      });

      test('platform is supported and probe requests d3d11', () {
        expect(isNativeCompositionPlatformSupported, isTrue);
        final options = optionsForNativeCompositionMode(
          NativeCompositionMode.probe,
        );
        expect(options.graphics, NativeCompositionGraphics.d3d11);
        expect(options.toWire()['graphics'], 'd3d11');
        expect(options.allowTextureFallback, isFalse);
      });

      test('auto requests d3d11 with fallback enabled', () {
        final options = optionsForNativeCompositionMode(
          NativeCompositionMode.auto,
        );
        expect(options.graphics, NativeCompositionGraphics.d3d11);
        expect(options.allowTextureFallback, isTrue);
        expect(options.allowGpuRendererRetry, isTrue);
      });

      test('off remains textureOnly', () {
        final options = optionsForNativeCompositionMode(
          NativeCompositionMode.off,
        );
        expect(options.presentation, NativeCompositionPresentation.textureOnly);
      });
    });
  });
}
