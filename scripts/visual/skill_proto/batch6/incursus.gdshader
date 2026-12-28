shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform int mode;

void fragment() {
	vec2 p = UV*2.-1.;
	float y = abs(p.y), x = abs(p.x), r = length(p);
	vec3 mint = vec3(.026, 1., .57);
	vec3 ice = vec3(.69, 1., .89);
	vec3 c;
	if (mode==0) {
		float spike = pow(.5+.5*cos(atan(p.y, p.x)*7.+6.*r-clock*8.), 21.);
		c = ice*6.26*exp(-r*r*310.)+mint*(2.33*exp(-r*11.)+.74*exp(-r*4.1));
		c+=mint*(exp(-y*234.-x*3.)*1.83+spike*exp(-r*6.));
	} else if (mode==1) {
		float u = UV.x;
		float g = sin(u*26.+clock*37.+sin(p.y*12.));
		float w = abs(y-.22*(1.-u)-.075*g);
		c = mint*(2.*exp(-w*14.)+.67*exp(-y*4.))+ice*4.6*exp(-y*15.);
		c*=u*u;
	} else if (mode==2) {
		float noise = sin(p.y*69.+sin(p.x*3.-clock*6.+p.y*44.));
		float warp = abs(p.y+.039*noise-.045*sin(p.x*3.+clock*12.));
		float s = exp(-warp*7.);
		c = mint*(s*(.49+.37*noise)+.18*exp(-y*3.))+ice*.91*exp(-y*83.);
		c+=mint*exp(-abs(warp-.27)*122.)*.56;
	} else if (mode==3) {
		c = mint*(.78*exp(-r*r*6.)+.21*exp(-r*3.));
	} else {
		float a = atan(p.y, p.x);
		float shear = abs(r-.7-.04*sin(a*6.-clock*7.));
		c = mint*(2.26*exp(-shear*19.)+.7*exp(-shear*6.));
		c+=ice*4.7*exp(-shear*81.)*pow(abs(cos(a*3.-clock*4.)), 4.);
	}
	ALBEDO = c*gain;
	ALPHA = 1.-smoothstep(.78, 1., max(x, y));
}
