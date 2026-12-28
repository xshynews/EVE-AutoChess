shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec3 tint;
uniform float gain;
uniform float spikes;
uniform float phase;

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float a = atan(p.y,p.x);
	float dir = .5+.5*sin(a*19.+phase+1.26*sin(13.*a-phase));
	float rays = pow(dir,8.)+pow(.5+.5*cos(a*32.+phase),15.);
	float glare = exp(-r*5.)*.17+exp(-r*13.)*.62;
	float streak = exp(-abs(p.y)*210.)*exp(-abs(p.x)*3.2);
	streak += .21*exp(-abs(p.y)*48.)*exp(-abs(p.x)*3.7);
	float glint = spikes*(rays*exp(-r*10.)*.32+streak*.76);
	float hot = exp(-r*r*490.);
	ALBEDO = tint*(glare+glint)*gain+mix(tint,vec3(1.),.86)*hot*min(5.5,4.5*gain);
	ALPHA = 1.-smoothstep(.71,1.,r);
}
