shader_type spatial;
render_mode ambient_light_disabled, cull_back;

// EVE PaperDoll skinnedavatarbrdf_detailed / linear / doublelinear / singlepassskin / clothavatarlinear。
// [NOTE] 本 shader（及 pd_hair_opaque）为不透明着色器，保留 CutMaskMap / alpha_cutout discard
//   以避免深度排序错叠（与 fx_debris.gdshader / ship_hull.gdshader 一致）；半透明变体
//   pd_avatar_trans / pd_hair_trans 已按提交 91b4450 改为 alive 遮罩，不含 discard。
// 采样器总数：9（含可选 cloth_disp_tex，远低于 GLES3 16 上限）。

uniform sampler2D diffuse_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D specular_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_detail_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D cut_mask_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D brdf_lut : filter_linear, repeat_disable;
uniform sampler2D ndotl_lut : source_color, filter_linear, repeat_disable;
uniform sampler2D refl_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform bool has_normal_detail = false;
uniform bool has_cut_mask = true;
uniform bool has_refl = false;
uniform bool is_skin = false;
uniform bool is_double_mat = false;

uniform vec4 transform_uv0 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 diffuse_color = vec4(1.0);
uniform vec4 spec_color = vec4(1.0);
uniform vec4 spec_curve = vec4(0.0, 50.0, 0.0, 0.0); // x=exp1, y=exp2, z=lobe1_weight, w=min_exp
uniform vec4 spec_factors = vec4(1.0, 0.0, 0.0, 0.0); // x=scale, y=bias, z=gloss_pow
uniform vec4 mat_lib_id = vec4(0.0);
uniform vec4 cutout_color = vec4(0.0);
uniform float cut_mask_influence = 0.0;
uniform float normal_detail_strength = 0.0;
uniform float normal_detail_tiling = 8.0;
uniform float skin_glow_threshold = 2.0;
uniform vec4 skin_glow_color = vec4(1.0);
uniform vec4 cube_refl = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec4 cube_refl_color = vec4(1.0);

// 2nd material blend (driven by normal_tex.a in EVE double shaders)
uniform vec4 mat2_spec_color = vec4(1.0);
uniform vec4 mat2_spec_curve = vec4(5.0, 20.0, 1.0, 0.0);
uniform vec4 mat2_spec_factors = vec4(0.5, 1.0, 0.0, 0.0);
uniform vec4 mat2_lib_id = vec4(0.0);

uniform bool has_cloth = false;
uniform sampler2D cloth_disp_tex : filter_nearest, repeat_disable;
uniform int cloth_tex_width = 128;
uniform int cloth_tex_rows = 1;
uniform int cloth_vert_offset = 0;
uniform float cloth_normal_blend = 0.0;

uniform float ambient_intensity = 0.22;
uniform float direct_intensity = 1.0;

void vertex() {
	if (has_cloth) {
		int cid = VERTEX_ID + cloth_vert_offset;
		int ty = cid / cloth_tex_width;
		int tx = cid - ty * cloth_tex_width;
		vec4 cd = texelFetch(cloth_disp_tex, ivec2(tx, ty), 0);
		VERTEX += cd.xyz;
		if (cloth_normal_blend > 0.001) {
			vec4 nd = texelFetch(cloth_disp_tex, ivec2(tx, ty + cloth_tex_rows), 0);
			if (nd.w > 0.001) {
				NORMAL = normalize(mix(NORMAL, nd.xyz, nd.w * cloth_normal_blend));
			}
		}
	}
}

vec2 dir_to_eq(vec3 d) {
	vec3 n = d / max(length(d), 1e-6);
	return vec2(atan(n.x, abs(n.x) + abs(n.z) < 1e-6 ? 1e-6 : n.z) * 0.15915494 + 0.5, 0.5 - asin(clamp(n.y, -1.0, 1.0)) * 0.31830989);
}

void fragment() {
	// 导出 .glb 保留原 .gr2 局部 [0,1] UV0/UV2，按 UVCalculator::ApplyUVs 提供的 TransformUV0 映射到图集象限。
	vec2 local_uv = UV;
	vec2 atlas_uv = mix(transform_uv0.xy, transform_uv0.zw, UV);
	vec2 mask_uv = mix(transform_uv0.xy, transform_uv0.zw, UV2);
	vec4 diff = texture(diffuse_tex, atlas_uv);
	if (has_cut_mask && cut_mask_influence > 0.001) {
		float cm = texture(cut_mask_tex, mask_uv).r;
		float a = (cut_mask_influence < 1.0)
			? mix(diff.a, cm, cut_mask_influence)
			: clamp(cm + diff.a - 1.0, 0.0, 1.0);
		if (a < 0.35) {
			discard;
		}
	}

	vec4 spec = texture(specular_tex, atlas_uv);
	vec4 nrm_s = texture(normal_tex, atlas_uv);
	vec2 det_off = vec2(0.0);
	if (has_normal_detail && normal_detail_strength > 0.001) {
		det_off = (texture(normal_detail_tex, local_uv * normal_detail_tiling).rg - 0.5) * normal_detail_strength * 0.5;
	}
	vec2 nxy = (nrm_s.rg + vec2(0.0175, 0.0100) + det_off) * 2.0 - 1.0;
	float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.0));
	vec3 N = normalize(nz * NORMAL + nxy.x * TANGENT + nxy.y * BINORMAL);
	NORMAL = N;

	vec3 alb = diff.rgb * diffuse_color.rgb;
	// 轻微的肤色 cutout 保护
	if (cutout_color.a > 0.5 && length(diff.rgb - cutout_color.rgb) < 0.02) {
		discard;
	}

	float mb = is_double_mat ? clamp(nrm_s.a, 0.0, 1.0) : 0.0;
	vec3 s_col = mix(spec_color.rgb, mat2_spec_color.rgb, mb);
	float s_scale = mix(spec_factors.x, mat2_spec_factors.x, mb);
	vec3 spec_rgb = min(spec.rgb * s_col * s_scale, vec3(2.0));

	float lib_id = mix(mat_lib_id.x, mat2_lib_id.x, mb);
	float lv = clamp(lib_id * 0.03125 + 0.015625, 0.0, 1.0);

	// 柔光环境 + 反射（近似原版 SH + ClothingReflectionCube）
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 wv = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float nov = abs(dot(wn, wv));
	vec3 brdf = texture(brdf_lut, vec2(clamp(nov, 0.0, 1.0), lv)).rgb;
	float hemi = wn.y * 0.5 + 0.5;
	vec3 amb_col = mix(vec3(0.06, 0.065, 0.085), vec3(0.36, 0.35, 0.34), hemi);
	if (is_skin) {
		amb_col = mix(amb_col, amb_col * vec3(1.05, 0.96, 0.92), 0.5);
	}
	vec3 emission = alb * amb_col * ambient_intensity * max(brdf.b, 0.35);

	float refl_str = cube_refl.x * max(brdf.r + brdf.g, 0.15);
	if (has_refl && refl_str > 0.001) {
		vec3 wr = reflect(-wv, wn);
		vec3 rc = textureLod(refl_tex, dir_to_eq(wr), (1.0 - spec.a) * 4.0).rgb;
		emission += rc * cube_refl_color.rgb * refl_str * spec_rgb;
	}
	if (spec.a > skin_glow_threshold) {
		emission += skin_glow_color.rgb * (spec.a - skin_glow_threshold) * 0.45;
	}

	ALBEDO = alb;
	BACKLIGHT = spec_rgb;
	ROUGHNESS = clamp(spec.a, 0.0, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.0;
	EMISSION = emission;
}

void light() {
	float nol = dot(NORMAL, LIGHT);
	float nol_sat = clamp(nol, 0.0, 1.0);
	float nov = abs(dot(NORMAL, VIEW));
	float lv = clamp(mat_lib_id.x * 0.03125 + 0.015625, 0.0, 1.0);
	vec3 brdf = texture(brdf_lut, vec2(clamp(nov, 0.0, 1.0), lv)).rgb;
	vec3 wrap_d = texture(ndotl_lut, vec2(nol * 0.5 + 0.5, lv)).rgb;
	if (is_skin) {
		// 柔和次表面暖色散射兜底
		float wrap = clamp((nol + 0.28) / 1.28, 0.0, 1.0);
		wrap_d = mix(vec3(nol_sat), vec3(wrap, wrap * 0.90, wrap * 0.82), 0.72);
	} else {
		wrap_d = max(wrap_d, vec3(nol_sat));
	}

	vec3 H = VIEW + LIGHT;
	H /= max(length(H), 1e-6);
	float noh = clamp(dot(NORMAL, H), 1e-6, 1.0);
	float gloss_a = clamp(ROUGHNESS, 1e-6, 1.0);
	vec2 exp_xy = mix(vec2(spec_curve.w + 1.0), max(spec_curve.xy, vec2(1.0)), pow(gloss_a, spec_factors.z + 1.0));
	float lobe = (spec_curve.z * pow(noh, exp_xy.x) + pow(noh, exp_xy.y)) * nol_sat;
	vec3 spec_f = mix(vec3(brdf.r), BACKLIGHT, clamp(brdf.g, 0.0, 1.0)) + BACKLIGHT * 0.35;

	vec3 lc = LIGHT_COLOR * ATTENUATION * direct_intensity * 0.31830989;
	DIFFUSE_LIGHT += wrap_d * max(brdf.b, 0.65) * lc;
	SPECULAR_LIGHT += spec_f * lobe * lc * (is_skin ? 0.045 : 0.12);
}
