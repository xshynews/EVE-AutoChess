shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform int frame;
uniform float clock;
uniform float gain;
void fragment(){
	vec2 offset = vec2(float(frame%2),float(frame/2));
	vec3 storm = texture(atlas,(UV+offset)*.5).rgb;
	float d = length(UV*2.-1.);
	ALBEDO = gain*(vec3(.15,.68,1.24)*storm*storm*2.+vec3(.038,.17,.97)*exp(-d*4.));
	ALPHA = 1.-smoothstep(.36,.96,d);
}
