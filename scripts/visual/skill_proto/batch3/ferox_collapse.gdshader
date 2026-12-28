shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
void fragment(){
	float edge = pow(1.-abs(dot(VIEW,NORMAL)),3.);
	float interference = fract(sin(floor(UV.y*59.)+floor(clock*23.)*17.)*3241.);
	float strip = exp(-abs(UV.y-.47-.064*sin(clock*34.+UV.x*53.+interference))*58.);
	ALBEDO = gain*vec3(.14,.55,1.57)*(edge*(.31+interference)+strip+.046);
	ALPHA = gain;
}
