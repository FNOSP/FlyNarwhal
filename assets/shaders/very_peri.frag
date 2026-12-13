#include <flutter/runtime_effect.glsl>

uniform vec2 size;
uniform vec2 sourceSize;
uniform float phase;
uniform vec2 anchor;
uniform sampler2D painting;
out vec4 fragColor;

// Keep the sphere rigid, blending back into the wind outside its silhouette.
vec2 drift(vec2 p, vec2 wind, vec3 sphere, float t, float offset, float rate) {
  float d = length(p - sphere.xy) / sphere.z;
  vec2 motion = vec2(8.0 * sin(4.0*t + 2.0*offset),
                     (10.0 + .048*sphere.z) * sin(rate*t + offset));
  return mix(motion, wind, smoothstep(1.16, 2.0, d));
}

void main() {
  vec2 extent = sourceSize * max(size.x/sourceSize.x, size.y/sourceSize.y);
  vec2 uv = (FlutterFragCoord().xy + (extent-size)*anchor) / extent;
  vec2 p = uv * sourceSize;
  float t = 6.2831853 * phase;
  // Integer harmonics keep the advancing front and tip flutter seamless.
  float wave = .007*p.x + .003*p.y + .65*sin(.0095*p.y) - 9.0*t;
  float gust = .5 + .5*cos(wave);
  gust *= gust*gust;
  float bend = gust*(28.0 + 6.0*sin(.0275*p.x - .02*p.y - 19.0*t))
               + 6.0*sin(2.0*wave - .8);
  vec2 wind = vec2(bend, .26*bend*sin(.0045*p.x + .006*p.y) + 6.0*gust);
  wind = drift(p, wind, vec3(521,354,45), t, 0.0, 3.0);
  wind = drift(p, wind, vec3(1414,465,40), t, 1.0, 3.0);
  wind = drift(p, wind, vec3(1320,564,63), t, 2.0, 3.0);
  wind = drift(p, wind, vec3(336,890,110), t, 3.0, 3.0);
  wind = drift(p, wind, vec3(150,1045,80), t, 4.0, 4.0);
  wind = drift(p, wind, vec3(548,977,46), t, 5.0, 4.0);
  wind = drift(p, wind, vec3(461,1130,74), t, 6.0, 4.0);
  wind = drift(p, wind, vec3(1620,1048,174), t, 7.0, 4.0);
  fragColor = texture(painting, clamp(uv - wind/sourceSize, 0.0, 1.0));
}
