shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform int layer;
uniform float clock;
uniform float gain;
uniform float length_world;
varying vec3 local_pos;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(.131,.193,.117));
	q += dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p) {
	vec2 b = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(b),hash(b+vec2(1,0)),f.x),
		mix(hash(b+vec2(0,1)),hash(b+1.),f.x),f.y);
}

void vertex() {
	local_pos = VERTEX;
	float x = (VERTEX.y+.5)*length_world;
	float drift = x*2.3-clock*25.;
	float wobble = sin(4.*drift)*.035 + sin(drift*1.9)*.045;
	VERTEX.xz *= (1.+wobble)*(.73+.27*smoothstep(0.,1.9,x));
	VERTEX.xz += vec2(cos(drift),sin(drift*.75))*.041;
}

void fragment() {
	// A single side per tube keeps the core HDR peak independent of overdraw.
	// Avoid discard for Godot 4.7.2 D3D12+Intel Arc stability (blend_add + depth_draw_never).
	float face = FRONT_FACING ? 1.0 : 0.0;
	float x = (local_pos.y+.5)*length_world;
	float angle = atan(local_pos.z,local_pos.x);
	float fresnel = clamp(abs(dot(NORMAL,VIEW)),0.,1.);
	float u = x-clock*19.;
	vec2 flow = vec2(u*.84,angle*4.+x*2.6-clock*23.);
	float f = .64*noise(flow)+.36*noise(flow*vec2(3.1,4.7));
	float bands = .5+.5*cos(3.*angle-3.1*u+f*3.);
	float pulse = pow(.5+.5*cos(x*1.28-clock*20.),6.);
	vec3 gold = pow(vec3(1.,.62,.14),vec3(2.2));
	vec3 ember = pow(vec3(.88,.28,.04),vec3(2.2));
	vec3 c;
	if (layer == 0) {
		vec3 hot = vec3(1.,.97,.88)*5.5;
		c = mix(gold*2.6,hot,smoothstep(.23,.95,fresnel+f*.28))*(.84+f*.25);
	} else if (layer == 1) {
		float filament = pow(bands,6.)*(.2+.8*f);
		c = mix(ember*1.2,gold*2.6,f*f)*(.09+.64*f*f+filament+.13*pulse);
		c *= smoothstep(0.,.76,fresnel);
	} else {
		float eddies = smoothstep(.32,.92,f)*(.4+.6*bands);
		c = mix(ember,gold,f*.6)*(.071+.41*eddies+.08*pulse)*pow(fresnel,3.);
	}
	ALBEDO = c*gain*face;
	ALPHA = smoothstep(0.,.12,x)*face;
}
