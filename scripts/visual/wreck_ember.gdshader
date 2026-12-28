shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, fog_disabled, shadows_disabled;

#include "res://scripts/visual/fx_hull_destruction.gdshaderinc"

uniform mat4 mesh_to_hull;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float fade = 1.0;
uniform bool spark = false;
uniform float span = 1.0;
varying float heat;

void vertex() {
	if (spark) {
		float t = fract(age * 0.72 + INSTANCE_CUSTOM.w);
		heat = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.27, 0.9, t));
		vec3 travel = INSTANCE_CUSTOM.xyz * (span * 0.46);
		vec3 center = (MODELVIEW_MATRIX * vec4(travel * t, 1.0)).xyz;
		vec2 axis = (MODELVIEW_MATRIX * vec4(travel, 0.0)).xy;
		axis = normalize(axis + vec2(0.00001));
		float pixel = -2.0 * center.z / (VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]);
		vec2 local = VERTEX.xy * vec2(1.6, 1.0) * max(span * 0.021, 5.0 * pixel);
		POSITION = PROJECTION_MATRIX * vec4(center + vec3(mat2(axis, vec2(-axis.y, axis.x)) * local, 0.0), 1.0);
	} else {
		death_local = (mesh_to_hull * vec4(VERTEX, 1.0)).xyz;
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	if (spark) {
		vec2 q = UV * 2.0 - 1.0;
		float r2 = dot(q, q);
		ALBEDO = vec3(0.0);
		EMISSION = vec3(3.6, 0.81, 0.085) + vec3(2.1, 1.5, 0.37) * exp(-r2 * 16.0);
		ALPHA = fade * heat * (0.83 * exp(-r2 * 17.0) + 0.17 * exp(-r2 * 4.8));
	} else {
		// Shared ship coordinates keep fractures continuous across material seams.
		vec3 p = death_local * 8.0 + vec3(death_seed);
		float soot = death_noise(p * 1.72);
		float grain = death_noise(p * 6.3);
		float cut = 0.18 - death_local.x + 0.18 * (soot - 0.5) + 0.045 * (grain - 0.5);
		float seam = death_cells(p + 0.13 * grain).y;
		float fissure = exp(-seam * 40.0) + 0.12 * exp(-seam * 8.0);
		float molten = exp(-abs(cut) * 62.0) + fissure * smoothstep(0.36, 0.81, soot);
		float fire = molten * (1.0 + 0.18 * sin(age * 6.5 + soot * 18.0)) * exp(-age * 0.35);
		float plate = dot(texture(albedo_tex, UV).rgb, vec3(0.299, 0.587, 0.114));
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		ALBEDO = vec3(0.088, 0.10, 0.125) * (0.17 + sqrt(plate)) * (0.35 + grain * 0.65);
		ROUGHNESS = 0.53 + soot * 0.34;
		METALLIC = 0.65;
		EMISSION = vec3(4.0, 0.48, 0.028) * fire + vec3(1.1, 1.25, 0.22) * fire * fire;
		ALPHA = fade * smoothstep(-0.003, 0.003, cut);
	}
}
