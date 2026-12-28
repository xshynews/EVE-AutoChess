shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float clock;
uniform float gain;
uniform vec4 strike = vec4(0.,1.,0.,-2.);
varying vec3 coord;
varying float opening;
void vertex(){
	float delay = .12+UV2.x*.94+UV2.y;
	opening = smoothstep(delay,delay+.27,clock)*(1.-smoothstep(5.+.4*(1.-UV2.x),5.69,clock));
	VERTEX = mix(NORMAL,VERTEX,opening)*(.88+.12*opening);
	coord = VERTEX;
}
void fragment(){
	float alive = step(0.0, coord.y);
	float rim = pow(clamp(1.-abs(dot(NORMAL,VIEW)),0.,1.),2.);
	float edge = clamp(1.-UV.y,0.,1.);
	float flange = exp(-edge*32.)+.39*exp(-abs(edge-.078)*79.);
	float key = smoothstep(.79,.98,abs(UV.x))*smoothstep(.8,1.,UV.y);
	float tilt = sin(dot(NORMAL,vec3(3.5,7.,-3.))+clock*.9);
	vec3 glass = mix(vec3(.012,.14,.66),vec3(.013,.76,.49),.5+.5*tilt);
	float d = distance(coord,strike.xyz);
	float age = clock-strike.w;
	float hash = fract(sin(dot(floor(coord.xy*vec2(128.,351.)+clock*23.),vec2(13.11,72.37)))*4937.);
	float waves = pow(.5+.5*cos(d*69.-age*39.+hash*1.6),4.);
	float static_fx = step(0.,age)*exp(-abs(d-age*.91)*9.-abs(age)*2.)*(.42+hash*waves*3.);
	float rail = exp(-max(0.0, coord.y)*43.);
	vec3 frame = vec3(.12,.85,.76)*(flange*.41+key*.4+rail*.54);
	vec3 volume = glass*(.041+.44*rim+.065*UV.y+.7*(1.-opening));
	ALBEDO = gain*(frame+volume+vec3(.31,.83,1.6)*static_fx)*alive;
	ALPHA = opening*(FRONT_FACING ? .93 : .41)*alive;
}
