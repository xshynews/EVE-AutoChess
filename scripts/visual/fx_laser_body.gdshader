shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://scripts/visual/fx_screen_size.gdshaderinc"

// UV.y follows the hardpoint to the struck plate, including on a moving hull.
uniform vec3 point_a;
uniform vec3 point_b;
uniform float width = 0.7;
uniform float age = 0.0;
uniform float lifetime = 0.50;
uniform float delay = 0.0;
uniform float travel_time = 0.19;
uniform float cutoff = 0.46;
uniform bool scatter = false;
uniform float energy = 1.0;
uniform float lead = 0.0;
uniform float core_fraction = 0.093;
uniform float filament_strength = 0.32;
uniform float miss_fraction = 1.0;
uniform float focus_distance = 44.0;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.4, 1.0);
varying float beam_length;
varying float near_weight;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	return noise(p) * 0.57 + noise(p * 2.07 + 13.1) * 0.28 + noise(p * 4.19 + 7.3) * 0.15;
}
void vertex() {
	vec3 delta_ab = point_b - point_a;
	beam_length = length(delta_ab);
	vec3 axis = beam_length > 0.0001 ? (delta_ab / beam_length) : vec3(0.0, 0.0, 1.0);
	vec3 pos = mix(point_a, point_b, UV.y);
	near_weight = smoothstep(0.80, 1.24, focus_distance / max(distance(pos, INV_VIEW_MATRIX[3].xyz), 0.01));
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - pos;
	vec3 cam_dir = dot(to_cam, to_cam) > 0.000001 ? normalize(to_cam) : INV_VIEW_MATRIX[2].xyz;
	vec3 side = cross(axis, cam_dir);
	if (dot(side, side) < 0.00001) { side = INV_VIEW_MATRIX[0].xyz; }
	float pixel_scale = fx_pixel_scale(pos, width, VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE);
	float power = smoothstep(0.0, 0.032, age - delay);
	float tail_width = miss_fraction < 0.999 ? mix(1.0, 0.58, smoothstep(miss_fraction, 1.0, UV.y)) : 1.0;
	float focus = mix(1.0, 0.49, smoothstep(0.018, 0.14, UV.y));
	focus *= 1.0 - 0.23 * smoothstep(0.88, 1.0, UV.y);
	float ignition = (1.0 - smoothstep(0.025, 0.10, UV.y)) * (1.0 - smoothstep(0.032, 0.070, age - delay));
	float diameter = width * pixel_scale * (scatter ? 1.0 : focus);
	pos += normalize(side) * (UV.x - 0.5) * diameter * tail_width
		* mix(0.18, 1.0, max(ignition, power));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
}
void fragment() {
	// [PITFALL] 禁用 discard（D3D12+Intel Arc 会设备丢失），改存活遮罩
	float alive = 1.0;
	float t = age - delay;
	if (t < 0.0 || t >= lifetime) { alive = 0.0; }
	float u = UV.y;
	float front_u = clamp(t / travel_time, 0.0, 1.0);
	// One continuous trailing edge. A primary holds pressure a little longer
	// before draining toward the target, still inside the blink cutoff.
	float release = mix(0.24, 0.305, lead);
	float tail_u = clamp((t - release) / (cutoff - release), 0.0, 1.0);
	float lit = smoothstep(0.0, 0.012, front_u - u) * smoothstep(-0.003, 0.036, u - tail_u);
	if (miss_fraction < 0.999) {
		lit *= 1.0 - smoothstep(mix(miss_fraction, 1.0, 0.50), 1.0, u);
	}
	float head = (front_u - u - 0.018) / 0.034;
	float packet = ((t - travel_time) / 0.153 - u) / 0.041;
	float crest = exp(-head * head) * (1.0 - smoothstep(travel_time, travel_time + 0.032, t));
	crest += exp(-packet * packet) * 0.84;
	float muzzle = (1.0 - smoothstep(0.018, 0.10, u)) * (1.0 - smoothstep(0.032, 0.070, t));
	float envelope = smoothstep(0.0, 0.027, t);
	float x = (UV.x - 0.5) * 2.0;
	float s = UV.y * beam_length;
	vec3 radiance;
	if (scatter) {
		radiance = tint.rgb * exp(-x*x*8.0) * envelope * (1.0 + 6.0 * crest);
	} else {
		float travel = s - t * 36.0;
		float cooling = smoothstep(0.20, cutoff, t);
		// The optical axis remains locked to both end points. Heat breaks up
		// the bright filament first, leaving the plume on the wider wake pass.
		float breakup = noise(vec2(s * 1.7 - t * 4.0, 3.6));
		envelope *= 1.0 - cooling * 0.43 * smoothstep(0.21, 0.72, breakup);
		x += cooling * (breakup - 0.5) * 0.10;
		float fine = max(fwidth(x), 0.002);
		// Stable optical core plus a textured plasma sheath. Thin filaments are
		// independently displaced by coherent noise, without the old two hard rails.
		// Limit subpixel coverage instead of adding a constant-width white rail.
		float core_radius = core_fraction + 0.145 * muzzle + 0.21 * crest;
		float core = 1.0 - smoothstep(core_radius - fine * 0.55, core_radius + fine * 0.55, abs(x));
		core *= min(1.0, 2.0 * core_radius / fine);
		float turbulence = fbm(vec2(travel * 0.8, x * 18.0));
		float sheath = exp(-x * x * 32.0) * (0.40 + turbulence * 0.60);
		float envelope_edge = exp(-x * x * 8.0) * (0.25 + turbulence * 0.75);
		float threads = 0.0;
		for (int i = 0; i < 5; i++) {
			float n = float(i);
			float center = (n - 2.0) * 0.13 + (noise(vec2(travel * 0.65 + n * 3.7, n + 4.1)) - 0.5) * 0.09;
			float d = abs(x - center);
			float line = (1.0 - smoothstep(0.003, 0.003 + fine * 0.64, d)) * min(1.0, 0.09 / fine);
			float gaps = smoothstep(0.24, 0.58, noise(vec2(travel * 2.4 + n * 5.3, n)));
			threads += line * gaps;
		}
		float tips = smoothstep(0.0, 0.055, s) * smoothstep(0.0, 0.055, beam_length - s);
		vec3 hot = vec3(1.9, 1.75, 1.35) * core;
		vec3 body = tint.rgb * (sheath * 0.60 + threads * filament_strength + envelope_edge * 0.08);
		vec3 flare = vec3(3.2, 3.15, 3.05) * (core + 0.28 * sheath) * muzzle;
		radiance = ((hot + body) * envelope * (1.0 + 1.4 * crest) + flare) * tips;
	}
	ALBEDO = radiance * lit * energy * alive * mix(0.60, 1.15, near_weight);
	ALPHA = 1.0;
}
