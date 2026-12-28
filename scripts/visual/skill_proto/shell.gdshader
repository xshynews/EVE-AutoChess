shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec3 tint;
uniform float gain;
uniform float phase;
uniform float cells;
varying vec3 xyz;

void vertex() {
	xyz = VERTEX;
}
float hex(vec2 p) {
	vec2 g = vec2(1.,1.73205);
	vec2 a = mod(p+.5*g,g)-.5*g;
	vec2 b = mod(p,g)-.5*g;
	vec2 h = abs(dot(a,a)<dot(b,b)?a:b);
	return max(h.x,dot(h,vec2(.5,.866025)));
}
void fragment() {
	float face = FRONT_FACING ? 1.0 : 0.0;
	vec3 p = normalize(xyz);
	float rim = 1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.);
	float front = .5+.5*p.x;
	float d = abs(front-phase);
	float sweep = exp(-d*14.);
	float wave = exp(-d*74.);
	vec2 plane = vec2(p.x*2.15,atan(p.y,p.z))*6.;
	float h = hex(plane);
	float grid = (smoothstep(.43,.5,h)+.09)*cells*smoothstep(.07,.31,front)*(1.-smoothstep(.74,.98,front));
	float thin = pow(rim,3.6);
	float modulation = .59+.41*sin(p.x*7.+p.z*3.+phase*7.);
	float film = .012 + thin*.73 + .135*pow(rim,1.3);
	film += grid*(.034+.35*sweep)+sweep*(.115+rim*.36)+wave*.21;
	ALBEDO = tint*gain*film*modulation*face;
	ALPHA = face;
}
