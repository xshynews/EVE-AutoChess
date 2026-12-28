shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform float clock;

void fragment() {
	vec2 p = UV*2.-1.;
	float d = length(p);
	vec3 light = COLOR.rgb;
	if (UV2.y > 1.5) {
		light *= 1.-smoothstep(.31,.98,d);
		light += vec3(.93,.45,.081)*exp(-d*d*16.);
	} else if (UV2.y > .5) {
		float ring = abs(d-.51-.045*sin(clock*29.));
		light *= 1.4*exp(-d*4.)+1.6*exp(-ring*41.);
		light += vec3(3.1)*exp(-d*d*26.);
	} else {
		float flow = .5+.5*cos(UV.x*13.-clock*32.);
		light *= (1.-smoothstep(.18,1.,abs(p.y)))*(.58+.85*flow);
	}
	ALBEDO = light*UV2.x;
	ALPHA = 1.;
}
