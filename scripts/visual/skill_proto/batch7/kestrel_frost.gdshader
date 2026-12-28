shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform float age;
uniform bool spill;

float hash(vec2 p) {
	vec3 v = fract(p.xyx*vec3(.11369,.13787,.1099));
	v += dot(v,v.yzx+19.19);
	return fract((v.x+v.y)*v.z);
}

float cloud(vec2 p) {
	vec2 i = floor(p), f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),
		mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);
}

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float a = atan(p.y,p.x);
	vec3 frost = vec3(.076,.56,1.);
	vec3 c;
	if (spill) {
		c = frost*exp(-5.9*r*r)*.29;
	} else {
		vec2 st = p*9.-vec2(age,clock*.82);
		float mist = cloud(st)*.6+cloud(st*2.3)*.29+cloud(st*5.2)*.11;
		float wave = abs(r-.18-age*.64-mist*.18);
		float rays = pow(.5+.5*cos(22.*a+sin(37.*a)+clock*2.),19.);
		c = vec3(.034,.28,1.)*(exp(-3.82*r)*.73+mist*exp(-wave*11.)*2.4);
		c += frost*(exp(-9.*r)*2.52+.92*rays*exp(-r*6.7)+1.77*exp(-abs(p.y)*201.-abs(p.x)*4.));
		c += vec3(.79,.98,1.)*6.2*exp(-r*r*143.);
		if (age < 0.) {
			c = vec3(.037,.46,1.)*(.75*exp(-r*4.)+1.56*exp(-r*12.)+1.2*exp(-abs(p.y)*104.-abs(p.x)*3.));
		}
	}
	ALBEDO = gain*c;
	ALPHA = 1.-smoothstep(.72,1.,r);
}
