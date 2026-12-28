shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform int kind;

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	vec3 cobalt = vec3(.024,.12,1.);
	vec3 ice = vec3(.09,.71,1.);
	vec3 c;
	if (kind == 0) {
		float a = atan(p.y,p.x);
		float spokes = pow(.5+.5*sin(a*14.+sin(a*7.+clock*9.)-r*8.),23.);
		c = cobalt*(.83*exp(-3.89*r)+2.31*exp(-8.23*r));
		c += ice*(spokes*1.36*exp(-5.91*r)+1.69*exp(-abs(p.y)*212.-abs(p.x)*3.3));
		c += vec3(.69,.92,1.)*6.36*exp(-r*r*217.);
	} else if (kind == 1) {
		c = cobalt*.33*exp(-r*r*3.)+ice*(.24*exp(-abs(r-.84)*16.)+.64*exp(-abs(r-.84)*112.));
	} else if (kind == 2) {
		float edge = max(max(.64*p.x+p.y,-p.y-.27*p.x),max(-.81*p.x+.4*p.y,p.x*.69));
		float cut = step(.09,p.y-.19*p.x);
		c = mix(cobalt,ice,.51+.49*cut)*(.65+.34*p.x);
		c += vec3(.61,.92,1.)*1.67*exp(-abs(edge-.46)*28.);
		c *= 1.-smoothstep(.46,.54,edge);
	} else {
		c = mix(cobalt,vec3(.87,.017,.079),.33+.23*sin(clock*4.+p.x*3.))*exp(-r*r*3.5);
	}
	ALBEDO = c*gain;
	ALPHA = 1.-smoothstep(.86,1.,r);
}
