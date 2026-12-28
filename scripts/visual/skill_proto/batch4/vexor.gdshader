shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform float gain = 1.;

void fragment() {
	vec2 p = 2.*UV-1.;
	ALBEDO = vec3(.053,.47,.32)*gain*exp(-5.*dot(p,p));
	ALPHA = 1.;
}
