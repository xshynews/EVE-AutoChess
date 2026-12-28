shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform float gain;
uniform float clock;

float grit(vec2 p) {
	vec2 i = floor(p), f = smoothstep(vec2(0.), vec2(1.), fract(p));
	vec4 h = fract(sin(dot(i,vec2(13.7,41.1))+vec4(0.,13.7,41.1,54.8))*4131.7);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
void fragment() {
	float x = UV.x;
	float z = abs(UV.y*2.-1.);
	float wear = grit(vec2(z*42.,clock*2.));
	float n = grit(vec2(x*6.-clock*7.,z*90.));
	float d = z-.26-.41*pow(1.-x,3.);
	float gouge = exp(-abs(d)*29.)+exp(-abs(d+.09)*84.)*.45;
	float spray = pow(n,3.)*exp(-abs(d)*7.);
	float stain = exp(-z*z*6.)*(.07+grit(UV*vec2(9.,84.)));
	ALBEDO = gain*(vec3(1.,.18,.012)*(stain+spray)+vec3(1.,.58,.08)*gouge*(.6+n));
	ALPHA = smoothstep(.0,.42,x-.26*wear)*(1.-smoothstep(.69,1.,x+.1*wear))*(1.-smoothstep(.37,.9,z));
}
