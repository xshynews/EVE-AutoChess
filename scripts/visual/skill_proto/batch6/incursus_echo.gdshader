shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform float clock;
uniform float gain;
varying vec3 at;
uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	at = (field_from_world*MODEL_MATRIX*vec4(VERTEX, 1.)).xyz;
}
void fragment() {
	float band = sin(at.y*38.+at.z*21.+clock*18.);
	float displace = sin(at.x*5.-clock*26.+2.*band);
	float rim = pow(clamp(1.-abs(dot(NORMAL, VIEW)), 0., 1.), 2.3);
	ALBEDO = vec3(.014, .79, .56)*(.28+.22*band+rim)+vec3(.24, 1., .69)*pow(.5+.5*displace, 6.)*.58;
	float breakup = smoothstep(-.84, .32, displace+.58*band);
	ALPHA = gain*(.38+.33*band+.26*breakup);
}
