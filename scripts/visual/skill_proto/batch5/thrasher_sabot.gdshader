shader_type spatial;
varying float axial;

void vertex() {
	axial = VERTEX.y/1.93+.5;
	float ogive = 1.-pow(smoothstep(.54,1.,axial),1.64);
	VERTEX.xz *= (.61+.39*smoothstep(.0,.15,axial))*ogive;
}

void fragment() {
	float ring = abs(fract((axial-.12)*13.)-.5);
	float rifling = step(axial,.48)*smoothstep(.24,.3,ring);
	float sleeve = smoothstep(.46,.5,axial);
	ALBEDO = mix(vec3(.58,.14,.017),vec3(.87,.82,.73),sleeve);
	METALLIC = .79;
	ROUGHNESS = .21;
	EMISSION = mix(vec3(1.,.25,.043)*(.33+rifling*1.65),vec3(1.,.81,.61)*4.47,sleeve);
}
