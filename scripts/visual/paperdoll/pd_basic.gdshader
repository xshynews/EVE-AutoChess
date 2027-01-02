shader_type spatial;
render_mode ambient_light_disabled, cull_back;

// EVE PaperDoll portraitbasic（牙齿/舌头等基础材质）。

uniform sampler2D diffuse_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D specular_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec4 transform_uv0 = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 diffuse_color = vec4(1.0);
uniform float ambient_intensity = 0.35;
uniform float direct_intensity = 1.0;

void fragment() {
	vec2 atlas_uv = mix(transform_uv0.xy, transform_uv0.zw, UV);
	vec4 diff = texture(diffuse_tex, atlas_uv);
	vec4 spec = texture(specular_tex, atlas_uv);
	vec2 nxy = (texture(normal_tex, atlas_uv).rg + vec2(0.0175, 0.0100)) * 2.0 - 1.0;
	float nz = sqrt(max(1.0 - dot(nxy, nxy), 0.0));
	NORMAL = normalize(nz * NORMAL + nxy.x * TANGENT + nxy.y * BINORMAL);
	ALBEDO = diff.rgb * diffuse_color.rgb;
	BACKLIGHT = spec.rgb;
	EMISSION = ALBEDO * ambient_intensity * 0.5;
}

void light() {
	float nol = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 H = VIEW + LIGHT;
	H /= max(length(H), 1e-6);
	float s = pow(clamp(dot(NORMAL, H), 1e-6, 1.0), 40.0) * nol;
	vec3 lc = LIGHT_COLOR * ATTENUATION * direct_intensity;
	DIFFUSE_LIGHT += vec3(nol) * lc * 0.31830989;
	SPECULAR_LIGHT += BACKLIGHT * s * lc * 0.12;
}
