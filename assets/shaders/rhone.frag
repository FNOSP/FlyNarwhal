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
  // The near bank runs diagonally up to the right, below the reflections.
  float shore = mix(.79, .65, smoothstep(.18, .64, uv.x));
  float water = smoothstep(.47, .51, uv.y) * (1.0 - smoothstep(shore - .04, shore, uv.y));
  float d = (uv.y - .47) * extent.y;
  float wave = 2.6*sin(.14*d + 6.0*t) + 1.6*sin(.36*d - 4.0*t);
  uv.x += wave * water / extent.x;
  vec3 rgb = texture(painting, clamp(uv, 0.0, 1.0)).rgb;
  // Only brighten existing luminous paint in the sky, not the blue ground.
  float stars = (1.0 - smoothstep(.33, .40, uv.y)) * smoothstep(.49, .75, rgb.g);
  float pulse = .5 + .5*sin(4.0*t + 32.0*uv.x + 17.0*uv.y);
  rgb += (1.0 - rgb) * vec3(1.0,.89,.48) * stars * (.08 + .47*pulse);
  fragColor = vec4(rgb, 1.0);
}
