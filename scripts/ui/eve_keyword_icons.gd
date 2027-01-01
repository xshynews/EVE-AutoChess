extends RefCounted

## White alpha masks in registry order, one strip per display size.
## One TILE square per path. Bake white strokes (1.45px timing, 1.22px
## status, miter limit 2.5, no fill) via Image.load_svg_from_string at
## 16x. Halve three times with bilinear filtering for a 2x alpha mask.
## See EveTierIcon for why we use a fixed size and LINEAR without mipmaps.
const LABELS := {
	"prep":"预备", "deploy":"入场", "salvage":"撤退", "start":"接敌",
	"death":"殉爆", "revive":"复生", "victory":"战胜", "defeat":"战败",
	"upgrade":"合流", "blink":"短程跃迁", "siphon":"夺取", "overdrive":"临时过载",
	"cast":"释放", "kill":"击毁", "counter":"反制", "link":"共振",
}
const GLYPHS := {
	"prep": "M6 2.5H14L18.5 10L14 17.5H6L1.5 10Z M10 6V14M6 10H14",
	"deploy": "M2.5 12V17.5H17.5V12 M10 1.5V13 M4 7L10 13L16 7",
	"salvage": "M2.5 12V17.5H17.5V12 M10 14V2 M4 8L10 2L16 8",
	"start": "M2 2L7 4V16L2 18 M18 2L13 4V16L18 18 M1 10H7 M13 10H19",
	"death": "M8 2L2 8M12 18L18 12 M8 18L2 12M12 2L18 8 M6 6L14 14M6 14L14 6",
	"revive": "M17.5 10A7.5 7.5 0 1 0 14 16.5 M17.5 4V10H12 M10 6.5V13.5M6.5 10H13.5",
	"victory": "M2 10L10 2L18 10 M2 16L10 8L18 16 M7 18L10 15L13 18",
	"defeat": "M2 4L10 12L18 4 M2 10L10 18L18 10 M7 2L10 5L13 2",
	"upgrade": "M2 16L10 8L18 16 M10 8V18 M4 8L10 2L16 8",
	"blink": "M2 4L8 10L2 16 M9 2L17 10L9 18",
	"siphon": "M3.5 2V18 M18.5 5H15V15H18.5 M15 10H6.5L11 5.5 M6.5 10L11 14.5",
	"overdrive": "M3 15A8 8 0 1 1 17 15 M10 12L15 5 M6 17.5H14 M5 10H7",
	"cast": "M11.5 1.5L4 11H9L8.5 18.5L16 9H11Z",
	"kill": "M2 8V2H8 M12 2H18V8 M18 12V18H12 M8 18H2V12 M5 10H15 M10 5V15",
	"counter": "M10 18L3 12V4L10 2L17 4V9 M18 15L12 9H7 M11 5L7 9L11 13",
	"link": "M12 7L7 2L2 7L7 12 M8 13L13 18L18 13L13 8 M6 6L14 14",
}
const TILE := 20
const ATLAS := preload("res://assets/ui/combat_icons/timing.png")
const LIFETIME := 0.75
const STEP := 26
const RISE := 10
const HEIGHT := STEP + RISE
static var _regions := regions(GLYPHS, TILE)

const MEDAL_TIME := .98
const MEDAL_SIZE := Vector2(72, 60)
const MEDAL_INK := [Color("e0f3ff"), Color("57f5ff"), Color("ffca60")]
# The same 72 x 60 engraving grid for all ranks. Negative space between blades
# survives the downsample, and the crown's enamel stays separate from the gilt.
const CRESTS := [
	"""<circle cx="36" cy="27" r="15" fill="none" stroke="#d3eeff" stroke-width="2"/>
	<path d="M36 3L39 23 36 29 33 23Z M12 27L30 24 34 27 30 30Z M60 27L42 24 38 27 42 30Z
	M36 51L33 32 36 28 39 32Z M18 37L36 48 54 37 50 44 36 54 22 44Z"/>""",
	"""<path d="M7 13L32 26 32 34 15 24Z M65 13L40 26 40 34 57 24Z
	M12 29L36 42 60 29 54 40 36 52 18 40Z M36 5L41 16 36 32 31 16Z"/>
	<path fill="#e4ffff" d="M2 5L27 15 31 21 12 13Z M70 5L45 15 41 21 60 13Z M22 46L36 53 50 46 36 58Z"/>""",
	"""<path d="M4 11L23 22 17 6 31 18 36 2 41 18 55 6 49 22 68 11 57 31 36 43 15 31Z
	M16 35L36 46 56 35 52 43 36 54 20 43Z"/>
	<path fill="#871f32" d="M36 13L44 27 36 39 28 27Z M9 31L17 36 23 48 13 41Z M63 31L55 36 49 48 59 41Z"/>
	<path fill="#ff5260" d="M36 17L41 27 36 34 31 27Z M31 54L36 56 41 54 36 60Z"/>
	<path fill="#fff5c5" d="M36 17L36 28 31 27Z M4 11L23 22 25 29Z M68 11L49 22 47 29Z"/>""",
]
static var _medals: Array[ImageTexture] = []


static func regions(paths: Dictionary, size: int) -> Dictionary:
	var out := {}
	for key in paths:
		out[key] = Rect2(out.size() * size * 2, 0, size * 2, size * 2)
	return out


static func tint(key: String) -> Color:
	match key:
		"death", "defeat", "kill": return Color("d49c93")
		"upgrade", "victory", "overdrive": return Color("d4c59f")
		"link", "revive", "prep": return Color("97cbbd")
	return Color("bad4db")


static func draw_popup(canvas: CanvasItem, key: String, center: Vector2, age: float, combat := false) -> void:
	var t := clampf(age / LIFETIME, 0.0, 1.0)
	var settle := 1.0 - exp(-t * 14.0)
	var alpha := smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.58, 1.0, t))
	if alpha <= 0.005:
		return
	var p := (center - Vector2(12.0, 12.0 + RISE * settle)).round()
	var col := tint(key)
	var ch := 3.0
	var tl := p
	var br := p + Vector2(24.0, 24.0)
	# Sleek cold smoked-slate chamfered micro-reticle (replaces crude opaque 24x24 grey box)
	var poly := PackedVector2Array([
		tl,
		Vector2(br.x - ch, tl.y),
		Vector2(br.x, tl.y + ch),
		br,
		Vector2(tl.x + ch, br.y),
		Vector2(tl.x, br.y - ch),
	])
	var fill_a := (0.28 if combat else 0.44) * alpha
	canvas.draw_colored_polygon(poly, Color(0.027, 0.049, 0.078, fill_a))
	canvas.draw_line(tl + Vector2(1.0, 0.5), Vector2(br.x - ch, tl.y + 0.5),
			Color(col, alpha * 0.18), 1.0, false)
	canvas.draw_line(Vector2(tl.x + ch, br.y - 0.5), br - Vector2(1.0, 0.5),
			Color(col, alpha * 0.18), 1.0, false)

	# 1px tinted corner caliper ticks snapping inward with exponential settle
	var pad := roundf((1.0 - settle) * 3.0)
	var arm := 4.5
	var tick_col := Color(col.lightened(0.18), alpha * (0.56 if combat else 0.76))
	var ctl := tl - Vector2(pad, pad) + Vector2(0.5, 0.5)
	var cbr := br + Vector2(pad, pad) - Vector2(0.5, 0.5)
	canvas.draw_polyline(PackedVector2Array([
		ctl + Vector2(0.0, arm), ctl, ctl + Vector2(arm, 0.0)
	]), tick_col, 1.0, false)
	canvas.draw_polyline(PackedVector2Array([
		cbr - Vector2(0.0, arm), cbr, cbr - Vector2(arm, 0.0)
	]), tick_col, 1.0, false)

	var icon_rect := Rect2(p + Vector2(2.0, 2.0), Vector2(TILE, TILE))
	canvas.draw_texture_rect_region(ATLAS, Rect2(icon_rect.position + Vector2.DOWN, icon_rect.size),
			_regions[key], Color(0.012, 0.024, 0.043, alpha * 0.84))
	canvas.draw_texture_rect_region(ATLAS, icon_rect, _regions[key],
			Color(col.lerp(Color.WHITE, 0.18 + 0.35 * (1.0 - settle)), alpha))


static func medal(kills: int) -> ImageTexture:
	if _medals.is_empty():
		for i in CRESTS.size():
			var accent: String = MEDAL_INK[i].to_html(false)
			var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="72" height="60">
				<defs><linearGradient id="foil" x1="0" y1="0" x2="0" y2="1">
				<stop offset="0" stop-color="#ffffff"/><stop offset="0.48" stop-color="#%s"/>
				<stop offset="1" stop-color="#%s"/></linearGradient></defs>
				<path fill="#071421" fill-opacity="0.88" stroke="#%s" stroke-opacity="0.74"
				d="M36 2L60 14 57 39 36 58 15 39 12 14Z"/>
				<g fill="url(#foil)">%s</g></svg>""" % [accent,MEDAL_INK[i].darkened(.29).to_html(false),accent,CRESTS[i]]
			var img := Image.new()
			img.load_svg_from_string(svg, 8.)
			img.resize(int(MEDAL_SIZE.x*2), int(MEDAL_SIZE.y*2), Image.INTERPOLATE_LANCZOS)
			_medals.append(ImageTexture.create_from_image(img))
	return _medals[clampi(kills-1,0,2)]


static func draw_medal(canvas: CanvasItem, center: Vector2, kills: int, age: float) -> void:
	# Authentic EVE-style geometric Killmarks (slanted tactical tally marks, zero cartoon shield).
	var t := clampf(age / MEDAL_TIME, 0., 1.)
	var a := smoothstep(0., .06, t) * (1. - smoothstep(.68, 1., t))
	var p := (center + Vector2.UP * (smoothstep(0., .22, t) * 7. + smoothstep(.7, 1., t) * 9.)).round()
	var n := mini(kills, 5)
	var ink := Color("d4a85e") if kills >= 3 else Color("dce5ec")
	var burst := 1. - smoothstep(.04, .36, t)
	var span := 16. + n * 7. + burst * 10.
	canvas.draw_line(p - Vector2(span, 0.), p + Vector2(span, 0.), Color(ink, a * .45), 1., true)
	var start_x := -float(n - 1) * 5.5
	for i in n:
		var x := start_x + i * 11.
		var top := p + Vector2(x + 3.5, -9. - burst * 2.)
		var bot := p + Vector2(x - 3.5, 9. + burst * 2.)
		canvas.draw_line(top, bot, Color("050a11", a * .85), 5., true)
		canvas.draw_line(top, bot, Color(ink, a), 2.4, true)
	if kills >= 3:
		var apex := p + Vector2(0., -15.)
		canvas.draw_colored_polygon(PackedVector2Array([
			apex + Vector2(0., -4.), apex + Vector2(4., 0.),
			apex + Vector2(0., 4.), apex + Vector2(-4., 0.)
		]), Color(ink, a))


static func draw_pips(canvas: CanvasItem, bar: Rect2, kills: int) -> void:
	var ink: Color = MEDAL_INK[mini(kills,3)-1]
	var p := bar.end + Vector2(-4,1)
	for i in mini(kills,8):
		var tip := p - Vector2(7*i,0)
		canvas.draw_line(tip,tip+Vector2(-2,5),Color("06111e"),6.,true)
		canvas.draw_line(tip,tip+Vector2(-2,5),ink,3.,true)
