shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float clock;
uniform float gain;
varying vec2 pane;

void vertex() {
	pane = VERTEX.xy;
	VERTEX = vec3(-1.24*pane.x*pane.x-.19*pane.y*pane.y,1.69*pane.y,3.12*pane.x);
}
void fragment() {
	vec2 p = abs(pane);
	float bevel = max(max(p.x,p.y),.72*p.x+.75*p.y-.28);
	float alive = step(bevel, 1.0);
	float rim = smoothstep(.824,.835,bevel);
	float slot = abs(p.x-.474);
	float keel = 1.-smoothstep(.012,.016,slot);
	float spine = 1.-smoothstep(.066,.073,p.x+.079*p.y);
	float frame = max(rim,max(keel,spine));
	float brushing = sin(p.y*592.+p.x*21.)*.033+sin(p.x*725.)*.016;
	float end = smoothstep(.964,.97,bevel);
	float ridge = exp(-abs(bevel-.946)*110.)+.42*exp(-abs(bevel-.841)*165.);
	float glint = pow(.5+.5*sin(pane.x*8.+pane.y*3.+clock*1.4),6.);
	vec3 steel = vec3(.073,.117,.159)*(.65+.78*glint+brushing-.49*end)+ridge*vec3(.33,.48,.67);
	float join = 1.-smoothstep(.002,.008,abs(p.y-.41));
	steel *= 1.-.8*join;
	float bus = exp(-abs(bevel-.811)*113.)+exp(-abs(bevel-.989)*188.)*.54;
	bus += exp(-abs(slot-.02)*242.)*.58+exp(-abs(p.x-.047+.034*p.y)*161.);
	float reflect = .5+.5*cos(pane.x*17.-clock*4.+pane.y*2.);
	float ripple = 0.;
	float k = floor((clock-.46)/.16);
	for(int j=0;j<3;j++){
		float n = k-float(j);
		if(n>=0. && n<18.){
			float t = clock-.46-.16*n;
			vec2 d = (pane-vec2(.68*sin(n*12.9+1.),.61*cos(n*7.7)))*vec2(3.12,1.69);
			float r = length(d);
			ripple += exp(-abs(r-t*4.5)*16.-t*7.)*2.1+exp(-r*3.-t*8.)*3.2;
		}
	}
	float sweep = exp(-abs(p.x-fract(clock-.33)*1.77)*14.);
	float etch = pow(.5+.5*cos(pane.y*162.+pane.x*1.74),9.);
	vec3 field = vec3(.009,.32,.58)*(.36+.41*reflect+.26*etch+.72*sweep);
	ALBEDO = (mix(field,steel,frame)+vec3(.025,.65,1.)*(bus*1.87+ripple*1.19))*alive;
	ALPHA = gain*mix(.37+.38*ripple+.52*bus,1.,frame)*alive;
}
