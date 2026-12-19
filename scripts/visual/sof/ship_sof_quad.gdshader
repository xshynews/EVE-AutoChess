shader_type spatial;
render_mode ambient_light_disabled, cull_back;

// EVE SOF quadv5（含 SOPPT 双槽图案投影、5 种 BLEND_MODE、灰尘、全彩 PBR 直通与击毁溶解）。
// 采样器总数：10（远低于 GLES3 16 上限）。

#include "res://scripts/visual/sof/eve_sof_brdf.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rmpg_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D dust_noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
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
uniform float env_intensity = 1.0;
uniform float direct_intensity = 1.0;
uniform float glow_intensity = 1.0;
uniform bool alpha_cutout = false;
uniform float alpha_scissor = 0.5;

uniform vec4 general_data = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec3 glow_color = vec3(1.0);
uniform float dirt_level = -0.5;

uniform vec3 mtl1_diffuse = vec3(0.5);
uniform vec3 mtl2_diffuse = vec3(0.2);
uniform vec3 mtl3_diffuse = vec3(0.1);
uniform vec3 mtl4_diffuse = vec3(0.0);

uniform vec3 mtl1_fresnel = vec3(0.04);
uniform vec3 mtl2_fresnel = vec3(0.2);
uniform vec3 mtl3_fresnel = vec3(0.04);
uniform vec3 mtl4_fresnel = vec3(0.8);

uniform vec4 mtl_gloss = vec4(0.4, 0.6, 0.6, 0.8);

uniform vec3 mtl1_dust = vec3(0.08);
uniform vec3 mtl2_dust = vec3(0.06);
uniform vec3 mtl3_dust = vec3(0.03);
uniform vec3 mtl4_dust = vec3(0.02);

// Pattern projection (SOPPT)
uniform int pattern_blend_mode = 0; // 0=overlay,1=subtract,2=exclusion,3=nested,4=nested_inverted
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
	if (alpha_cutout && alb_s.a < alpha_scissor) {
		discard;
	}
	vec4 rmpg = texture(rmpg_tex, UV);
	vec2 nxy = (texture(normal_tex, UV).rg + 0.002) * 2.0 - 1.0;
	vec3 N = normalize(NORMAL + nxy.x * TANGENT + nxy.y * BINORMAL);
	NORMAL = N;

	vec4 mw = sof_material_weights(rmpg.g);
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

	vec3 albedo;
	vec3 fres_col;
	float gloss;
	float ao_val = 1.0;

	if (full_pbr) {
		// 全彩 PBR 直通（DCC 自由绘制痛船/金属手绘，打破 4 槽与 PaintMaskMap 非金属锁）
		vec4 orm = has_orm_tex
			? texture(orm_tex, UV)
			: vec4(1.0, clamp(1.0 - rmpg.r, 0.04, 1.0), rmpg.b, 1.0);
		ao_val = clamp(orm.r, 0.0, 1.0);
		float metal = clamp(orm.b, 0.0, 1.0);
		albedo = alb_s.rgb * (1.0 - metal);
		fres_col = mix(vec3(0.04), alb_s.rgb, metal);
		gloss = clamp(1.0 - orm.g, 0.0, 0.98);
		float s1 = clamp(dot(w1, mw), 0.0, 1.0);
		float s2 = clamp(dot(w2, mw), 0.0, 1.0);
		if (s1 > 0.001) {
			albedo = mix(albedo, pmtl1_diffuse, s1);
			fres_col = mix(fres_col, pmtl1_fresnel, s1);
			gloss = mix(gloss, pmtl1_gloss, s1);
		}
		if (s2 > 0.001) {
			albedo = mix(albedo, pmtl2_diffuse, s2);
			fres_col = mix(fres_col, pmtl2_fresnel, s2);
			gloss = mix(gloss, pmtl2_gloss, s2);
		}
		if (dirt_level > 0.0) {
			float d_mask = texture(dirt_tex, UV).r;
			float d_noise = texture(dust_noise_tex, UV * 8.0).r;
			float dirt = clamp(dirt_level * d_mask * mix(0.65, 1.25, d_noise), 0.0, 1.0);
			vec3 dust_col = mtl1_dust;
			albedo = mix(albedo, dust_col, dirt * 0.7);
			gloss = mix(gloss, 0.12, dirt * 0.7);
			fres_col = mix(fres_col, vec3(0.035), dirt * 0.5);
		}
	} else {
		// 漆面遮罩（PaintMaskMap * GeneralData.x）
		float paint = clamp(rmpg.b * general_data.x, 0.0, 1.0);
		vec3 diff_col = mix(mtl_diff, vec3(1.0), paint);
		fres_col = mix(mtl_fres, vec3(0.038384, 0.039352, 0.039165), paint);
		gloss = mix(mtl_g * rmpg.r, 0.4, paint);

		// 灰尘混合
		if (dirt_level > 0.0) {
			float d_mask = texture(dirt_tex, UV).r;
			float d_noise = texture(dust_noise_tex, UV * 8.0).r;
			float dirt = clamp(dirt_level * d_mask * mix(0.65, 1.25, d_noise), 0.0, 1.0);
			vec3 dust_col = mtl1_dust * mw.x + mtl2_dust * mw.y + mtl3_dust * mw.z + mtl4_dust * mw.w;
			diff_col = mix(diff_col, dust_col, dirt * 0.7);
			gloss = mix(gloss, 0.12, dirt * 0.7);
			fres_col = mix(fres_col, vec3(0.035), dirt * 0.5);
		}
		albedo = diff_col * alb_s.rgb;
	}

	float roughness = clamp(1.0 - gloss, 0.0, 1.0);
	float a = roughness * roughness;

	// IBL（Lazarov EnvBRDF + 视界遮蔽）
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 world_v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 world_r = reflect(-world_v, world_n);
	vec3 world_gn = normalize(v_world_gn);
	float nov = clamp(dot(world_n, world_v), 0.0, 1.0);
	vec3 env_f = sof_env_brdf(fres_col, nov, a);
	float smip = sof_spec_mip(a, env_max_mip);
	vec3 env_diff = (vec3(1.0) - env_f) * albedo * sof_sample_env(env_map, has_env_map, world_n, max(env_max_mip - 1.0, 0.0)) * env_intensity * ao_val;
	vec3 env_spec = env_f * sof_sample_env(env_map, has_env_map, world_r, smip) * sof_horizon_occ(world_gn, world_r, a) * env_intensity * ao_val;

	// 自发光（pow(g^2, 1.2) == pow(g, 2.4)，另支持可选全彩 RGB emissive_tex）
	float g_val = pow(max(rmpg.a * rmpg.a, 0.0), 1.2);
	vec3 em_rgb = glow_color * g_val;
	if (has_emissive_tex) {
		em_rgb += texture(emissive_tex, UV).rgb * glow_color;
	}
	vec3 emission = env_diff + env_spec + em_rgb * glow_intensity;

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
