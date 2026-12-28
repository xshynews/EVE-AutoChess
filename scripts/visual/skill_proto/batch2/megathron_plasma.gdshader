shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform float clock;

void fragment() {
	float d = abs(2.*UV.y-1.);
	float surge = pow(.5+.5*cos(UV.x*25.-clock*53.),4.);
	float taper = smoothstep(0.,.08,UV.x)*(1.-smoothstep(.93,1.,UV.x));
	float core = 1.-smoothstep(.09,.29,d);
	float skin = exp(-abs(d-.48-.066*surge)*23.);
	vec3 field = vec3(.009,1.,.31)*(exp(-d*3.4)*(1.45+surge)+skin*(.36+.48*surge));
	ALBEDO = (field+vec3(2.2,3.7,3.1)*core)*UV2.x;
	ALPHA = taper*(1.-smoothstep(.69,1.,d));
}
