shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform float ignition;

vec2 random2(vec2 p) {
	vec3 p3 = fract(p.xyx*vec3(.1031,.1030,.0973));
	p3 += dot(p3,p3.yzx+33.33);
	return fract((p3.xx+p3.yz)*p3.zy);
}
float noise(vec2 p) {
	vec2 b = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(random2(b).x,random2(b+vec2(1,0)).x,f.x),
		mix(random2(b+vec2(0,1)).x,random2(b+1.).x,f.x),f.y);
}
float fbm(vec2 p) {
	float n = 0.;
	float a = .52;
	for(int i=0;i<5;i++) {
		n += noise(p)*a;
		p = mat2(vec2(1.58,1.36),vec2(-1.36,1.58))*p;
		a *= .5;
	}
	return n;
}
float crack(vec2 p) {
	vec2 d = vec2(9.);
	for (int i=-1; i<=1; i++) {
		for (int j=-1; j<=1; j++) {
			vec2 c = vec2(float(i),float(j));
			vec2 v = c+.09+random2(floor(p)+c)*.82-fract(p);
			float l = dot(v,v);
			d = vec2(min(d.x,l),min(d.y,max(d.x,l)));
		}
	}
	return sqrt(d.y)-sqrt(d.x);
}
void fragment() {
	vec2 p = (UV*2.-1.)*1.08;
	float r = length(p);
	float alive = step(r, 1.06);
	float a = .63*r*r+.26*clock*(1.4-r);
	vec2 q = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*p;
	float n = fbm(q*5.5+clock*.19);
	float m = fbm(q*12.-n*2.+clock*.12);
	vec2 warped = q*4.6+vec2(n,m)*.74;
	float vein = crack(warped);
	float dust = smoothstep(.39,.72,n*.68+m*.32);
	float micro = crack(warped*2.38);
	float iron = exp(-vein*48.)+.26*exp(-vein*8.)+.34*exp(-micro*58.);
	float glow = (dust*.34+iron*(.18+dust*1.93))*(.82+ignition*.87);
	float mask = 1.-smoothstep(.81,1.04,r+.073*(m-.5));
	float rim = exp(-abs(r-.997)*130.);
	vec3 slate = vec3(.10,.16,.22)*(.12+.45*m*m);
	vec3 magma = mix(vec3(1.,.125,.024),vec3(1.,.42,.12),smoothstep(.22,1.3,glow));
	ALBEDO = gain*((slate+magma*glow)*mask + vec3(.28,.78,1.)*rim*.72)*alive;
	ALPHA = alive;
}
