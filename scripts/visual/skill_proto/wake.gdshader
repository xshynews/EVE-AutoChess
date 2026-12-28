shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled;
uniform vec3 tint;
uniform float gain;
uniform float clock;
uniform float head;
uniform float span;
uniform float charge;

float hash(float p) { return fract(sin(p*72.135)*938.51); }
float streaks(vec2 p) {
	float seed = hash(floor(p.y));
	float blade = abs(fract(p.y)-.5);
	float x = fract(p.x+seed*63.-clock*(.7+seed));
	return exp(-blade*7.)*smoothstep(.22,.95,x)*seed*seed;
}
void fragment() {
	float x = UV.x;
	float y = abs(2.*UV.y-1.);
	float fade = smoothstep(.0,.06,x)*(1.-smoothstep(.95,1.,x));
	float v = x*span;
	float f = head-x;
	float envelope = .17+.5*sqrt(max(.0,sin(x*PI)))+.32*exp(-abs(f)*10.);
	vec2 p = vec2(v*.24,(UV.y-.5)*51./envelope);
	p.y += sin(v*.85-clock*7.)*.44;
	float stream = streaks(p)+.5*streaks(p*1.61+8.);
	float lines = exp(-y*11.)*.73+exp(-y*3.5)*.24+stream*.82;
	// Soft travelling glints along two uninterrupted flight-path hairlines.
	float edge = y-.65;
	float rail = exp(-abs(edge)*115.)+.11*exp(-abs(edge)*24.);
	float glint = pow(.5+.5*cos(v*1.73-clock*6.),5.);
	float guide = rail*(.34+.66*glint);
	float leader = exp(-abs(f)*32.);
	float body = (lines*(1.-smoothstep(.23,.86,y))+.4*rail)*(.7+leader);
	float core = exp(-y*56.)+leader*exp(-y*8.);
	ALBEDO = tint*charge*guide + (tint*body*1.74+mix(tint,vec3(1.),.85)*core*2.4)*gain*smoothstep(-.013,.01,f);
	ALPHA = fade;
}
