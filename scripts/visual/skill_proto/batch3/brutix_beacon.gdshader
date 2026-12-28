shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
void fragment(){
	float y = .85-UV.y;
	float x = UV.x-.5;
	float v = abs(x+.028*y*sin(y*33.-clock*12.));
	float pulse = abs(fract(y*2.2-clock*1.34)-.5);
	float gas = exp(-v*17.)*(.54+.3*sin(55.*y-clock*11.));
	float spark = exp(-abs(v-.16*y)*135.)*exp(-pulse*12.);
	ALBEDO = gain*(vec3(1.,.18,.022)*(gas+spark*2.)+vec3(2.,.91,.24)*exp(-v*151.));
	ALPHA = smoothstep(-.08,0.,y)*(1.-smoothstep(.12,.83,y));
}
