shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never;
uniform float clock;
uniform float gain;
uniform float delay;
uniform vec3 center;
uniform vec3 span;
varying vec3 local;
uniform mat4 field_from_world = mat4(1.0);

void vertex(){
	local = ((field_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz-center)/span;
	VERTEX += NORMAL*.009/length(MODEL_MATRIX[0].xyz);
}
void fragment(){
	float activation = smoothstep(delay,delay+.4,clock);
	float front = fract(.54*clock-.37*delay)*2.-1.;
	float sweep = exp(-abs(local.x-.23*local.y-front)*17.);
	float edge = pow(1.-max(0.,dot(VIEW,NORMAL)),2.);
	float grain = .5+.5*sin(63.*local.y+21.*local.x);
	vec3 jade = vec3(.044,.78,.46)*(.038+.4*edge+grain*.041);
	vec3 brass = vec3(1.,.58,.14)*(.7*sweep+edge*grain*.59);
	ALBEDO = (jade+brass)*gain*activation*.76;
	ALPHA = activation;
}
