shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
#include "noise.gdshaderinc"
uniform float clock;

void fragment() {
	vec2 p = UV*2.-1.;
	float d = abs(p.y);
	float w = 1.-smoothstep(.0,1.,d);
	float glow = w*w+.8*exp(-11.*d);
	if (UV2.y > 1.5) {
		float r = length(p);
		glow = 4.*exp(-r*10.)+exp(-abs(p.x)*53.)*max(0.,.84-r);
	} else if (UV2.y > .5) {
		float n = fbm(vec2(UV.x*9.-clock*7.,p.y*3.));
		float curve = abs(p.y+.67*(n-.5));
		glow = (w*n*n+2.*exp(-curve*19.))*(1.-smoothstep(.12,1.,UV.x));
	}
	ALBEDO = (COLOR.rgb*glow+vec3(.17,.26,.29)*glow*glow)*UV2.x;
	ALPHA = 1.;
}
