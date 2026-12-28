shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float gain;
uniform float clock;
uniform float age;
uniform float seed;

float hash(vec2 p) {
	vec3 a = fract(p.xyx*vec3(.107,.113,.127));
	a += dot(a,a.yzx+19.19);
	return fract((a.x+a.y)*a.z);
}
float gas(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f *= f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
float billow(vec2 p) {
	float sum = 0.;
	float w = .54;
	for(int i=0;i<5;i++) {
		sum += w*gas(p);
		p = mat2(vec2(1.68,1.38),vec2(-1.38,1.68))*p+age*1.6;
		w *= .506;
	}
	return sum;
}
void fragment() {
	vec2 xy = UV*2.-1.;
	float r = length(xy);
	vec2 p = xy*(4.7-age*2.1)+seed;
	float n = billow(p+vec2(.0,clock*.66));
	float m = billow(p*1.7+n*1.61);
	float d = r-.55+(n-.5)*.84;
	float shell = exp(-abs(d)*11.);
	float cells = pow(max(.0,1.-abs(m-.51)*4.1),3.);
	float inside = 1.-smoothstep(-.28,.12,d);
	float burn = inside*(.18+1.4*m+cells)*exp(-4.6*age);
	vec3 hot = mix(vec3(.003,1.,.38),vec3(.74,1.,.81),exp(-28.*r*r));
	vec3 slag = mix(vec3(1.,.13,.007),vec3(1.,.59,.125),cells);
	vec3 fire = hot*burn*1.94+slag*(shell*(.27+1.59*cells)+inside*age*m*.3);
	ALBEDO = fire*gain;
	ALPHA = (1.-smoothstep(.78,1.,r))*smoothstep(age*.83-.08,age*.83+.21,n+.11);
}
