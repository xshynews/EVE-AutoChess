shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_mix;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float clock;
uniform float gain;

void fragment() {
	vec2 p = UV*2.-1.;
	float d = length(p)-.795;
	float bevel = exp(-abs(d)*17.);
	float pulse = sin(55.*d+.22*sin(clock*16.));
	vec2 shift = p*vec2(.014,.025)*bevel*pulse*gain;
	vec3 src = textureLod(scene,SCREEN_UV+shift,0.).rgb;
	src.b = textureLod(scene,SCREEN_UV+shift*1.42,0.).b;
	float lobe = pow(abs(p.y),3.)+.17;
	vec3 c = vec3(.021,.19,1.)*(1.85*bevel+.49*exp(-abs(d+.12)*61.));
	c += vec3(.59,.89,1.)*4.3*lobe*exp(-abs(d)*182.);
	ALBEDO = src+c;
	ALPHA = gain*(1.-smoothstep(.062,.185,abs(d)));
}
