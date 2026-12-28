shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
void fragment(){
	float x = UV.x;
	float d = abs(UV.y*2.-1.);
	float width = .044+.024*x+.084*pow(abs(x*2.-1.),7.);
	float tail = pow(.5+.5*cos(69.*x-clock*59.),5.);
	vec3 hot = vec3(9.,7.1,4.)*(1.-smoothstep(width*.42,width,d));
	vec3 haze = vec3(1.,.41,.028)*(exp(-d*9.)*2.5+exp(-d*3.)*.36);
	haze += vec3(1.,.57,.07)*exp(-abs(d-.21)*98.)*(.19+tail);
	ALBEDO = (hot+haze)*gain;
	ALPHA = 1.-smoothstep(.76,1.,d);
}
