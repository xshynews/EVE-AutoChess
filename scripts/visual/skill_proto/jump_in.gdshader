shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled;

// Cyno_JumpIN energy and ma1. DX11 ubershader.sm_hi, REGULAR / TWO.
// Native maps and DiffuseColor are linear. ONE + ONE ignores texture alpha.
uniform sampler2D diffuse_1 : filter_linear_mipmap, repeat_enable;
uniform sampler2D diffuse_2 : filter_linear_mipmap, repeat_enable;
uniform sampler2D mask_map : filter_linear_mipmap, repeat_disable;
uniform vec4 transform_1;
uniform vec4 transform_2;
uniform vec4 scroll_1;
uniform vec4 scroll_2;
uniform vec3 diffuse_color;
uniform float clock;
uniform float gain;
uniform float fresnel_bias;
uniform bool blast;
varying vec3 native_normal;
varying vec3 native_view;

void vertex() {
	// Flatten the Z cone before its quarter turn. Keep the node basis invertible.
	if (blast) {
		VERTEX.z = 0.0;
	}
	native_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	native_view = normalize(CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec2 uv1 = UV * transform_1.zw + transform_1.xy + scroll_1.xy * clock + scroll_1.zw;
	vec2 uv2 = UV * transform_2.zw + transform_2.xy + scroll_2.xy * clock + scroll_2.zw;
	vec3 energy = texture(diffuse_1, uv1).rgb * texture(diffuse_2, uv2).rgb;
	// Both additive areas have FresnelFactors.x = 1 and nonnegative gain.
	float fresnel = 1.0 - clamp(dot(native_view, native_normal) - fresnel_bias, 0.0, 1.0);
	ALBEDO = diffuse_color * energy * texture(mask_map, UV).rgb * (gain * fresnel);
	ALPHA = 1.0;
}
