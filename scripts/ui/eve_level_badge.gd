extends RefCounted

## The simulator caps stars at three. Only Star Chess attaches the full level.
const META := &"starchess_level"
const FONT := preload("res://assets/fonts/NotoSansSC-Bold.ttf")
const ICE := Color("7cc6e2")
const GOLD := Color("c8bca0")
const APEX := Color("b8646e")
const INK := {0: Color("cad8e4"), 10: ICE, 40: GOLD, 100: Color("eef5fa")}
const BASE := {0: Color("0b141e"), 10: Color("0b1d2a"), 40: Color("131820"), 100: Color("151b24")}
const RIM := Color("9ab4c7")
const ETCH := Color(0.012, 0.027, 0.047, 0.94)
static var _tabular_font: FontVariation
static var _tag_font: FontVariation


static func tabular_font() -> FontVariation:
	if _tabular_font == null:
		var fv := FontVariation.new()
		fv.base_font = FONT
		fv.opentype_features = {"tnum": 1, "kern": 0}
		fv.spacing_glyph = 1
		_tabular_font = fv
	return _tabular_font


static func tag_font() -> FontVariation:
	if _tag_font == null:
		var fv := FontVariation.new()
		fv.base_font = FONT
		fv.opentype_features = {"tnum": 1, "kern": 0}
		fv.spacing_glyph = 1
		fv.variation_transform = Transform2D(Vector2(0.92, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
		_tag_font = fv
	return _tag_font


static func tier(level: int) -> int:
	if level >= 100: return 100
	if level >= 40: return 40
	if level >= 10: return 10
	return 0


static func breakthrough(previous: int, level: int) -> int:
	return tier(level) if tier(level) > tier(previous) else 0


static func index_ink(rank: int) -> Color:
	return APEX if rank == 100 else INK[rank]


static func draw(canvas: CanvasItem, rect: Rect2, level: int, team := Color.TRANSPARENT) -> void:
	var box := Rect2(rect.position.round(), rect.size.round())
	var rank := tier(level)
	var ink: Color = INK[rank]
	var small := box.size.y <= 22.0
	var chamfer := 3.0 if small else 4.0

	# Cold smoked optical slate chamfered plate (zero pill corners, zero fuzzy outer neon glow)
	var tl := box.position
	var br := box.end
	var tr_a := Vector2(br.x - chamfer, tl.y)
	var tr_b := Vector2(br.x, tl.y + chamfer)
	var poly := PackedVector2Array([
		tl, tr_a, tr_b, br, Vector2(tl.x, br.y)
	])
	canvas.draw_colored_polygon(poly, Color(BASE[rank], 0.90))

	# A single neutral hairline leaves the left index legible at every rank.
	var rim_col := Color(RIM, 0.46 if rank > 0 else 0.30)
	var border := PackedVector2Array([
		tl + Vector2(0.5, 0.5),
		Vector2(br.x - chamfer, tl.y + 0.5),
		Vector2(br.x - 0.5, tl.y + chamfer),
		br - Vector2(0.5, 0.5),
		Vector2(tl.x + 0.5, br.y - 0.5),
		tl + Vector2(0.5, 0.5),
	])
	canvas.draw_polyline(border, rim_col, 1.0, true)

	var bar_col := index_ink(rank) if rank > 0 else (team if team.a > 0.0 else Color(ink, 0.48))
	canvas.draw_rect(Rect2(tl + Vector2(1.0, 2.0), Vector2(2.0, box.size.y - 4.0)), bar_col)

	var inner := Rect2(tl.x + 4.0, tl.y, maxf(12.0, box.size.x - 6.0), box.size.y)
	var num_f := tabular_font()
	var sub_f := tag_font()
	var prefix := "Lv."
	var digits := str(level)
	var fs := 12 if small else 16
	var sub_fs := maxi(8, fs - 2)
	var gap := 1.0
	var total_w := sub_f.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x + gap \
			+ num_f.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	while fs > 9 and total_w > inner.size.x - 4.0:
		fs -= 1
		sub_fs = maxi(8, fs - 2)
		total_w = sub_f.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x + gap \
				+ num_f.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

	var pre_w := ceilf(sub_f.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x)
	var dig_w := ceilf(num_f.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var x0 := roundf(inner.get_center().x - (pre_w + gap + dig_w) * 0.5)
	var base_y := roundf(inner.get_center().y + (num_f.get_ascent(fs) - num_f.get_descent(fs)) * 0.5)

	# Dual-tone baseline pairing: tracked cold-steel "Lv." sub-tag + bright ice-white/rank tabular digits
	var sub_col := Color(ink.lerp(Color("7d97ad"), 0.58), 0.84)
	canvas.draw_string(sub_f, Vector2(x0, base_y + 1.0), prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs, ETCH)
	canvas.draw_string(sub_f, Vector2(x0, base_y), prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs, sub_col)
	canvas.draw_string(num_f, Vector2(x0 + pre_w + gap, base_y + 1.0), digits, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ETCH)
	canvas.draw_string(num_f, Vector2(x0 + pre_w + gap, base_y), digits, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
