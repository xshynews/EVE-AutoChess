shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

float stroke(float d) {
	return 1.0-smoothstep(0.0,max(fwidth(d)*1.1,.009),abs(d));
}

void fragment() {
	vec2 p = (UV-.5)*72.0;
	float radius = length(p);
	float a = atan(p.y,p.x);
	float fade = 1.0-smoothstep(10.,21.,radius);
	float circles = stroke(fract(radius/2.5+.5)*2.5-1.25);
	float theta = a*60./TAU;
	float ticks = stroke((fract(theta+.5)-.5)*radius*.10472);
	float gauge = (1.-smoothstep(.025,.19,abs(radius-10.)))*ticks;
	float quadrant = smoothstep(.76,.82,abs(sin(a*2.)));
	vec2 g = vec2(1.,1.73205);
	vec2 v = p/2.5;
	vec2 u = mod(v+.5*g,g)-.5*g;
	vec2 k = mod(v,g)-.5*g;
	vec2 h = abs(dot(u,u)<dot(k,k)?u:k);
	float hex = max(h.x,dot(h,vec2(.5,.866025)));
	float line = stroke(hex-.5);
	float crosshair = min(1.,stroke(min(h.x,h.y)))*(1.-smoothstep(.012,.032,length(h)));
	float datum = .43*circles*(.34+.66*quadrant)+.92*gauge;
	datum += line*.16+crosshair*.69+stroke(radius-10.0)*.39;
	ALBEDO = vec3(.075,.188,.28);
	ALPHA = .135*clamp(datum,0.,1.)*fade;
}
