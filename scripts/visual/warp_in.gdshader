shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform bool ripple = false;
uniform float age = 0.0;
uniform float foreshortening = 1.0;

float line(float distance_to_line, float width) {
	float d = distance_to_line / width;
	return exp(-d * d);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 ice = vec3(0.06, 0.58, 1.0);
	vec3 white = vec3(0.72, 0.96, 1.0);
	vec3 light;
	if (ripple) {
		float t = smoothstep(0.115, 0.35, age);
		float radius = 0.13 + 0.76 * (1.0 - (1.0 - t) * (1.0 - t));
		float d = length(vec2(p.x / foreshortening, p.y)) - radius;
		float width = max(0.009, fwidth(d) * 0.7);
		float arcs = 0.38 + 0.62 * abs(p.y) / max(radius, 0.1);
		float wave = line(d, width) + 0.21 * line(d, 0.056) + 0.22 * line(d + 0.075, width);
		float edge = smoothstep(0.115, 0.168, age) * (1.0 - t);
		float flash = 0.45 + 0.75 * line(age - 0.15, 0.037);
		float r = length(p);
		light = ice * wave * arcs * edge * 0.62
			+ flash * (1.0 - smoothstep(0.15, 0.26, age)) *
			(white * line(r, 0.034) * 2.8 + ice * line(r, 0.22) * 0.34);
	} else {
		// Longitudinal filaments flare apart around the braking front.
		float x = UV.x;
		float w = 0.035 + 0.24 * x * x;
		float width = max(0.018, fwidth(p.y) * 0.64);
		float core = line(p.y, width) * 2.1;
		float sheath = line(p.y, w) * 0.36 + line(p.y, w * 2.2) * 0.08;
		float threads = line(abs(p.y) - w * 0.84, width) * 0.40
			+ line(abs(p.y) - w * 1.78, width * 0.7) * 0.16;
		float fade = smoothstep(0.0, 0.018, age) * (1.0 - smoothstep(0.145, 0.275, age));
		float taper = 1.0 - smoothstep(0.89, 1.0, x);
		light = (white * core + ice * (sheath + threads) * taper) * x * x * fade;
	}
	ALBEDO = light;
	ALPHA = 1.0;
}
