shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled;
uniform float clock;
uniform float spin;
uniform float gain;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(.103,.109,.137));
	q += dot(q,q.yzx+23.57);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p) {
	vec2 b = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(b),hash(b+vec2(1,0)),f.x),
		mix(hash(b+vec2(0,1)),hash(b+1.),f.x),f.y);
}
void fragment() {
	vec2 p = (UV*2.-1.)*1.6;
	float r = max(.001,length(p));
	float spin_angle = spin*(2.7*log(r)+clock*2.62);
	vec2 q = mat2(vec2(cos(spin_angle),sin(spin_angle)),vec2(-sin(spin_angle),cos(spin_angle)))*p;
	float large = noise(q*5.+3.);
	float turbulence = noise(q*13.+large*2.2);
	float grain = noise(vec2(r*105.-clock*2.,4.*large+2.*turbulence));
	float edge = r-1.+.038*(turbulence-.5);
	float disk = exp(-abs(edge)*4.)*pow(.39*large+.61*turbulence,2.);
	float threads = .5+.5*sin(edge*187.+large*13.+clock*4.);
	float ridges = disk*(.34+grain*grain+.66*threads*threads);
	float whirl = .5+.5*sin(atan(q.y,q.x)*5.+large*3.);
	float lens = exp(-abs(r-.74)*34.)*.32+exp(-abs(r-.816)*91.)*.24;
	float fresnel = pow(1.-sqrt(max(0.,1.-min(r*r,1.))),2.)*step(r,1.);
	float caustic = exp(-abs(edge)*89.)+fresnel*.61;
	vec3 uv = vec3(.27,.023,1.);
	vec3 ice = vec3(.035,.62,1.);
	vec3 accretion = (uv*(ridges*1.9+lens+.1*exp(-abs(edge)*6.))+ice*disk*whirl);
	accretion += vec3(.67,.07,.98)*exp(-abs(edge+.063)*54.)*(.32+large);
	accretion += ice*exp(-abs(edge-.034)*59.)*(.44+whirl);
	ALBEDO = gain*(accretion + caustic*mix(vec3(.73,.86,1.),ice,large)*1.62);
	ALPHA = smoothstep(.18,.62,r)*(1.-smoothstep(1.19,1.57,r));
}
