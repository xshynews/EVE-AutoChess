shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled;

#include "res://scripts/visual/space/celestials.gdshaderinc"

uniform sampler2D bg_texture : source_color, filter_linear, repeat_enable;
uniform vec3 bg_tint : source_color = vec3(1.0);
uniform float intensity = .86;
uniform float bg_compress = 0.0;
uniform mat3 panorama;
uniform vec3 dust : source_color;
uniform vec3 filament : source_color;
uniform bool curated;
uniform bool show_celestials = false;

vec2 sphere_uv(vec3 ray) {
	return vec2(atan(ray.x, ray.z) / TAU, .5 - asin(clamp(ray.y, -1.0, 1.0)) / PI);
}

// One point per 3D cell near a shell, with its footprint kept inside that
// cell. No polar singularities or texture seams during an orbit.
vec3 stars(vec3 ray, float cells, float width, float brightness) {
	vec3 p = ray * cells + surface_seed;
	vec3 h = hash3(floor(p));
	float d = length(fract(p) - .14 - .72 * h);
	float core = 1.0 - smoothstep(.0, width, d);
	float halo = .032 * (1.0 - smoothstep(.0, width * 1.85, d));
	vec3 tint = mix(vec3(.55, .77, 1.0), vec3(1.0, .83, .66), h.z);
	float magnitude = fract(dot(h, vec3(14.7, 42.6, 18.5)));
	return tint * (core * core + halo) * pow(magnitude, 7.0) * brightness;
}

void fragment() {
	vec3 ray = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec3 col;
	if (curated && show_celestials) {
		vec2 scale = vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, -1.);
		vec3 dir = panorama * ray;
		vec3 cloud = texture(bg_texture, sphere_uv(dir)).rgb;
		vec3 near_ray = normalize(ray + CAMERA_POSITION_WORLD / 3500.0);
		vec2 near_uv = sphere_uv(panorama * near_ray);
		vec3 veil = texture(bg_texture, vec2(.37 - near_uv.x, .07 + near_uv.y * .90)).rgb;
		// Integer longitudinal frequencies wrap cleanly through atan's seam.
		vec2 filament_uv = vec2(2.0 * near_uv.x - .18, clamp(near_uv.y * 1.51 - .29, .005, .995));
		vec3 detail = texture(bg_texture, filament_uv).rgb;
		float l = dot(cloud, vec3(.3, .56, .14));
		float v = dot(veil, vec3(.25, .54, .21));
		float grain = dot(detail, vec3(.31, .58, .11));
		vec3 hue = mix(dust, cloud / (.15 + l), .25);
		col = vec3(.0028, .0055, .013) + hue * (.009 + .47 * l / (.58 + l)) * (.66 + grain * .72);
		col += filament * (.009 + .17 * v / (.36 + v) + .13 * grain / (.4 + grain)) * (1.0 - .77 * l);
		float px = 1080.0 / VIEWPORT_SIZE.y;
		col += stars(ray, 208.0, clamp(.137 * px, .11, .19), .83);
		col += stars(near_ray, 76.0, clamp(.094 * px, .063, .12), 2.8);

		float spill = length((SCREEN_UV - sun_pos) * scale);
		col += sunlight * .18 * exp(-spill * 6.0);
		vec2 centre = (SCREEN_UV - .5) * vec2(2.52, 1.32);
		float gutter = smoothstep(.35, .98, length(centre));
		col *= mix(.34, 1.0, gutter);
		col *= 1.0 - .31 * smoothstep(.32, .72, length(SCREEN_UV - .5));
		vec2 delta = (SCREEN_UV - planet.xy) * scale / planet.z;
		if (length(delta) < (ring.y > .0 ? 1.95 : 1.24)) {
			col = world(col, delta, 1.0 / (planet.z * VIEWPORT_SIZE.y), false);
		}
		if (moon.z > .0) {
			vec2 m = (SCREEN_UV - moon.xy) * scale / moon.z;
			if (length(m) < 1.0 + 1.0 / (moon.z * VIEWPORT_SIZE.y)) {
				col = world(col, m, 1.0 / (moon.z * VIEWPORT_SIZE.y), true);
			}
		}
	} else {
		// Original AutoChess equirectangular skybox (decoded 4K official EVE cubemap panorama),
		// graded into tranquil cold slate-navy depth so 3D metallic hulls and sheer smoked-glass UI stand out crisply.
		vec3 raw_sky = texture(bg_texture, UV).rgb;
		col = pow(max(raw_sky, vec3(0.0)), vec3(1.44)) * vec3(0.42, 0.46, 0.52);
	}
	col /= 1.0 + bg_compress * max(col - .85, vec3(0.0));
	ALBEDO = col * bg_tint * intensity;
	ALPHA = 1.0;
}
