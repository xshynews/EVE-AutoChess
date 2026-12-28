shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

uniform vec3 tint : source_color;
uniform int hull_class = -1;
uniform sampler2D emblem_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_emblem = false;
uniform float attention = 0.0;
uniform float combat_fade = 1.0;
uniform float expansion = 1.0;

void vertex() {
	// Follow the anchor and yaw so directional emblems point with the ship's bow.
	vec3 ground = vec3(MODEL_MATRIX[3].x, 0.0, MODEL_MATRIX[3].z);
	vec3 fwd = vec3(MODEL_MATRIX[2].x, 0.0, MODEL_MATRIX[2].z);
	float fl = length(fwd);
	fwd = fl > 0.001 ? fwd / fl : vec3(0.0, 0.0, 1.0);
	vec3 right = vec3(fwd.z, 0.0, -fwd.x);
	vec3 local = (right * VERTEX.x + fwd * VERTEX.z) * expansion;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(ground + local, 1.0);
	// As on the holo-grid, even the lower half of a hull occludes the marking.
	POSITION.z = mix(CLIP_SPACE_FAR * POSITION.w, POSITION.z, .12);
}

float stroke(float d, float half_width, float aa) {
	float w = max(half_width, .58 * aa);
	return 1.0 - smoothstep(w - .5 * aa, w + .5 * aa, abs(d));
}

void fragment() {
	if (use_emblem) {
		// Flip V so the emblem's upward apex aligns with the ship's forward bow (+Z).
		vec2 uv = vec2(UV.x, 1.0 - UV.y);
		float mask = texture(emblem_tex, uv).a;
		// Subtle multi-tap holographic halo around crisp white-core linework.
		float px = 0.0045;
		float blur = (
			texture(emblem_tex, uv + vec2(px, 0.0)).a +
			texture(emblem_tex, uv - vec2(px, 0.0)).a +
			texture(emblem_tex, uv + vec2(0.0, px)).a +
			texture(emblem_tex, uv - vec2(0.0, px)).a
		) * 0.25;
		float glow = max(mask, blur * 0.35);
		float vis = step(0.015, glow);
		float pulse = attention * (.63 + .37 * sin(TIME * 4.8));
		ALBEDO = mix(tint, vec3(1.0), (0.12 + .24 * pulse) * mask) * (0.96 + .42 * pulse);
		ALPHA = clamp((mask * 0.28 + blur * (0.05 + .16 * pulse)) * combat_fade * (1.0 + .55 * pulse), 0.0, 0.52) * vis;
	} else {
		vec2 p = (UV - .5) * 2.0;
		float r = length(p);
		float aa = max(fwidth(r), .0014);
		vec2 q = abs(p);
		float primary = stroke(r - .78, .012, aa);
		float detail = step(min(q.x, q.y), .06) * stroke(r - .86, .014, aa);
		float aura = (1.0 - smoothstep(0.0, .16, abs(r - .78))) * .28;
		ALBEDO = mix(tint, vec3(1.0), .25 * primary) * 1.35;
		ALPHA = .42 * (.50 * primary + .35 * detail + .20 * aura);
	}
}
