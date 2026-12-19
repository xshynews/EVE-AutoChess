shader_type spatial;
render_mode ambient_light_disabled, cull_back;

// EVE SOF quaddetailv5（叠加 3 层细节法线与反照率/菲涅尔混合，受 DetailSelector 控制）。
// 采样器总数：9（远低于 GLES3 16 上限）。

#include "res://scripts/visual/sof/eve_sof_brdf.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rmpg_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail1_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail2_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail3_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D pattern1_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D pattern2_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D env_map : source_color, filter_linear_mipmap, repeat_enable;

uniform bool has_env_map = false;
uniform float env_max_mip = 8.0;
uniform float env_intensity = 1.0;
uniform float direct_intensity = 1.0;
uniform float glow_intensity = 1.0;

uniform vec4 general_data = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec3 glow_color = vec3(1.0);
uniform vec4 detail_selector = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec4 detail1_data = vec4(8.0, 0.0, 0.0, 0.0);
uniform vec4 detail2_data = vec4(16.0, 0.0, 0.0, 0.0);
uniform vec4 detail3_data = vec4(32.0, 0.0, 0.0, 0.0);
uniform vec3 detail_albedo = vec3(0.5);
uniform vec3 detail_fresnel = vec3(0.04);

uniform vec3 mtl1_diffuse = vec3(0.5);
uniform vec3 mtl2_diffuse = vec3(0.2);
uniform vec3 mtl3_diffuse = vec3(0.1);
uniform vec3 mtl4_diffuse = vec3(0.0);
uniform vec3 mtl1_fresnel = vec3(0.04);
uniform vec3 mtl2_fresnel = vec3(0.2);
uniform vec3 mtl3_fresnel = vec3(0.04);
uniform vec3 mtl4_fresnel = vec3(0.8);
uniform vec4 mtl_gloss = vec4(0.4, 0.6, 0.6, 0.8);

uniform int pattern_blend_mode = 0;
uniform bool pattern1_enabled = false;
uniform bool pattern2_enabled = false;
uniform bool pattern1_mirrored = false;
uniform bool pattern2_mirrored = false;
uniform bool pattern1_clamp_uv = false;
uniform bool pattern2_clamp_uv = false;
uniform int pattern1_proj_u = 0;
uniform int pattern1_proj_v = 0;
uniform int pattern2_proj_u = 0;
uniform int pattern2_proj_v = 0;
uniform vec4 pattern1_target = vec4(1.0);
uniform vec4 pattern2_target = vec4(1.0);
uniform mat4 pattern1_inv_xform = mat4(1.0);
uniform mat4 pattern2_inv_xform = mat4(1.0);
uniform vec3 pmtl1_diffuse = vec3(0.5);
uniform vec3 pmtl1_fresnel = vec3(0.04);
uniform float pmtl1_gloss = 0.5;
uniform vec3 pmtl2_diffuse = vec3(0.5);
uniform vec3 pmtl2_fresnel = vec3(0.04);
uniform float pmtl2_gloss = 0.5;

varying vec3 v_view_gn;
varying vec3 v_world_gn;
varying vec2 v_pat1_uv;
varying vec2 v_pat2_uv;

void vertex() {
	death_local = (VERTEX - death_center) / max(death_extent, vec3(0.001));
	v_view_gn = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_gn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_pat1_uv = pattern1_enabled ? sof_project_pattern_uv(VERTEX, pattern1_inv_xform, pattern1_mirrored) : vec2(0.0);
	v_pat2_uv = pattern2_enabled ? sof_project_pattern_uv(VERTEX, pattern2_inv_xform, pattern2_mirrored) : vec2(0.0);
}

void fragment() {
	vec4 alb_s = texture(albedo_tex, UV);
	vec4 rmpg = texture(rmpg_tex, UV);
	vec4 mw = sof_material_weights(rmpg.g);
	float sel = clamp(dot(detail_selector, mw), 0.0, 1.0);

	vec4 d1 = texture(detail1_tex, UV * detail1_data.x + detail1_data.zw) + vec4(0.002, 0.002, 0.0, 0.0);
	vec4 d2 = texture(detail2_tex, UV * detail2_data.x + detail2_data.zw) + vec4(0.002, 0.002, 0.0, 0.0);
	vec4 d3 = texture(detail3_tex, UV * detail3_data.x + detail3_data.zw) + vec4(0.002, 0.002, 0.0, 0.0);
	float det_alpha = clamp(d1.a * detail1_data.y + d2.a * detail2_data.y + d3.a * detail3_data.y, 0.0, 1.0) * sel;

	vec2 base_nxy = (texture(normal_tex, UV).rg + 0.002) * 2.0 - 1.0;
	vec3 det_n = ((d1.xyz + d2.xyz + d3.xyz) * 2.0 - vec3(3.0)) * sel;
	vec3 n_ts = normalize(vec3(base_nxy, 1.0) + det_n);
	vec3 N = normalize(n_ts.z * NORMAL + n_ts.x * TANGENT + n_ts.y * BINORMAL);
	NORMAL = N;

	float m1 = sof_sample_pattern_mask(pattern1_tex, pattern1_enabled, v_pat1_uv, pattern1_proj_u, pattern1_proj_v, pattern1_clamp_uv);
	float m2 = sof_sample_pattern_mask(pattern2_tex, pattern2_enabled, v_pat2_uv, pattern2_proj_u, pattern2_proj_v, pattern2_clamp_uv);
	vec4 w1, w2;
	sof_pattern_weights(m1, m2, pattern1_target, pattern2_target, pattern_blend_mode, w1, w2);

	vec3 mtl_diff, mtl_fres;
	float mtl_g;
	sof_eval_4slot(
		mw, w1, w2,
		mtl1_diffuse, mtl2_diffuse, mtl3_diffuse, mtl4_diffuse,
		mtl1_fresnel, mtl2_fresnel, mtl3_fresnel, mtl4_fresnel,
		mtl_gloss,
		pmtl1_diffuse, pmtl1_fresnel, pmtl1_gloss,
		pmtl2_diffuse, pmtl2_fresnel, pmtl2_gloss,
		mtl_diff, mtl_fres, mtl_g
	);
	mtl_diff = mix(mtl_diff, detail_albedo, det_alpha);
	mtl_fres = mix(mtl_fres, detail_fresnel, det_alpha);

	float paint = clamp(rmpg.b * general_data.x, 0.0, 1.0);
	vec3 diff_col = mix(mtl_diff, vec3(1.0), paint);
	vec3 fres_col = mix(mtl_fres, vec3(0.038384, 0.039352, 0.039165), paint);
	float gloss = mix(mtl_g * rmpg.r, 0.4, paint);
	float roughness = clamp(1.0 - gloss, 0.0, 1.0);
	float a = roughness * roughness;
	vec3 albedo = diff_col * alb_s.rgb;

	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 world_v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 world_r = reflect(-world_v, world_n);
	vec3 env_f = sof_env_brdf(fres_col, clamp(dot(world_n, world_v), 0.0, 1.0), a);
	vec3 env_diff = (vec3(1.0) - env_f) * albedo * sof_sample_env(env_map, has_env_map, world_n, max(env_max_mip - 1.0, 0.0)) * env_intensity;
	vec3 env_spec = env_f * sof_sample_env(env_map, has_env_map, world_r, sof_spec_mip(a, env_max_mip)) * sof_horizon_occ(normalize(v_world_gn), world_r, a) * env_intensity;
	vec3 emission = env_diff + env_spec + glow_color * pow(max(rmpg.a * rmpg.a, 0.0), 1.2) * glow_intensity;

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
