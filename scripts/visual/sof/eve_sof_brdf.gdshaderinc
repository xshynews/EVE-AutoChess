// EVE Online Serenity 24.01 (quadv5) 精确 Spec-Gloss BRDF、材质分区、SKINR 图案投影与击毁溶解公共库。
// 同时兼容 Forward+ (D3D12/Vulkan) 与 gl_compatibility (GLES3)。

#include "res://scripts/visual/fx_hull_destruction.gdshaderinc"
instance uniform float skill_albedo_gain = 1.0;

vec4 sof_material_weights(float m) {
	return clamp(1.031915 - abs((vec4(m) - vec4(0.0, 0.33333334, 0.66666669, 1.0)) * 3.191489), vec4(0.0), vec4(1.0));
}

float sof_horizon_occ(vec3 ng, vec3 dir, float a) {
	return clamp(10.0 * (1.0 - a) * dot(ng, dir) + 1.0, 0.0, 1.0);
}

// Lazarov EnvBRDF（quadv5__Main__p0__PS 精确系数）
vec3 sof_env_brdf(vec3 f0, float nov, float a) {
	float g_lin = 1.0 - a;
	vec4 t = g_lin * vec4(1.041667, 0.475, 0.018229, 0.25) + vec4(0.0, 0.0, -0.015625, 0.75);
	float bias = t.x * min(exp2(-9.28 * clamp(nov, 0.0, 1.0)), t.y) + t.z;
	return clamp(f0 * (t.w - bias) + bias, vec3(0.0), vec3(1.0));
}

// EVE 镜面环境贴图 mip 计算（quadv5__Main__p0__PS 精确系数）
float sof_spec_mip(float a, float max_mip) {
	if (a < 0.000526) {
		return 0.0;
	}
	float a2 = a * a;
	float a4 = max(a2 * a2, 1e-12);
	float frac = clamp(1.0 - log2(max(2.0 / a4 - 1.0, 1.0)) * 0.035714286, 0.0, 1.0);
	return frac * max_mip;
}

vec2 sof_dir_to_equirect(vec3 d) {
	vec3 n = d / max(length(d), 1e-6);
	float lon = atan(n.x, abs(n.x) + abs(n.z) < 1e-6 ? 1e-6 : n.z);
	float lat = asin(clamp(n.y, -1.0, 1.0));
	return vec2(lon * 0.15915494 + 0.5, 0.5 - lat * 0.31830989);
}

vec3 sof_sample_env(sampler2D env_tex, bool has_env, vec3 world_dir, float lod) {
	if (!has_env) {
		vec3 d = world_dir / max(length(world_dir), 1e-6);
		vec3 bot = vec3(0.05, 0.07, 0.11);
		vec3 mid = vec3(0.14, 0.13, 0.16);
		vec3 top = vec3(0.28, 0.23, 0.19);
		float h = d.y * 0.5 + 0.5;
		return h < 0.5 ? mix(bot, mid, h * 2.0) : mix(mid, top, (h - 0.5) * 2.0);
	}
	return textureLod(env_tex, sof_dir_to_equirect(world_dir), lod).rgb;
}

// mode: 0 = Clamp (TA_BORDER, 越界返回 0), 1 = Repeat (TA_WRAP), 2 = Border (TA_CLAMP)
float sof_sample_pattern_mask(sampler2D tex, bool enabled, vec2 uv, int mode_u, int mode_v, bool clamp_uv) {
	if (!enabled) {
		return 0.0;
	}
	vec2 p = clamp_uv ? clamp(uv, vec2(0.0), vec2(1.0)) : uv;
	if (mode_u == 0 && (p.x < 0.0 || p.x > 1.0)) {
		return 0.0;
	}
	if (mode_v == 0 && (p.y < 0.0 || p.y > 1.0)) {
		return 0.0;
	}
	if (mode_u == 1) {
		p.x = fract(p.x);
	} else if (mode_u == 2) {
		p.x = clamp(p.x, 0.0, 1.0);
	}
	if (mode_v == 1) {
		p.y = fract(p.y);
	} else if (mode_v == 2) {
		p.y = clamp(p.y, 0.0, 1.0);
	}
	return texture(tex, p).r;
}

// 5 种原版 BLEND_MODE（quadv5_ppt__BLEND_MODE_*__PS 反汇编精确公式）
void sof_pattern_weights(float m1, float m2, vec4 t1, vec4 t2, int blend_mode, out vec4 w1, out vec4 w2) {
	if (blend_mode == 1) {
		// SUBTRACT
		w1 = max(m1 - m2, 0.0) * t1;
		w2 = vec4(0.0);
	} else if (blend_mode == 2) {
		// EXCLUSION
		w1 = clamp(m1 + m2 - 2.0 * m1 * m2, 0.0, 1.0) * t1;
		w2 = vec4(0.0);
	} else if (blend_mode == 3) {
		// NESTED
		w1 = m1 * t1;
		w2 = (m1 * m2) * t2;
	} else if (blend_mode == 4) {
		// NESTED_INVERTED
		w1 = m1 * t1;
		w2 = ((1.0 - m1) * m2) * t2;
	} else {
		// OVERLAY (0)
		w1 = m1 * t1;
		w2 = m2 * t2;
	}
}

void sof_eval_4slot(
	vec4 mw, vec4 w1, vec4 w2,
	vec3 d1, vec3 d2, vec3 d3, vec3 d4,
	vec3 f1, vec3 f2, vec3 f3, vec3 f4,
	vec4 gloss4,
	vec3 pd1, vec3 pf1, float pg1,
	vec3 pd2, vec3 pf2, float pg2,
	out vec3 out_diff, out vec3 out_fres, out float out_gloss
) {
	vec3 cd1 = mix(mix(d1, pd1, w1.x), pd2, w2.x);
	vec3 cd2 = mix(mix(d2, pd1, w1.y), pd2, w2.y);
	vec3 cd3 = mix(mix(d3, pd1, w1.z), pd2, w2.z);
	vec3 cd4 = mix(mix(d4, pd1, w1.w), pd2, w2.w);
	out_diff = cd1 * mw.x + cd2 * mw.y + cd3 * mw.z + cd4 * mw.w;

	vec3 cf1 = mix(mix(f1, pf1, w1.x), pf2, w2.x);
	vec3 cf2 = mix(mix(f2, pf1, w1.y), pf2, w2.y);
	vec3 cf3 = mix(mix(f3, pf1, w1.z), pf2, w2.z);
	vec3 cf4 = mix(mix(f4, pf1, w1.w), pf2, w2.w);
	out_fres = cf1 * mw.x + cf2 * mw.y + cf3 * mw.z + cf4 * mw.w;

	float cg1 = mix(mix(gloss4.x, pg1, w1.x), pg2, w2.x);
	float cg2 = mix(mix(gloss4.y, pg1, w1.y), pg2, w2.y);
	float cg3 = mix(mix(gloss4.z, pg1, w1.z), pg2, w2.z);
	float cg4 = mix(mix(gloss4.w, pg1, w1.w), pg2, w2.w);
	out_gloss = cg1 * mw.x + cg2 * mw.y + cg3 * mw.z + cg4 * mw.w;
}

// 直接光 Spec-Gloss GGX（quadv5__Main__p0__PS 精确公式）
void sof_direct_brdf(
	vec3 N, vec3 Ng, vec3 V, vec3 L,
	vec3 albedo, vec3 f0, float roughness,
	out vec3 out_diff, out vec3 out_spec
) {
	float nol = clamp(dot(N, L), 0.0, 1.0);
	if (nol <= 0.0) {
		out_diff = vec3(0.0);
		out_spec = vec3(0.0);
		return;
	}
	float a = max(roughness * roughness, 0.002);
	float a2 = a * a;
	float nov = abs(dot(V, N)) + 1e-5;
	vec3 H = V + L;
	H /= max(length(H), 1e-6);
	float noh = clamp(dot(N, H), 0.0, 1.0);
	float loh = clamp(dot(L, H), 0.0, 1.0);

	float om_loh = 1.0 - loh;
	float om_loh2 = om_loh * om_loh;
	vec3 F = f0 + (vec3(1.0) - f0) * (om_loh2 * om_loh2 * om_loh);

	float denom = noh * noh * (a2 - 1.0) + 1.0;
	float D = a2 / max(3.14159265 * denom * denom, 1e-7);

	float vis = 0.5 / max(nov * (nol * (1.0 - a) + a) + nol * (nov * (1.0 - a) + a), 1e-7);
	float hocc = sof_horizon_occ(Ng, L, a);

	// Godot 4 在 light() 结束后自动将 DIFFUSE_LIGHT 乘以 ALBEDO；
	// 同时除以 PI（0.31830989）与 Godot 标准 LIGHT_COLOR 能量单位对齐，避免亮色装甲过曝泛白。
	out_diff = nol * (vec3(1.0) - F) * hocc * 0.31830989;
	out_spec = nol * (D * vis * F) * hocc;
}

vec2 sof_project_pattern_uv(vec3 local_pos, mat4 inv_mask, bool mirrored) {
	vec3 p = mirrored ? vec3(abs(local_pos.x), local_pos.y, local_pos.z) : local_pos;
	return (inv_mask * vec4(p, 1.0)).xy * 0.5 + 0.5;
}

// [NOTE] 调用本函数的不透明船体着色器（ship_sof_quad* / heat / sails / oil / templates/*）
//   与原版 ship_hull.gdshader、fx_debris.gdshader 一致，保留 discard 用于击毁溶解与
//   alpha_cutout（改用 blend_mix 会引入不透明船体深度排序错误）。透明管线
//   ship_sof_glass 已按提交 91b4450 改为 alive 遮罩，不含 discard。
//   参考：Godot 4.7.2 D3D12 + Intel Arc (Xe2) 上游 issue godotengine/godot#120857。
bool sof_apply_death_dissolve(vec3 d_local, inout vec3 albedo, inout vec3 emission) {
	if (!death_active) {
		albedo *= skill_albedo_gain;
		return false;
	}
	vec3 p = d_local * 5.0 + vec3(death_seed);
	vec2 cells = death_cells(p * 1.8);
	float noise = death_noise(p * 2.0) * 0.67 + death_noise(p * 5.1) * 0.33;
	float heat = smoothstep(0.10, 0.36, age);
	float dissolve = smoothstep(0.34, 1.30, age);
	float threshold = mix(-0.08, 1.08, dissolve);
	if (noise < threshold) {
		return true;
	}
	float cracks = exp(-pow(abs(cells.y) * 32.0, 2.0));
	float edge = (1.0 - smoothstep(0.0, 0.075, noise - threshold)) * step(0.01, dissolve);
	float hot = (cracks * 0.65 + edge * 1.5) * heat;
	albedo *= mix(1.0, 0.24, heat);
	emission += vec3(1.0, 0.18, 0.025) * hot * 3.0 + vec3(1.0, 0.68, 0.20) * pow(max(hot, 0.0), 3.0) * 1.2;
	return false;
}
