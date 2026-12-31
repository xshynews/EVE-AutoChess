extends RefCounted

## 舰队构成「全息星舰终端」纯静态工具（颜色 / 字体 / 立绘缩略图 / 排版截断）
## 与 sc_fleet_holo.gd 拆分：[WHY] GDScript 内类不自动继承外层静态函数作用域，独立静态脚本供各内类 preload，无循环依赖。

const Surface := preload("res://scripts/starchess/sc_surface.gd")
const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
const ShipTable := preload("res://scripts/data/eve_ship_table.gd")
const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")

const ACCENT := Color("68b5d6")
const ICE_WHITE := Color("eef5fa")
const DIM := Color("8fa5b6")
const MUTED := Color("63798c")
const AMBER := Color("e2be78")

const TIER_TRIM := {
	1: Color("b88a64"),
	2: Color("9cb4c8"),
	3: Color("d4b472"),
	4: Color("b4a5cf"),
	5: Color("d38089"),
}
const EMPIRE_TINT := {
	"艾玛": Color("d2b578"), "amarr": Color("d2b578"),
	"加达里": Color("6bb7d6"), "caldari": Color("6bb7d6"),
	"盖伦特": Color("62b09e"), "gallente": Color("62b09e"),
	"米玛塔尔": Color("c97e5a"), "minmatar": Color("c97e5a"),
}


static func tier_color(tier: int) -> Color:
	return TIER_TRIM.get(tier, ACCENT)


static func ship_tier(sid: String) -> int:
	if sid.is_empty():
		return 0
	return Schema.ship_tier(sid)


static func ship_tier_color(sid: String) -> Color:
	return tier_color(ship_tier(sid))


static func empire_color(faction: String) -> Color:
	return EMPIRE_TINT.get(faction.strip_edges(), ACCENT)


static func ship_name(sid: String) -> String:
	var row: Dictionary = ShipTable.find_row(sid)
	return str(row.get("name", sid)) if not row.is_empty() else sid


static func ship_faction(sid: String) -> String:
	var row: Dictionary = ShipTable.find_row(sid)
	return str(row.get("faction", "")) if not row.is_empty() else ""


static func draw_text(canvas: CanvasItem, pos: Vector2, text: String, px: int, ink: Color,
		bold := false, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var f: Font = BOLD if bold else REGULAR
	canvas.draw_string(f, pos, text, align, width, px, ink)


static func fit_text(text: String, px: int, max_w: float, bold := false) -> String:
	var f: Font = BOLD if bold else REGULAR
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_w:
		return text
	var s := text
	while s.length() > 1:
		s = s.substr(0, s.length() - 1)
		if f.get_string_size(s + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_w:
			return s + "…"
	return ""


static func draw_ship_fit(canvas: CanvasItem, sid: String, r: Rect2, tint := Color.WHITE, zoom := 1.0) -> void:
	var tex: Texture2D = Surface.ship_thumb(sid, 200)
	if tex == null or r.size.x <= 1.0 or r.size.y <= 1.0:
		return
	var ts := tex.get_size()
	var s := minf(r.size.x / maxf(1.0, ts.x), r.size.y / maxf(1.0, ts.y)) * zoom
	var dst := Vector2(ts.x * s, ts.y * s)
	var pos := r.position + (r.size - dst) * 0.5
	canvas.draw_texture_rect(tex, Rect2(pos, dst), false, tint)


static func ship_tip(p_sid: String) -> String:
	if p_sid.is_empty():
		return ""
	var t := ship_tier(p_sid)
	var fac := ship_faction(p_sid)
	var head := ship_name(p_sid)
	if t > 0:
		head += "  ·  %d 阶" % t
	if not fac.is_empty():
		head += " · " + fac
	return head
