shader_type spatial;
render_mode ambient_light_disabled, blend_mix, depth_draw_never, cull_disabled;

// EVE PaperDoll glassshader（眼镜/护目镜半透明着色器，含菲涅尔反射与自发光）。

uniform sampler2D diffuse_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D glow_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D glass_refl_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_refl = false;
uniform vec4 transform_uv0 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 diffuse_color = vec4(0.2, 0.25, 0.3, 0.5);
uniform vec4 transparency_color = vec4(0.15, 0.2, 0.25, 0.5);
uniform vec4 glow_color = vec4(0.0);
uniform float direct_intensity = 1.0;

vec2 dir_to_eq(vec3 d) {
	vec3 n = d / max(length(d), 1e-6);
	return vec2(atan(n.x, abs(n.x) + abs(n.z) < 1e-6 ? 1e-6 : n.z) * 0.15915494 + 0.5, 0.5 - asin(clamp(n.y, -1.0, 1.0)) * 0.31830989);
}

void fragment() {
	vec2 uv0 = mix(transform_uv0.xy, transform_uv0.zw, UV);
	vec4 diff = texture(diffuse_tex, uv0);
	vec3 gn = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = gn;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(gn, 0.0)).xyz);
	vec3 wv = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float nov = clamp(abs(dot(wn, wv)), 0.0, 1.0);
	float fres = 0.08 + 0.92 * pow(max(1.0 - nov, 0.0), 4.0);
	vec3 em = glow_color.rgb * texture(glow_tex, uv0).rgb;
	if (has_refl) {
		em += textureLod(glass_refl_tex, dir_to_eq(reflect(-wv, wn)), 0.5).rgb * fres * 0.8;
	}
	ALBEDO = diff.rgb * diffuse_color.rgb * transparency_color.rgb;
	EMISSION = em;
	ALPHA = clamp(max(diff.a * 0.45, fres * 0.85), 0.18, 0.9);
}

void light() {
	vec3 H = VIEW + LIGHT;
	H /= max(length(H), 1e-6);
	float s = pow(clamp(dot(NORMAL, H), 1e-6, 1.0), 220.0) * clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	SPECULAR_LIGHT += vec3(s) * LIGHT_COLOR * ATTENUATION * direct_intensity;
}
