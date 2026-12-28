shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "noise.gdshaderinc"
uniform float clock;

vec3 blackbody(float heat) {
	vec3 ember = vec3(.85,.046,.002)*smoothstep(.04,.42,heat);
	vec3 gold = mix(ember,vec3(3.6,1.04,.069),smoothstep(.35,.74,heat));
	return mix(gold,vec3(6.,4.84,3.3),smoothstep(.71,1.,heat));
}

void fragment() {
	vec2 p = UV*2.-1.;
	float curl = 1.4*COLOR.a*(1.-length(p))+.46*sin(UV2.y+clock);
	vec2 q = mat2(vec2(cos(curl),sin(curl)),vec2(-sin(curl),cos(curl)))*p*2.17;
	q += UV2.y+vec2(-.41,1.16)*clock;
	float swirl = fbm(q*1.3);
	float soot = fbm(q*1.66+vec2(swirl,-swirl)*2.77);
	float pockets = fbm(q*3.2+soot*2.3);
	float cloud = length(p)+.88*(soot-.5)+.43*(swirl-.5);
	float coverage = (1.-smoothstep(.47,.96,cloud))*(1.-smoothstep(.72,1.,length(p)));
	float heat = .95-COLOR.a*1.24-.41*cloud+1.09*(pockets-.5)+.67*(swirl-.5);
	float scatter = smoothstep(.12,.86,cloud)*(.29+.71*pockets)*(.65-.32*p.y);
	vec3 smoke = vec3(.002,.003,.006)+vec3(.088,.091,.113)*scatter;
	float rim = exp(-abs(cloud-.67)*11.)*pockets*(1.-smoothstep(.55,.95,COLOR.a));
	ALBEDO = smoke+blackbody(heat)+vec3(.52,.066,.009)*rim;
	ALPHA = coverage*UV2.x*.94;
}
