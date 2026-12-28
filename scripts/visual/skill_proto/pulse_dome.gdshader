shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled;
uniform vec3 tint;
uniform float gain;
uniform float clock;
varying vec3 pos;
void vertex() { pos = VERTEX; }
float hash(vec2 p) {
	vec3 q = fract(p.xyx*vec3(.1091,.1317,.1161));
	q += dot(q,q.yzx+17.8);
	return fract((q.x+q.y)*q.z);
}
float field(vec2 p) {
	vec2 b = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(b),hash(b+vec2(1,0)),f.x),
			mix(hash(b+vec2(0,1)),hash(b+1.),f.x),f.y);
}
void fragment() {
	vec3 p = normalize(pos);
	float h = p.y;
	float rim = pow(1.-abs(dot(NORMAL,VIEW)),3.);
	float a = atan(p.z,p.x)/TAU;
	vec2 uv = vec2(61.*a,5.*h+clock*3.);
	float n = field(uv)+.47*field(uv*2.7);
	float surge = exp(-abs(h-.09-.13*n)*48.);
	float waves = pow(.5+.5*cos(h*66.+n*6.+clock*11.),5.);
	float fringe = exp(-abs(h)*18.)*1.56+surge*.67;
	float energy = (.045+rim*.72+.1*waves+.33*fringe)*(.39+n*n);
	vec3 color = mix(tint,vec3(.78,.97,1.),min(.81,rim*.46+fringe*.26));
	ALBEDO = gain*color*energy;
	ALPHA = smoothstep(-.05,.016,h)*(FRONT_FACING ? 1. : .52);
}
