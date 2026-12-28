shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform float gain;
uniform float clock;
varying vec3 point;
uniform mat4 field_from_world = mat4(1.0);

void vertex(){
	point = (field_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	VERTEX += NORMAL*(.015*sin(18.*point.x-11.*clock));
}
void fragment(){
	float trace = pow(.5+.5*cos(point.y*87.+clock*21.),5.);
	float edge = pow(1.-max(dot(VIEW,NORMAL),0.),2.);
	ALBEDO = vec3(.84,.39,.093)*gain*(.043+.29*edge+.17*trace);
	ALPHA = gain;
}
