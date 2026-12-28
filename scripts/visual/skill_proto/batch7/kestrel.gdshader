shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_mix;
uniform float gain;
uniform float clock;

void fragment() {
	vec2 p = UV*2.-1.;
	float x = p.x, y = abs(p.y);
	float hull = .181*(1.-smoothstep(.27,.54,x));
	float fin = .39*(1.-smoothstep(-.32,-.08,x));
	float edge = max(hull,fin);
	float body = smoothstep(-.36,-.33,x)*(1.-smoothstep(.48,.56,x))*(1.-smoothstep(edge,edge+.04,y));
	float collar = step(-.265,x)-step(-.204,x);
	float nose = smoothstep(.18,.39,x);
	vec3 shell = mix(vec3(.022,.12,.24),vec3(.26,.77,1.),exp(-abs(p.y+.054)*22.)*1.9);
	shell += vec3(.06,.54,1.)*(.16+2.4*nose+collar);
	shell *= 1.-.68*(step(-.074,x)-step(-.027,x));
	float fire = abs(x+.36);
	float exhaust = exp(-fire*4.-y*6.)*(1.+.14*sin(48.*x+61.*clock))*(1.-smoothstep(-.37,-.17,x));
	vec3 c = shell*body+vec3(.089,.71,1.)*exhaust*2.36;
	c += vec3(.69,.94,1.)*5.95*exp(-11.*fire-13.*y);
	c += vec3(.31,.85,1.)*2.42*nose*exp(-abs(x-.39)*21.-y*7.);
	ALBEDO = c*gain;
	ALPHA = max(body, min(1.,exhaust*8.+nose*exp(-abs(x-.39)*10.-y*4.)*3.));
}
