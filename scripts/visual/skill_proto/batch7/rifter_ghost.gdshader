shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
uniform float clock;
uniform float gain;
varying vec3 world;

uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	world = (field_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment() {
	float rim = pow(1.-abs(dot(normalize(NORMAL),VIEW)),1.6);
	float slice = pow(.5+.5*cos(world.y*118.+clock*19.),6.);
	float wipe = smoothstep(-3.65,-.9,world.x+clock*1.1);
	vec3 ice = vec3(.076,.48,1.);
	ALBEDO = ice*(.43+rim*1.92)+vec3(.48,.91,1.)*(rim*rim+slice*.47);
	ALPHA = gain*(.14+.43*rim+.24*slice)*(.49+.51*wipe);
}
