shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform vec3 focus;
uniform float clock;
uniform float gain;
varying vec3 point;

uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	point = (field_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment() {
	vec3 v = point-focus;
	float r = length(v);
	// Repair wave follows the armour itself, including the raised housings.
	float front = fract(clock-.85)*2.7;
	float crest = exp(-abs(r-front)*11.);
	vec2 cell = abs(fract((point.xz+point.y*vec2(.14,.55))*4.5)-.5);
	float crossbar = (1.-smoothstep(.05,.11,min(cell.x,cell.y)))*(1.-smoothstep(.23,.31,max(cell.x,cell.y)));
	float rim = pow(1.-max(0.,dot(NORMAL,VIEW)),2.);
	vec3 patina = vec3(.013,1.,.39)*(.15+.68*rim)*exp(-r*.97);
	ALBEDO = gain*(patina+vec3(.36,1.,.78)*(.18+crossbar*1.6+rim)*crest);
	ALPHA = 1.-smoothstep(1.37,2.7,r);
}
