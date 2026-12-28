shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float clock;
uniform float gain;
uniform int mode;

void fragment() {
	vec2 p = UV*2.-1.;
	float x = abs(p.x), y = abs(p.y), r = length(p);
	vec3 rust = vec3(1.,.129,.009);
	vec3 brass = vec3(1.,.58,.093);
	vec3 white = vec3(1.,.91,.55);
	vec3 sky = vec3(.047,.47,1.);
	vec3 c;
	if (mode == 0) {
		float flare = abs(y-.45*x-.027*sin(p.x*19.+clock*73.));
		c = rust*(.59*exp(-4.*r)+2.46*exp(-8.*r));
		c += brass*exp(-4.8*r)*(1.97*exp(-flare*39.)+1.53*exp(-y*14.))*smoothstep(-.15,.1,p.x);
		c += white*(5.97*exp(-229.*r*r)+1.27*exp(-y*205.-4.*x));
	} else if (mode == 1) {
		float a = atan(p.y,p.x);
		float fleck = pow(.5+.5*sin(29.*a+sin(17.*a+clock*17.)+r*2.),19.);
		c = rust*(.78*exp(-3.1*r)+2.14*exp(-7.9*r));
		c += brass*(.94*fleck*exp(-r*6.)+1.38*exp(-y*179.-5.*x));
		c += white*6.25*exp(-153.*r*r);
	} else if (mode == 5) {
		c = rust*.78*exp(-4.8*r)+brass*2.2*exp(-9.3*r)+white*3.55*exp(-183.*r*r);
	} else if (mode == 3) {
		c = sky*(.61*exp(-3.16*r)+2.32*exp(-7.3*r)+1.73*exp(-y*175.-3.*x));
		c += vec3(.72,.96,1.)*5.92*exp(-r*r*195.);
	} else {
		c = (mode == 2 ? rust : sky)*(.42*exp(-r*r*4.9)+.13*exp(-r*2.91));
	}
	ALBEDO = c*gain;
	ALPHA = 1.-smoothstep(.75,1.,r);
}
