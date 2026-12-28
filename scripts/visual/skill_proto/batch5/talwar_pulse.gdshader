shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float gain;
uniform float clock;
uniform float phase;

void fragment() {
	float z = UV.y*2.-1.;
	float x = 1.93-(UV.x*2.-1.)*2.2-1.98*z*z;
	float wave = .5+.5*sin(z*58.+phase*13.+3.*sin(z*41.-clock*13.+x*4.));
	float crest = exp(-abs(x)*19.);
	float ebb = exp(-abs(x-.39)*32.)+.49*exp(-abs(x-.63)*43.);
	float eddy = exp(-abs(x)*2.25)*(.29+wave*.28+.21*cos(x*25.-wave*2.))*step(.0,x);
	ALBEDO = gain*(vec3(.04,.54,1.)*(eddy+ebb*.67)+vec3(.21,1.,1.)*crest*1.67);
	ALPHA = 1.-smoothstep(.63,1.,abs(z));
}
