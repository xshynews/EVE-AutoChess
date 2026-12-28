shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform float hit;
void fragment() {
	float fresnel = pow(1.-abs(dot(NORMAL,VIEW)),2.);
	ALBEDO = vec3(.41,.75,1.)*hit*(.09+fresnel*2.);
	ALPHA = 1.;
}
