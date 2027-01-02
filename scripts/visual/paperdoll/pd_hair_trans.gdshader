shader_type spatial;
render_mode ambient_light_disabled, blend_mix, depth_draw_never, cull_disabled;

// EVE PaperDoll skinnedavatarhair_detailed Pass 1（半透明发丝边缘，next_pass 叠加）。

uniform sampler2D diffuse_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D specular_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D tangent_tex : filter_linear_mipmap, repeat_enable;

uniform vec4 transform_uv0 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 diffuse_color = vec4(1.0);
uniform vec4 hair_params = vec4(0.25, 1.0, 0.25, 0.0);
uniform vec4 hair_spec_factors1 = vec4(1.0, 0.1, 70.0, 1.0);
uniform vec4 hair_spec_color1 = vec4(1.0);
uniform vec4 hair_spec_factors2 = vec4(0.5, -0.1, 100.0, 1.0);
uniform vec4 hair_spec_color2 = vec4(1.0);
uniform float alpha_cutoff = 0.85;
uniform float ambient_intensity = 0.22;
uniform float direct_intensity = 1.0;

float kk_spec(vec3 T, vec3 H, float exp_p) {
	float th = dot(T, H);
	float sin_th = sqrt(max(1.0 - th * th, 0.0));
	return smoothstep(-1.0, 0.0, th) * pow(max(sin_th, 1e-6), max(exp_p, 1.0));
}

uniform bool has_cloth = false;
uniform sampler2D cloth_disp_tex : filter_nearest, repeat_disable;
uniform int cloth_tex_width = 128;
uniform int cloth_tex_rows = 1;
uniform int cloth_vert_offset = 0;
uniform float cloth_normal_blend = 0.0;

varying vec3 v_view_binormal;

void vertex() {
	if (has_cloth) {
		int cid = VERTEX_ID + cloth_vert_offset;
		int ty = cid / cloth_tex_width;
		int tx = cid - ty * cloth_tex_width;
		vec4 cd = texelFetch(cloth_disp_tex, ivec2(tx, ty), 0);
		VERTEX += cd.xyz;
	}
	v_view_binormal = normalize((MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 local_uv = UV;
	vec2 atlas_uv = mix(transform_uv0.xy, transform_uv0.zw, UV);
	vec4 diff = texture(diffuse_tex, atlas_uv);
	// blend_mix + depth_draw_never：用 alive 遮罩替代 discard，绕开 D3D12 + Intel Arc 缺陷（91b4450）
	float alive = step(0.02, diff.a) * (1.0 - step(alpha_cutoff, diff.a));
	vec4 spec = texture(specular_tex, atlas_uv);
	vec2 nxy = (texture(normal_tex, atlas_uv).rg + vec2(0.0175, 0.0100)) * 2.0 - 1.0;
	float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.0));
	vec3 gn = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 N = normalize(nz * gn + nxy.x * TANGENT + nxy.y * BINORMAL);
	NORMAL = N;

	vec3 alb = diff.rgb * diffuse_color.rgb;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 amb = mix(vec3(0.05, 0.05, 0.065), vec3(0.34, 0.32, 0.31), wn.y * 0.5 + 0.5);

	ALBEDO = alb * alive;
	BACKLIGHT = spec.rgb * alive;
	ROUGHNESS = texture(tangent_tex, local_uv).g;
	EMISSION = alb * amb * ambient_intensity * alive;
	ALPHA = diff.a * alive;
}

void light() {
	vec3 H = VIEW + LIGHT;
	H /= max(length(H), 1e-6);
	vec3 strand_t = normalize(v_view_binormal);
	float shift_n = ROUGHNESS - 0.5;
	vec3 t1 = normalize(strand_t + NORMAL * (hair_spec_factors1.y + shift_n * 0.25));
	vec3 t2 = normalize(strand_t + NORMAL * (hair_spec_factors2.y + shift_n * 0.25));
	float s1 = kk_spec(t1, H, hair_spec_factors1.z) * hair_spec_factors1.x;
	float s2 = kk_spec(t2, H, hair_spec_factors2.z) * hair_spec_factors2.x;
	float nol = dot(NORMAL, LIGHT);
	float tol = dot(strand_t, LIGHT);
	float k_diff = 0.9 * (clamp(nol, 0.0, 1.0) + hair_params.z * clamp(-nol, 0.0, 1.0)) + 0.1 * sqrt(max(1.0 - min(tol * tol, 1.0), 0.0));
	vec3 lc = LIGHT_COLOR * ATTENUATION * direct_intensity * 0.31830989;
	DIFFUSE_LIGHT += vec3(k_diff) * lc;
	SPECULAR_LIGHT += (hair_spec_color1.rgb * s1 + hair_spec_color2.rgb * s2 * ALBEDO) * BACKLIGHT * lc * 0.08;
}
