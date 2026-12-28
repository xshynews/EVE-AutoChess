shader_type spatial;
render_mode cull_disabled;
void fragment(){
	float u = UV.x;
	float band = step(.12,u)*step(u,.22)+step(.64,u)*step(u,.73);
	float ribs = step(.6,fract(UV.y*3.));
	vec3 steel = mix(vec3(.14,.118,.105),vec3(.43,.38,.29),ribs);
	ALBEDO = mix(steel,vec3(.82,.15,.031),band);
	METALLIC = .68;
	ROUGHNESS = .34;
	EMISSION = vec3(1.,.163,.021)*(.33*band+step(u,.076)*3.1+step(.94,u)*1.32)+steel*.25;
}
