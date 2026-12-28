shader_type spatial;
render_mode cull_disabled;

varying float axial;
varying float azimuth;

void vertex() {
	axial = VERTEX.y;
	azimuth = atan(VERTEX.x,VERTEX.z);
	float fins = pow(.5+.5*cos(4.*azimuth),9.)*smoothstep(.16,.68,-axial);
	float casing = 1.-.36*smoothstep(.3,.95,axial);
	VERTEX.xz *= casing+1.4*fins;
}
void fragment() {
	float band = step(abs(axial+.52),.088)+step(abs(axial-.5),.057);
	float nozzle = 1.-smoothstep(-.92,-.51,axial);
	ALBEDO = vec3(.31,.43,.52)*(.6+.4*cos(4.*azimuth));
	METALLIC = .58;
	ROUGHNESS = .32;
	EMISSION = vec3(.24,.65,1.)*band*1.9+vec3(.82,.94,1.)*nozzle*4.2;
}
