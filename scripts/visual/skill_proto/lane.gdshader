shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform float burn;
uniform float length_world;

void fragment() {
	float x = UV.x*length_world;
	float z = abs(UV.y-.5)*2.4;
	float r = abs(z-1.);
	float rail = 1.-smoothstep(0.,fwidth(z)*1.4,r);
	float hashmark = (1.-smoothstep(.0,.034,abs(fract(x/2.5)-.5)))*step(r,.065);
	float cursor = abs(fract((x-clock*4.)*.4+.18*z)-.5);
	float arrows = step(abs(z-.92),.08)*(1.-smoothstep(.0,.02,cursor));
	float flow = sin(2.6*x-clock*4.+sin(z*25.+x)*2.);
	float soot = exp(-z*7.)*(.63+.31*flow)*(.6+.4*sin(z*51.+x*.3));
	float edge = .12*exp(-r*24.)+.42*rail+.4*hashmark+.7*arrows;
	ALBEDO = vec3(1.,.46,.032)*gain*(edge+.027*step(z,1.))+vec3(.91,.17,.009)*burn*soot*.27;
	ALPHA = smoothstep(0.,1.3,x)*(1.-smoothstep(.89,1.,UV.x));
}
