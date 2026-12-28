shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://scripts/visual/fx_screen_size.gdshaderinc"

// Local +Z points back along the velocity. UV.y runs from the moving
// nozzle (or hot chip) into previously occupied space.
uniform bool motor = false;
uniform float focus_distance = 44.0;
uniform float nozzle_z = 0.0;
uniform float age = 0.0;
uniform float delay = 0.0;
uniform float lifetime = 0.13;
uniform float phase = 0.0;
uniform float power = 0.0;
uniform float brightness = 0.0;
uniform float seed = 0.0;
uniform float energy = 1.0;
uniform float streak_length = 0.3;
uniform float width = 0.12;
uniform vec4 tint : source_color = vec4(0.13, 0.57, 1.0, 1.0);
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
varying float near_weight;
varying float progress;

void vertex() {
	vec3 head = (MODEL_MATRIX * vec4(0.0, 0.0, nozzle_z, 1.0)).xyz;
	vec3 eye = INV_VIEW_MATRIX[3].xyz - head;
	vec3 axis = normalize(MODEL_MATRIX[2].xyz);
	vec3 side = cross(axis, eye);
	if (dot(side, side) < 0.00001) { side = INV_VIEW_MATRIX[0].xyz; }
	near_weight = smoothstep(0.80, 1.24, focus_distance / max(length(eye), 0.01));
	progress = motor ? phase : clamp((age - delay) / lifetime, 0.0, 1.0);
	float extent = streak_length * (1.0 - 0.72 * progress) * smoothstep(0.0, 0.15, progress);
	float diameter = width;
	if (motor) {
		float caliber = length(MODEL_MATRIX[2].xyz);
		float drive = smoothstep(0.0, 1.9, power);
		float pulse = 1.0 + 0.07 * sin(seed + age * 19.0) + 0.09 * sin(seed * 3.1);
		extent = caliber * mix(0.28, 2.55, near_weight) * (0.33 + 0.38 * drive + 0.56 * phase) * pulse;
		diameter = caliber * mix(0.15, 0.24, drive) * (1.0 - 0.24 * phase);
	}
	diameter *= fx_pixel_scale(head, diameter, VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE);
	vec3 pos = head + axis * UV.y * extent + normalize(side) * (UV.x - 0.5) * diameter;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(pos, 1.0);
}

void fragment() {
	float q = UV.y;
	float x = UV.x * 2.0 - 1.0;
	float aa = max(0.025, fwidth(x) * 0.52);
	float radius = mix(0.23, 0.12, progress) * (1.0 - 0.32 * q);
	float filament = (1.0 - smoothstep(radius - aa, radius + aa, abs(x))) * min(1.0, 1.6 * radius / aa);
	float ends = smoothstep(0.0, 0.04, q) * (1.0 - smoothstep(0.58, 1.0, q));
	float nose = (q - 0.10) * 10.0;
	float halo = exp(-x * x * 6.5);
	vec3 light;
	if (motor) {
		float flow = texture(turbulence, vec2(q * 3.4 - age * 2.4, seed + x * 0.65)).r;
		float taper = mix(6.8, 2.8, near_weight) * (1.0 - 0.24 * phase);
		float cells = 0.78 + 0.22 * sin(q * 34.0 - age * 4.0 + seed);
		vec3 jet = mix(vec3(0.68, 1.28, 1.65), tint.rgb, smoothstep(0.04, 0.54, q));
		light = jet * (filament * (1.45 + brightness * cells) + halo * (0.22 + 0.38 * flow)) * exp(-q * taper);
		light += vec3(0.82, 0.95, 1.0) * filament * exp(-nose * nose) * (0.65 + 1.35 * brightness);
		light *= smoothstep(0.0, 0.42, power);
	} else {
		vec3 metal = mix(vec3(1.0, 0.79, 0.43), tint.rgb, smoothstep(0.0, 0.76, progress));
		light = metal * (filament * (1.6 * exp(-nose * nose) + 0.9) + 0.36 * halo);
		light *= (1.0 - smoothstep(0.43, 1.0, progress)) * exp(-q * 1.9);
	}
	ALBEDO = light * ends * energy * mix(0.60, 1.15, near_weight);
	ALPHA = 1.0;
}
