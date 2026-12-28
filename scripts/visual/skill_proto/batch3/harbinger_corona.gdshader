shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
void fragment(){
	vec2 p = UV*2.-1.;
	float a = atan(p.y,p.x);
	float r = length(p);
	float sector = (a-.14*r)*4.45634;
	float x = fract(sector)-.5;
	float width = .76-.19*abs(x)+.055*sin(floor(sector)*17.+clock*5.);
	float blade = smoothstep(.34,.69,r)*(1.-smoothstep(width,width+.025,r));
	float edge = exp(-abs(width-r)*95.);
	float heat = .53+.24*sin(a*31.+3.*sin(a*18.+clock*5.))+.22*cos(a*73.-clock);
	float d = abs(r-.807-.009*sin(a*28.)-.005*cos(a*61.-clock*24.));
	vec3 gold = vec3(1.,.255,.011);
	vec3 light = gold*heat*(exp(-d*16.)*.57+blade*.19);
	light += vec3(1.,.665,.18)*(blade*exp(-abs(x)*12.)*1.82+edge*.47+exp(-d*135.)*1.8);
	light += gold*exp(-abs(r-.84)*176.);
	ALBEDO = light*gain;
	ALPHA = 1.-smoothstep(.9,1.,r);
}
