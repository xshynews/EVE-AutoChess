shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
uniform int surface;
uniform vec3 contact;
varying vec3 world;

uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	world = (field_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

float grit(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(.3513,.6197,.2243));
	q += dot(q,q.yzx+27.13);
	return fract((q.x+q.y)*q.z);
}

float eddy(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = smoothstep(vec2(0.),vec2(1.),f);
	return mix(mix(grit(i),grit(i+vec2(1,0)),f.x),
	           mix(grit(i+vec2(0,1)),grit(i+1.),f.x),f.y);
}

void fragment() {
	vec2 uv = vec2(UV.x, UV.y*2.-1.);
	vec3 fire = vec3(1.,.085,.006);
	vec3 slag = vec3(1.,.32,.011);
	vec3 light;
	if (surface == 1) {
		vec3 d = world-contact;
		vec2 q = vec2(d.x+d.z*.4,d.y+d.z*.63)*12.;
		float c = eddy(q+clock*3.)*.67+.33*eddy(q*3.-clock*6.);
		float r = length(d)+.49*(c-.5);
		float s = exp(-abs(r-.39)*24.);
		light = fire*(1.6*s+exp(-3.6*r)*1.2)+slag*4.*(1.-smoothstep(.01,.43,r))*c;
	} else {
		vec2 q = vec2(uv.x*21.-clock*21.,uv.y*5.);
		float warp = eddy(q*.7+clock);
		float swirl = .55*eddy(q+warp*3.)+.3*eddy(q*2.78+warp*4.)+.15*eddy(q*6.);
		float v = abs(uv.y+.054*(warp-.5));
		float r = v/(.65+.61*swirl+.12*sin(clock*62.83+uv.x*8.));
		float plasma = exp(-r*4.9)*(.32+2.8*swirl*swirl);
		float filaments = pow(.5+.5*cos(v*44.+swirl*12.-uv.x*34.),6.)*exp(-3.6*v);
		light = fire*(plasma*1.67+filaments*1.16)+slag*1.52*exp(-r*11.);
		light += vec3(5.6,4.1,2.76)*(1.-smoothstep(.023,.098,r));
		if (surface == 2) {
			light = fire*(.44*exp(-3.*v)+.18*plasma)*smoothstep(0.,.16,uv.x);
		}
		light *= smoothstep(0.,.023,uv.x)*(1.-smoothstep(.81,1.,uv.x))*(1.-smoothstep(.67,1.,v));
	}
	ALBEDO = light*gain;
	ALPHA = 1.;
}
