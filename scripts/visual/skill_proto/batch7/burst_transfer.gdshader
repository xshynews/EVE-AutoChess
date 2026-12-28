shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float gain;
uniform float clock;
uniform vec3 start_point;
uniform vec3 end_point;
uniform vec3 normal_axis;

void vertex() {
	float u = UV.x;
	float v = UV.y*2.-1.;
	float arch = sin(PI*u);
	VERTEX = mix(start_point,end_point,u);
	VERTEX.y += arch*(1.68+.17*u);
	VERTEX += normal_axis*v*(.24+.37*arch);
}

void fragment() {
	float u = UV.x, v = UV.y*2.-1.;
	float phase = u*13.1-clock*12.5;
	float twist = sin(phase)*.26;
	float width = .22+.13*cos(phase);
	float foil = abs(v-twist);
	float strand = abs(v+twist*.81);
	float surge = pow(.5+.5*cos(12.6*u-clock*23.),5.);
	vec3 ice = vec3(.045,.52,1.);
	vec3 c = vec3(.023,.187,1.)*(.37*exp(-abs(v)*3.9)+.94*exp(-foil*8.));
	c += ice*(.91*exp(-strand*14.)+1.62*exp(-abs(foil-width)*41.)+.28*exp(-foil*3.4));
	c += vec3(.72,.96,1.)*(1.84+3.5*surge)*exp(-foil*36.);
	c += ice*.96*surge*exp(-strand*8.2);
	ALBEDO = c*gain;
	ALPHA = (1.-smoothstep(.81,1.,abs(v)))*(1.-smoothstep(clock*4.-.22,clock*4.,u));
}
