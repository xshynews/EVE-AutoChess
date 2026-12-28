shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 paint : source_color;
uniform vec3 ion : source_color;
uniform bool textured = false;
uniform bool native_ar = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D spec_tex : hint_default_white, filter_linear_mipmap;
uniform sampler2D glow_tex : source_color, filter_linear_mipmap;
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	if (textured) {
		vec4 ar = texture(albedo_tex, UV);
		float spec = native_ar ? .62 : smoothstep(.31, .81, texture(spec_tex, UV).r);
		vec3 base = pow(max(ar.rgb, vec3(0.0)), vec3(.60));
		ALBEDO = base * mix(vec3(1.0), paint, .42);
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		METALLIC = .28 + .51*spec;
		ROUGHNESS = native_ar ? clamp(ar.a,.28,.72) : mix(.55,.26,spec);
		EMISSION = texture(glow_tex, UV).rgb*2.1 + base*.16 + ion*rim*.20;
	} else {
		// Recessed vents, chamfered access panels and contrasting collar bands.
		// Filter the cuts out when the entire nacelle is just a few pixels.
		float x = local.x + .44*abs(abs(local.z)-.146);
		float detail = 1.-smoothstep(.004,.022,fwidth(x));
		float vents = smoothstep(.05,.74,cos(348.*x))*step(-.215,x)*step(x,-.139);
		float seam = 1.-smoothstep(.002,.006,abs(abs(x+.05)-.063));
		float collar = 1.-smoothstep(.007,.01,abs(local.x+.288));
		float cut = max(collar,max(vents,seam)*detail);
		ALBEDO = mix(vec3(.014,.025,.038), paint*.68, COLOR.r*(1.-.93*cut));
		METALLIC = .74 - .38*COLOR.g;
		ROUGHNESS = mix(.41,.18,COLOR.g) + .18*cut;
		EMISSION = ALBEDO*.12 + ion*(.15*rim + 1.85*COLOR.g + collar*.39)
				+ vec3(.9,1.,1.)*COLOR.b*1.7;
	}
}
