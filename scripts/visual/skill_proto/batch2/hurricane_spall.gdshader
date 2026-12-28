shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform float clock;
void fragment() {
	vec2 q = clamp(UV,vec2(0.),vec2(1.))*2.-1.;
	float w = 1.-abs(q.y);
	vec3 light = COLOR.rgb*w*w*(.48+UV.x);
	if (UV2.y > .5) {
		float glare = exp(-length(q)*6.);
		float slash = exp(-abs(q.x)*43.)*pow(w,3.);
		light = COLOR.rgb*glare*2.+vec3(1.,.79,.46)*(slash*.53+glare*glare);
	} else {
		light += vec3(.55,.27,.075)*pow(w,5.)*pow(max(0.,UV.x),3.);
	}
	ALBEDO = UV2.x*light;
	ALPHA = 1.;
}
