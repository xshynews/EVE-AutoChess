shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "noise.gdshaderinc"
uniform float clock;

void fragment() {
	vec2 p = UV*2.-1.;
	vec2 q = p*3.4+UV2.y;
	float slag = fbm(q);
	float grain = fbm(q*3.94+slag);
	float mask = (1.-smoothstep(.2,.94,length(p)+.46*(slag-.48)))*(1.-smoothstep(.76,1.,length(p)));
	// Warped ridges stay fixed to the floor as pockets of slag cool.
	float bed = noise2(q+vec2(slag,grain)*.83);
	float vein = abs(bed-.51);
	float crust = smoothstep(.28,.65,grain*.73+.27*slag);
	float flicker = noise2(q*1.47+clock*.91);
	float heat = (.49+.64*flicker)*(.26+.74*crust);
	float cracks = exp(-vein*39.)+.32*exp(-vein*8.);
	float crust_edge = exp(-abs(grain-.48)*47.)*smoothstep(.38,.81,slag);
	float vein_glow = exp(-abs(length(p)+.39*(slag-.5)-.51)*9.);
	float molten = cracks+.73*crust_edge+vein_glow*(.21+.4*flicker);
	vec3 ash = vec3(.009,.006,.008)+vec3(.028,.019,.02)*grain;
	ALBEDO = ash+vec3(1.41,.064,.008)*heat*molten*UV2.x;
	ALBEDO += vec3(1.6,.41,.044)*smoothstep(.62,1.,heat*molten)*UV2.x;
	ALPHA = mask*UV2.x*.94;
}
