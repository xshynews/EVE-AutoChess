shader_type spatial;
render_mode ambient_light_disabled, cull_back;

// EVE PaperDoll eyeshader（虹膜/巩膜 + 角膜高光 + 眼球环境反射）。

uniform sampler2D diffuse_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D specular_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D eye_refl_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_refl = false;
uniform vec4 transform_uv0 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 diffuse_color = vec4(1.0);
uniform vec4 eye_options2 = vec4(500.0, 50.0, 3.6, 0.0); // x=cornea_exp, y=sclera_exp
uniform float ambient_intensity = 0.25;
uniform float direct_intensity = 1.0;

vec2 dir_to_eq(vec3 d) {
	vec3 n = d / max(length(d), 1e-6);
	return vec2(atan(n.x, abs(n.x) + abs(n.z) < 1e-6 ? 1e-6 : n.z) * 0.15915494 + 0.5, 0.5 - asin(clamp(n.y, -1.0, 1.0)) * 0.31830989);
}

void fragment() {
	vec2 atlas_uv = mix(transform_uv0.xy, transform_uv0.zw, UV);
	vec4 diff = texture(diffuse_tex, atlas_uv);
	vec4 spec = texture(specular_tex, atlas_uv);
	vec2 nxy = (texture(normal_tex, atlas_uv).rg + vec2(0.0175, 0.0100)) * 2.0 - 1.0;
	float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.0));
	vec3 N = normalize(nz * NORMAL + nxy.x * TANGENT + nxy.y * BINORMAL);
	NORMAL = N;

	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(N, 0.0)).xyz);
	vec3 wv = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float nov = clamp(abs(dot(wn, wv)), 0.0, 1.0);
	float fres = 0.04 + 0.96 * pow(max(1.0 - nov, 0.0), 4.0);
	vec3 alb = diff.rgb * diffuse_color.rgb;
	vec3 em = alb * ambient_intensity * 0.45;
	if (has_refl) {
		em += textureLod(eye_refl_tex, dir_to_eq(reflect(-wv, wn)), 0.5).rgb * fres * 0.65;
	}
	ALBEDO = alb;
	BACKLIGHT = spec.rgb;
	EMISSION = em;
}

void light() {
	float nol = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 H = VIEW + LIGHT;
	H /= max(length(H), 1e-6);
	float noh = clamp(dot(NORMAL, H), 1e-6, 1.0);
	float s = pow(noh, eye_options2.x) * 1.6 + pow(noh, eye_options2.y) * 0.25;
	vec3 lc = LIGHT_COLOR * ATTENUATION * direct_intensity * 0.31830989;
	DIFFUSE_LIGHT += vec3(nol) * lc;
	SPECULAR_LIGHT += vec3(s) * nol * lc * 0.45;
}
