shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float gain;
uniform float phase;
varying vec3 normal_view;

void vertex() {
	vec2 p = UV*2.-1.;
	VERTEX = vec3(-dot(p,p),-p.y,p.x);
	normal_view = MODELVIEW_NORMAL_MATRIX*vec3(1.,-2.*p.y,2.*p.x);
}
void fragment() {
	vec2 p = UV*2.-1.;
	float r = length(p);
	float rim = pow(1.-abs(dot(VIEW,normalize(normal_view))),3.);
	float a = atan(p.y,p.x);
	float streak = pow(.5+.5*cos(47.*a+sin(11.*a)+5.*phase),8.);
	float compression = exp(-abs(r-.84)*39.)+.52*exp(-abs(r-.96)*86.);
	float air = pow(.5+.5*cos(39.*r-13.*phase),6.)*.26;
	vec3 amber = vec3(1.,.39,.027);
	vec3 hot = vec3(1.,.91,.56);
	ALBEDO = amber*(.18+air+rim*1.4+streak*.47)+hot*(compression*2.4+1.62*exp(-r*6.));
	ALPHA = gain*(1.-smoothstep(.96,1.,r));
}
