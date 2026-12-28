shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

uniform float span;

uniform float transition = 0.0;

// Keep the plane behind the entire hull without moving the picking plane.
void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = mix(CLIP_SPACE_FAR * POSITION.w, POSITION.z, .1);
}

void fragment() {
	vec2 p = (UV - .5) * span;
	vec2 px = max(fwidth(p), vec2(.0001));
	vec2 d = abs(fract(p) - .5) / px;
	float line = 1.0 - smoothstep(0., 1., min(d.x, d.y));
	float fade = 1.0 - smoothstep(.50, 1., length(p) * 2.0 / span);
	float ink = line * mix(.023 * fade, .095, transition);
	float wash = transition * .16 * (1.0 - ink);
	ALBEDO = (wash * vec3(.004, .010, .015) + ink * vec3(.19, .32, .39)) / max(wash + ink, .0001);
	ALPHA = wash + ink;
}
