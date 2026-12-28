shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform int mode;
uniform float clock;
uniform float gain;
void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float x = abs(p.x);
	vec3 gold = vec3(1., .48, .065);
	vec3 ivory = vec3(1., .9, .62);
	vec3 c;
	if (mode==0) {
		c = gold*(.63*exp(-r*4.)+1.83*exp(-r*12.))+ivory*5.9*exp(-r*r*357.);
		c+=gold*1.6*exp(-abs(p.y)*216.-x*3.);
	} else if (mode==1) {
		float u = UV.y;
		float ripple = sin(u*88.-clock*49.)*.5+.5;
		float edge = abs(x-.12-.066*ripple);
		c = ivory*6.1*exp(-x*61.)+gold*(2.35*exp(-x*13.)+.52*exp(-x*3.9));
		c+=gold*(.6*ripple*exp(-edge*101.)+.51*exp(-abs(x-.29)*112.));
		c*=smoothstep(.0, .34, u);
	} else if (mode==2) {
		c = gold*(.55*exp(-r*r*5.)+.56*exp(-abs(r-.65)*83.));
	} else {
		float a = atan(p.y, p.x)+clock*3.8;
		float sweep = pow(.5+.5*cos(a*2.), 4.);
		float d = abs(r-.73);
		float lace = abs(r-.79-.06*sin(a*2.));
		c = gold*(.72*exp(-d*9.)+2.2*exp(-d*39.)+.81*exp(-lace*115.))*(.24+sweep);
		c+=ivory*4.35*exp(-d*152.)*sweep;
	}
	ALBEDO = c*gain;
	ALPHA = 1.-smoothstep(.84, 1., mode==1?x:r);
}
