shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform float phase;

float hash(float x) {
	return fract(sin(x*13.393)*5421.47);
}
float noise(float v) {
	return mix(hash(floor(v)),hash(floor(v)+1.),smoothstep(.0,1.,fract(v)));
}
void fragment() {
	float h = 1.-UV.y;
	float t = clock*5.+phase;
	float x = (UV.x*2.-1.)+.16*h*sin(t+h*7.);
	float ropes = noise(x*19.+noise(h*5.-t)*.75+phase);
	float strata = noise(h*6.-t+ropes*2.);
	float tip = 1.-smoothstep(.12,.99,h+(.5-ropes)*.52);
	float f = exp(-abs(x)*4.8)*tip*(.25+ropes*ropes*1.9)*(.57+strata);
	ALBEDO = (vec3(1.,.24,.043)*f*1.8+vec3(1.,.79,.48)*exp(-abs(x)*32.)*tip)*gain;
	ALPHA = smoothstep(.0,.052,h)*(1.-smoothstep(.82,1.,h));
}
