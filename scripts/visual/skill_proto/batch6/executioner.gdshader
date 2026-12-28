shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform float seed_id;
uniform int mode;

float hash(vec2 p) {
	vec3 h = fract(p.xyx*vec3(.1051, .1471, .1151));
	h += dot(h, h.zxy+31.73);
	return fract((h.x+h.z)*h.y);
}
float noise(vec2 p) {
	vec2 b = floor(p), f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash(b), hash(b+vec2(1, 0)), f.x), mix(hash(b+vec2(0, 1)), hash(b+1.), f.x), f.y);
}

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float y = abs(p.y);
	vec3 sun = vec3(1., .67, .31);
	vec3 lava = vec3(1., .157, .006);
	vec3 color;
	if (mode==0) {
		float wheel = pow(.5+.5*cos(atan(p.y, p.x)*9.+clock*6.+r*15.), 16.);
		color = lava*(.58*exp(-r*3.7)+2.45*exp(-r*11.)+wheel*exp(-r*6.));
		color+=sun*(6.35*exp(-r*r*246.)+1.9*exp(-y*190.-abs(p.x)*4.));
	} else if (mode==1) {
		float x = UV.x;
		float heat = noise(vec2(x*17.-clock*16., p.y*5.));
		float edge = abs(y-.24*(1.-x)*(.47+heat));
		color = sun*(5.8*exp(-y*44.)) + lava*(2.46*exp(-y*9.)+.61*exp(-y*3.4));
		color+=lava*heat*(exp(-edge*48.)+1.7*exp(-abs(x-.87)*9.-y*7.));
		color*=smoothstep(0., .18, x)*(.48+.68*x);
	} else if (mode==2) {
		float h = 1.-UV.y;
		vec2 q = vec2(p.x*2.4+17.*seed_id, h*3.8-clock*(3.1+fract(seed_id*.91)*1.72));
		float curl = noise(q*.66+clock*.6);
		q.x+=(curl-.5)*2.4;
		float density = noise(q)*.56+noise(q*2.12+1.7)*.27+noise(q*4.6)*.12+noise(q*9.16)*.05;
		float dx = abs(p.x+.72*(curl-.5)*h);
		float fuel = 1.28*density+.38-h*.87-dx*1.06;
		float tongue = smoothstep(.24, .47, fuel);
		float heart = smoothstep(.58, .92, fuel);
		color = vec3(.67, .036, .001)*tongue + vec3(1.76, .4, .008)*heart*heart;
		color+=sun*3.7*smoothstep(.95, 1.27, fuel);
		color+=vec3(.39, .041, .001)*exp(-dx*3.-h*3.);
		color*=smoothstep(.04, .23, h)*(1.-smoothstep(.42, .98, h));
	} else {
		color = lava*exp(-r*r*5.);
	}
	ALBEDO = color*gain;
	ALPHA = 1.-smoothstep(.81, 1., mode==1?y:max(abs(p.x), y));
}
