shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never;
uniform float gain;
uniform float clock;
uniform float age;
uniform float seed_id;
float hash(vec3 p){
	p = fract(p*vec3(.1351,.1031,.1293));
	p += dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}
float gas(vec3 p){
	vec3 f = smoothstep(vec3(0.),vec3(1.),fract(p));
	p = floor(p);
	vec3 x = vec3(1,0,0), y = vec3(0,1,0), z = vec3(0,0,1);
	return mix(mix(mix(hash(p),hash(p+x),f.x),mix(hash(p+y),hash(p+x+y),f.x),f.y),
		mix(mix(hash(p+z),hash(p+x+z),f.x),mix(hash(p+y+z),hash(p+x+y+z),f.x),f.y),f.z);
}
void fragment(){
	vec2 p = UV*2.-1.;
	float alive = step(dot(p,p), 1.0);
	// Front-to-back integration through a turbulent expanding sphere.
	float trans = 1.;
	vec3 radiance = vec3(0.);
	if (alive > 0.5) {
		for(int i=0;i<8;i++){
			vec3 pos = vec3(p,.875-float(i)*.25);
			vec3 q = pos*2.48+vec3(seed_id*4.27,clock*.94,age);
			float n = gas(q)*.57+gas(q*2.1)*.27+gas(q*4.5)*.16;
			float r = length(pos)+.98*(n-.48);
			float density = smoothstep(0.,.4,.79-r)*.53;
			float heat = max(0.,1.32-r*1.02-age*1.47+.68*(n-.4));
			vec3 smoke = mix(vec3(.024,.016,.023),vec3(.32,.143,.068),n);
			vec3 flame = vec3(3.4,.34,.013)*heat*heat+vec3(3.4,2.34,1.26)*pow(heat,5.)*smoothstep(.28,.91,gain);
			radiance += trans*density*(smoke+flame*gain);
			trans *= 1.-density;
		}
	}
	ALBEDO = (radiance/max(.01,1.-trans))*alive;
	ALPHA = min(1.,.32+gain*.62)*(1.-trans)*(1.-smoothstep(.38,.99,age))*(1.-smoothstep(.83,1.,length(p)))*alive;
}
