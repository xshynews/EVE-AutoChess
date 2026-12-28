shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform float gain;
uniform float clock;
uniform vec3 center;
varying vec3 local;
uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	local = (field_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz-center;
}
void fragment() {
	float rim = pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),2.);
	float sweep = local.x+.28*local.y-.19*local.z-2.16+4.44*smoothstep(.11,1.08,clock);
	float light = exp(-abs(sweep)*5.)*(1.-smoothstep(.9,1.18,clock));
	vec3 amber = vec3(1.,.41,.072);
	ALBEDO = amber*(.072+.46*rim+.21*light)+vec3(1.,.79,.43)*light*(.23+rim);
	ALPHA = gain;
}
