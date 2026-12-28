shader_type spatial;
render_mode unshaded, cull_back, blend_add, depth_draw_never;
uniform float clock;
varying vec3 q;

void vertex() {
	q = VERTEX*2.;
	float throat = .57+.43*smoothstep(-.93,.38,q.x);
	VERTEX.yz *= throat;
}
void fragment() {
	float end = q.x;
	float edge = pow(clamp(1.-abs(dot(normalize(NORMAL),VIEW)),0.,1.),1.23);
	float plasma = .5+.5*sin(atan(q.y,q.z+.00001)*5.+end*9.-clock*18.);
	float collar = exp(-abs(end+.015)*49.)+exp(-abs(end+.72)*39.);
	vec3 jacket = mix(vec3(.003,.12,.94),vec3(.009,.68,1.),plasma);
	ALBEDO = jacket*(.025+1.75*edge+collar*1.65)+vec3(.01,.42,1.)*pow(max(.0,end),7.)*2.2;
	ALPHA = 1.;
}
