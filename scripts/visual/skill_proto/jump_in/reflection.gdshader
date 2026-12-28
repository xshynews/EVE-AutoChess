shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled;

// distortionfx.sm_hi, ball. The source sets diffuse/specular and DistortionFactors.x
// to zero. ReflectionFactors = (1,0,1,0) leaves a perturbed EnvMap1 reflection.
uniform sampler2D environment_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D gradient_map : filter_linear_mipmap, repeat_disable;
uniform float translation_x;
uniform float fade;

void fragment() {
	vec2 n = texture(normal_map, UV * vec2(0.0, 0.6) + vec2(translation_x, 0.0)).ga * 2.0 - 1.0;
	vec3 normal = normalize(-TANGENT * n.x + BINORMAL * n.y
			+ NORMAL * sqrt(max(0.0, 1.0 - dot(n, n))));
	vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, normal);
	vec2 sky_uv = vec2(atan(ray.x, -ray.z) / TAU, -asin(clamp(ray.y, -1.0, 1.0)) / PI) + 0.5;
	// Preserve the preview's separately composited background under the gradient.
	ALBEDO = textureLod(environment_map, sky_uv, 0.0).rgb * texture(gradient_map, UV).a * fade;
	ALPHA = 1.0;
}
