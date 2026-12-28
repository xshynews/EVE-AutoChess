shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://scripts/visual/fx_screen_size.gdshaderinc"

// Nova heavy missile's 8x8 motion-particle maps, adapted to Godot.
// RGB is intensity, A is coverage; the companion RG map stores optical flow.
uniform sampler2D atlas : filter_linear, repeat_disable;
uniform sampler2D flow_atlas : filter_linear, repeat_disable;
uniform sampler2D color_ramp : source_color, filter_linear, repeat_disable;
uniform sampler2D heat_ramp : source_color, filter_linear, repeat_disable;
uniform float age = 0.0;
uniform float lifetime = 0.9;
uniform float delay = 0.0;
uniform float rotation = 0.0;
uniform float energy = 2.4;
uniform float density = 0.9;
uniform float temperature = 1.0;
uniform float first_frame = 0.0;
uniform float last_frame = 55.0;
uniform float growth = 1.0;
// Alpha zero selects the unmodified destruction fire atlas.
uniform vec4 mist_tint : source_color = vec4(0.0);
uniform bool backscatter = false;

vec2 tile_uv(vec2 p, float frame) {
	return (clamp(p, vec2(0.008), vec2(0.992)) + vec2(mod(frame, 8.0), floor(frame / 8.0))) / 8.0;
}
void vertex() {
	float base_size = max(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	VERTEX *= fx_pixel_scale(MODEL_MATRIX[3].xyz, base_size, VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE);
	float k = clamp((age - delay) / lifetime, 0.0, 1.0);
	float expand = mix(0.34, growth, 1.0 - exp(-k * 12.0));
	if (mist_tint.a > 0.0) {
		expand = mix(backscatter ? 0.67 : 0.46, growth, 1.0 - (1.0 - k) * (1.0 - k));
	}
	VERTEX *= expand;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
		INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
		INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz), MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	// [PITFALL] 禁用 discard（D3D12+Intel Arc 会设备丢失），改存活遮罩
	float alive = 1.0;
	float t = age - delay;
	if (t < 0.0 || t >= lifetime) { alive = 0.0; }
	float k = clamp(t / lifetime, 0.0, 1.0);
	float c = cos(rotation), s = sin(rotation);
	vec2 p = mat2(vec2(c, s), vec2(-s, c)) * (UV - 0.5) + 0.5;
	if (any(lessThan(p, vec2(0.0))) || any(greaterThan(p, vec2(1.0)))) { alive = 0.0; }
	float frame = mix(first_frame, last_frame, k);
	float f0 = floor(frame), f1 = min(f0 + 1.0, 63.0), blend = fract(frame);
	vec2 v0 = texture(flow_atlas, tile_uv(p, f0)).rg * 2.0 - 1.0;
	vec2 v1 = texture(flow_atlas, tile_uv(p, f1)).rg * 2.0 - 1.0;
	// Warp both samples towards the same intermediate instant before blending.
	vec4 a = texture(atlas, tile_uv(p - v0 * blend * 0.025, f0));
	vec4 b = texture(atlas, tile_uv(p + v1 * (1.0 - blend) * 0.025, f1));
	vec4 texel = mix(a, b, blend);
	// Retain fire in the rolling frames. Low-intensity regions are transparent
	// light, never dark smoke coverage over the ship.
	float heat = clamp(texel.r * temperature * mix(1.0, 2.2, k), 0.0, 1.0);
	// The orange ramp is symmetric; use its rising half so hotter texels stay
	// brighter. Sampling across both halves would turn a fireball into a rim.
	vec3 fire = texture(color_ramp, vec2(heat * 0.5, 0.5)).rgb;
	vec3 ember = texture(heat_ramp, vec2(heat, 0.5)).rgb;
	float envelope = smoothstep(0.0, 0.008, t) * (1.0 - smoothstep(0.55, 1.0, k));
	// A purely additive flame cannot darken a bright ship/background. Bound
	// each layer's radiance before salvos overlap, preserving orange detail.
	float coverage = texel.a * smoothstep(0.10, 0.30, heat) * density * envelope;
	vec3 radiance = fire * (0.25 + heat * 0.85) + ember * pow(heat, 2.0) * energy * 0.12;
	vec3 light = radiance * coverage * 0.70;
	// Roll off the hottest atlas samples without bleaching the orange ramp.
	light /= max(1.0, max(light.r, max(light.g, light.b)) / 0.82);
	if (mist_tint.a > 0.0) {
		// A slowly expanding veil scatters colored light through the local
		// gas. The cooling plume erodes with the atlas instead of a hot ramp.
		vec2 q = (p - 0.5) * 2.0;
		float r2 = dot(q, q);
		float billow = clamp(texel.r * 1.25 + texel.a * 0.42, 0.0, 1.0);
		float veil = exp(-r2 * 3.8) * (1.0 - smoothstep(0.46, 0.97, r2));
		if (backscatter) {
			float fade = 1.0 - smoothstep(0.34, 1.0, k);
			light = mist_tint.rgb * veil * (0.36 + 0.64 * billow) * fade;
		} else {
			float rise = smoothstep(0.0, 0.19, k);
			float erosion = smoothstep(k * 0.54, k * 0.54 + 0.38, billow);
			float wisp = (0.18 + 0.82 * erosion) * (0.30 + 0.70 * billow);
			vec3 ash = mix(mist_tint.rgb, mist_tint.rgb * mist_tint.rgb, k);
			light = ash * veil * wisp * rise * (1.0 - smoothstep(0.22, 1.0, k));
		}
		light *= energy * density;
	}
	ALBEDO = light * alive;
	ALPHA = 1.0;
}
