shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, blend_mix, depth_draw_opaque;

// EVE SOF quadglassv5（半透明玻璃罩，菲涅尔反射 + FRONT_FACING 法线翻转 + 不透明度按 Albedo/PaintMask 调制）。

#include "res://scripts/visual/sof/eve_sof_brdf.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rmpg_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D env_map : source_color, filter_linear_mipmap, repeat_enable;

uniform bool has_env_map = false;
uniform float env_max_mip = 8.0;
uniform float env_intensity = 1.0;
uniform float direct_intensity = 1.0;
uniform float glow_intensity = 1.0;

uniform vec3 glow_color = vec3(1.0);
uniform vec3 mtl1_diffuse = vec3(0.08, 0.14, 0.18);
uniform vec3 mtl2_diffuse = vec3(0.08, 0.14, 0.18);
uniform vec3 mtl3_diffuse = vec3(0.08, 0.14, 0.18);
uniform vec3 mtl4_diffuse = vec3(0.08, 0.14, 0.18);
uniform vec3 mtl1_fresnel = vec3(0.18);
uniform vec3 mtl2_fresnel = vec3(0.18);
uniform vec3 mtl3_fresnel = vec3(0.18);
uniform vec3 mtl4_fresnel = vec3(0.18);
uniform vec4 mtl_gloss = vec4(0.92, 0.92, 0.92, 0.92);

varying vec3 v_view_gn;
varying vec3 v_world_gn;

void vertex() {
	death_local = (VERTEX - death_center) / max(death_extent, vec3(0.001));
	v_view_gn = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_gn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 rmpg = texture(rmpg_tex, UV);
	vec2 nxy = (texture(normal_tex, UV).rg + 0.002) * 2.0 - 1.0;
	vec3 gn = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 N = normalize(gn + nxy.x * TANGENT + nxy.y * BINORMAL);
	NORMAL = N;

	vec4 mw = sof_material_weights(rmpg.g);
	vec3 mtl_diff = mtl1_diffuse * mw.x + mtl2_diffuse * mw.y + mtl3_diffuse * mw.z + mtl4_diffuse * mw.w;
	vec3 mtl_fres = mtl1_fresnel * mw.x + mtl2_fresnel * mw.y + mtl3_fresnel * mw.z + mtl4_fresnel * mw.w;
	float mtl_g = dot(mtl_gloss, mw);
	float roughness = clamp(1.0 - mtl_g * rmpg.r, 0.0, 1.0);
	float a = roughness * roughness;

	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 world_v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 world_r = reflect(-world_v, world_n);
	float nov = abs(dot(world_n, world_v));
	vec3 env_f = sof_env_brdf(mtl_fres, clamp(nov, 0.0, 1.0), a);
	vec3 env_spec = env_f * sof_sample_env(env_map, has_env_map, world_r, sof_spec_mip(a, env_max_mip)) * env_intensity;

	float tint_fac = 1.0 - nov * 0.75;
	vec3 alb = mtl_diff * texture(albedo_tex, UV).rgb * tint_fac;
	vec3 emission = env_spec + alb + glow_color * pow(max(rmpg.a * rmpg.a, 0.0), 1.2) * glow_intensity;
	// blend_mix 透明通道：用 alive 遮罩替代 discard，绕开 D3D12 + Intel Arc 缺陷（91b4450）
	float alive = sof_apply_death_dissolve(death_local, alb, emission) ? 0.0 : 1.0;

	float alpha_base = clamp(rmpg.b, 0.0, 1.0);
	float alpha = clamp(max(alpha_base * 0.55 + 0.25, max(env_f.r, max(env_f.g, env_f.b)) * 0.9), 0.18, 0.92);

	ALBEDO = alb * alive;
	BACKLIGHT = mtl_fres * alive;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	EMISSION = emission * alive;
	ALPHA = alpha * alive;
}

void light() {
	vec3 ng = normalize(v_view_gn);
	if (dot(ng, VIEW) < 0.0) {
		ng = -ng;
	}
	vec3 d_out, s_out;
	sof_direct_brdf(NORMAL, ng, VIEW, LIGHT, ALBEDO, BACKLIGHT, ROUGHNESS, d_out, s_out);
	vec3 lc = LIGHT_COLOR * ATTENUATION * direct_intensity;
	DIFFUSE_LIGHT += d_out * lc * 0.25;
	SPECULAR_LIGHT += s_out * lc;
}
