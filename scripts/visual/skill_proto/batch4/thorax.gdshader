shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float gain;
uniform float clock;
uniform float pull;
uniform float transit;
uniform float port;

void fragment() {
	vec2 p = 2.*UV-1.;
	vec3 green = vec3(.02,1.,.42), ice = vec3(.49,1.,.96);
	vec3 light = green*exp(-dot(p,p)*4.5)*(.33+.1*sin(clock*100.53));
	if (port >= 0.) {
		float x = UV.x;
		light = green*exp(-5.*abs(p.y))*.092;
		for (int i=0;i<3;i++) {
			float lane = float(i)+port*3.;
			float time = pull - x*transit - lane*.141;
			float shot = floor(time+.26);
			float u = time-shot;
			float seed = fract(sin(shot*19.416+lane*76.43)*1392.47);
			u += (seed-.5)*.27*sin(PI*x);
			float v = p.y+(lane-2.5)*.13+(.64*seed-.32)*sin(x*PI)+.108*sin(x*11.+shot+lane);
			float bead = exp(-u*u*603.-v*v*751.);
			float tail = exp(-max(0.,u)*6.7-abs(v)*27.)*smoothstep(-.059,0.,u);
			float corona = exp(-u*u*84.-v*v*41.);
			float active_shot = step(0.,shot)*step(shot,39.);
			light += (mix(green,ice,seed)*(1.43*tail+.21*corona)+vec3(.86,1.,1.)*bead*5.6)*active_shot;
		}
		light *= smoothstep(-.19,.04,pull-transit*x)*(1.-smoothstep(39.,40.,pull-transit*x));
	}
	ALBEDO = light*gain;
	ALPHA = 1.-smoothstep(.79,1.,abs(p.y));
}
