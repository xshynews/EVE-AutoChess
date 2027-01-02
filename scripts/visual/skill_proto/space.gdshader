shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// The clip-space plate sits at the far end of the reverse-Z depth range.
void vertex() {
	float z_far = CLIP_SPACE_FAR == 0.0 ? 0.00001 : 0.99999;
	POSITION = vec4(VERTEX.xy, z_far, 1.0);
}

float hash(vec2 v) {
	vec3 p = fract(v.xyx * vec3(.1031, .11369, .13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float noise(vec2 p) {
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec2 b = floor(p);
	return mix(mix(hash(b),hash(b+vec2(1,0)),f.x),
		mix(hash(b+vec2(0,1)),hash(b+1.0),f.x),f.y);
}

float clouds(vec2 p) {
	float s = 0.0;
	float a = .51;
	for(int i = 0; i < 6; i++) {
		s += a*noise(p);
		p = mat2(vec2(1.72,1.26),vec2(-1.26,1.72))*p+5.4;
		a *= .5;
	}
	return s;
}

vec3 stars(vec2 p, float freq, float density) {
	vec2 cell = floor(p*freq);
	float h = hash(cell);
	vec2 d = (fract(p*freq)-.2-.6*vec2(hash(cell+27.0),hash(cell-14.0))) / freq;
	float r2 = dot(d,d)*518400.0;
	float l = smoothstep(1.0-density,1.0,h);
	vec3 hue = mix(vec3(.34,.64,1),vec3(1,.86,.68),hash(cell+7.0));
	return hue*l*l*(exp(-r2/(.16+.53*l))+.023*exp(-r2*.063))*mix(.09,.59,hash(cell-37.0));
}

void fragment() {
	vec2 p = (SCREEN_UV-.5)*vec2(1.77778,1);
	vec2 q = mat2(vec2(.89,.46),vec2(-.46,.89))*p;
	float w = clouds(q*3.7+31.0);
	float dust = clouds(q*vec2(4.1,11.0)+vec2(2.4*w,1.3*w)+12.);
	float veil = exp(-abs(q.y+.9*w-.28)*4.25);
	float knots = pow(max(0.,dust-.22),2.)*veil;
	vec3 gas = vec3(.0024,.0043,.0075) + vec3(.004,.009,.014)*w*w;
	gas += mix(vec3(.028,.104,.147),vec3(.089,.116,.19),w)*knots;
	gas += vec3(.003,.010,.014)*exp(-length(p-vec2(-.7,-.37))*3.0);
	gas *= 1.0-.45*dot(p,p);
	gas += stars(p,119.,.073)*.30+stars(p,49.,.055)*.76;
	ALBEDO = gas + (hash(floor(FRAGCOORD.xy))-.5)*.00048;
}
