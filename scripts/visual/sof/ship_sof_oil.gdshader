shader_type spatial;
render_mode ambient_light_disabled, cull_back;

// EVE SOF quadoilv5（薄膜干涉虹彩 LUT 叠加）。

#include "res://scripts/visual/sof/eve_sof_brdf.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rmpg_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D oil_lut_tex : source_color, filter_linear, repeat_disable;
uniform sampler2D env_map : source_color, filter_linear_mipmap, repeat_enable;

uniform bool has_env_map = false;
uniform float env_max_mip = 8.0;
uniform float env_intensity = 1.0;
uniform float direct_intensity = 1.0;
uniform float glow_intensity = 1.0;
uniform vec4 general_data = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec3 glow_color = vec3(1.0);
uniform vec3 mtl1_diffuse = vec3(0.5);
uniform vec3 mtl2_diffuse = vec3(0.2);
uniform vec3 mtl3_diffuse = vec3(0.1);
uniform vec3 mtl4_diffuse = vec3(0.0);
uniform vec3 mtl1_fresnel = vec3(0.04);
uniform vec3 mtl2_fresnel = vec3(0.2);
uniform vec3 mtl3_fresnel = vec3(0.04);
uniform vec3 mtl4_fresnel = vec3(0.8);
uniform vec4 mtl_gloss = vec4(0.4, 0.6, 0.6, 0.8);

varying vec3 v_view_gn;
varying vec3 v_world_gn;

void vertex() {
	death_local = (VERTEX - death_center) / max(death_extent, vec3(0.001));
	v_view_gn = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_gn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 alb_s = texture(albedo_tex, UV);
	vec4 rmpg = texture(rmpg_tex, UV);
	vec2 nxy = (texture(normal_tex, UV).rg + 0.002) * 2.0 - 1.0;
	vec3 N = normalize(NORMAL + nxy.x * TANGENT + nxy.y * BINORMAL);
	NORMAL = N;

	vec4 mw = sof_material_weights(rmpg.g);
	vec3 mtl_diff = mtl1_diffuse * mw.x + mtl2_diffuse * mw.y + mtl3_diffuse * mw.z + mtl4_diffuse * mw.w;
	vec3 mtl_fres = mtl1_fresnel * mw.x + mtl2_fresnel * mw.y + mtl3_fresnel * mw.z + mtl4_fresnel * mw.w;
	float mtl_g = dot(mtl_gloss, mw);

	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 world_v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float nov = clamp(dot(world_n, world_v), 0.0, 1.0);
	vec3 irid = texture(oil_lut_tex, vec2(1.0 - nov, 0.5)).rgb;
	mtl_fres = mix(mtl_fres, mtl_fres * irid * 2.0, clamp(general_data.z > 0.0 ? general_data.z : 0.65, 0.0, 1.0));

	float paint = clamp(rmpg.b * general_data.x, 0.0, 1.0);
	vec3 diff_col = mix(mtl_diff, vec3(1.0), paint);
	vec3 fres_col = mix(mtl_fres, vec3(0.038384, 0.039352, 0.039165), paint);
	float gloss = mix(mtl_g * rmpg.r, 0.4, paint);
	float roughness = clamp(1.0 - gloss, 0.0, 1.0);
	float a = roughness * roughness;
	vec3 albedo = diff_col * alb_s.rgb;

	vec3 world_r = reflect(-world_v, world_n);
	vec3 env_f = sof_env_brdf(fres_col, nov, a);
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
