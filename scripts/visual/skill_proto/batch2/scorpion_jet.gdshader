shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
#include "noise.gdshaderinc"
uniform float clock;
uniform float gain;

void vertex() {
	float u = UV.x;
	float v = UV.y*2.-1.;
	float k = UV2.y;
	float wave = sin(u*19.-clock*10.+v*8.+k)*.25+sin(u*37.-clock*17.-v*5.+k*3.)*.10;
	float roll = sin(u*28.-clock*14.+k*1.3);
	VERTEX.y += (wave+.17*k+roll*pow(abs(v),5.)*.7)*smoothstep(.0,.42,u);
	VERTEX.z += (.35*wave+.18*roll*v)*u;
}

void fragment() {
	float k = UV2.y;
	float u = UV.x;
	float v = UV.y*2.-1.;
	float edge = abs(v);
	float x = u*8.-clock*4.+k*12.;
	vec2 q = vec2(x,v*8.);
	float bend = fbm(q*.7+clock*.2)-.5;
	q.y += bend*1.8+sin(x*1.6+v*3.)*.19;
	float billow = fbm(q*vec2(1.1,2.3));
	float stria = fbm(q*vec2(.65,9.)+billow*3.);
	float field = billow*.71+stria*.52-.19;
	float crest = smoothstep(.47,.79,field);
	float hot = exp(-abs(v+.24*bend)*5.);
	float shear = exp(-abs(edge-.875+.15*bend)*17.);
	float profile = (1.-smoothstep(.83,1.,edge));
	float drift = u+.19*bend+.19*(billow-.5)+v*v*.086;
	float front = (clock-.55)*2.81;
	float tail = (clock-2.10)*1.17;
	float envelope = (1.-smoothstep(front-.13,front,drift))*smoothstep(tail,tail+.18,drift);
	float leading = exp(-abs(drift-front+.12)*27.);
	vec3 blue = vec3(.013,.034,.36)*max(.0,field);
	blue += mix(vec3(.055,.21,1.),vec3(.02,1.26,1.64),hot)*(crest*crest+.44*hot*field);
	blue += vec3(.54,.035,.82)*shear*(crest+.19);
	blue += vec3(.12,.41,1.)*leading*field;
	blue += vec3(.45,1.,1.2)*smoothstep(.67,.86,field)*(.18+hot);
	ALBEDO = max(vec3(0.),blue)*profile*envelope*gain*(1.-smoothstep(.66,1.,drift));
	ALPHA = 1.;
}
