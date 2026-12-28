shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
#include "noise.gdshaderinc"
uniform float clock;

void fragment() {
	vec2 p = (UV*2.-1.)*4.7;
	float r = length(p);
	float px = max(.002,length(vec2(dFdx(r),dFdy(r))));
	float spread = smoothstep(.73,1.73,clock);
	float front = 1.28+1.92*sqrt(spread);
	float d = r-front;
	float alive = step(-2.15, d)*step(d, .65);
	float n = fbm(p*2.4-p/max(.1,r)*clock*1.86);
	float dust = noise2(p*24.+n*6.);
	float wave = exp(-abs(d+.19)*9.)+.64*exp(-abs(d+.86+.075*sin(clock*5.))*6.);
	float guide = 1.-smoothstep(.02,1.04,abs(d)/px);
	float pressure = exp(-abs(d+.32+.54*n)*2.65)*smoothstep(.36,.8,n);
	float pulse = exp(-abs(clock-1.44)*2.65);
	vec3 air = vec3(.087,.38,1.)*wave*(.11+.26*pulse)*(.35+n);
	air += vec3(.37,.74,1.22)*guide*(.34+.34*pulse+.38*n);
	air += vec3(1.,.34,.055)*pressure*(.056+.27*pow(dust,5.))*(.5+pulse);
	ALBEDO = air*UV2.x*alive;
	ALPHA = smoothstep(-2.15,-1.61,d)*(1.-smoothstep(.36,.64,d))*alive;
}
