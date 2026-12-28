shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled;
uniform float gain;
uniform float age;
uniform float clock;
uniform float index;

void fragment() {
	vec2 q = UV*2.-1.;
	float r = length(q);
	float a = atan(q.y,q.x)+index*1.89;
	float facet = fract(sin(floor(a*7.4+age*.48)*23.9)*1345.2);
	float shard = abs(fract(a*7.4+age*.48)-.5);
	float lip = .47+.45*facet-shard*.23;
	float cut = pow(max(0.,1.-2.*shard),1.6)*exp(-abs(r-lip)*9.);
	float ice = (cut*(.23+1.53*facet)+exp(-abs(r-lip)*48.))*(.12+facet);
	float heat = smoothstep(.075,.13,age);
	float rays = pow(.5+.5*sin(a*13.+3.*sin(a*17.-clock*5.)),5.);
	float gold = exp(-r*4.)*(.76+3.8*rays)*heat;
	ALBEDO = gain*(vec3(.016,.34,1.)*ice+vec3(1.,.25,.008)*gold);
	ALPHA = 1.-smoothstep(.84,1.,r);
}
