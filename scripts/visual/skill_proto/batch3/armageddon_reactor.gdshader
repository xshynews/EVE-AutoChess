shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform vec3 center;
uniform float phase;
uniform float gain;
varying vec3 offset;

uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	offset = (field_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz-center;
}
void fragment() {
	float y = offset.y + .14*cos(offset.x*2.3) + .08*offset.z;
	float q = (y+.97)/2.36;
	float d = abs(fract(q-phase+.5)-.5);
	float rim = pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),2.);
	float rib = pow(.5+.5*cos(15.*offset.x+offset.z*4.),7.);
	ALBEDO = vec3(.008,.19,1.)*(.21*rim+exp(-d*31.)*(.58+rib))
			+vec3(1.,.48,.052)*.37*rim*rib;
	ALPHA = gain;
}
