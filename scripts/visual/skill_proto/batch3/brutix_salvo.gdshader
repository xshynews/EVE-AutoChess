shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
void fragment(){
	float s = clamp(UV.x,0.,1.);
	float v = UV.y*2.-1.;
	float d = abs(v);
	float braid = abs(d-.38*abs(sin(s*21.+clock*19.))*(1.-s));
	vec3 hot = vec3(.65,1.6,1.28)*exp(-d*25.)*4.2;
	vec3 sheath = vec3(.035,1.,.67)*(exp(-d*5.)*1.7+exp(-braid*47.));
	ALBEDO = (hot+sheath)*gain;
	ALPHA = pow(1.-s,1.6)*(1.-smoothstep(.61,1.,d));
}
