shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;

uniform vec3 center;
uniform vec3 extent;
uniform float phase;
uniform float pulse;
uniform float heat;
varying vec3 hull;

uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	hull = ((field_from_world * MODEL_MATRIX * vec4(VERTEX, 1.)).xyz - center) / extent;
}

void fragment() {
	// Follow the curved plating; the hot boundary recedes from bow to stern.
	float edge = pow(1. - clamp(dot(NORMAL, VIEW), 0., 1.), 2.);
	float deck = hull.x + .12 * abs(hull.z) - .08 * hull.y;
	float wave = deck - mix(1.32, -1.35, phase);
	float crest = exp(-abs(wave) * 13.) + .32 * exp(-abs(wave - .11) * 30.);
	float fins = pow(.5 + .5 * cos(84. * deck), 5.);
	float shunt = exp(-abs(deck + .51) * 6.) * smoothstep(.24, .75, abs(hull.z));
	vec3 current = vec3(.048, .94, .63) * pulse * crest * (.23 + 1.36 * edge);
	vec3 cooling = vec3(1., .225, .032) * shunt * fins * (.41 + edge);
	ALBEDO = current + heat * (cooling + vec3(.014, .27, .36) * edge);
	ALPHA = 1.;
}
