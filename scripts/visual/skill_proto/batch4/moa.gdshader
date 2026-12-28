shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform float gain;
uniform float age;

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float a = atan(p.y,p.x);
	// Jagged radial fracture planes, sharp white fractures and blue flanks.
	float fan = a*9. + .45*sin(a*17.) + .31*cos(a*7.);
	float facet = abs(fract(fan/TAU+.5)-.5)*2.;
	float variation = .5+.5*sin(mod(floor(fan/TAU+.5),9.)*17.42);
	float edge = .23+(.31+.29*variation)*pow(1.-facet,1.4)+.045*sin(a*14.);
	float wall = abs(r-edge);
	float ice = exp(-wall*129.)+.34*exp(-wall*24.);
	float blade = pow(1.-facet,14.)*(1.-smoothstep(.18,edge+.17,r));
	float splinters = pow(.5+.5*cos(37.*a+2.4*sin(21.*a)),27.)*exp(-abs(r-.47)*8.)*(.5+.5*sin(a*14.));
	vec3 cyan = vec3(.013,.51,1.);
	vec3 pearl = vec3(.64,.96,1.);
	vec3 light = cyan*(ice+exp(-r*5.)*2.2+splinters);
	light += pearl*(blade*2.4+ice*.31+5.*exp(-r*r*48.-age*5.));
	ALBEDO = light*gain;
	ALPHA = 1.-smoothstep(.83,1.,r);
}
