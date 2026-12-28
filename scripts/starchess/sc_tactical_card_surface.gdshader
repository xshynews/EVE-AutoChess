shader_type canvas_item;
render_mode unshaded;

uniform vec2 plate_size = vec2(292.0, 368.0);
uniform vec4 accent : source_color = vec4(0.408, 0.710, 0.839, 1.0);
uniform float glass_alpha : hint_range(0.012, 0.22) = 0.018;
uniform int tier_grade = 1;
uniform float boot_phase : hint_range(0.0, 1.0) = 1.0;
uniform float hover : hint_range(0.0, 1.0) = 0.0;
uniform vec2 pointer_uv = vec2(0.5);
uniform bool compact_strip = false;
uniform bool rail_strip = false;
uniform bool draft_offer = false;
uniform vec2 reticle_center = vec2(-1.0);

const vec3 HOLO_ICE = vec3(238.0, 245.0, 250.0) / 255.0;
const vec3 GLASS = vec3(7.0, 12.0, 20.0) / 255.0;

// Distance down from the top edge, mirrored about the offer centre.
float shoulder_depth(float x) {
	if (tier_grade == 1) {
		return 0.0;
	}
	if (tier_grade == 2) {
		// Two raised calipers, each with a second, lower outboard step.
		return clamp(66.0 - x, 0.0, 12.0) + clamp(x - 108.0, 0.0, 6.0);
	}
	// A recessed crest between two outer lugs.
	return 7.0 + clamp(x - 40.0, 0.0, 10.0) - clamp(x - 102.0, 0.0, 17.0);
}

// Plan B hull plate in local UI pixels. Negative distances are inside.
float hull_plate_sdf(vec2 p, vec2 h) {
	vec2 q = abs(p) - h;
	float box = max(q.x, q.y);
	if (compact_strip) {
		return max(box, (q.x + q.y + 4.0) * 0.70710678);
	}
	if (draft_offer) {
		float cut = tier_grade == 1 ? 5.0 : (tier_grade == 2 ? 15.0 : 22.0);
		float chamfer = (q.x + q.y + cut) * 0.70710678;
		return max(max(box, chamfer), shoulder_depth(abs(p.x)) - (p.y + h.y));
	}
	float tr = (p.x - p.y - (h.x + h.y - 20.0)) * 0.70710678;
	float bl = (-p.x + p.y - (h.x + h.y - 14.0)) * 0.70710678;
	float tl = (-p.x - p.y - (h.x + h.y - 4.5)) * 0.70710678;
	float br = (p.x + p.y - (h.x + h.y - 4.0)) * 0.70710678;
	float d = max(box, max(max(tr, bl), max(tl, br)));
	// Each 45-degree shoulder meets the 68 px floor at a depth of 4.2 px.
	float y = p.y + h.y;
	float top_depth = 4.2;
	float notch_ramp = (abs(p.x + 2.0) - (34.0 + top_depth) + y) * 0.70710678;
	return max(d, -max(y - top_depth, notch_ramp));
}

// Both steps follow the height of the original 225 x 300 ship plate.
float rail_right(float y) {
	return mix(14.5, 10.0, clamp((y - 92.0) / 6.0, 0.0, 1.0));
}

float rail_left(float y) {
	float in_top = clamp((y - 103.0) / 5.5, 0.0, 1.0);
	float out_bot = clamp((y - 201.0) / 5.5, 0.0, 1.0);
	return 5.2 * (in_top - out_bot);
}

vec4 anodized_rail(vec4 under, vec2 card, float aa, float locked) {
	float k = compact_strip ? 0.58 : 1.0;
	float x = card.x / k;
	float y = card.y / plate_size.y;
	float rr = rail_right(y * 300.0);
	float rl = rail_left(y * 300.0);
	float soft = aa / k;
	float rail = smoothstep(rl - soft, rl + soft, x) * (1.0 - smoothstep(rr - soft, rr + soft, x));
	float channel = 1.0 - smoothstep(rr + 1.8 - soft, rr + 1.8 + soft, x);
	vec4 result = mix(under, vec4(0.018, 0.022, 0.028, 0.88), channel);

	// Keep the groove pitch in screen pixels even on the short forge plates.
	float rib = 0.5 + 0.5 * cos(card.y * (6.2831853 / 3.5));
	vec3 grip = mix(vec3(0.094, 0.118, 0.149), vec3(0.165, 0.196, 0.235), rib);
	result = mix(result, vec4(grip, 1.0), 1.0 - smoothstep(rl - 1.5 - soft, rl - 1.5 + soft, x));

	float brush = sin(card.x * 5.2) * 0.025;
	vec3 metal = accent.rgb * (0.84 + 0.16 * smoothstep(rl, rr, x)) * (mix(1.06, 0.88, y) + brush);
	metal *= mix(0.48, 1.0, smoothstep(0.6, 1.6, x - rl));
	float bevel = 1.0 - smoothstep(0.5 - soft, 0.5 + soft, abs(x - (rr - 0.8)));
	metal = mix(metal, mix(accent.rgb, HOLO_ICE, 0.44), bevel);
	if (draft_offer && tier_grade == 1) {
		float wear = fract(sin(dot(floor(card * vec2(0.48, 1.6)), vec2(37.7, 11.3))) * 1273.1);
		metal = mix(metal, vec3(0.14, 0.16, 0.18), 0.36 + 0.16 * wear - 0.22 * bevel);
	}
	if (!draft_offer && plate_size.y > 300.0 && x >= 1.8 && x <= rr - 2.4) {
		// Only the full-height protocol plates carry the rotated PRT stencil.
		metal *= 1.0 - 0.22 * step(18.0, card.y) * step(card.y, 88.0);
		metal += accent.rgb * 0.32 * (step(87.5, card.y) * step(card.y, 88.5)
				- step(17.5, card.y) * step(card.y, 18.5));
	}
	float pin_d = length(card / k - vec2(7.2, 10.5));
	float collar = 1.0 - smoothstep(2.4, 3.1, pin_d);
	float bore = 1.0 - smoothstep(1.1, 1.7, pin_d);
	metal = mix(metal, vec3(0.30, 0.35, 0.40), collar * 0.85);
	metal = mix(metal, vec3(0.05, 0.07, 0.09), bore * 0.95);
	return mix(result, vec4(metal * mix(0.72, 1.0, locked), 1.0), rail);
}

float clamp_mask(vec2 card) {
	vec2 far_edge = plate_size - card;
	// Shorten the vertical legs on 110/144 px forge cards to expose the glass.
	float k = min(plate_size.y / 200.0, 1.0);
	float shoulders = (1.0 - smoothstep(21.5, 24.0, card.y))
			* (draft_offer ? 1.0 : smoothstep(26.0, 28.5, abs(card.x - plate_size.x * 0.5 + 2.0)));
	float instrument = 1.0 - smoothstep(55.5, 58.0, max(far_edge.x, card.y / k));
	float heel = 1.0 - smoothstep(41.5, 44.0, max(far_edge.x, far_edge.y / k));
	float toe = 1.0 - smoothstep(39.5, 42.0, max(card.x, far_edge.y / k + 14.0));
	return max(max(shoulders, instrument), max(heel, toe));
}

// A one-render-pixel stroke, even when the hardware window is scaled down.
float hairline(float d, float pixel) {
	return max(0.0, 1.0 - abs(d) / pixel);
}

float grid_patch(vec2 p, float cells, float pitch, float pixel) {
	float span = 0.5 * cells * pitch;
	vec2 d = abs(mod(p + span + 0.5 * pitch, pitch) - 0.5 * pitch);
	float clip = step(max(abs(p.x), abs(p.y)), span + 0.5 * pixel);
	return clip * hairline(min(d.x, d.y), pixel);
}

float blueprint_backdrop(vec2 card, vec2 center, float pixel) {
	if (draft_offer || compact_strip) {
		return 0.0;
	}
	float scale = clamp(min((center.y - 5.0) / 96.0, (plate_size.y - center.y - 4.0) / 92.0), 0.1, 1.0);
	vec2 p = (card - center) / scale;
	float px = pixel / scale;
	float r = length(p);
	float rings = 0.17 * hairline(r - 48.0, px) + 0.12 * hairline(r - 78.0, px);
	float axes = hairline(p.y, px) * step(abs(p.x), 94.0) + hairline(p.x, px) * step(abs(p.y), 86.0);
	float diag_ne = hairline((p.x + p.y) * 0.70710678, px) * step(26.0, r) * step(r, 98.0);
	float diag_se = hairline((p.x - p.y) * 0.70710678, px) * step(46.0, r) * step(r, 92.0);
	vec2 tick = mod(p + 100.0, 12.0) - 6.0;
	float ticks = hairline(tick.x, px) * step(abs(p.y), 2.5) * step(32.0, abs(p.x)) * step(abs(p.x), 86.0)
			+ hairline(tick.y, px) * step(abs(p.x), 2.5) * step(32.0, abs(p.y)) * step(abs(p.y), 80.0);

	// Place the drafting marks around the art, above the text on tall cards.
	float k = plate_size.y > 300.0 ? 1.0 : max(0.6, scale);
	vec2 ul = card - (vec2(25.0, 19.0) + 18.0 * k);
	float ul_grid = grid_patch(ul, 4.0, 9.0 * k, pixel);
	float circle = hairline(length(ul) - 14.0 * k, pixel);
	vec2 lr = card - vec2(plate_size.x - 23.5 - 13.5 * k, center.y + (plate_size.y > 300.0 ? 40.0 : 82.0 * scale));
	float lr_grid = grid_patch(lr, 3.0, 9.0 * k, pixel);
	return rings + axes * 0.095 + (diag_ne + diag_se) * 0.075 + ticks * 0.12
			+ ul_grid * 0.12 + circle * 0.16 + lr_grid * 0.10;
}

// Inventory rows share a backing. Keep the stamped alloy and scan timing
// without carrying the forge plate's rim, clamps or reticle into the rack.
vec4 inventory_row(vec2 card, vec2 pixel, float phase, float hot) {
	float mid = plate_size.y * 0.5;
	float reach = 1.0 - smoothstep(plate_size.x * 0.68, plate_size.x, card.x);
	float tip = 1.0 - smoothstep(10.0, 10.0 + pixel.y, abs(card.y - mid));
	float tick = tip * (1.0 - smoothstep(2.0 - 0.5 * pixel.x, 2.0 + 0.5 * pixel.x, card.x));
	float rule = hairline(plate_size.y - card.y - 0.5 * pixel.y, pixel.y) * reach;
	float sweep = step(0.3, phase) * step(card.x, phase * plate_size.x);
	vec3 alloy = mix(accent.rgb, HOLO_ICE, 0.14 + 0.24 * hot);
	vec3 brush = alloy * (1.04 - 0.36 * card.y / plate_size.y + 0.06 * cos(card.y * 2.2));
	vec4 result = vec4(mix(GLASS, accent.rgb, hot * 0.52), (glass_alpha + 0.12 * hot) * reach * sweep);
	result = mix(result, vec4(alloy, (0.23 + 0.28 * hot) * sweep), rule);
	return mix(result, vec4(brush, mix(0.58, 1.0, step(0.18, phase))), tick);
}

vec4 offer_frame(vec4 plate, vec2 card, vec2 center, float edge, float px, float hot) {
	float side = min(card.x, plate_size.x - card.x);
	float foot = plate_size.y - card.y;
	float x = abs(card.x - plate_size.x * 0.5);
	float top = card.y - shoulder_depth(x);
	vec3 alloy = mix(accent.rgb, HOLO_ICE, 0.18 + hot * 0.22);

	// Smoke the entire hardware bay, including the negative space around the
	// 108 px model. The elliptical key falls away before the text field.
	float bay = smoothstep(3.5, 7.0, edge) * (1.0 - smoothstep(142.0, 149.0, card.y));
	vec2 light = (card - center + vec2(9.0, 7.0)) / vec2(86.0, 49.0);
	float studio = exp(-dot(light, light));
	vec3 obsidian = vec3(0.018, 0.031, 0.050) + mix(vec3(0.08, 0.12, 0.16), alloy * 0.17, 0.28) * studio;
	plate = mix(plate, vec4(obsidian, 0.94 - 0.03 * studio), bay);
	if (tier_grade == 1) {
		return plate;
	}

	// The calibrated and command housings use a slim spine in place of the
	// broad bronze clamp, leaving room for a matched pair of instruments.
	float spine = 1.0 - smoothstep(2.5, 3.5, card.x);
	plate = mix(plate, vec4(alloy * 0.62, 1.0), spine);
	if (tier_grade == 2) {
		float shoulder = smoothstep(50.0, 57.0, x) * (1.0 - smoothstep(8.0, 9.0, top));
		vec3 steel = mix(vec3(0.20, 0.26, 0.32), alloy, 0.72 - 0.052 * min(top, 10.0));
		plate = mix(plate, vec4(steel, 0.98), shoulder);
		plate = mix(plate, vec4(alloy, 0.72), hairline(edge - 5.5, px));
		float rail = smoothstep(22.0, 27.0, card.y) * (1.0 - smoothstep(133.0, 138.0, card.y));
		float mark = round((card.y - 30.5) / 5.0);
		float span = mod(mark, 5.0) == 0.0 ? 10.0 : 5.0;
		float tick = hairline(card.y - 30.5 - mark * 5.0, px) * step(11.0, side) * step(side, 11.0 + span);
		float scale = max(hairline(side - 10.5, px), tick);
		plate.rgb = mix(plate.rgb, alloy, rail * scale * 0.32);
	} else {
		// One burnished crown follows the shoulder cut. Keep the bay dark.
		float crown = 1.0 - smoothstep(115.0, 120.0, x);
		float outer = 1.0 - smoothstep(1.4, 2.4, abs(top - 4.5));
		plate = mix(plate, vec4(alloy * (0.68 + 0.20 * hairline(top - 3.5, px)), 1.0), outer * crown);
		float brace = side + foot;
		float gusset = 1.0 - smoothstep(38.0, 39.0, brace);
		vec3 facet = mix(GLASS, alloy, 0.17 + 0.12 * step(foot, side));
		plate = mix(plate, vec4(facet, 1.0), gusset);
	}
	return plate;
}

vec4 hull_surface(vec2 card, vec2 pixel, float phase, float hot) {
	vec2 half_size = plate_size * 0.5;
	float edge = -hull_plate_sdf(card - half_size, half_size);
	float aa = pixel.x * 0.55;
	float coverage = smoothstep(-aa, aa, edge);

	// The CPU latches stamp, hold and each 30 Hz step with the label reveal.
	float scan_y = floor(phase * plate_size.y / pixel.y + 0.0001);
	float row = floor(card.y / pixel.y);
	float locked = step(1.0, phase);
	float reveal = max(locked, step(0.30, phase) * (1.0 - step(scan_y, row)));

	vec2 center = reticle_center;
	if (center.x < 0.0 || center.y < 0.0) {
		center = compact_strip ? half_size : plate_size * vec2(0.53, 122.0 / 300.0);
	}
	float etch = blueprint_backdrop(card, center, pixel.x);
	if (!draft_offer) {
		etch += hairline(edge - (compact_strip ? 4.5 : 8.5), pixel.x) * (compact_strip ? 0.065 : 0.11);
	}

	// Two narrow diagonal reflections glide over the clear pane.
	vec2 aim = clamp(pointer_uv, vec2(0.0), vec2(1.0)) * plate_size;
	vec2 axis = vec2(1.0, 0.58);
	float band = dot(card, axis) - mix(118.0, dot(aim, axis), hot);
	float fine = band - mix(124.0, 23.0, hot);
	float glint = (0.03 + 0.035 * hot) * exp(-band * band / 132.25)
			+ (0.02 + 0.055 * hot) * exp(-fine * fine / 36.0);
	float ink = min(etch + glint, 0.20);
	float alpha = max(clamp(glass_alpha, 0.012, 0.22), ink);
	vec4 plate = vec4(mix(GLASS, vec3(0.71, 0.84, 0.95), ink / alpha), alpha * reveal);
	if (draft_offer && reveal > 0.0) {
		plate = offer_frame(plate, card, center, edge, pixel.x, hot);
	}

	// Stamp the shoes first. The glass, rail and labels still follow the boot scan.
	if (edge < 3.0 + aa) {
		float stamp = mix(0.58, 1.0, step(0.18, phase));
		float clamp_zone = compact_strip ? 0.0 : clamp_mask(card);
		float rim_w = compact_strip ? 0.9 : mix(0.95, 1.9, clamp_zone);
		float rim = 1.0 - smoothstep(rim_w - aa, rim_w + aa, edge);
		float diagonal = card.x + card.y * 0.48;
		float spec = exp(-pow(abs(diagonal - 62.0) / 47.0, 2.0))
				+ 0.78 * exp(-pow(abs(diagonal - plate_size.x * 1.12) / 39.0, 2.0));
		float incidence = clamp(0.52 - dot(card / plate_size - 0.5, vec2(0.63, 0.57)), 0.0, 1.0);
		float grain = fract(sin(dot(floor(card * vec2(0.32, 1.6)), vec2(12.99, 78.23))) * 4375.3);
		float ridge = 1.0 - smoothstep(0.35, 1.65, edge);
		float polish = clamp(0.38 * incidence + 0.38 * ridge + 0.36 * spec + 0.10 * grain, 0.0, 1.0);
		vec3 titanium = mix(vec3(36.0, 45.0, 55.0), vec3(76.0, 90.0, 105.0), polish) / 255.0;
		vec3 crystal = mix(vec3(0.34, 0.44, 0.54), HOLO_ICE, clamp(spec * 0.45 + hot * 0.25, 0.0, 1.0));
		vec3 bevel = mix(crystal, titanium, compact_strip ? 0.62 : clamp_zone);
		float opacity = compact_strip ? 0.54 + hot * 0.18 : mix(0.30 + 0.12 * hot, 0.94, clamp_zone);
		plate = mix(plate, vec4(bevel, opacity * stamp), rim);

		// The toe joins the rail in plain titanium. The other shoes carry protocol metal.
		if (clamp_zone > 0.0 && (card.y < 24.0 || card.x > plate_size.x - 58.0)) {
			float filament = clamp_zone * (1.0 - smoothstep(0.425 - aa, 0.425 + aa, abs(edge - 2.35)));
			float foil = 0.0;
			if (tier_grade >= 3 && locked > 0.0) {
				float sweep = diagonal + 120.0 - fract(TIME / 6.0) * 860.0;
				foil = exp(-sweep * sweep / 1550.0) + 0.38 * exp(-pow(abs(sweep - 48.0), 2.0) / 56.0);
			}
			vec3 inlay = accent.rgb + HOLO_ICE * (0.25 * foil + glint + 0.10 * hot);
			plate.rgb = mix(plate.rgb, inlay, filament);
			plate.a = max(plate.a, filament * stamp);
		}
	}
	if (card.x < 16.3 + aa && reveal > 0.0 && (!draft_offer || tier_grade == 1)) {
		plate = anodized_rail(plate, card, aa, locked);
	}
	if (phase >= 0.30 && phase < 1.0 && row == scan_y) {
		plate = vec4(HOLO_ICE, 1.0);
	}
	return vec4(plate.rgb, plate.a * coverage);
}

void fragment() {
	vec2 card = UV * plate_size;
	vec2 pixel = max(fwidth(card), vec2(0.0001));
	float phase = clamp(boot_phase, 0.0, 1.0);
	float hot = clamp(hover, 0.0, 1.0) * step(1.0, phase);
	if (rail_strip) {
		COLOR *= inventory_row(card, pixel, phase, hot);
	} else {
		COLOR *= hull_surface(card, pixel, phase, hot);
	}
}
