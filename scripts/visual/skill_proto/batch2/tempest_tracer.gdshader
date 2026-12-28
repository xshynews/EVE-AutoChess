shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
#include "noise.gdshaderinc"
uniform float clock;

void fragment() {
	float d = abs(UV.y*2.-1.);
	float a = 1.-smoothstep(.0,1.,d);
	float u = UV.x;
	float e = a*a+.8*exp(-d*7.);
	vec3 c = COLOR.rgb;
	if (UV2.y < 0.) {
		vec2 p = UV*2.-1.;
		float n = fbm(p*2.8+UV2.y+clock*1.8);
		e = smoothstep(.24,.76,n)*(1.-smoothstep(.06,.96,length(p)));
	} else if (UV2.y > 1.5) {
		vec2 q = vec2(u*4.-clock*9.,UV.y*7.)+UV2.y*13.;
		float roll = fbm(q);
		float vapor = fbm(q*vec2(.84,2.6)+roll*3.1);
		float y = abs(2.*UV.y-1.+(roll-.5)*(.19+u*.73));
		float width = .044+u*.49+.31*(vapor-.5);
		float eddy = (y-width)/(.049+u*.25);
		float mist = exp(-eddy*eddy)*.77+.32*exp(-y*3.6);
		float along = u+.27*(vapor-.5);
		float fade = smoothstep(.0,.19,along)*(1.-smoothstep(.41,.96,along));
		e = mist*fade*(.09+1.13*vapor*vapor)*(1.-smoothstep(.66,1.,d));
		e *= smoothstep(0.,.11,u)*(1.-smoothstep(.82,1.,u));
	} else if (UV2.y > .5) {
		e = u*(a*a+2.2*exp(-d*12.))*(1.-smoothstep(.89,1.,u));
		c += vec3(1.,.77,.44)*pow(u,4.)*e;
	} else {
		c += vec3(.55,.48,.34)*max(0.,a-.66);
	}
	ALBEDO = c*e*UV2.x;
	ALPHA = 1.;
}
