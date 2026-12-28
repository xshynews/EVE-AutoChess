shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled;

uniform vec3 tint;
uniform float gain;
uniform float clock;
uniform float spin;
uniform int mode; // designation, priority, repair, EMP, transit, fleet, verticals

// Full widths in units of the lock radius. Keep a subpixel stroke stable
// on the foreshortened side of a tactical plane.
float hair(float d, float width) {
	float pixel = max(.0001, length(vec2(dFdx(d), dFdy(d))));
	float half_width = .5 * max(width, .86 * pixel);
	return 1. - smoothstep(half_width - .58 * pixel, half_width + .58 * pixel, abs(d));
}

void fragment() {
	vec2 p = (UV * 2. - 1.) * 1.2;
	float r = length(p);
	float a = atan(p.y, p.x) + spin;
	vec2 q = abs(p);
	float ink = 0.;
	float accent = 0.;
	float rim = 0.;
	vec3 highlight = tint;

	if (mode == 6) {
		float rise = 1. - smoothstep(.0, .63, -p.y);
		ink = hair(q.x - 1.043, .005) * rise * step(p.y, 0.);
	} else if (mode == 2) {
		// Open, camera-facing corners. Keep the entire centre clear for the tether.
		float breath = .5 + .5 * sin(clock * 3.8 + spin);
		vec2 d = q - vec2(.97, .54) * (1. + .018 * breath);
		float x = hair(d.x, .008) * smoothstep(-.136, -.095, d.y);
		float y = hair(d.y, .008) * smoothstep(-.174, -.112, d.x);
		float corner = max(x, y) * (1. - smoothstep(.0, .01, max(d.x, d.y)));
		float echo = hair(d.y - .037, .004) * (1. - smoothstep(.018, .04, abs(d.x + .027)));
		ink = (corner + .52 * echo) * (.81 + .19 * breath);
		float side = length(vec2(q.x, q.y * .87)) - 1.035;
		float gap = smoothstep(.04, .19, q.y) * (1. - smoothstep(.26, .42, q.y));
		ink += .42 * hair(side, .004) * gap;
		rim = .06 * exp(-length(d) * 19.) + .025 * exp(-abs(side) * 47.) * gap;
	} else {
		float count = mode == 0 ? 6. : (mode == 4 ? 3. : 4.);
		float sector = TAU / count;
		float angle = mod(a + sector * .5, sector) - sector * .5;
		float gap = abs(angle);
		float arc = smoothstep(.06, .12, gap) * (1. - smoothstep(.39, .47, gap / sector));
		float edge = r - 1.;
		ink = hair(edge, .006) * arc;
		rim = exp(-abs(edge) * 42.) * (.012 + .043 * arc);

		if (mode == 1) {
			// Four interrupted intersections, with warm glints outboard of the red arc.
			float cross = max(hair(p.x, .008), hair(p.y, .008)) * (1. - smoothstep(.046, .066, abs(edge - .026)));
			accent = cross + hair(edge - .043, .007) * (1. - smoothstep(.025, .04, gap));
			ink += .49 * hair(edge + .047, .004) * (1. - smoothstep(.12, .36, gap));
			highlight = vec3(1., .25, .038);
		} else if (mode == 0 || mode == 4) {
			float tip = 1. - smoothstep(.042, .086, gap);
			accent = tip * hair(edge - .035, .009);
			ink += .44 * hair(edge + .051, .004) * (1. - smoothstep(.085, .22, gap));
		} else if (mode == 3) {
			float echo = smoothstep(.14, .33, angle) * (1. - smoothstep(.42, .68, angle));
			accent = .75 * hair(edge - .082, .007) * echo;
		} else {
			ink *= .64;
			rim *= .38;
		}
	}
	ALBEDO = gain * (tint * (ink + rim) + highlight * accent);
	ALPHA = 1.;
}
