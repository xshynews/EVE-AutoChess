shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://scripts/visual/fx_screen_size.gdshaderinc"

uniform vec3 point_a;
uniform vec3 point_b;
uniform float width = 0.24;
uniform float round_length = 3.0;
uniform float focus_distance = 44.0;
uniform float age = 0.0;
uniform float delay = 0.0;
uniform float lifetime = 0.5;
uniform float energy = 2.0;
uniform vec4 tint : source_color = vec4(1.0, 0.24, 0.035, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.92, 0.72, 1.0);
varying float near_weight;
varying float stretch;

void vertex() {
	float phase = clamp((age - delay) / max(lifetime, 0.0001), 0.0, 1.0);
	vec3 head = mix(point_a, point_b, phase);
	vec3 eye = INV_VIEW_MATRIX[3].xyz - head;
	near_weight = smoothstep(0.80, 1.24, focus_distance / max(length(eye), 0.01));
	vec3 axis = normalize(point_b - point_a + vec3(0.00001));
	vec3 side = cross(axis, eye);
	if (dot(side, side) < 0.00001) { side = INV_VIEW_MATRIX[0].xyz; }

	// Sample the head once for the entire ribbon. Stretch along velocity
	// without turning the far end into a perspective-compensated wedge.
	stretch = smoothstep(0.0, 0.30, phase) * (1.0 - 0.35 * smoothstep(0.78, 1.0, phase));
	float trail = round_length * mix(0.13, 1.32, near_weight) * mix(0.38, 1.0, stretch);
	float diameter = width * mix(0.56, 1.04, near_weight) * mix(1.08, 0.82, stretch);
	diameter *= fx_pixel_scale(head, diameter, VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE);
	vec3 pos = head - axis * UV.y * min(distance(point_a, head), trail);
	pos += normalize(side) * (UV.x - 0.5) * diameter;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
}

void fragment() {
	float q = UV.y;
	float x = UV.x * 2.0 - 1.0;
	float alive = step(delay, age) * (1.0 - step(delay + lifetime, age));
	float edge = max(fwidth(x) * 0.45, 0.035);
	float radius = mix(0.22, 0.13, stretch) * mix(1.0, 0.64, q);
	float line = (1.0 - smoothstep(radius - edge, radius + edge, abs(x))) * min(1.0, 1.5 * radius / edge);
	float cutoff = smoothstep(0.0, 0.035, q) * (1.0 - smoothstep(0.64, 1.0, q));
	float taper = mix(7.5, 3.1, near_weight * stretch);
	float nose = (q - 0.065) * 15.0;
	float hot = line * (1.9 * exp(-nose * nose) + 1.05 * exp(-q * taper));
	float ion = (0.86 * line + 0.48 * exp(-x*x * 7.0)) * exp(-q * taper * 0.45);
	ALBEDO = (core.rgb * hot + tint.rgb * ion) * cutoff * energy * alive * mix(0.60, 1.15, near_weight);
	ALPHA = 1.0;
}
