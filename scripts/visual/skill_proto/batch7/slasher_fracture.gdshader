shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float age;
uniform float gain;

vec2 site(vec2 p) {
	return .13+.74*fract(sin(vec2(dot(p,vec2(17.,99.)),dot(p,vec2(56.,21.))))*246.2);
}

void fragment() {
	vec2 uv = UV*vec2(14.,6.);
	float first = 9., second = 9., seed = 0.;
	for (int i=-1;i<=1;i++) {
		for (int j=-1;j<=1;j++) {
			vec2 cell = floor(uv)+vec2(float(i),float(j));
			vec2 delta = cell+site(mod(cell,14.))-uv;
			float d = dot(delta,delta);
			if (d < first) {
				second = first;
				first = d;
				seed = site(mod(cell,14.)).x;
			} else {
				second = min(second,d);
			}
		}
	}
	float fracture = smoothstep(-.095,.054,age);
	float rim = pow(1.-abs(dot(normalize(NORMAL),VIEW)),1.63);
	float d = second-first;
	float fault = exp(-d*18.);
	float gap = clamp(age*3.25,0.,1.);
	float fade = smoothstep(gap,gap+.12,seed)*smoothstep(gap*.28,gap*.28+.069,d);
	vec3 c = vec3(.025,.23,1.)*(.046+rim*.49);
	c += vec3(.063,.71,1.)*(seed*.21+rim*.48)*fracture;
	c += vec3(.49,.92,1.)*fault*fracture*1.95;
	ALBEDO = c*gain;
	ALPHA = mix(1.,fade,fracture)*(FRONT_FACING ? .65 : .16);
}
