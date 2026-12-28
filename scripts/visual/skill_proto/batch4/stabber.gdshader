shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
uniform float seed;
uniform int mode;

float noise(vec2 q) {
	vec3 h = fract(q.xyx*vec3(.3241,.3163,.3772));
	h += dot(h,h.zxy+23.7);
	return fract((h.x+h.y)*h.z);
}

float turbulence(vec2 q) {
	vec2 a = floor(q);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(q));
	return mix(mix(noise(a),noise(a+vec2(1,0)),f.x),mix(noise(a+vec2(0,1)),noise(a+1.),f.x),f.y);
}

void fragment() {
	float x = 1.-UV.x;
	float y = 2.*UV.y-1.;
	vec3 copper = vec3(1.,.143,.009), amber = vec3(1.,.51,.062);
	vec3 light;
	if (mode == 0) {
		vec2 q = vec2(8.*x-clock*17.,y*12.+seed);
		float n = turbulence(q)*.6 + turbulence(q*2.8)*.28 + turbulence(q*6.)*.12;
		float r = abs(y+x*.49*(n-.5));
		float diamond = abs(sin(x*21.-.55*sin(clock*24.)));
		float density = exp(-r*(5.8-2.*x+3.*diamond));
		float core = exp(-r*r*86.)*(1.-smoothstep(0.,.54,x));
		light = copper*(1.65*density+.38*exp(-r*3.))*(.38+n);
		light += amber*(density*2.41+core*diamond*2.4);
		light += vec3(1.,.92,.56)*core*4.62;
		light += copper*exp(-abs(r-.116-.106*diamond)*36.)*n;
		light *= (1.-smoothstep(.07,.98,x))*(1.-smoothstep(.57,.98,abs(y)));
	} else if (mode == 1) {
		vec2 p = vec2(UV.x-.116,y*.41);
		float angle = atan(p.y,p.x);
		float star = pow(.5+.5*cos(11.*angle+clock*12.+seed),7.);
		float r = length(p)*3.6+abs(p.y)*5.;
		light = amber*(2.+3.4*star)*exp(-r*1.75)+copper*exp(-r)*2.;
		light += vec3(1.,.82,.52)*5.41*exp(-abs(y)*29.-abs(p.x)*4.);
		light *= smoothstep(0.,.09,UV.x)*(1.-smoothstep(.63,.97,UV.x))*(1.-smoothstep(.48,.97,abs(y)));
	} else {
		light = copper*exp(-abs(x-.64)*5.-y*y*6.)*(.76+.19*sin(27.*x-clock*15.));
		light *= smoothstep(0.,.18,x)*(1.-smoothstep(.82,1.,x));
	}
	ALBEDO = gain*light;
	ALPHA = 1.;
}
