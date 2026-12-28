shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
uniform float phase;
uniform int kind;

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float x = abs(p.x), y = abs(p.y);
	vec3 cobalt = vec3(.023,.137,1.);
	vec3 ice = vec3(.19,.64,1.);
	vec3 white = vec3(.79,.96,1.);
	vec3 c;
	if (kind == 0) {
		// Dense penetrator, recessed collar and two blown-back bow waves.
		float shell = length(vec2(p.x*1.88, p.y*3.32));
		float bow = abs(p.x-.53+1.64*y*y);
		float band = abs(p.x+.21+.46*y*y);
		c = cobalt*(2.4*exp(-r*2.9)+1.7*exp(-shell*shell));
		c += ice*2.42*(exp(-bow*41.)+exp(-band*55.))*exp(-2.*y);
		c += white*5.73*(1.-smoothstep(.64,.96,shell));
		c += ice*1.95*exp(-y*12.)*(1.-smoothstep(-.7,.1,p.x));
	} else if (kind == 1) {
		vec2 q = abs(p);
		float h = max(q.x, dot(q,vec2(.5,.866025)));
		float reflection = smoothstep(-.14,.17, p.x+.4*p.y+.32*sin(clock*4.+phase));
		float edge = exp(-abs(h-.72)*29.);
		c = mix(cobalt,ice,reflection)*(.24+.52*reflection+.27*p.y);
		c += mix(ice,white,reflection)*edge*1.54;
		c *= 1.-smoothstep(.72,.8,h);
	} else if (kind == 2) {
		float a = atan(p.y,p.x)+r*2.7-clock*.69;
		float mist = sin(a*5.+sin(a*8.+r*12.)+.4*sin(a*11.-clock));
		float w = sin(47.*p.x+7.*mist+clock)*sin(33.*p.y-4.*mist+clock*.33);
		float frost = .39+.21*mist+.09*cos(31.*r+mist*3.)+.11*w;
		c = mix(cobalt,vec3(.27,.08,.98),smoothstep(0.,1.8,phase));
		c *= frost*exp(-abs(r-.56-.058*mist)*5.);
	} else if (kind == 3) {
		c = cobalt*(.45*exp(-r*r*4.)+.126*exp(-abs(r-.65)*13.));
		c += ice*phase*exp(-abs(r-.81)*88.);
	} else {
		float rays = pow(.5+.5*cos(atan(p.y,p.x)*11.+clock*6.+r*5.),22.);
		c = mix(cobalt,vec3(.44,.13,1.),phase)*(2.43*exp(-7.*r)+.52*exp(-3.6*r));
		c += ice*(exp(-237.*y-3.*x)*2.2+1.3*rays*exp(-8.*r));
		c += white*5.81*exp(-r*r*217.);
	}
	ALBEDO = gain*c;
	ALPHA = 1.-smoothstep(.81,1.,max(x,y));
}
