shader_type spatial;
render_mode ambient_light_disabled, cull_back;

// 模板着色器：动态流光 / 能量脉冲纹（Pulse Flow）。
// 支持图案 UV 滚动、发光图案槽与沿舰艉(-Z)→舰艏(+Z)扫过的能量波纹。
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
uniform float env_intensity = 0.72;
uniform float direct_intensity = 1.0;
uniform float glow_intensity = 1.0;
uniform bool alpha_cutout = false;
uniform float alpha_scissor = 0.5;

uniform vec4 general_data = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec3 glow_color = vec3(1.0);
uniform float dirt_level = -0.5;

uniform vec3 mtl1_diffuse = vec3(0.03);
uniform vec3 mtl2_diffuse = vec3(0.02);
uniform vec3 mtl3_diffuse = vec3(0.015);
uniform vec3 mtl4_diffuse = vec3(0.02);
uniform vec3 mtl1_fresnel = vec3(0.08);
uniform vec3 mtl2_fresnel = vec3(0.25);
uniform vec3 mtl3_fresnel = vec3(0.06);
uniform vec3 mtl4_fresnel = vec3(0.45);
uniform vec4 mtl_gloss = vec4(0.65, 0.72, 0.45, 0.80);
uniform vec3 mtl1_dust = vec3(0.05);
uniform vec3 mtl2_dust = vec3(0.05);
uniform vec3 mtl3_dust = vec3(0.04);
uniform vec3 mtl4_dust = vec3(0.04);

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
uniform vec3 pmtl1_diffuse = vec3(0.02);
uniform vec3 pmtl1_fresnel = vec3(0.2, 0.8, 1.0);
uniform float pmtl1_gloss = 0.85;
uniform vec3 pmtl2_diffuse = vec3(0.02);
uniform vec3 pmtl2_fresnel = vec3(1.0, 0.35, 0.1);
uniform float pmtl2_gloss = 0.85;

// --- 动态流光与脉冲波参数 ---
uniform vec2 flow_speed = vec2(0.18, 0.0);
uniform float pulse_speed = 2.4;
uniform vec3 pat1_emissive_color = vec3(0.04, 0.72, 1.15);
uniform float pat1_emissive_intensity = 0.72;
uniform vec3 pat2_emissive_color = vec3(1.2, 0.28, 0.05);
uniform float pat2_emissive_intensity = 0.65;
uniform float wave_speed = 0.55;
uniform float wave_freq = 0.0022;
uniform float wave_sharpness = 18.0;
uniform vec3 wave_color = vec3(0.08, 0.82, 1.25);
uniform float wave_intensity = 0.85;
uniform float rim_intensity = 0.28;

varying vec3 v_view_gn;
varying vec3 v_local_pos;
varying vec2 v_pat1_uv;
varying vec2 v_pat2_uv;

void vertex() {
	v_local_pos = VERTEX;
	death_local = (VERTEX - death_center) / max(death_extent, vec3(0.001));
	v_view_gn = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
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
	vec2 uv1 = v_pat1_uv + flow_speed * TIME;
	float m1 = sof_sample_pattern_mask(pattern1_tex, pattern1_enabled, uv1, pattern1_proj_u, pattern1_proj_v, pattern1_clamp_uv);
	float m2 = sof_sample_pattern_mask(pattern2_tex, pattern2_enabled, v_pat2_uv, pattern2_proj_u, pattern2_proj_v, pattern2_clamp_uv);
	vec4 w1, w2;
	sof_pattern_weights(m1, m2, pattern1_target, pattern2_target, pattern_blend_mode, w1, w2);
	vec3 mtl_diff, mtl_fres;
	float mtl_g;
	sof_eval_4slot(mw, w1, w2, mtl1_diffuse, mtl2_diffuse, mtl3_diffuse, mtl4_diffuse, mtl1_fresnel, mtl2_fresnel, mtl3_fresnel, mtl4_fresnel, mtl_gloss, pmtl1_diffuse, pmtl1_fresnel, pmtl1_gloss, pmtl2_diffuse, pmtl2_fresnel, pmtl2_gloss, mtl_diff, mtl_fres, mtl_g);

	vec3 albedo;
	vec3 fres_col;
	float gloss;
	float ao_val = 1.0;
	if (full_pbr) {
		vec4 orm = has_orm_tex ? texture(orm_tex, UV) : vec4(1.0, clamp(1.0 - rmpg.r, 0.04, 1.0), rmpg.b, 1.0);
		ao_val = clamp(orm.r, 0.0, 1.0);
		float metal = clamp(orm.b, 0.0, 1.0);
		albedo = alb_s.rgb * (1.0 - metal);
		fres_col = mix(vec3(0.04), alb_s.rgb, metal);
		gloss = clamp(1.0 - orm.g, 0.0, 0.98);
	} else {
		float paint = clamp(rmpg.b * general_data.x, 0.0, 1.0);
		albedo = mix(mtl_diff, vec3(1.0), paint) * alb_s.rgb;
		fres_col = mix(mtl_fres, vec3(0.038384, 0.039352, 0.039165), paint);
		gloss = mix(mtl_g * rmpg.r, 0.4, paint);
	}

	if (dirt_level > 0.0) {
		float dirt = clamp(dirt_level * texture(dirt_tex, UV).r, 0.0, 1.0);
		albedo = mix(albedo, mtl1_dust, dirt * 0.65);
		gloss = mix(gloss, 0.12, dirt * 0.65);
	}

	float roughness = clamp(1.0 - gloss, 0.0, 1.0);
	float a = roughness * roughness;
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 world_v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 world_r = reflect(-world_v, world_n);
	float nov = clamp(dot(world_n, world_v), 0.0, 1.0);
	vec3 env_f = sof_env_brdf(fres_col, nov, a);
	vec3 env_diff = (vec3(1.0) - env_f) * albedo * sof_sample_env(env_map, has_env_map, world_n, max(env_max_mip - 1.0, 0.0)) * env_intensity * ao_val;
	vec3 env_spec = env_f * sof_sample_env(env_map, has_env_map, world_r, sof_spec_mip(a, env_max_mip)) * env_intensity * ao_val;

	// 脉动发光图案（按 mw 正确加权目标槽，并突出图案轮廓脉络避免整片过曝）+ 轴向扫描波
	float pulse = 0.72 + 0.28 * sin(TIME * pulse_speed);
	float s1 = clamp(dot(w1, mw), 0.0, 1.0);
	float s2 = clamp(dot(w2, mw), 0.0, 1.0);
	float seam_line = smoothstep(0.18, 0.48, s1) * (1.0 - smoothstep(0.54, 0.84, s1));
	float edge1 = clamp(seam_line * 2.1 + s1 * 0.14, 0.0, 1.0);
	float w_phase = sin((v_local_pos.z * wave_freq - TIME * wave_speed) * 6.2831853) * 0.5 + 0.5;
	float wave = pow(w_phase, wave_sharpness);
	float seam_hint = clamp(1.0 - rmpg.r * 0.55, 0.2, 1.0);
	float rim = pow(1.0 - nov, 3.4) * rim_intensity;

	float g_val = pow(max(rmpg.a * rmpg.a, 0.0), 1.2);
	vec3 em_rgb = glow_color * g_val;
	em_rgb += pat1_emissive_color * edge1 * pat1_emissive_intensity * (0.55 + 1.15 * wave) * pulse;
	em_rgb += pat2_emissive_color * s2 * pat2_emissive_intensity * (0.45 + 0.8 * wave) * pulse;
	em_rgb += wave_color * (wave * wave_intensity * seam_hint * 0.35 + rim * (0.45 + 0.55 * pulse));
	if (has_emissive_tex) {
		em_rgb += texture(emissive_tex, UV).rgb * glow_color * pulse;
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
