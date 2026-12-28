shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
void fragment(){
	vec2 p = UV*2.-1.;
	float a = atan(p.y,p.x);
	float r = length(p);
	float wave = sin(a*15.+clock*11.)*.009+sin(a*49.-clock*6.)*.004;
	float d = abs(r-.81+wave);
	float rays = pow(.5+.5*sin(a*53.+sin(a*79.)+wave*11.),6.);
	vec3 front = vec3(2.,1.52,.71)*exp(-d*108.)+vec3(1.31,.36,.039)*exp(-d*22.);
	front += vec3(1.17,.23,.03)*exp(-abs(r-.724+wave)*56.)*(.39+.61*rays);
	ALBEDO = front*gain+vec3(1.,.28,.038)*rays*gain*exp(-r*4.);
	ALPHA = 1.-smoothstep(.87,.99,r);
}
