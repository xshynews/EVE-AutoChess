shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform float rise;
varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	vec2 p = UV*vec2(32.,10.1);
	vec2 step_size = vec2(1.,1.73205);
	vec2 a = mod(p+.5*step_size,step_size)-.5*step_size;
	vec2 b = mod(p,step_size)-.5*step_size;
	vec2 local = dot(a,a)<dot(b,b) ? a : b;
	vec2 cell = p-local;
	float h = max(abs(local.x),dot(abs(local),vec2(.5,.866025)));
	float edge = smoothstep(.405,.481,h);
	float seed = fract(sin(dot(cell,vec2(2.72,59.1)))*345.32);
	float y = height+.13*seed;
	float front = y+1.42-2.98*rise;
	float scan = exp(-abs(front)*4.3)*gain;
	float rim = pow(1.-abs(dot(normalize(NORMAL),VIEW)),2.);
	float fill = smoothstep(.24,1.01,gain+.19*seed);
	float repair = smoothstep(.04,.29,clock-.57-seed*.68);
	vec3 ice = mix(vec3(.034,.31,1.),vec3(.06,1.,.89),scan+.15*seed);
	float energy = (.031+.14*rim+.19*scan)*(.34+seed)+edge*(.076+.33*scan+.23*rim);
	energy *= (1.-smoothstep(.81,1.,abs(height)))*(.27+.73*fill);
	vec3 c = ice*(energy+rim*.57+exp(-abs(front)*21.)*.33);
	// Isolated failed cells lose their amber tint when the first wave reaches them.
	c += vec3(1.,.19,.021)*step(.74,seed)*(.19+.32*edge)*(1.-repair);
	ALBEDO = c;
	ALPHA = (FRONT_FACING ? .63 : .22)*(1.-smoothstep(3.96,4.5,clock));
}
