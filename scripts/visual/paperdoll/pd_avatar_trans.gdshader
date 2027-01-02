shader_type spatial;
render_mode ambient_light_disabled, blend_mix, depth_draw_never, cull_disabled;

// EVE PaperDoll 半透明非头发/非眼镜 Avatar 表面（睫毛 Eyelashes、眼影 AO EyeShadow、C_SkinShiny_Tans 贴花带等）。
// 采样器总数：5（含可选 cloth_disp_tex，远低于 GLES3 16 上限）。

uniform sampler2D diffuse_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D specular_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D cut_mask_tex : hint_default_white, filter_linear_mipmap, repeat_disable;

uniform bool has_cut_mask = true;
uniform vec4 transform_uv0 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 diffuse_color = vec4(1.0);
uniform vec4 spec_color = vec4(1.0);
uniform float cut_mask_influence = 0.0;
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
	}
}

void fragment() {
	vec2 atlas_uv = mix(transform_uv0.xy, transform_uv0.zw, UV);
	vec2 mask_uv = mix(transform_uv0.xy, transform_uv0.zw, UV2);
	vec4 diff = texture(diffuse_tex, atlas_uv);
	float a = diff.a * diffuse_color.a;
	if (has_cut_mask && cut_mask_influence > 0.001) {
		float cm = texture(cut_mask_tex, mask_uv).r;
		a *= cm;
	}
	// blend_mix + depth_draw_never：用 alive 遮罩替代 discard，绕开 D3D12 + Intel Arc 缺陷（91b4450）
	float alive = step(0.015, a);

	vec4 spec = texture(specular_tex, atlas_uv);
	vec2 nxy = (texture(normal_tex, atlas_uv).rg + vec2(0.0175, 0.0100)) * 2.0 - 1.0;
	float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.0));
	vec3 gn = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 N = normalize(nz * gn + nxy.x * TANGENT + nxy.y * BINORMAL);
	NORMAL = N;

	vec3 alb = diff.rgb * diffuse_color.rgb;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 amb = mix(vec3(0.05, 0.055, 0.075), vec3(0.34, 0.33, 0.32), wn.y * 0.5 + 0.5);

	ALBEDO = alb * alive;
	BACKLIGHT = min(spec.rgb * spec_color.rgb, vec3(1.5)) * alive;
	ROUGHNESS = clamp(spec.a, 0.0, 1.0);
	EMISSION = alb * amb * ambient_intensity * alive;
	ALPHA = clamp(a, 0.0, 1.0) * alive;
}

void light() {
	float nol = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 H = VIEW + LIGHT;
	H /= max(length(H), 1e-6);
	float s = pow(clamp(dot(NORMAL, H), 1e-6, 1.0), 40.0) * nol;
	vec3 lc = LIGHT_COLOR * ATTENUATION * direct_intensity;
	DIFFUSE_LIGHT += vec3(nol) * lc * 0.31830989;
	SPECULAR_LIGHT += BACKLIGHT * s * lc * 0.04;
}
