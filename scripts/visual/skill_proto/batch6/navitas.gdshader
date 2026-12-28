shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform int mode;
void fragment() {
	vec2 p = UV*2.-1.;
	float x = abs(p.x), y = abs(p.y), r = length(p);
	vec3 blue = vec3(.051, .221, 1.);
	vec3 pearl = vec3(.56, .86, 1.);
	vec3 gold = vec3(1., .58, .152);
	vec3 c;
	if (mode==0) {
		// Repeated compression and expansion along a turbulent exhaust jet.
		float z = clamp(1.-UV.x, 0., 1.);
		float wave = cos(27.*z+4.*z*z-.21*sin(clock*43.));
		float eddy = sin(z*84.+p.y*14.-clock*29.)*sin(p.y*34.+z*16.);
		float width = .062+.26*(1.-z)*(.55+.45*wave)+.023*eddy;
		float edge = abs(y-width);
		float core = exp(-y*y/(.002+width*width*.56));
		c = blue*(2.46*exp(-edge*19.)+.94*exp(-y*3.2));
		c+=pearl*(4.65*core+.92*exp(-y*26.))*(.69+.31*wave);
		c+=blue*.53*exp(-abs(y-.43+.36*z)*15.);
		c*=pow(1.-z, 1.52)*(.78+.11*eddy)*smoothstep(.0, .13, z);
	} else if (mode==5) {
		float shock = .36+.59*UV.x;
		float thread = pow(.5+.5*cos(57.*p.y+p.x*3.+clock*24.),6.);
		c = blue*(.81+thread)*exp(-y*3.9);
		c += pearl*(1.3*exp(-y*43.)+.27*thread*exp(-y*6.));
		c *= shock*smoothstep(.0,.26,UV.x);
	} else if (mode==2) {
		float a = atan(p.y, p.x);
		float d = r-.76;
		float glint = pow(abs(sin(a*2.+clock*1.7)), 9.);
		c = mix(gold, pearl, .5+.5*cos(a*3.))*(2.23*exp(-abs(d)*47.)+.66*exp(-abs(d)*12.));
		c+=pearl*(5.1*exp(-abs(d)*165.)*glint+.81*exp(-abs(d+.079)*122.));
	} else if (mode==3) {
		// Separate cool exhaust spill from the warm reflection under the prow.
		c = blue*.24*exp(-length(p+vec2(.54, 0))*4.);
		c+=gold*.84*exp(-length(p-vec2(.43, 0))*3.8);
	} else {
		vec3 hue = mode==1 ? blue : gold;
		c = hue*(2.28*exp(-r*11.)+.77*exp(-r*4.));
		c+=pearl*6.3*exp(-r*r*294.)+hue*1.68*exp(-y*228.-x*3.);
	}
	ALBEDO = c*gain;
	ALPHA = 1.-smoothstep(.81, 1., mode==0?y:max(x, y));
}
