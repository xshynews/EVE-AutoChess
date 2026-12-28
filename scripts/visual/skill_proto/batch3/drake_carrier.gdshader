shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
void fragment(){
	float x = UV.x;
	float y = UV.y*2.-1.;
	float chunk = floor(x*43.);
	float noise = fract(sin(chunk*37.43+floor(clock*47.)*31.9)*1687.);
	float d = abs(y+.084*(noise-.5));
	float p = fract(x-clock*5.+.5)-.5;
	float energy = exp(-abs(p)*19.);
	float wave = .12*sin(43.*p+clock*11.)+.044*(noise-.5);
	vec3 cyan = vec3(.035,1.22,1.7);
	vec3 magenta = vec3(1.4,.04,.93);
	vec3 signal = cyan*exp(-d*51.)*2.73+magenta*exp(-abs(d-.091)*48.)*1.45;
	signal += (magenta*exp(-abs(y+wave)*21.)+cyan*exp(-abs(y-wave)*27.))*(noise+.32);
	float bulge = length(vec2(p*5.,y))-.43;
	signal += mix(cyan,magenta,noise)*(exp(-abs(bulge)*19.)+energy*exp(-d*4.)*2.7);
	ALBEDO = gain*(signal*(.61+noise*.5)+vec3(.41,.06,.96)*exp(-d*4.));
	ALPHA = 1.-smoothstep(.64,.98,d);
}
