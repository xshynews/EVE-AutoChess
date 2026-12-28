shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform float age;
uniform float seed_id;
float hash(vec2 v) {
	vec3 h = fract(v.xyx*vec3(.3127,.1637,.2241));
	h += dot(h,h.zxy+43.2);
	return fract((h.y+h.z)*h.x);
}
float gas(vec2 p){
	vec2 u = smoothstep(vec2(0.),vec2(1.),fract(p));
	p = floor(p);
	return mix(mix(hash(p),hash(p+vec2(1,0)),u.x),mix(hash(p+vec2(0,1)),hash(p+1.),u.x),u.y);
}
void fragment(){
	vec2 p = UV*2.-1.;
	vec2 q = p*3.24+seed_id*4.3+vec2(0.,clock*1.6);
	float n = .52*gas(q)+.27*gas(q*2.3)+.14*gas(q*5.1)+.07*gas(q*13.);
	float r = length(p)+.78*(n-.46);
	float shell = exp(-abs(r-.55)*13.);
	float plasma = smoothstep(.0,.42,.63-r)*gain;
	vec3 flame = vec3(.019,.88,.59)*(shell*.69+plasma*.68);
	flame += vec3(.61,1.45,1.39)*plasma*plasma*1.94;
	flame += vec3(.028,.27,.45)*(1.-smoothstep(.29+age*.2,.96,r))*n;
	ALBEDO = flame*gain;
	ALPHA = 1.-smoothstep(.68,1.,length(p));
}
