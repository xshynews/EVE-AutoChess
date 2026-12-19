shader_type spatial;
render_mode ambient_light_disabled, cull_back;

// 模板着色器：星海 / 虚空视窗装甲（Galactic Window）。
// 在指定材质槽或图案遮罩内，以视线方向视差采样星云与双层程序闪烁星点，零额外必选贴图。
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

uniform vec3 mtl1_diffuse = vec3(0.02);
uniform vec3 mtl2_diffuse = vec3(0.02);
uniform vec3 mtl3_diffuse = vec3(0.05);
uniform vec3 mtl4_diffuse = vec3(0.02);
uniform vec3 mtl1_fresnel = vec3(0.15);
uniform vec3 mtl2_fresnel = vec3(0.15);
uniform vec3 mtl3_fresnel = vec3(0.55);
uniform vec3 mtl4_fresnel = vec3(0.95, 0.80, 0.42);
uniform vec4 mtl_gloss = vec4(0.9, 0.9, 0.75, 0.92);
uniform vec3 mtl1_dust = vec3(0.04);
uniform vec3 mtl2_dust = vec3(0.04);
uniform vec3 mtl3_dust = vec3(0.05);
uniform vec3 mtl4_dust = vec3(0.05);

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
uniform vec3 pmtl1_diffuse = vec3(0.01);
uniform vec3 pmtl1_fresnel = vec3(0.8);
uniform float pmtl1_gloss = 0.9;
uniform vec3 pmtl2_diffuse = vec3(0.01);
uniform vec3 pmtl2_fresnel = vec3(0.8);
uniform float pmtl2_gloss = 0.9;

// --- 星海视窗参数 ---
uniform vec4 galactic_slot_mask = vec4(1.0, 0.85, 0.0, 0.0); // 默认作用于 Mtl1 & Mtl2，保留金属骨架与金饰
uniform bool galactic_use_pattern1 = false;
uniform vec3 nebula_tint_a = vec3(0.14, 0.05, 0.42);
uniform vec3 nebula_tint_b = vec3(0.08, 0.58, 0.95);
uniform float nebula_boost = 0.85;
uniform float star_density = 180.0;
uniform float star_brightness = 2.8;
uniform float swirl_speed = 0.06;
uniform vec3 edge_rim_color = vec3(0.45, 0.75, 1.35);

varying vec3 v_view_gn;
varying vec2 v_pat1_uv;
varying vec2 v_pat2_uv;

void vertex() {
	death_local = (VERTEX - death_center) / max(death_extent, vec3(0.001));
	v_view_gn = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_pat1_uv = pattern1_enabled ? sof_project_pattern_uv(VERTEX, pattern1_inv_xform, pattern1_mirrored) : vec2(0.0);
	v_pat2_uv = pattern2_enabled ? sof_project_pattern_uv(VERTEX, pattern2_inv_xform, pattern2_mirrored) : vec2(0.0);
}

float hash31(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p.zxy, p.yxz + 19.19);
	return fract(p.x * p.y * p.z);
}

float vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float fbm_nebula(vec3 p) {
	float v = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 4; i++) {
		v += amp * vnoise3(p);
		p = p * 2.07 + vec3(13.1, 7.7, 19.3);
		amp *= 0.5;
	}
	return v;
}

float star_layer(vec3 dir, float scale, float threshold, float t) {
	vec3 g = dir * scale;
	vec3 id = floor(g);
	vec3 f = fract(g) - 0.5;
	float h = hash31(id);
	if (h < threshold) {
		return 0.0;
	}
	vec3 jitter = vec3(hash31(id + 1.7), hash31(id + 3.1), hash31(id + 5.9)) - 0.5;
	float d = length(f - jitter * 0.55);
	float tw = 0.65 + 0.35 * sin(t * (2.0 + h * 4.0) + h * 40.0);
	return smoothstep(0.18, 0.02, d) * tw * ((h - threshold) / (1.0 - threshold));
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

	float gal_m = clamp(dot(mw, galactic_slot_mask), 0.0, 1.0);
	if (galactic_use_pattern1 && pattern1_enabled) {
		gal_m *= clamp(m1, 0.0, 1.0);
	}
	// 轻微保留装甲接缝暗线（albedo 明度）
	float panel_ao = clamp(dot(alb_s.rgb, vec3(0.3, 0.59, 0.11)) * 1.4, 0.18, 1.0);

	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 world_v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float nov = clamp(dot(world_n, world_v), 0.0, 1.0);

	// 视差旋转星云方向（深黑虚空底色 + 高对比度程序化星云丝带 + 双层闪烁星点）
	float ang = TIME * swirl_speed;
	float ca = cos(ang); float sa = sin(ang);
	vec3 vd = normalize(-world_v + world_n * 0.22);
	vec3 rdir = vec3(vd.x * ca - vd.z * sa, vd.y, vd.x * sa + vd.z * ca);
	vec3 neb_raw = sof_sample_env(env_map, has_env_map, rdir, 1.2);
	float n1 = fbm_nebula(rdir * 5.2 + vec3(0.0, TIME * 0.02, 0.0));
	float n2 = fbm_nebula(rdir * 11.5 - vec3(n1 * 2.4));
	float cloud = smoothstep(0.42, 0.86, n1 * 0.65 + n2 * 0.50);
	float ridge = pow(clamp(1.0 - abs(n2 * 2.0 - 1.0), 0.0, 1.0), 3.0) * smoothstep(0.35, 0.75, n1);
	vec3 void_base = vec3(0.004, 0.003, 0.014);
	vec3 band = mix(nebula_tint_a, nebula_tint_b, clamp(n2 * 1.15 + ridge * 0.5, 0.0, 1.0));
	vec3 neb_col = void_base + (band * (cloud * 0.34 + ridge * 0.48) + neb_raw * nebula_tint_a * 0.16) * nebula_boost;
	float stars = star_layer(rdir, star_density, 0.968, TIME) + star_layer(vd, star_density * 1.9, 0.984, TIME * 1.3) * 0.8;
	vec3 rim = edge_rim_color * pow(1.0 - nov, 3.4) * 0.42;
	vec3 cosmic = (neb_col + vec3(0.88, 0.94, 1.0) * stars * star_brightness + rim) * panel_ao;

	// 视窗内部压暗漫反射、保留玻璃清漆高光
	albedo = mix(albedo, vec3(0.008), gal_m);
	fres_col = mix(fres_col, vec3(0.18, 0.24, 0.35), gal_m);
	gloss = mix(gloss, 0.92, gal_m);

	float roughness = clamp(1.0 - gloss, 0.0, 1.0);
	float a = roughness * roughness;
	vec3 world_r = reflect(-world_v, world_n);
	vec3 env_f = sof_env_brdf(fres_col, nov, a);
	vec3 env_diff = (vec3(1.0) - env_f) * albedo * sof_sample_env(env_map, has_env_map, world_n, max(env_max_mip - 1.0, 0.0)) * env_intensity * ao_val;
	vec3 env_spec = env_f * sof_sample_env(env_map, has_env_map, world_r, sof_spec_mip(a, env_max_mip)) * env_intensity * ao_val;

	float g_val = pow(max(rmpg.a * rmpg.a, 0.0), 1.2);
	vec3 em_rgb = glow_color * g_val;
	if (has_emissive_tex) {
		em_rgb += texture(emissive_tex, UV).rgb * glow_color;
	}
	vec3 emission = env_diff + env_spec + cosmic * gal_m + em_rgb * glow_intensity;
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
