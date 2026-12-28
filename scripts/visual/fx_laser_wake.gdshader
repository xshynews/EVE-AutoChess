shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://scripts/visual/fx_screen_size.gdshaderinc"

// A continuous wake advects along the last safe bearing. Rail tracers
// release locally as their nose passes. Lasers drain after the hold.
uniform bool tracer = false;
uniform float lead = 0.0;
uniform float energy = 1.0;
uniform vec3 point_a;
uniform vec3 point_b;
uniform float width = 0.50;
uniform float effect_scale = 1.0;
uniform float age = 0.0;
uniform float lifetime = 0.23;
uniform float delay = 0.0;
uniform float travel_time = 0.19;
uniform float cutoff = 0.46;
uniform float seed = 0.0;
uniform float miss_fraction = 1.0;
uniform float focus_distance = 44.0;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.38, 1.0);
varying float path_length;
varying float near_weight;

float hash(float p) {
	return fract(sin(p * 127.1 + seed * 17.3) * 43758.5453);
}
float drift_noise(float x) {
	float cell = floor(x);
	return mix(hash(cell), hash(cell + 1.0), smoothstep(0.0, 1.0, x - cell));
}

vec3 wisps(vec2 p, float elapsed, float cooling, float pixel) {
	float x = p.x - elapsed * 4.6;
	float bend = drift_noise(x * 0.71 + 8.42) - 0.5;
	float grain = drift_noise(x * 2.37 + 2.8 * bend);
	float center = (bend + 0.28 * (grain - 0.5)) * (0.047 + 0.26 * cooling);
	float w = max(0.014 + 0.018 * grain, pixel * 0.66);
	float a = (p.y - center) / w;
	float b = (p.y + 0.046 + center * 0.78) / (1.45 * w);
	float veil = exp(-38.0 * (p.y - center) * (p.y - center));
	float strand = exp(-a*a) * (0.52 + 0.48 * grain) + exp(-b*b) * (0.35 - 0.17 * grain);
	return tint.rgb * (0.12 * veil + strand * 0.50);
}
void vertex() {
	path_length = length(point_b - point_a);
	vec3 axis = normalize(point_b - point_a + vec3(0.00001));
	vec3 pos = mix(point_a, point_b, UV.y);
	near_weight = smoothstep(0.80, 1.24, focus_distance / max(distance(pos, INV_VIEW_MATRIX[3].xyz), 0.01));
	vec3 side = cross(axis, normalize(INV_VIEW_MATRIX[3].xyz - pos));
	if (dot(side, side) < 0.00001) { side = INV_VIEW_MATRIX[0].xyz; }
	float pixel_scale = fx_pixel_scale(pos, width, VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE);
	pos += normalize(side) * (UV.x - 0.5) * width * pixel_scale;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
}
void fragment() {
	// [PITFALL] 禁用 discard（D3D12+Intel Arc 会设备丢失），改存活遮罩
	float elapsed = age - delay;
	float arrival = UV.y * travel_time;
	float release = mix(0.24, 0.305, lead);
	float t = elapsed - (tracer ? arrival : mix(release, cutoff, UV.y));
	vec2 p = vec2(UV.y * path_length, (UV.x - 0.5) * width) / effect_scale;
	float cooling = smoothstep(0.0, lifetime, t);
	float rise = smoothstep(0.0, 0.016, elapsed - arrival);
	float ends = smoothstep(0.0, 0.04, p.x) * smoothstep(0.0, 0.06, path_length / effect_scale - p.x);
	if (miss_fraction < 0.999) { ends *= 1.0 - smoothstep(miss_fraction, 1.0, UV.y); }
	vec3 light = wisps(p, elapsed, cooling, fwidth(p.y));
	float intensity = tracer ? mix(1.46, 0.10, smoothstep(0.032, 0.22, t))
		: mix(0.58, 0.20, smoothstep(-0.04, 0.045, t));
	ALBEDO = light * (ends * rise * (1.0 - cooling) * energy * intensity) * mix(0.60, 1.15, near_weight);
	ALPHA = 1.0;
}
