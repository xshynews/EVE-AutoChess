shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float clock;
uniform float gain;
uniform float age;

void fragment() {
	vec2 q = UV*2.-1.;
	float r = length(q);
	float a = atan(q.y,q.x);
	float shiver = sin(27.*a+sin(a*38.-clock*3.));
	float corona = .45+.047*shiver+.094*sin(7.*a+sin(a*11.+r*5.));
	float stream = pow(.5+.5*cos(59.*a+shiver*4.+r*1.1),7.);
	float spike = pow(.5+.5*sin(17.*a+sin(5.*a)*14.),33.);
	float veins = exp(-abs(r-corona)*21.)*(.2+stream+shiver*.13);
	float core = exp(-r*r*12.)*5.9*exp(-age*6.1);
	float rays = (spike*3.5+stream*1.6)*exp(-r*3.9);
	vec3 plasma = mix(vec3(1.,.72,.27),vec3(1.,.31,.028),smoothstep(.13,.68,r));
	ALBEDO = gain*(plasma*(rays+veins)+vec3(1.,.94,.69)*core);
	ALPHA = 1.-smoothstep(.74,1.,r);
}
