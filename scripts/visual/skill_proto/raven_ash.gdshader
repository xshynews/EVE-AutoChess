shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
#include "batch2/noise.gdshaderinc"
uniform float clock;
uniform float gain;
uniform float phase;

void fragment() {
	vec2 p = UV*2.-1.;
	vec2 wind = vec2(.27,.49)*clock;
	vec2 q = p*vec2(2.3,1.72)+wind+phase;
	float roll = fbm(q);
	float cloud = fbm(q*1.73+vec2(roll,-roll)*2.85+wind);
	float density = smoothstep(.31,.67,cloud*.65+roll*.35);
	float edge = 1.-smoothstep(.23,.99,length(p)+.53*(.5-roll));
	float scatter = smoothstep(-.46,.73,p.y+.96*(roll-.5));
	float light = pow(cloud,2.)*(.13+.87*scatter);
	ALBEDO = vec3(.023,.018,.026)+vec3(.83,.142,.024)*light+vec3(.22,.104,.087)*roll*roll;
	ALPHA = edge*density*gain;
}
