shader_type spatial;
render_mode ambient_light_disabled, cull_back;

// 模板着色器：战术全息 / 能量蜂窝覆层（Hologram）。
// 保留清晰船体 PBR 轮廓的同时叠加三平面六边形蜂窝网格、扫描线、菲涅尔边缘光与轻微故障波。
// 采样器总数：9（GLES3 上限 16）。

#include "res://scripts/visual/sof/eve_sof_brdf.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rmpg_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D pattern1_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D pattern2_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D env_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D emissive_tex : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;

uniform bool has_env_map = false;
uniform bool full_pbr = false;
uniform bool has_orm_tex = false;
uniform bool has_emissive_tex = false;
uniform float env_max_mip = 8.0;
uniform float env_intensity = 0.45;
uniform float direct_intensity = 0.65;
uniform float glow_intensity = 1.0;
uniform bool alpha_cutout = false;
uniform float alpha_scissor = 0.5;

uniform vec4 general_data = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec3 glow_color = vec3(0.2, 0.9, 1.2);
uniform float dirt_level = -0.5;

uniform vec3 mtl1_diffuse = vec3(0.015, 0.04, 0.07);
uniform vec3 mtl2_diffuse = vec3(0.015, 0.04, 0.07);
uniform vec3 mtl3_diffuse = vec3(0.01, 0.025, 0.045);
uniform vec3 mtl4_diffuse = vec3(0.02, 0.06, 0.10);
uniform vec3 mtl1_fresnel = vec3(0.12, 0.35, 0.55);
uniform vec3 mtl2_fresnel = vec3(0.12, 0.35, 0.55);
uniform vec3 mtl3_fresnel = vec3(0.08, 0.25, 0.40);
uniform vec3 mtl4_fresnel = vec3(0.20, 0.55, 0.85);
uniform vec4 mtl_gloss = vec4(0.75, 0.75, 0.65, 0.82);

// --- 全息蜂窝与扫描线参数 ---
uniform vec3 holo_color = vec3(0.03, 0.42, 0.88);
uniform vec3 holo_accent = vec3(0.18, 0.82, 1.20);
uniform float hull_opacity_tint = 0.22;
uniform float hex_scale = 0.032;
uniform float hex_intensity = 0.65;
uniform float scan_freq = 0.14;
uniform float scan_speed = 6.0;
uniform float scan_intensity = 0.28;
uniform float rim_power = 2.8;
uniform float rim_intensity = 0.92;
uniform float glitch_strength = 0.16;

varying vec3 v_view_gn;
varying vec3 v_local_pos;
varying vec3 v_local_nrm;

void vertex() {
	v_local_pos = VERTEX;
	v_local_nrm = normalize(NORMAL);
	death_local = (VERTEX - death_center) / max(death_extent, vec3(0.001));
	v_view_gn = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hex_edge(vec2 p) {
	p *= vec2(1.0, 1.1547005);
	float is_two = fract(floor(p.x) * 0.5) * 2.0;
	float is_one = 1.0 - is_two;
	p.y += 0.5 * is_two;
	vec2 f = fract(p) - 0.5;
	float px = abs(f.x);
	float py = abs(f.y);
	float d = max(px * 0.8660254 + py * 0.5, py);
	float edge = smoothstep(0.425, 0.485, d);
	return edge + 0.0 * is_one;
}

float triplanar_hex(vec3 pos, vec3 nrm, float scale) {
	vec3 w = abs(nrm);
	w = pow(w, vec3(4.0));
	w /= max(w.x + w.y + w.z, 1e-4);
	return hex_edge(pos.zy * scale) * w.x + hex_edge(pos.xz * scale) * w.y + hex_edge(pos.xy * scale) * w.z;
}

void fragment() {
	vec4 alb_s = texture(albedo_tex, UV);
	if (alpha_cutout && alb_s.a < alpha_scissor) {
		discard;
	}
	vec4 rmpg = texture(rmpg_tex, UV);
	vec2 nxy = (texture(normal_tex, UV).rg + 0.002) * 2.0 - 1.0;
	vec3 N = normalize(NORMAL + nxy.x * TANGENT + nxy.y * BINORMAL);
	NORMAL = N;

	vec4 mw = sof_material_weights(rmpg.g);
	vec3 base_d = (mtl1_diffuse * mw.x + mtl2_diffuse * mw.y + mtl3_diffuse * mw.z + mtl4_diffuse * mw.w) * alb_s.rgb;
	vec3 albedo = full_pbr ? alb_s.rgb * 0.2 : base_d * hull_opacity_tint;
	vec3 fres_col = (mtl1_fresnel * mw.x + mtl2_fresnel * mw.y + mtl3_fresnel * mw.z + mtl4_fresnel * mw.w);
	float gloss = clamp(dot(mw, mtl_gloss) * rmpg.r, 0.25, 0.92);
	float roughness = clamp(1.0 - gloss, 0.0, 1.0);
	float a = roughness * roughness;

	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 world_v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 world_r = reflect(-world_v, world_n);
	float nov = clamp(dot(world_n, world_v), 0.0, 1.0);
	vec3 env_f = sof_env_brdf(fres_col, nov, a);
	vec3 env_spec = env_f * sof_sample_env(env_map, has_env_map, world_r, sof_spec_mip(a, env_max_mip)) * env_intensity;

	float hex = triplanar_hex(v_local_pos, v_local_nrm, hex_scale);
	float scan = sin(v_local_pos.y * scan_freq - TIME * scan_speed) * 0.5 + 0.5;
	scan = pow(scan, 6.0);
	float sweep = pow(sin(v_local_pos.z * 0.004 - TIME * 1.4) * 0.5 + 0.5, 16.0);
	float glitch = step(0.92, sin(TIME * 17.0 + floor(v_local_pos.y * 0.04) * 12.7)) * glitch_strength;
	float rim = pow(1.0 - nov, rim_power) * rim_intensity;
	float panel = clamp(dot(alb_s.rgb, vec3(0.3, 0.59, 0.11)), 0.15, 1.0);

	vec3 holo = holo_color * (0.055 * panel + hex * hex_intensity * (0.35 + 0.65 * (rim + sweep)) + scan * scan_intensity);
	holo += holo_accent * (rim + sweep * 0.65 + glitch);

	float g_val = pow(max(rmpg.a * rmpg.a, 0.0), 1.2);
	vec3 em_rgb = glow_color * g_val;
	if (has_emissive_tex) {
		em_rgb += texture(emissive_tex, UV).rgb * glow_color;
	}
	vec3 emission = env_spec + holo + em_rgb * glow_intensity;
	if (sof_apply_death_dissolve(death_local, albedo, emission)) {
		discard;
	}

	ALBEDO = albedo;
	BACKLIGHT = fres_col;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	EMISSION = emission;
}

void light() {
	vec3 d_out, s_out;
	sof_direct_brdf(NORMAL, normalize(v_view_gn), VIEW, LIGHT, ALBEDO, BACKLIGHT, ROUGHNESS, d_out, s_out);
	vec3 lc = LIGHT_COLOR * ATTENUATION * direct_intensity;
	DIFFUSE_LIGHT += d_out * lc;
	SPECULAR_LIGHT += s_out * lc;
}
