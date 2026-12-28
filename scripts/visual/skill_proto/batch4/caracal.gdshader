shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform float clock;
uniform float gain;
uniform int mode;
uniform vec3 center;
uniform float progress;
varying vec3 hull;

uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	hull = (field_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz-center;
}

void fragment() {
	vec2 p = 2.*UV-1.;
	vec3 blue = vec3(.018,.115,1.);
	vec3 ice = vec3(.19,.68,1.);
	vec3 light;
	if (mode == 0) {
		float x = .88-UV.x;
		float v = abs(p.y);
		float blade = smoothstep(-.008,.003,x)*(1.-smoothstep(.127,.165,x-.36*v));
		float dart = 1.-smoothstep(-.013,.014,v-x*.87);
		float swept = exp(-abs(v-1.03*x)*76.);
		float feather = pow(.5+.5*cos(135.*x+v*33.-clock*180.),6.);
		float shock = exp(-9.*abs(v-1.04*x))*exp(-3.6*x);
		float body = exp(-v*9.-x*4.6);
		light = blue*(body*2.32+shock*(.67+feather*1.4));
		light += ice*(swept*1.13+exp(-v*38.-x*4.)*1.54);
		light += vec3(.44,.64,1.)*(dart*blade*5.38+exp(-v*71.-x*7.)*3.);
		light *= smoothstep(-.028,.002,x)*(1.-smoothstep(.16,.82,v))
		         *(1.-smoothstep(.01,.12, x-min(.73,progress*1.6)));
	} else if (mode == 1) {
		float dx = hull.x-1.96+3.89*smoothstep(-.03,1.23,clock)+.36*abs(hull.z);
		float edge = pow(clamp(1.-abs(dot(NORMAL,VIEW)),0.,1.),2.);
		float crystal = pow(.5+.5*sin(59.*hull.x+24.*abs(hull.z)),5.);
		light = blue*(.22+edge*.86+exp(-abs(dx)*3.));
		light += ice*(exp(-abs(dx)*14.)*2.48+(.18+edge+crystal)*exp(-abs(dx)*2.6));
	} else if (mode == 2) {
		light = blue*exp(-5.*abs(p.y))*(1.-pow(abs(p.x),5.));
	} else {
		float r = length(p);
		float shards = pow(abs(cos(atan(p.x,p.y)*17.)),12.);
		light = ice*(2.*exp(-abs(r-.76)*63.)+(.48+shards)*exp(-abs(r-.69)*9.));
	}
	ALBEDO = gain*light;
	ALPHA = 1.;
}
