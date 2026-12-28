shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform int mode;

void fragment() {
	vec2 p = UV*2.-1.;
	float x = abs(p.x), y = abs(p.y), r = length(p);
	vec3 gold = vec3(1.,.42,.042);
	vec3 copper = vec3(1.,.138,.024);
	vec3 blue = vec3(.035,.27,1.);
	vec3 ice = vec3(.64,.91,1.);
	vec3 c;
	if (mode == 0) {
		float dx = abs(p.x-.54);
		float u = smoothstep(-1.,.57,p.x)*(1.-smoothstep(.55,.88,p.x));
		float shock = abs(y-.13-.051*sin(31.*p.x+clock*61.));
		c = gold*(1.73*exp(-dx*8.-y*6.)+1.41*exp(-shock*29.)*u);
		c += blue*exp(-y*6.)*u*2.46+ice*5.72*exp(-dx*4.2-y*21.)*u;
		c += copper*.66*exp(-dx*3.-y*3.);
	} else if (mode == 1) {
		float warp = p.y+.46*sin(UV.x*PI);
		float jet = abs(warp+.046*sin(53.*warp+p.x*4.+clock*13.));
		c = blue*((.29+.23*cos(74.*warp+sin(39.*warp+clock*5.)*3.))*exp(-jet*3.6)+1.7*exp(-jet*15.));
		c += ice*2.19*exp(-jet*69.);
		c += gold*.83*exp(-abs(warp-.23)*59.);
	} else if (mode == 2) {
		// Two opposed cutting edges separate as the shock leaves the hull.
		float d = abs(p.y-.047+.26*p.x*p.x);
		float e = abs(p.y+.044-.31*p.x*p.x);
		float blade = smoothstep(.98,1.32,clock)*1.58-.79;
		float taper = (1.-smoothstep(.38,.99,x))*(.69+.31*exp(-abs(p.x-blade)*4.));
		c = blue*(1.76*exp(-e*43.)+.26*exp(-e*8.))*taper;
		c += gold*(1.83*exp(-d*54.)+.21*exp(-d*10.))*taper;
		c += (ice*3.91*exp(-e*211.)+vec3(1.,.89,.46)*5.35*exp(-d*243.))*taper;
		c += vec3(1.,.96,.83)*5.41*exp(-y*38.-abs(p.x-blade)*28.)+gold*1.18*exp(-y*239.-x*2.41);
	} else if (mode == 3) {
		c = mix(blue,gold,.33+.32*p.x)*exp(-r*r*4.81);
	} else {
		c = copper*(2.55*exp(-r*8.)+.87*exp(-r*4.9))+gold*4.55*exp(-r*r*181.);
	}
	ALBEDO = c*gain;
	ALPHA = 1.-smoothstep(.65,1.,max(x,y));
}
