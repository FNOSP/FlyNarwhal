#include <flutter/runtime_effect.glsl>

uniform vec2 size;
uniform vec2 sourceSize;
uniform float phase;
uniform vec2 anchor;
uniform sampler2D painting;
uniform sampler2D flow;
out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy;
  // Match BoxFit.cover and Alignment so reduced motion preserves the crop.
  vec2 extent = sourceSize * max(size.x / sourceSize.x, size.y / sourceSize.y);
  vec2 uv = (p + (extent - size) * anchor) / extent;
  // RG encodes signed displacement in thirds of a source pixel, over the
  // upper 640 rows of the 1200 px wide painting. Neutral is exactly 128.
  vec2 flowUv = vec2(uv.x, uv.y * sourceSize.y / 640.0);
  vec2 delta =
      (texture(flow, clamp(flowUv, 0.0, 1.0)).rg * 255.0 - 128.0) /
      (3.0 * sourceSize);
  delta *= 1.0 - smoothstep(0.88, 1.0, flowUv.y);
  float second = fract(phase + 0.5);
  float weight = 0.5 - 0.5 * cos(6.2831853 * phase);
  // Each sample wraps only while its contribution is zero.
  vec2 a = clamp(uv - delta * (phase - 0.5), 0.0, 1.0);
  vec2 b = clamp(uv - delta * (second - 0.5), 0.0, 1.0);
  fragColor = mix(texture(painting, b), texture(painting, a), weight);
}
