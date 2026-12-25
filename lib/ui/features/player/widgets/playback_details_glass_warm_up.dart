import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Pre-loads and pre-compiles everything the “播放详细信息” liquid glass panel
/// needs, so the first expand no longer pays the cold start.
///
/// The panel only ever renders at `GlassQuality.standard` (see
/// `PlaybackDetailsMorph`, which leaves the quality unset and therefore falls
/// back to the standard tier): it never mounts a `LiquidGlassLayer`, the
/// premium multi-pass `liquid_glass_geometry_blended.frag` /
/// `liquid_glass_render.frag` pair. The work moved off the first expand is
/// therefore limited to the standard single-pass lightweight shader:
///
/// 1. **Program load.** `LiquidGlassWidgets.initialize()` already pre-warms
///    the standard program set at app boot on desktop, and
///    [LightweightLiquidGlass.preWarm] is idempotent, so this only matters if
///    the boot preload was skipped (e.g. Android, where `auto` defers it).
///    It must not re-run `initialize` with [GlassWarmUpMode.always]: that also
///    forces the premium shader set (the two multi-pass programs plus the lens
///    warp shader) to load on Windows/Linux, which this panel never uses and
///    the boot `auto` mode deliberately skips there.
///
/// 2. **Pipeline creation.** Loading a `FragmentProgram` only puts the program
///    in RAM — the GPU pipeline (and the offscreen surface the backdrop blur
///    needs) is still built on the first real draw, on the raster thread. This
///    rasterises one tiny 16×16 picture that draws the same lightweight glass
///    shader inside a blur+saturation layer the panel pushes, which is what
///    actually compiles the pipeline. The picture is discarded immediately.
///
/// Both steps are best-effort: any failure is logged and swallowed, because a
/// failed warm-up must only mean "the first expand is as slow as before".
class PlaybackDetailsGlassWarmUp {
  PlaybackDetailsGlassWarmUp._();

  /// The 2D shader every `GlassContainer` uses at `GlassQuality.standard`,
  /// which is the only tier the details panel resolves to.
  static const String _lightweightShaderAsset =
      'packages/liquid_glass_widgets/shaders/lightweight_glass.frag';

  /// Test-only fallback path (no package prefix resolution in unit tests).
  static const String _lightweightShaderTestAsset =
      'shaders/lightweight_glass.frag';

  static const double _warmUpSize = 16;

  static bool _started = false;

  /// Warms the glass resources up. Safe to call from every player screen: only
  /// the first call does any work.
  static Future<void> warmUp() async {
    if (_started) return;
    _started = true;
    try {
      // Only the standard single-pass shader is needed; never force the
      // premium multi-pass programs through `initialize(always)`.
      await LightweightLiquidGlass.preWarm();
      await _warmLightweightPipeline();
    } catch (e) {
      debugPrint('[PlaybackDetailsGlassWarmUp] warm-up skipped: $e');
    }
  }

  /// Rasterises one throwaway frame with the lightweight glass shader so the
  /// GPU pipeline and the backdrop-blur surface exist before the panel opens.
  static Future<void> _warmLightweightPipeline() async {
    if (kIsWeb) return;
    final program = await _loadLightweightProgram();
    if (program == null) return;

    final shader = program.fragmentShader();
    try {
      _applyWarmUpUniforms(shader);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      const rect = ui.Rect.fromLTWH(0, 0, _warmUpSize, _warmUpSize);
      // Mirrors the panel's paint order: a blur+saturation layer with the
      // glass shader drawn inside it (see `_RenderLightweightGlass.paint`).
      canvas.saveLayer(
        rect,
        ui.Paint()..imageFilter = _backdropFilter(),
      );
      canvas.drawRect(rect, ui.Paint()..shader = shader);
      canvas.restore();
      final picture = recorder.endRecording();
      final image = picture.toImageSync(
        _warmUpSize.toInt(),
        _warmUpSize.toInt(),
      );
      image.dispose();
      picture.dispose();
    } finally {
      shader.dispose();
    }
  }

  static Future<ui.FragmentProgram?> _loadLightweightProgram() async {
    try {
      return await ui.FragmentProgram.fromAsset(_lightweightShaderAsset);
    } catch (_) {
      try {
        return await ui.FragmentProgram.fromAsset(_lightweightShaderTestAsset);
      } catch (e) {
        debugPrint('[PlaybackDetailsGlassWarmUp] shader load failed: $e');
        return null;
      }
    }
  }

  /// The blur + saturation filter the standard glass path pushes as its
  /// `BackdropFilterLayer`.
  static ui.ImageFilter _backdropFilter() {
    const double rw = 0.2126, gw = 0.7152, bw = 0.0722;
    const double sat = 1.0;
    final colorFilter = ui.ColorFilter.matrix(<double>[
      rw + (1 - rw) * sat,
      gw - gw * sat,
      bw - bw * sat,
      0,
      0,
      rw - rw * sat,
      gw + (1 - gw) * sat,
      bw - bw * sat,
      0,
      0,
      rw - rw * sat,
      gw - gw * sat,
      bw + (1 - bw) * sat,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ]);
    return ui.ImageFilter.compose(
      outer: colorFilter,
      inner: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
    );
  }

  /// Writes the uniform slots in the same order as the package's
  /// `_updateShaderUniforms`, with representative values taken from the
  /// details panel's `LiquidGlassSettings`. Values do not affect which
  /// pipeline gets compiled, but a sane set keeps the draw well-defined.
  ///
  /// A shader with fewer slots than this (future package version) must not
  /// break the warm-up, so write failures are ignored — the draw below is what
  /// actually compiles the pipeline.
  static void _applyWarmUpUniforms(ui.FragmentShader shader) {
    try {
      int index = 0;
      // 0,1: uSize
      shader.setFloat(index++, _warmUpSize);
      shader.setFloat(index++, _warmUpSize);
      // 2,3: uOrigin (physical)
      shader.setFloat(index++, 0);
      shader.setFloat(index++, 0);
      // 4..7: uGlassColor (fully transparent white, like the panel)
      shader.setFloat(index++, 1);
      shader.setFloat(index++, 1);
      shader.setFloat(index++, 1);
      shader.setFloat(index++, 0);
      // 8: uThickness
      shader.setFloat(index++, 40);
      // 9,10: uLightDirection
      shader.setFloat(index++, 1);
      shader.setFloat(index++, 0);
      // 11: uLightIntensity
      shader.setFloat(index++, 0.5);
      // 12: uAmbientStrength
      shader.setFloat(index++, 0.5);
      // 13: uSaturation
      shader.setFloat(index++, 1);
      // 14: uRefractiveIndex
      shader.setFloat(index++, 30);
      // 15: uChromaticAberration
      shader.setFloat(index++, 0);
      // 16: uCornerRadius
      shader.setFloat(index++, _warmUpSize / 2);
      // 17,18: uScale
      shader.setFloat(index++, 1);
      shader.setFloat(index++, 1);
      // 19: uGlowIntensity
      shader.setFloat(index++, 0);
      // 20: uDensityFactor
      shader.setFloat(index++, 0);
      // 21: uIndicatorWeight
      shader.setFloat(index++, 0);
      // 22: uSpecularSharpnessF
      shader.setFloat(index++, 0);
      // 23: backdropLuma
      shader.setFloat(index++, 0.15);
      // 24..27: per-corner radii (symmetric shape → unused)
      shader.setFloat(index++, 0);
      shader.setFloat(index++, 0);
      shader.setFloat(index++, 0);
      shader.setFloat(index++, 0);
      // 28..31: background texture origin / size
      shader.setFloat(index++, 0);
      shader.setFloat(index++, 0);
      shader.setFloat(index++, 1);
      shader.setFloat(index++, 1);
      // 32: uEdgeAbsorption
      shader.setFloat(index++, 0.41);
      // 33: uFresnelStrength
      shader.setFloat(index++, 0.8);

      shader.setImageSampler(
        0,
        LightweightLiquidGlass.dummyImage,
        filterQuality: ui.FilterQuality.medium,
      );
    } catch (e) {
      debugPrint('[PlaybackDetailsGlassWarmUp] uniform setup skipped: $e');
    }
  }
}
