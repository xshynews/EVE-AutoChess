shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;

// Each strip carries its own radiance and taper, allowing all sparks and arcs
// to share a single draw. UV2.y controls the gaps in a decaying discharge.
void fragment() {
	float v = abs(UV.y);
	float wave = .5+.5*sin(UV.x*78.-clock*44.+sin(UV.x*37.+clock*8.));
	float mask = smoothstep(UV2.y-.1,UV2.y+.1,wave+.05);
	float core = 1.-smoothstep(.037,.101+min(.37,fwidth(v)*.42),v);
	float sheath = exp(-v*7.8)*1.48 + .19*exp(-v*2.6);
	float luminance = UV2.x;
	vec3 tint = pow(COLOR.rgb,vec3(2.2));
	// Cooling metal has a much lower white point than the discharge itself.
	float heat = step(COLOR.b,COLOR.r);
	vec3 hot = mix(vec3(.92,.99,1.),mix(tint,vec3(1.,.54,.075),.21),heat);
	ALBEDO = (tint*sheath*(.85+.19*wave)+hot*core)*luminance;
	ALPHA = COLOR.a*mask*(1.-smoothstep(.68,1.,v));
}
