shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
#include "noise.gdshaderinc"
uniform float clock;

void fragment() {
	vec2 p = UV*2.-1.;
	vec2 q = p*3.1+UV2.y-vec2(.3,clock*.83);
	float n = fbm(q+fbm(q*1.7)*2.3);
	float cloud = smoothstep(.28,.76,n)*(1.-smoothstep(.03,.94,length(p)+.24*(n-.5)));
	ALBEDO = mix(vec3(.012,.015,.022),COLOR.rgb,n*n);
	ALPHA = clamp(cloud*UV2.x,0.,.94);
	if (UV2.y < 0.) {
		float r = length(p)+.58*(n-.5);
		float rim = exp(-abs(r-.48)*14.);
		ALBEDO = vec3(.011,.005,.003)+vec3(1.41,.17,.013)*rim*UV2.x;
		ALPHA = (1.-smoothstep(.51,.85,r))*UV2.x;
	}
}
