#include <flutter/runtime_effect.glsl>

uniform vec2 size;
uniform vec2 sourceSize;
uniform float phase;
uniform sampler2D painting;
out vec4 fragColor;

// Coordinates follow the 1000 x 777 reproduction, independent of display DPI.
float mist(vec2 p, vec2 center) {
  float d = length((p - center) / vec2(275.0, 60.0));
  return 1.0 - smoothstep(0.0, 1.0, d);
}

float boat(vec2 p, vec2 center, vec2 radius) {
  return smoothstep(0.85, 1.15, length((p - center) / radius));
}

void main() {
  vec2 p = FlutterFragCoord().xy * sourceSize / size;
  float t = phase * 6.2831853;
  float depth = clamp((p.y - 365.0) / 371.0, 0.0, 1.0);
  float water = smoothstep(0.0, 0.13, depth) * (1.0 - smoothstep(0.87, 1.0, depth));
  water *= boat(p, vec2(175, 435), vec2(53, 27))
         * boat(p, vec2(294, 470), vec2(71, 49))
         * boat(p, vec2(478, 550), vec2(66, 52));
  float swell = .014*p.x + .055*p.y - 5.0*t;
  vec2 ripple = vec2(4.1*sin(.112*p.y + 8.0*t + .6*sin(swell))
                   + 2.3*sin(.047*p.y - 6.0*t),
                     1.35*sin(.084*p.y - 7.0*t) + .5*sin(swell));

  // Move the horizontal sky strokes, not the solar disc or the docks.
  float sky = smoothstep(118.0, 186.0, p.y) * (1.0 - smoothstep(250.0, 317.0, p.y));
  float clearSun = smoothstep(21.0, 62.0, distance(p, vec2(610.0, 240.0)));
  const float skyMotion = .8;
  float wind = .018*p.x + .036*p.y - 3.0*t;
  vec2 drift = skyMotion * vec2(4.8*sin(wind) + 2.6*sin(.052*p.y - 2.0*t), .9*cos(wind));
  vec2 uv = (p + ripple * water * (.65 + depth) + drift * sky * clearSun) / sourceSize;
  vec3 rgb = texture(painting, clamp(uv, 0.0, 1.0)).rgb;
  vec2 fog = p + vec2(0.0, skyMotion*10.0*sin(.021*p.x - 2.0*t));
  float haze = mist(fog, vec2(310.0 + skyMotion*135.0*sin(2.0*t), 251.0))
             + mist(fog, vec2(725.0 + skyMotion*126.0*sin(2.0*t + 2.0), 300.0));
  rgb = mix(rgb, vec3(1.0, .93, .84), clearSun * haze * (.38 + skyMotion*.09*sin(wind)));
  // Limit the reflection to warm marks in the column beneath the sun.
  float warm = smoothstep(.09, .20, rgb.r - rgb.b);
  float reflection = water * warm * (1.0 - smoothstep(35.0, 62.0, abs(p.x - 605.0)));
  rgb += rgb * (1.0 - rgb) * reflection * (.22 + .19*sin(8.0*t - .064*p.y + .4*sin(swell)));
  fragColor = vec4(rgb, 1.0);
}
