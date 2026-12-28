shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
uniform int mode;

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float x = abs(p.x), y = abs(p.y);
	vec3 brass = vec3(1., .385, .033);
	vec3 fire = vec3(1., .81, .46);
	vec3 col;
	if (mode == 0) {
		// Hollow brass jacket opens behind a white, forward-weighted slug.
		float u = UV.x;
		float e = smoothstep(.0, .79, u)*(1.-smoothstep(.82, .96, u));
		float s = y/(.09+e);
		float jacket = abs(y-.27*e-.04);
		float tips = exp(-abs(u-.81)*17.);
		col = brass*(2.25*exp(-s*5.)+.53*exp(-y*3.5)+1.5*exp(-jacket*49.)*e);
		col += fire*(5.9*exp(-s*s*66.)+tips*exp(-y*5.)*2.);
		col *= smoothstep(.0, .48, u)*(1.-smoothstep(.82, .99, u));
	} else if (mode == 1) {
		float star = pow(abs(sin(atan(p.y, p.x)*5.+clock*2.)), 22.);
		col = fire*5.3*exp(-r*r*304.)+brass*(2.*exp(-r*10.)+.65*exp(-r*3.9));
		col += brass*(star*.8*exp(-r*6.)+exp(-y*194.-x*3.5)*1.67);
	} else if (mode == 2) {
		col = vec3(1., .31, .02)*(.62*exp(-r*r*6.)+.32*exp(-y*9.-x*3.));
	} else if (mode == 3) {
		float a = atan(p.y, p.x);
		float crackle = sin(a*11.+2.*sin(a*7.-clock*13.)+r*17.);
		float slag = abs(r-.28-.029*crackle);
		col = vec3(1., .16, .008)*(1.72*exp(-r*4.)+exp(-slag*25.)*(.55+.43*crackle));
		col += fire*3.8*exp(-r*11.);
	} else {
		float cut = abs(p.y - (.27-2.1*abs(x-.32))) + max(x-.65, 0.)*3.;
		float foot = abs(p.y-.38)+max(0., x-.41);
		float line = min(cut, foot);
		col = fire*3.8*exp(-line*49.)+brass*(1.9*exp(-line*12.)+.6*exp(-r*2.));
		col += brass*exp(-abs(p.y-.37)*192.-x*2.);
		col *= 1.-smoothstep(.64, 1., r);
	}
	ALBEDO = col*gain;
	ALPHA = 1.-smoothstep(.79, 1., max(x, y));
}
