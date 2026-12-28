shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform sampler2D bolt : filter_linear_mipmap, repeat_enable;
uniform float clock;
uniform float gain;
uniform float leg;
uniform float travel;
float hash(float x){return fract(sin(x*85.19)*3274.93);}
float zig(float x){return mix(hash(floor(x)),hash(1.+floor(x)),fract(x))-.5;}
void fragment(){
	float x = UV.x;
	float tick = floor(clock*19.)+leg*29.;
	float span = sin(3.14159*x);
	float leader = .68*zig(x*8.+tick)+.31*zig(24.*x+tick)+.086*zig(x*84.+tick);
	float y = 2.*UV.y-1.-span*leader;
	vec2 uv = vec2(y*2.32+.5,x*.94+travel+leg*.23);
	vec3 map = texture(bolt,uv).rgb*(1.-smoothstep(.38,.49,abs(uv.x-.5)));
	float d = abs(y);
	vec3 plasma = vec3(.012,.084,1.)*exp(-6.8*d)*.86;
	plasma += vec3(.032,.56,1.39)*exp(-27.*d)*.93;
	ALBEDO = gain*(plasma+map*vec3(3.91,4.56,5.7));
	ALPHA = (1.-smoothstep(.58,.98,d))*smoothstep(0.,.024,min(x,1.-x));
}
