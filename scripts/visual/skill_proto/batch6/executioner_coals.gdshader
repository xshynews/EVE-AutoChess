shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform float clock;
uniform float gain;
varying vec3 location;
uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	location = (field_from_world*MODEL_MATRIX*vec4(VERTEX, 1.)).xyz;
}
void fragment() {
	vec3 p = location*6.;
	float fissure = sin(p.x+p.z+clock*3.+1.7*sin(p.y-p.z-clock*4.))
		+.54*sin(p.x*3.8+p.y+clock*5.)+.27*cos(p.z*9.+p.x*11.);
	float rim = pow(clamp(1.-abs(dot(NORMAL, VIEW)), 0., 1.), 1.9);
	ALBEDO = vec3(1., .104, .006)*(.065+.91*rim)+vec3(2.26, .52, .033)*exp(-abs(fissure)*11.);
	ALPHA = gain*(.38+.45*smoothstep(-.66, .19, location.y));
}
