shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float clock;
uniform float age;
uniform float gain;

float hash(vec2 p) {
	vec3 s = fract(p.xyx*vec3(.121,.109,.153));
	s += dot(s,s.zxy+19.27);
	return fract((s.x+s.z)*s.y);
}
float vapor(vec2 p) {
	vec2 i = floor(p);
	vec2 u = smoothstep(vec2(.0),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);
}
float turbulence(vec2 p){
	float sum = 0.;
	float amp = .54;
	for(int i=0;i<5;i++){
		sum += amp*abs(2.*vapor(p)-1.);
		p = mat2(vec2(1.5,1.31),vec2(-1.31,1.5))*p+clock*.71;
		amp *= .5;
	}
	return sum;
}

void fragment(){
	float x = UV.x;
	float y = UV.y*2.-1.;
	float t = max(0.,age-.196*x);
	float width = .13+.48*(1.-x)+.84*t;
	vec2 p = vec2(11.*x-clock*4.,y*2.9/width);
	float eddy = turbulence(p);
	float n = turbulence(p+vec2(1.,2.)*eddy);
	float v = abs(y)/width;
	float slip = abs(v-.47+.47*(eddy-.5));
	float vapor_cloud = exp(-v*2.)*(.28+1.8*pow(n,2.))*smoothstep(.12,.47,eddy);
	float tear = exp(-slip*15.)*(.09+1.31*n);
	float braid = exp(-abs(v-.2-.088*sin(x*53.-age*21.))*42.);
	vec3 exhaust = mix(vec3(.59,.114,.022),vec3(1.,.65,.4),n);
	ALBEDO = gain*(exhaust*(vapor_cloud+tear)+vec3(1.,.39,.071)*(braid*.93+exp(-v*11.)*1.76)*exp(-t*3.6));
	ALPHA = (1.-smoothstep(.75,1.,abs(y)))*smoothstep(.0,.052,x)*(1.-smoothstep(.92,1.,x));
}
