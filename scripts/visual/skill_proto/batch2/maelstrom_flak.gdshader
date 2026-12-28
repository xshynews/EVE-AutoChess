shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
#include "noise.gdshaderinc"
uniform float clock;

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float edge = min(1.,abs(p.y));
	float a = 1.-smoothstep(.0,1.,edge);
	vec3 light = COLOR.rgb*(a*a+.83*exp(-edge*16.));
	if (UV2.y > .5) {
		float age = COLOR.a;
		vec2 q = p*3.3+UV2.y+vec2(.8,-1.7)*age;
		float roll = fbm(q);
		float n = fbm(q*2.2+roll*2.8);
		float d = length(p+vec2(.08,-.04))+.39*(roll-.5)+.28*(n-.5);
		float peak = 1.-smoothstep(.04,.29,age);
		float core = 1.-smoothstep(.11,.56,d);
		float front = d-.46-.52*age+.19*(fbm(p*1.74+UV2.y)-.5);
		float wave = exp(-abs(front)*11.)*smoothstep(.03,.16,age);
		float slag = smoothstep(.19,.75,n+.5*(roll-.5));
		vec3 fire = mix(vec3(1.,.058,.003),vec3(2.7,.68,.037),slag*slag);
		light = vec3(6.,5.1,3.46)*core*core*peak;
		light += fire*(wave*(.35+slag*1.39)+exp(-max(0.,d)*4.6)*peak*2.8);
		light *= 1.-smoothstep(.76,1.,r);
	}
	ALBEDO = light*UV2.x;
	ALPHA = 1.;
}
