import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:media_kit_video/media_kit_video.dart';

import '../../../../core/config/native_composition_config.dart'
    show NativeCompositionMode;

/// Maps a resolved app [NativeCompositionMode] to the media_kit_video
/// `CompositionOptions` sent in the `prepare` command.
CompositionOptions optionsForNativeCompositionMode(NativeCompositionMode mode) {
  final graphics = defaultTargetPlatform == TargetPlatform.windows
      ? NativeCompositionGraphics.d3d11
      : NativeCompositionGraphics.openGL;
  return switch (mode) {
    NativeCompositionMode.off => const CompositionOptions(
      presentation: NativeCompositionPresentation.textureOnly,
      renderer: NativeCompositionRenderer.auto,
      graphics: NativeCompositionGraphics.auto,
      range: NativeCompositionColorRange.auto,
      allowTextureFallback: true,
      allowGpuRendererRetry: false,
    ),
    NativeCompositionMode.probe => CompositionOptions(
      presentation: NativeCompositionPresentation.nativePreferred,
      renderer: NativeCompositionRenderer.gpuNext,
      graphics: graphics,
      range: NativeCompositionColorRange.auto,
      allowTextureFallback: false,
      allowGpuRendererRetry: false,
    ),
    NativeCompositionMode.auto => CompositionOptions(
      presentation: NativeCompositionPresentation.auto,
      renderer: NativeCompositionRenderer.auto,
      graphics: graphics,
      range: NativeCompositionColorRange.auto,
      allowTextureFallback: true,
      allowGpuRendererRetry: true,
    ),
  };
}
