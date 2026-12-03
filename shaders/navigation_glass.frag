// SPDX-License-Identifier: AGPL-3.0-or-later
#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;
uniform float u_lens_height;
uniform sampler2D u_backdrop;

out vec4 frag_color;

void main() {
  vec2 point = FlutterFragCoord().xy;
  float radius = 0.5 * min(u_size.x, u_size.y);
  vec2 axis = vec2(clamp(point.x, radius, u_size.x - radius), 0.5 * u_size.y);
  vec2 from_axis = point - axis;
  float distance = length(from_axis);
  float rim = smoothstep(0.48 * radius, radius, distance);
  vec2 normal = from_axis / max(distance, 1.0);
  // Backdrop textures can cover more than the clipped bar.
  float lens_radius = min(radius, 0.5 * u_lens_height);
  // Bend the sampled image inward at the rim; keep the center stationary.
  // Flutter 3.50 uses top-down render-target textures on all Impeller backends.
  vec2 uv = (point - normal * (0.30 * lens_radius * rim * rim)) / u_size;
  vec2 blur = (lens_radius * 0.08) / u_size;
  frag_color = 0.40 * texture(u_backdrop, uv) + 0.15 * (
      texture(u_backdrop, uv + vec2(blur.x, 0.0)) +
      texture(u_backdrop, uv - vec2(blur.x, 0.0)) +
      texture(u_backdrop, uv + vec2(0.0, blur.y)) +
      texture(u_backdrop, uv - vec2(0.0, blur.y)));
}
