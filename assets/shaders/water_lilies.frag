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
  vec2 v = p / size;
  float swell = 3.6*sin(v.y*17.0 + 3.0*t) + 1.4*sin(v.y*52.0 - 4.0*t);
  vec2 offset = vec2(swell * (.44 + .56*sin(v.y*3.14159)), 0.0);
  // Two sets of three ripples per cycle, each fading out before it wraps.
  for (int i=0; i<3; i++) {
    vec2 centre = i==0 ? vec2(.69,.10) : (i==1 ? vec2(.115,.61) : vec2(.75,.71));
    float age = fract(phase*2.0 + float(i)/3.0) * 1.85;
    vec2 d = (p - centre*size) * vec2(1.0,3.125);
    float front = length(d) - 129.0*age;
    float envelope = smoothstep(-42.0,-18.0,front) * (1.0 - smoothstep(-6.0,5.0,front));
    float ripple = sin(front*.45) * envelope * sin(3.14159*min(age,1.0));
    offset += 3.3 * ripple * d / max(length(d),1.0);
  }
  fragColor = texture(painting, clamp(uv + offset/extent, 0.0, 1.0));
}
