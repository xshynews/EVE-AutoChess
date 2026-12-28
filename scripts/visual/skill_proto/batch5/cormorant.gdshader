shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back;
uniform float age;
uniform float gain;
varying vec3 q;

void vertex() {
	q = VERTEX;
	VERTEX *= .73+.27*smoothstep(-.025,.076,age);
}
void fragment() {
	vec3 p = normalize(q);
	float a = atan(p.y,p.z);
	float rim = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.6);
	float t = floor(age*20.)*.05;
	float phase = p.x*22.+t*21.;
	float warp = sin(phase+a*5.)*.053 + sin(phase*3.7-a*6.)*.021;
	float flux = a*5.+warp*7.-p.x*2.7+age*3.;
	float field = exp(-abs(sin(flux))*9.);
	float band = exp(-abs(p.x-.92*sin(age*9.)+warp)*21.);
	float induction = exp(-abs(abs(p.x)-.84+warp*.23)*75.);
	vec3 ion = mix(vec3(.025,.21,1.),vec3(.51,.094,1.),.5+.5*sin(a*3.+p.x*5.));
	ALBEDO = gain*(ion*(.058+rim*.94+field*.39+band*.34)+vec3(.27,.62,1.)*induction*1.7);
	ALPHA = 1.;
}
