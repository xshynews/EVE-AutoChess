shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform float clock;
uniform float gain;
uniform float progress;
uniform int mode;
uniform float half_length = 1.;
varying vec3 local;

uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	local = (field_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

float mesh(vec2 q) {
	vec2 period = vec2(1.,1.73205);
	vec2 a = mod(q+.5*period,period)-.5*period;
	vec2 b = mod(q,period)-.5*period;
	vec2 h = abs(dot(a,a)<dot(b,b)?a:b);
	float d = .5-max(dot(h,vec2(.5,.866025)),h.x);
	return 1.-smoothstep(.008,.035+min(.12,.54*fwidth(d)),d);
}

void fragment() {
	vec3 mint = vec3(.067,1.,.54);
	vec3 light;
	if (mode == 1) {
		vec2 q = vec2(local.x,local.y+local.z*.55)*8.;
		float cells = mesh(q);
		float x = .5+.5*local.x/half_length;
		float d = x-progress*1.28+.14+.04*sin(local.y*8.+clock*3.)+.05*sin(7.*local.z);
		float front = exp(-abs(d)*10.);
		float done = 1.-smoothstep(-.06,.04,d);
		float fill = smoothstep(.17,.81,fract(dot(floor(q),vec2(.42,.83))-clock*.88));
		float rim = pow(clamp(1.-abs(dot(NORMAL,VIEW)),0.,1.),2.);
		light = mint*(cells*(.13*done+.62*front)+(.026+.093*rim)*done+front*(.06+.15*fill));
		light += vec3(.59,1.,.91)*exp(-abs(d)*63.)*(.21+cells);
		float crack = abs(sin(local.y*7.+sin(local.x*11.3+local.z)*.61+sin(local.x*36.)*.11));
		light += vec3(1.,.21,.025)*(1.-done)*exp(-crack*22.)*smoothstep(.32,.92,fill);
	} else {
		vec2 p = UV*2.-1.;
		light = mint*exp(-p.y*p.y*4.5-abs(p.x-1.5*progress+.75)*3.);
		light *= (1.-smoothstep(.71,.99,abs(p.x)))*(1.-smoothstep(.65,1.,abs(p.y)));
	}
	ALBEDO = gain*light;
	ALPHA = 1.;
}
