shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform int mode;

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	vec3 sky = vec3(.04,.42,1.);
	vec3 mint = vec3(.12,1.,.87);
	vec3 c;
	if (mode == 0) {
		float a = atan(p.y,p.x)+clock*.57;
		float spire = pow(abs(cos(a*3.)),51.);
		c = sky*(2.57*exp(-r*8.)+.55*exp(-r*3.9)+spire*exp(-r*6.4));
		c += mint*1.45*exp(-abs(p.y)*241.-abs(p.x)*3.7);
		c += vec3(.72,1.,1.)*5.62*exp(-r*r*295.);
	} else if (mode == 1) {
		float d = length(p*vec2(1.,1.38));
		c = mix(sky,mint,r)*(.47*exp(-d*d*3.4)+.32*exp(-abs(d-.77)*47.));
	} else {
		float h = abs(p.x)*1.63+abs(p.y);
		c = mint*(.48*exp(-r*3.42)+1.72*exp(-r*8.));
		c += vec3(.67,.97,1.)*3.52*(1.-smoothstep(.21,.39,h));
	}
	ALBEDO = c*gain;
	ALPHA = 1.-smoothstep(.8,1.,r);
}
