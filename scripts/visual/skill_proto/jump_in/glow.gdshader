shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled;

// texturecolor.sm_hi with identity UV transform, RGB additive.
uniform sampler2D diffuse_map : filter_linear_mipmap, repeat_disable;
uniform vec3 diffuse_color;
uniform float brightness;

void fragment() {
	ALBEDO = texture(diffuse_map, UV).rgb * diffuse_color * brightness;
	ALPHA = 1.0;
}
