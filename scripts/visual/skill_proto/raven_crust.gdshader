shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
#include "batch2/noise.gdshaderinc"
uniform float clock;
uniform float gain;
uniform float ignition;
uniform float spread;

// Difference of the two nearest site distances. Distort the rock, then
// animate the heat inside its fractures independently of the rock surface.
float fracture(vec2 p) {
	vec2 cell = floor(p);
	vec2 uv = fract(p);
	vec2 nearest = vec2(9.);
	for (int i=-1; i<=1; i++) {
		for (int j=-1; j<=1; j++) {
			vec2 c = vec2(float(i),float(j));
			vec2 scatter = vec2(hash2(cell+c),hash2(cell+c+7.77));
			vec2 v = c+.085+scatter*.83-uv;
			float dist = dot(v,v);
			nearest = vec2(min(dist,nearest.x),min(nearest.y,max(dist,nearest.x)));
		}
	}
	return sqrt(nearest.y)-sqrt(nearest.x);
}

void fragment() {
	vec2 uv = (UV*2.-1.)*1.08;
	float r = length(uv);
	float alive = step(r, 1.05);
	vec2 p = uv*spread;
	float rough = fbm(p*8.);
	float grain = fbm(p*23.+rough*1.46);
	vec2 warp = p*5.45+.72*vec2(rough,grain)+.14*vec2(grain,rough);
	float rift = fracture(warp);
	float hair = fracture(warp*2.51+rough);
	float current = fbm(p*6.-clock*.39+grain);
	float heat = smoothstep(.28,.77,.51*current+.31*rough+.18*grain);
	float w = .014+.052*heat+.016*ignition;
	float aa = clamp(fwidth(rift)*.46,.009,.089);
	float vein = 1.-smoothstep(w-aa,w+aa,rift);
	float branch = exp(-hair*34.)*(.21+.83*heat);
	float pool = smoothstep(.58,.83,grain*.62+rough*.38);
	float bed = exp(-rift*7.8)*(.24+.76*heat)+.19*exp(-hair*8.)+.41*pool;
	float lip = smoothstep(.08,.27,rift)*(.58*grain+.42*rough);
	vec3 facet = normalize(vec3(dFdx(lip),dFdy(lip),.095));
	float glint = pow(max(0.,dot(facet,normalize(vec3(-.24,.72,.49)))),6.);
	vec3 rock = vec3(.004,.006,.012)+vec3(.028,.036,.056)*(lip*lip+.45*glint);
	float molten = (vein*1.25+branch)*(.42+1.35*heat)+.35*pool;
	vec3 magma = vec3(1.10,.084,.007)*(.42*bed+.10*pool);
	magma += mix(vec3(1.,.117,.004),vec3(1.65,.68,.068),smoothstep(.38,2.56,molten))*molten;
	float front = 1.-smoothstep(.36,.96,r+.14*(grain-.5));
	float veil = clamp(.08+molten*.46+bed*.20,0.,.70);
	ALBEDO = (rock+magma*(.80+.75*ignition)*(.69+.65*current))*alive;
	ALPHA = gain*front*veil*alive;
}
