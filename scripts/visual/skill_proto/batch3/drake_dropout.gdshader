shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float plane;
uniform float gain;
float hash(vec2 p){return fract(sin(dot(p,vec2(117.57,59.83)))*3386.);}
void fragment(){
	vec2 p = UV*2.-1.;
	float phase = floor(clock*24.)+13.*plane;
	float band = hash(vec2(floor(p.y*17.),phase));
	p.x += (band-.5)*.22;
	float r = length(p);
	float line = hash(vec2(floor(p.y*73.),phase));
	float scan = pow(.5+.5*cos(p.y*296.-clock*36.),7.);
	float dropout = hash(vec2(floor(p.x*7.)+phase,floor(p.y*32.)));
	float drift = fract(p.y*.5+clock*1.6+plane*.3);
	float power = max(0.,line+dropout+band-2.18)+.25*pow(drift,13.);
	float fog = exp(-r*r*3.);
	vec3 color = mix(vec3(.11,.85,1.4),vec3(1.19,.06,.86),step(.58,band));
	ALBEDO = gain*(vec3(.11,.029,.37)*fog*.42+color*(power+scan*line*.13)*(.24+fog));
	ALPHA = 1.-smoothstep(.42,.97,r);
}
