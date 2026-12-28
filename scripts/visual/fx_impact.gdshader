shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

// The quad lies on the struck plate. Local +X is the tangential component
// of the incoming shot, local +Z is the sampled surface normal.
uniform float age = 0.0;
uniform float delay = 0.0;
uniform float lifetime = 0.18;
uniform float energy = 1.0;
uniform float seed = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.58, 0.26, 1.0);

void fragment() {
	float t = age - delay;
	float k = clamp((t - 0.050) / (lifetime - 0.050), 0.0, 1.0);
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0;
	float px = clamp(length(fwidth(p)), 0.008, 0.13);
	float heat = exp(-dot(p, p) * 196.0) * (1.0 - smoothstep(0.022, 0.060, t));
	float cuts = 0.0;
	for (int i = 0; i < 6; i++) {
		float n = float(i);
		float mass = fract(sin(seed + 31.17 * n) * 239.71);
		// Unequal lengths and staggered release across an 86 degree fan.
		float angle = radians(-32.0 + 17.2 * n + (mass - 0.5) * 6.0);
		vec2 axis = vec2(cos(angle), sin(angle));
		float along = dot(p, axis);
		float across = dot(p, vec2(-axis.y, axis.x));
		float progress = max(0.0, k - 0.16 * mass);
		float front = (0.48 + 0.46 * mass) * (1.0 - exp(-5.0 * progress));
		float tail = max(0.0, front * k - 0.06);
		float line = 1.0 - smoothstep(0.006, 0.018 + px * 0.53, abs(across));
		cuts += line * smoothstep(tail, tail + px, along)
			* (1.0 - smoothstep(front - px, front, along)) * (0.48 + mass * 0.52);
	}
	vec3 shear = mix(vec3(1.0, 0.69, 0.34), tint.rgb, k) * min(cuts, 1.0);
	float fade = smoothstep(0.0, 0.09, k) * (1.0 - smoothstep(0.30, 1.0, k));
	ALBEDO = (shear * fade + vec3(1.65, 1.54, 1.37) * heat) * energy * step(0.0, t);
	ALPHA = 1.0;
}
