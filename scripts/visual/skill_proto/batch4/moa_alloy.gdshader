shader_type spatial;
render_mode cull_disabled;
varying vec3 body;

void vertex() {
	body = VERTEX;
}
void fragment() {
	float station = -body.x;
	float fin = smoothstep(.167,.185,length(body.yz));
	float rim = pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),2.);
	float band = min(abs(station-.46),abs(station-1.17));
	float trim = 1.-smoothstep(.016,.043,band);
	float cobalt = (1.-fin)*step(.49,station)*step(station,1.27);
	vec3 metal = mix(vec3(.61,.78,.92),vec3(.011,.079,.42),cobalt);
	ALBEDO = metal;
	METALLIC = .88;
	ROUGHNESS = .24;
	EMISSION = metal*(.29+.54*rim) + vec3(.04,.72,1.)*(trim*2.7+fin*.32)
			+vec3(.65,.94,1.)*(1.-smoothstep(.04,.16,station))*2.7;
}
