shader_type spatial;
render_mode unshaded, depth_draw_never, blend_mix;

uniform float age;
uniform float gain;
uniform vec3 hit;
varying vec3 world_pos;

uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	world_pos = (field_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment() {
	// A dark film on the actual hull. Preserve plate detail between tinted edges.
	vec3 p = world_pos-hit;
	float rim = 1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.);
	float phase = dot(p,vec3(3.,6.,4.))-age*3.;
	float shift = .5+.5*cos(phase+rim*6.);
	vec3 film = mix(vec3(.29,.009,.82),vec3(.034,.68,.64),pow(shift,4.));
	vec3 ink = vec3(.012,.003,.033)+film*(.066+.74*rim*rim);
	// Crossed traces follow the armor, with a moving glint at each intersection.
	float spine = dot(p.xz,vec2(.387,.922));
	float flank = dot(p.xz,vec2(.922,-.387))+.72*p.y;
	vec2 grid = vec2(spine+flank,spine-flank)*1.83;
	vec2 dist = abs(fract(grid+.5)-.5);
	vec2 lines = 1.-smoothstep(vec2(.015),vec2(.04)+min(fwidth(grid)*.62,vec2(.18)),dist);
	float glint = pow(.5+.5*cos(7.*spine-age*6.),5.);
	float lattice = max(lines.x,lines.y);
	ink += film*(lattice*(.46+.59*glint)+1.16*lines.x*lines.y);
	float cracks = abs(sin(phase+sin(p.z*15.))+sin(p.x*18.-p.y*12.));
	float heat = exp(-length(p)*2.5)*exp(-max(age,0.)*1.97);
	float melt = heat*(1.+5.*exp(-cracks*7.));
	ALBEDO = ink+vec3(2.9,.62,.05)*melt;
	ALPHA = clamp(gain*(.63+.26*rim+.28*lattice)+step(0.,age)*melt*(1.-smoothstep(1.,2.,age)),0.,1.);
}
