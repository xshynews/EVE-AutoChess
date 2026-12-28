shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float clock;

void fragment() {
	float angle = UV.x*TAU;
	float crown = max(0.,cos(angle-.38));
	float glint = pow(crown,18.);
	float vent = smoothstep(-.85,.17,cos(angle*5.));
	float groove = abs(UV.y-.26);
	float band = exp(-groove*38.)+.74*exp(-abs(UV.y-.75)*46.);
	float lip = smoothstep(.91,.96,UV.y)*(1.-smoothstep(.96,1.,UV.y));
	vec3 steel = vec3(.042,.058,.083)*(.24+.69*crown+glint*2.);
	float fire = (.72+.28*sin(29.*clock+angle))*UV2.x;
	ALBEDO = steel*(1.-.85*band)+vec3(3.4,.42,.025)*fire*(band*(.16+vent)+lip*.48);
}
