shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float lock_amount;
uniform float shock;
varying vec3 normal_view;

void vertex() {
	vec2 p = UV*2.-1.;
	float span = .23+.77*lock_amount;
	float x = 2.12 - 1.33*dot(p,p)*span - .38*(1.-lock_amount);
	VERTEX = vec3(x, -p.y*1.49*span, p.x*2.21*span);
	normal_view = MODELVIEW_NORMAL_MATRIX*vec3(1., -1.79*p.y, 1.2*p.x);
}

void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float a = atan(p.y,p.x);
	float edge = pow(1.-clamp(abs(dot(normalize(normal_view),VIEW)),0.,1.),2.4);
	float line = abs(fract(10.*a/TAU+.5)-.5);
	float strut = 1.-smoothstep(.009,.055,line);
	float plate = smoothstep(.59,.66,r)*(1.-smoothstep(.87,.91,r));
	float joint = abs(r-.69-.046*abs(cos(5.*a)));
	float seam = exp(-joint*76.);
	float outer = exp(-abs(r-.94)*63.);
	float inner = exp(-abs(r-.84)*116.);
	float light = pow(.5+.5*cos(4.*a-clock*4.),6.);
	float ripple = exp(-abs(r-1.+shock)*22.)*shock;
	vec3 ice = vec3(.068,.43,1.);
	vec3 gold = vec3(1.,.39,.045);
	vec3 white = vec3(.89,.95,1.);
	vec3 c = ice*(.048+.26*edge+plate*(.24+.19*light)+.42*seam+.69*ripple);
	c += gold*(outer*1.96+inner*.63+strut*plate*.9+.29*seam);
	c += white*(outer*(.17+light*1.68)+inner*light*.51+seam*.23+shock*.18);
	ALBEDO = c;
	ALPHA = lock_amount*(1.-smoothstep(.966,1.,r));
}
