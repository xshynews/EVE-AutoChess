shader_type canvas_item;
render_mode unshaded;

uniform vec2 face = vec2(225.0, 300.0);
uniform vec4 occ0_xy = vec4(1.0, 0.0, 0.0, 1.0);
uniform vec2 occ0_o = vec2(9999.0);
uniform float occ0_weight = 0.0;
uniform vec4 occ1_xy = vec4(1.0, 0.0, 0.0, 1.0);
uniform vec2 occ1_o = vec2(9999.0);
uniform float occ1_weight = 0.0;
const float OCC_GAP = 3.0;

// Draw-command transforms (notably the rotated serial) are in the model
// matrix on Forward+. Undo only the node pose, keeping those commands.
uniform vec4 canvas_xy = vec4(1.0, 0.0, 0.0, 1.0);
uniform vec2 canvas_o = vec2(0.0);
varying vec2 card_pt;

void vertex() {
	vec2 point = (CANVAS_MATRIX * MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	card_pt = canvas_xy.xy * point.x + canvas_xy.zw * point.y + canvas_o;
}

// Keep the plate distance and optical gap identical to sc_card_surface.
float hull_plate_sdf(vec2 p, vec2 h) {
	vec2 q = abs(p) - h;
	float box = max(q.x, q.y);
	float tr = (p.x - p.y - (h.x + h.y - 20.0)) * 0.70710678;
	float bl = (-p.x + p.y - (h.x + h.y - 14.0)) * 0.70710678;
	float tl = (-p.x - p.y - (h.x + h.y - 4.5)) * 0.70710678;
	float br = (p.x + p.y - (h.x + h.y - 4.0)) * 0.70710678;
	float d = max(box, max(max(tr, bl), max(tl, br)));

	float cx = p.x + 2.0;
	float top_depth = 4.2;
	float notch_box = max(abs(cx) - 34.0, (p.y + h.y) - top_depth);
	float notch_ramp = (abs(cx) - (34.0 + top_depth) - (p.y + h.y)) * 0.70710678;
	float top_carve = max(notch_box, notch_ramp);
	return max(d, -top_carve);
}

// The optical gap is measured in the covering plate's own pixels.
float occlusion(vec2 point, vec4 basis, vec2 origin, float weight) {
	if (weight <= 0.001) {
		return 1.0;
	}
	vec2 p = basis.xy * point.x + basis.zw * point.y + origin;
	float d = hull_plate_sdf(p - face * 0.5, face * 0.5);
	return mix(1.0, smoothstep(OCC_GAP - 0.8, OCC_GAP + 0.6, d), weight);
}

void fragment() {
	// CanvasItem COLOR already includes glyph/texture coverage.
	float keep = occlusion(card_pt, occ0_xy, occ0_o, occ0_weight);
	keep *= occlusion(card_pt, occ1_xy, occ1_o, occ1_weight);
	COLOR.a *= keep;
}
