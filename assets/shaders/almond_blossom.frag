#include <flutter/runtime_effect.glsl>

uniform vec2 size;
uniform vec2 sourceSize;
uniform float phase;
uniform vec2 anchor;
uniform sampler2D painting;
out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy;
  float t = 6.2831853 * phase;
  // Match BoxFit.cover and Alignment so reduced motion preserves the crop.
  vec2 extent = sourceSize * max(size.x / sourceSize.x, size.y / sourceSize.y);
  vec2 uv = (p + (extent - size) * anchor) / extent;
  // The canopy moves more than the base of the branches.
  float tip = 1.0 - uv.y;
  float breeze = 3.4*sin(5.0*t + uv.y*4.0) + 1.8*sin(7.0*t + uv.y*7.0);
  uv.x += tip * tip * breeze / extent.x;
  fragColor = texture(painting, clamp(uv, 0.0, 1.0));
}
