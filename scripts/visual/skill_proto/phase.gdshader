shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 tint;
uniform float gain;
uniform float clock;
uniform float sweep;
uniform float ghost;
uniform vec3 center;
uniform float length_x;
varying vec3 local;

uniform mat4 field_from_world = mat4(1.0);

void vertex() {
	local = (field_from_world*MODEL_MATRIX*vec4(VERTEX,1.)).xyz-center;
	// Inflate in view space by a fixed world distance, independent of GLB scale.
	vec4 point = MODELVIEW_MATRIX*vec4(VERTEX,1.);
	point.xyz += normalize(MODELVIEW_NORMAL_MATRIX*NORMAL)*.016;
	POSITION = PROJECTION_MATRIX*point;
}

void fragment() {
	float face = FRONT_FACING ? 1.0 : 0.0;
	float f = 1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.);
	float rim = .18*f+.85*pow(f,2.6);
	float x = local.x/length_x+.5;
	float d = abs(x-sweep);
	float front = exp(-d*18.)+.45*exp(-d*60.);
	float rows = .5+.5*cos(local.y*87.+clock*9.+local.z*2.);
	float grain = fract(sin(floor(local.y*28.)*17.2+floor(clock*18.))*358.51);
	float film = (.047+.095*rows+rim*.74)*(.5+.58*grain);
	float line = .52*pow(rows,5.)*smoothstep(.71,.98,grain);
	vec3 cold = mix(tint,vec3(.84,.973,1.),.38*front);
	ALBEDO = gain*(cold*(film+line)*ghost + tint*(front*(.29+rim)+(.015+rim*.54)*(1.-ghost)))*face;
	ALPHA = face;
}
