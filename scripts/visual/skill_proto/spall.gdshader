shader_type spatial;
render_mode cull_disabled;
uniform vec4 tint : source_color;
uniform float heat;

void fragment() {
	float d = min(min(UV.x,1.-UV.x),min(UV.y,1.-UV.y));
	float cut = 1.-smoothstep(.008,.104,d);
	ALBEDO = mix(vec3(.08,.11,.14),tint.rgb,.33);
	METALLIC = .86;
	ROUGHNESS = .2;
	EMISSION = tint.rgb*(.18+cut*.67+heat*1.52)+vec3(1.,.94,.83)*cut*heat*3.6;
}
