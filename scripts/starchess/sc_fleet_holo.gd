extends RefCounted

## 星舰万象棋 · 舰队构成「全息星舰终端」共享视觉组件（切角玻璃 / 阶色舰块 / 阵型板 / 全息按钮）
## 纯绘制组件集合；静态工具函数在 sc_fleet_holo_util.gd（内类通过各自 const U 引用）。

const U := preload("res://scripts/starchess/sc_fleet_holo_util.gd")
const Surface := preload("res://scripts/starchess/sc_surface.gd")
const KITS := preload("res://scripts/starchess/sc_commander_kits.gd")

const ACCENT := U.ACCENT
const ICE_WHITE := U.ICE_WHITE
const DIM := U.DIM
const MUTED := U.MUTED
const AMBER := U.AMBER


static func tier_color(tier: int) -> Color:
	return U.tier_color(tier)


static func ship_tier(sid: String) -> int:
	return U.ship_tier(sid)


static func ship_tier_color(sid: String) -> Color:
	return U.ship_tier_color(sid)


static func empire_color(faction: String) -> Color:
	return U.empire_color(faction)


static func ship_name(sid: String) -> String:
	return U.ship_name(sid)


static func ship_faction(sid: String) -> String:
	return U.ship_faction(sid)


static func commander_face_index(cid: String, commanders: Array = []) -> int:
	var rows: Array = commanders
	if rows.is_empty():
		rows = KITS.playable_commanders()
	for i in rows.size():
		var row: Dictionary = rows[i]
		if str(row.get("id", "")) == cid:
			return i
	return 0


# ───────────────────────── 通用全息玻璃容器 ─────────────────────────
	const U := preload("res://scripts/starchess/sc_fleet_holo_util.gd")
	const Surface := preload("res://scripts/starchess/sc_surface.gd")
	const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
	const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
	const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
	const ACCENT := Color("68b5d6")
	const ICE_WHITE := Color("eef5fa")
	const DIM := Color("8fa5b6")
	const AMBER := Color("e2be78")


class HoloBox extends Control:
	const U := preload("res://scripts/starchess/sc_fleet_holo_util.gd")
	const Surface := preload("res://scripts/starchess/sc_surface.gd")
	const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
	const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
	const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
	const ACCENT := Color("68b5d6")
	const ICE_WHITE := Color("eef5fa")
	const DIM := Color("8fa5b6")
	const AMBER := Color("e2be78")
	var fill := Color(0.014, 0.03, 0.052, 0.90)
	var edge := Color(0.55, 0.72, 0.85, 0.26)
	var accent := Color("68b5d6")
	var cut := 7.0
	var light_pipe := true
	var brackets := false
	var dot_matrix := false
	var grid_bg := false
	var left_bar := false
	var left_color := Color.TRANSPARENT
	var bg_alpha := 0.92

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if size.x < 2.0 or size.y < 2.0:
			return
		var poly := Surface.chamfer_path(r, cut)
		draw_colored_polygon(poly, Color(fill.r, fill.g, fill.b, fill.a * bg_alpha))
		if grid_bg:
			_draw_grid(r)
		var loop := poly.duplicate()
		loop.append(poly[0])
		draw_polyline(loop, edge, 1.0, true)
		if dot_matrix:
			Surface.eve_dot_matrix(self, Rect2(14, 8, size.x - 28, minf(54.0, size.y * 0.25)), 0.05, ICE_WHITE, 14.0)
		if light_pipe:
			var lw := minf(180.0, size.x * 0.22)
			Surface.holo_light_pipe(self, Rect2(cut + 6.0, 0.0, lw, 2.0), Color(accent, 0.85))
		if left_bar:
			var lc := left_color if left_color.a > 0.0 else accent
			draw_rect(Rect2(0.0, 12.0, 3.0, maxf(4.0, size.y - 24.0)), Color(lc, 0.92), true)
		if brackets:
			Surface.holo_brackets(self, Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(accent, 0.7), 11.0, false, 1.2)

	func _draw_grid(r: Rect2) -> void:
		var gc := Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.045)
		var x := r.position.x + 40.0
		while x < r.end.x:
			draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), gc, 1.0)
			x += 40.0
		var y := r.position.y + 40.0
		while y < r.end.y:
			draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), gc, 1.0)
			y += 40.0


# ───────────────────────── 全息切角按钮（继承 Button，回调/禁用/焦点原生保留） ─────────────────────────


class HoloBtn extends Button:
	const U := preload("res://scripts/starchess/sc_fleet_holo_util.gd")
	const Surface := preload("res://scripts/starchess/sc_surface.gd")
	const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
	const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
	const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
	const ACCENT := Color("68b5d6")
	const ICE_WHITE := Color("eef5fa")
	const DIM := Color("8fa5b6")
	const AMBER := Color("e2be78")
	var selected := false
	var primary := false
	var danger := false
	var accent := Color("68b5d6")
	var align_left := false
	var pad_left := 16.0
	var font_px := 15

	func _init() -> void:
		flat = true
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		focus_mode = Control.FOCUS_ALL
		mouse_filter = MOUSE_FILTER_STOP
		add_theme_font_override("font", REGULAR)
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)

	func configure(p_text: String, p_px: int, p_primary := false, p_min := Vector2(72, 36)) -> void:
		text = p_text
		font_px = p_px
		primary = p_primary
		custom_minimum_size = p_min
		queue_redraw()

	func set_selected(on: bool) -> void:
		selected = on
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2(0.5, 0.5), size - Vector2(1.0, 1.0))
		var dis := disabled
		var hov := (is_hovered() or has_focus()) and not dis
		var down := (is_pressed() or button_pressed) and not dis
		var ink := accent if not danger else Color("e0685e")
		var fill := Color(0.026, 0.058, 0.092, 0.92)
		var edge := Color(0.55, 0.72, 0.85, 0.32)
		var tcol := Color(0.92, 0.96, 1.0)
		var f: Font = REGULAR
		if selected or primary:
			fill = Color(0.05, 0.14, 0.20, 0.96) if selected else Color(0.06, 0.21, 0.29, 0.96)
			edge = Color("9fdcf2")
			f = BOLD
			if not primary:
				edge = Color(0.62, 0.85, 0.96, 0.85)
		if hov and not down:
			fill = fill.lightened(0.10)
			edge = Color("c9f0ff")
		elif down:
			fill = Color(0.03, 0.12, 0.18, 0.98)
		if danger and not dis:
			tcol = Color("f2a79d")
		if dis:
			fill = Color(0.02, 0.04, 0.065, 0.75)
			edge = Color(0.4, 0.5, 0.6, 0.20)
			tcol = Color(0.55, 0.63, 0.70, 0.55)

		var poly := Surface.chamfer_path(r, 5.0)
		draw_colored_polygon(poly, fill)
		var loop := poly.duplicate()
		loop.append(poly[0])
		draw_polyline(loop, edge, 1.0, true)

		if selected:
			Surface.holo_light_pipe(self, Rect2(6.0, 0.0, minf(size.x * 0.45, 90.0), 2.0), Color(ink, 0.95))
			draw_rect(Rect2(0.0, 7.0, 3.5, maxf(4.0, size.y - 14.0)), Color(ink, 0.95), true)
			Surface.eve_selection_line(self, r, 1.0, ink, 5.0, true)
		elif primary and not dis:
			Surface.holo_light_pipe(self, Rect2(6.0, 0.0, minf(size.x * 0.40, 80.0), 2.0), Color(ACCENT, 0.9))
		elif hov:
			draw_rect(Rect2(0.0, 8.0, 2.5, maxf(4.0, size.y - 16.0)), Color(ink, 0.8), true)

		var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
		if align_left:
			var tx := pad_left
			if selected:
				tx += 8.0
			draw_string(f, Vector2(tx, size.y * 0.5 + font_px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, maxf(0.0, size.x - tx - 6.0), font_px, tcol)
		else:
			draw_string(f, Vector2((size.x - tw) * 0.5, size.y * 0.5 + font_px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_px, tcol)


# ───────────────────────── 舰船小卡（带舰级色边框/阶数角标/名称） ─────────────────────────


class ShipChip extends Control:
	const U := preload("res://scripts/starchess/sc_fleet_holo_util.gd")
	const Surface := preload("res://scripts/starchess/sc_surface.gd")
	const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
	const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
	const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
	const ACCENT := Color("68b5d6")
	const ICE_WHITE := Color("eef5fa")
	const DIM := Color("8fa5b6")
	const AMBER := Color("e2be78")
	var sid := ""
	var show_name := false
	var show_badge := true
	var dim := false
	var dense := false
	var _hovered := false

	func _init(p_sid := "", p_name := false, p_badge := true) -> void:
		sid = p_sid
		show_name = p_name
		show_badge = p_badge
		mouse_filter = MOUSE_FILTER_STOP
		tooltip_text = U.ship_tip(sid)
		mouse_entered.connect(func() -> void:
			_hovered = true
			queue_redraw()
		)
		mouse_exited.connect(func() -> void:
			_hovered = false
			queue_redraw()
		)

	func setup(p_sid: String, p_name := false, p_badge := true) -> void:
		sid = p_sid
		show_name = p_name
		show_badge = p_badge
		tooltip_text = U.ship_tip(sid)
		queue_redraw()

	static func ship_tip(p_sid: String) -> String:
		return U.ship_tip(p_sid)

	func _draw() -> void:
		if size.x < 4.0 or size.y < 4.0:
			return
		var r := Rect2(Vector2(0.5, 0.5), size - Vector2(1.0, 1.0))
		var tc := U.ship_tier_color(sid) if not sid.is_empty() else Color(0.4, 0.5, 0.6)
		if dim:
			tc = tc.darkened(0.45)
		var poly := Surface.chamfer_path(r, 4.0)
		draw_colored_polygon(poly, Color(0.018, 0.04, 0.068, 0.96) if not dim else Color(0.02, 0.035, 0.055, 0.8))
		# 舰级色内底衬（极淡）
		draw_colored_polygon(poly, Color(tc.r, tc.g, tc.b, 0.09 if not dim else 0.04))
		var loop := poly.duplicate()
		loop.append(poly[0])
		draw_polyline(loop, Color(tc, 0.88 if not dim else 0.5), 1.2, true)
		draw_rect(Rect2(0.0, 5.0, 2.5, maxf(2.0, size.y - 10.0)), Color(tc, 0.9), true)
		if _hovered and not dim:
			draw_colored_polygon(poly, Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.12))

		var name_h := 0.0
		if show_name and not sid.is_empty():
			name_h = 18.0
			draw_rect(Rect2(1.0, size.y - name_h, size.x - 2.0, name_h - 1.0), Color(0.01, 0.02, 0.035, 0.88), true)
			var nm := U.fit_text(U.ship_name(sid), 11, size.x - 8.0)
			U.draw_text(self, Vector2(4.0, size.y - 4.5), nm, 11, Color(0.92, 0.96, 1.0), false, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0)

		var img_rect := Rect2(4.0, 2.0, maxf(4.0, size.x - 8.0), maxf(4.0, size.y - name_h - 4.0))
		U.draw_ship_fit(self, sid, img_rect, Color(1, 1, 1, 1.0 if not dim else 0.55))

		if show_badge and size.x >= 34.0 and not sid.is_empty():
			var t := U.ship_tier(sid)
			var badge := Rect2(3.0, 3.0, 15.0, 15.0)
			draw_rect(badge, Color(0.01, 0.02, 0.035, 0.90), true)
			draw_rect(badge, Color(tc, 0.85), false, 1.0)
			U.draw_text(self, Vector2(3.0, 14.2), str(t), 10, tc, true, HORIZONTAL_ALIGNMENT_CENTER, 15.0)


# ───────────────────────── 小标签徽章 ─────────────────────────


class TagBadge extends Control:
	const U := preload("res://scripts/starchess/sc_fleet_holo_util.gd")
	const Surface := preload("res://scripts/starchess/sc_surface.gd")
	const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
	const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
	const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
	const ACCENT := Color("68b5d6")
	const ICE_WHITE := Color("eef5fa")
	const DIM := Color("8fa5b6")
	const AMBER := Color("e2be78")
	var label_txt := ""
	var tint := Color("e2be78")
	var px := 12

	func _init(txt := "", color := Color("e2be78")) -> void:
		label_txt = txt
		tint = color
		mouse_filter = MOUSE_FILTER_IGNORE
		refresh_size()

	func set_label(txt: String, color: Color) -> void:
		label_txt = txt
		tint = color
		refresh_size()

	func refresh_size() -> void:
		var w := BOLD.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 18.0
		custom_minimum_size = Vector2(w, 24.0)
		size = Vector2(w, 24.0)
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(tint.r, tint.g, tint.b, 0.14), true)
		draw_rect(Rect2(Vector2.ZERO, size), Color(tint.r, tint.g, tint.b, 0.75), false, 1.0)
		draw_rect(Rect2(0.0, 0.0, 2.5, size.y), tint, true)
		U.draw_text(self, Vector2(2.0, size.y * 0.5 + px * 0.35), label_txt, px, tint.lightened(0.15), true, HORIZONTAL_ALIGNMENT_CENTER, size.x - 2.0)


# ───────────────────────── 封面立绘块（势力色玻璃底 + 大图 + 舰名/阶数底牌） ─────────────────────────


class CoverArt extends Control:
	const U := preload("res://scripts/starchess/sc_fleet_holo_util.gd")
	const Surface := preload("res://scripts/starchess/sc_surface.gd")
	const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
	const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
	const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
	const ACCENT := Color("68b5d6")
	const ICE_WHITE := Color("eef5fa")
	const DIM := Color("8fa5b6")
	const AMBER := Color("e2be78")
	var sid := ""
	var faction := ""
	var dim := false

	func _init(p_sid := "") -> void:
		sid = p_sid
		mouse_filter = MOUSE_FILTER_IGNORE

	func set_ship(p_sid: String) -> void:
		sid = p_sid
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var fac := faction if not faction.is_empty() else U.ship_faction(sid)
		var ec := U.empire_color(fac)
		var tc := U.ship_tier_color(sid) if not sid.is_empty() else ec
		var poly := Surface.chamfer_path(r, 8.0)
		# 斜向金属底色：上方势力淡色 + 下方深色底牌
		draw_colored_polygon(poly, Color(0.016, 0.034, 0.058, 0.97))
		draw_colored_polygon(poly, Color(ec.r, ec.g, ec.b, 0.11))
		# 角落装饰细线（科技标尺感）
		for i in 5:
			var y := 18.0 + i * 14.0
			draw_line(Vector2(size.x - 26.0, y), Vector2(size.x - 8.0, y), Color(ec, 0.14), 1.0)
		var img_rect := Rect2(6.0, 8.0, size.x - 12.0, size.y - 36.0)
		# 瞄准镜刻度环底纹（全息扫描仪质感，填补竖长立绘两侧空白）
		var cc := img_rect.get_center()
		var rr := minf(img_rect.size.y, img_rect.size.x) * 0.42
		if rr > 8.0:
			draw_arc(cc, rr, 0.0, TAU, 48, Color(ec, 0.14), 1.0, true)
			draw_arc(cc, rr * 1.32, 0.0, TAU, 48, Color(ec, 0.08), 1.0, true)
			draw_arc(cc, rr, -PI * 0.22, -PI * 0.05, 10, Color(ec, 0.42), 1.5, true)
			draw_arc(cc, rr, PI * 0.78, PI * 0.95, 10, Color(ec, 0.42), 1.5, true)
			draw_line(Vector2(14, cc.y), Vector2(size.x - 14, cc.y), Color(ec, 0.08), 1.0)
		U.draw_ship_fit(self, sid, img_rect, Color.WHITE, 1.16)
		# 底部底牌
		var nh := 32.0
		draw_rect(Rect2(1.0, size.y - nh, size.x - 2.0, nh - 1.0), Color(0.01, 0.022, 0.04, 0.94), true)
		draw_line(Vector2(1.0, size.y - nh), Vector2(size.x - 1.0, size.y - nh), Color(tc, 0.75), 1.2)
		var nm := U.fit_text(U.ship_name(sid), 13, size.x - 52.0, true) if not sid.is_empty() else "未设封面"
		U.draw_text(self, Vector2(10.0, size.y - 10.5), nm, 13, ICE_WHITE, true)
		var t := U.ship_tier(sid)
		if t > 0:
			U.draw_text(self, Vector2(0.0, size.y - 10.5), "%d阶" % t, 12, tc, true, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 10.0)
		var loop := poly.duplicate()
		loop.append(poly[0])
		draw_polyline(loop, Color(ec, 0.55), 1.0, true)
		Surface.holo_brackets(self, Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(ec, 0.85), 9.0, false, 1.2)


# ───────────────────────── 4×11 阵型板（详情 / 迷你预览共用，带真实站位与提示） ─────────────────────────


class FormationBoard extends Control:
	const U := preload("res://scripts/starchess/sc_fleet_holo_util.gd")
	const Surface := preload("res://scripts/starchess/sc_surface.gd")
	const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
	const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
	const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
	const ACCENT := Color("68b5d6")
	const ICE_WHITE := Color("eef5fa")
	const DIM := Color("8fa5b6")
	const AMBER := Color("e2be78")
	var cell := Vector2(58, 50)
	var gap := 3.0
	var compact := false
	var show_names := false
	var row_labels := true
	var row_label_w := 32.0

	var _plan: Dictionary = {}
	var _phase_idx := 2

	func setup(plan: Dictionary, phase_idx: int, p_cell: Vector2, p_compact := false, p_show_names := false) -> void:
		_plan = plan
		_phase_idx = clampi(phase_idx, 0, 2)
		cell = p_cell
		compact = p_compact
		show_names = p_show_names
		gap = 3.0 if not compact else 2.5
		row_labels = not compact
		row_label_w = 32.0 if row_labels else 0.0
		_rebuild_tiles()
		refresh_size()
		queue_redraw()

	func refresh_size() -> void:
		var cols := Schema.BOARD_COL_MAX - Schema.BOARD_COL_MIN + 1
		var rows := Schema.BOARD_ROW_MAX - Schema.BOARD_ROW_MIN + 1
		var w := row_label_w + cols * cell.x + (cols - 1) * gap
		var h := rows * cell.y + (rows - 1) * gap
		custom_minimum_size = Vector2(w, h)
		size = Vector2(w, h)

	func _origin_x() -> float:
		return row_label_w

	func _cell_pos(r: int, c: int) -> Vector2:
		var lx := float(c - Schema.BOARD_COL_MIN)
		var ly := float(r - Schema.BOARD_ROW_MIN)
		return Vector2(row_label_w + lx * (cell.x + gap), ly * (cell.y + gap))

	func _rebuild_tiles() -> void:
		for c in get_children():
			remove_child(c)
			c.queue_free()
		var occ := _occupied()
		for key in occ.keys():
			var parts := str(key).split(":")
			var r := int(parts[0])
			var c := int(parts[1])
			var item: Dictionary = occ[key]
			var sid := str(item.get("ship", ""))
			var chip := ShipChip.new(sid, show_names, not compact or cell.x >= 30.0)
			chip.position = _cell_pos(r, c)
			chip.size = cell
			chip.dense = compact
			chip.dim = false
			add_child(chip)
		# 修正每个格子 cell 高度显示（show_name 只在足够高时开启）
		for ch in get_children():
			if ch is ShipChip:
				var chip2: ShipChip = ch
				chip2.show_name = show_names and cell.y >= 44.0

	func _occupied() -> Dictionary:
		var occ := {}
		var phases_v: Variant = _plan.get("phases", [])
		if typeof(phases_v) == TYPE_ARRAY and _phase_idx >= 0 and _phase_idx < (phases_v as Array).size() and typeof((phases_v as Array)[_phase_idx]) == TYPE_DICTIONARY:
			var bv: Variant = ((_phases_ref(phases_v, _phase_idx)) as Dictionary).get("board", [])
			if typeof(bv) == TYPE_ARRAY:
				for item_v in (bv as Array):
					if typeof(item_v) != TYPE_DICTIONARY:
						continue
					var item: Dictionary = item_v
					var r := int(item.get("row", -1))
					var c := int(item.get("col", -1))
					if r >= Schema.BOARD_ROW_MIN and r <= Schema.BOARD_ROW_MAX and c >= Schema.BOARD_COL_MIN and c <= Schema.BOARD_COL_MAX:
						occ["%d:%d" % [r, c]] = item
		return occ

	static func _phases_ref(phases: Array, idx: int) -> Variant:
		return phases[idx]

	func _draw() -> void:
		var cols := Schema.BOARD_COL_MAX - Schema.BOARD_COL_MIN + 1
		var ox := _origin_x()
		for r in range(Schema.BOARD_ROW_MIN, Schema.BOARD_ROW_MAX + 1):
			for c in range(Schema.BOARD_COL_MIN, Schema.BOARD_COL_MAX + 1):
				var pos := _cell_pos(r, c)
				var cr := Rect2(pos, cell)
				# 前排（row 7/8）与后排（row 9/10）用极淡的冷暖倾向区分
				var bg := Color(0.022, 0.052, 0.086, 0.72)
				if r >= 7 and r <= 8:
					bg = Color(0.032, 0.06, 0.095, 0.74)
				draw_rect(cr, bg, true)
				draw_rect(cr, Color(0.55, 0.72, 0.85, 0.14 if not compact else 0.15), false, 1.0)
		# 前排/后排分界虚线
		var split_y := 2.0 * (cell.y + gap) - gap * 0.5
		var bx0 := ox
		var bx1 := ox + cols * cell.x + (cols - 1) * gap
		var x := bx0
		while x < bx1:
			draw_line(Vector2(x, split_y), Vector2(minf(x + 6.0, bx1), split_y), Color(ACCENT, 0.28 if not compact else 0.18), 1.0)
			x += 11.0
		if row_labels:
			U.draw_text(self, Vector2(0.0, cell.y * 1.25), "前排", 11, Color(DIM, 0.85))
			U.draw_text(self, Vector2(0.0, cell.y * 3.75), "后排", 11, Color(DIM, 0.85))
		# 外框括线
		Surface.holo_brackets(self, Rect2(ox - 5.0, -5.0, cols * cell.x + (cols - 1) * gap + 10.0, 4.0 * cell.y + 3.0 * gap + 10.0), Color(ACCENT, 0.75), 10.0, false, 1.2)


# ───────────────────────── 指挥官侧栏按钮 ─────────────────────────


class CommanderBtn extends Button:
	const U := preload("res://scripts/starchess/sc_fleet_holo_util.gd")
	const Surface := preload("res://scripts/starchess/sc_surface.gd")
	const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
	const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
	const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
	const ACCENT := Color("68b5d6")
	const ICE_WHITE := Color("eef5fa")
	const DIM := Color("8fa5b6")
	const AMBER := Color("e2be78")
	var title_txt := ""
	var sub_txt := ""
	var face_idx := 0
	var empire := ""
	var selected := false
	var all_mode := false

	func setup(p_title: String, p_sub: String, p_face: int, p_empire: String, p_selected: bool, p_all := false) -> void:
		title_txt = p_title
		sub_txt = p_sub
		face_idx = p_face
		empire = p_empire
		selected = p_selected
		all_mode = p_all
		custom_minimum_size = Vector2(172, 74)
		size_flags_horizontal = SIZE_EXPAND_FILL
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		focus_mode = Control.FOCUS_ALL
		flat = true
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2(0.5, 0.5), size - Vector2(1, 1))
		var ec := U.empire_color(empire) if not empire.is_empty() else ACCENT
		var hov := is_hovered() and not disabled
		var fill := Color(0.03, 0.07, 0.11, 0.94)
		var edge := Color(0.55, 0.72, 0.85, 0.24)
		if selected:
			fill = Color(0.045, 0.12, 0.18, 0.97)
			edge = Color(0.62, 0.85, 0.96, 0.88)
		elif hov:
			fill = Color(0.055, 0.11, 0.17, 0.96)
			edge = Color(0.7, 0.85, 0.95, 0.55)
		var poly := Surface.chamfer_path(r, 6.0)
		draw_colored_polygon(poly, fill)
		var loop := poly.duplicate()
		loop.append(poly[0])
		draw_polyline(loop, edge, 1.0, true)
		draw_rect(Rect2(0.0, 8.0, 3.5 if selected else 2.5, maxf(4.0, size.y - 16.0)), Color(ec, 1.0 if selected else 0.55), true)

		var face_tex := Surface.commander_face_tex(face_idx) if not all_mode else null
		if face_tex != null:
			draw_circle_tex(self, face_tex, Vector2(34.0, size.y * 0.5), 21.0, ec)
		else:
			var c := Vector2(34.0, size.y * 0.5)
			draw_circle_fill(self, c, 21.0, ec)
			for d in 4:
				var ang := float(d) * PI * 0.5 + PI * 0.25
				draw_rect(Rect2(c + Vector2.from_angle(ang) * 7.0 - Vector2(3, 3), Vector2(6, 6)), Color(ec, 0.85), true)
			draw_circle_fill(self, c, 4.5, ec)
			draw_circle(c, 3.0, ec)

		var tx := 65.0
		U.draw_text(self, Vector2(tx, size.y * 0.5 - 1.5), U.fit_text(title_txt, 15, size.x - tx - 10.0, true), 15, ICE_WHITE if selected else Color("dbe8f2"), true)
		U.draw_text(self, Vector2(tx, size.y * 0.5 + 17.0), U.fit_text(sub_txt, 10, size.x - tx - 8.0), 10, Color(DIM, 0.95))
		if selected:
			Surface.holo_light_pipe(self, Rect2(20.0, 0.0, 62.0, 2.0), Color(ec, 0.95))

	static func draw_circle_tex(canvas: CanvasItem, tex: Texture2D, center: Vector2, radius: float, ring: Color) -> void:
		# 水平扫描线圆裁切（dst 为正方形内接放大版）
		var span := radius * 2.12
		var dst := Rect2(center - Vector2(span, span) * 0.5, Vector2(span, span))
		var ts := tex.get_size()
		for i in int(radius * 2.0):
			var ya := center.y - radius + i
			var yb := ya + 1.0
			var ym := (ya + yb) * 0.5
			var dy := (ym - center.y) / radius
			var hc := radius * sqrt(maxf(0.0, 1.0 - dy * dy))
			var cx0 := center.x - hc
			var cx1 := center.x + hc
			var u0 := (cx0 - dst.position.x) / dst.size.x
			var u1 := (cx1 - dst.position.x) / dst.size.x
			var v0 := (ya - dst.position.y) / dst.size.y
			var v1 := (yb - dst.position.y) / dst.size.y
			if u0 < 0.0 or u1 > 1.0 or v0 < 0.0 or v1 > 1.0:
				continue
			canvas.draw_texture_rect_region(tex, Rect2(cx0, ya, cx1 - cx0, 1.0), Rect2(u0 * ts.x, v0 * ts.y, (u1 - u0) * ts.x, v1 * ts.y))
		canvas.draw_arc(center, radius, 0.0, TAU, 40, Color(ring, 0.95), 1.6, true)
		canvas.draw_arc(center, radius + 3.0, 0.0, TAU, 40, Color(ring, 0.20), 1.0, true)

	static func draw_circle_fill(canvas: CanvasItem, center: Vector2, radius: float, ring: Color) -> void:
		canvas.draw_circle(center, radius, Color(0.04, 0.09, 0.14))
		canvas.draw_arc(center, radius, 0.0, TAU, 32, Color(ring, 0.8), 1.5, true)


class SlotBtn extends Button:
	const U := preload("res://scripts/starchess/sc_fleet_holo_util.gd")
	const Surface := preload("res://scripts/starchess/sc_surface.gd")
	const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
	const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
	const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")
	const ACCENT := Color("68b5d6")
	const ICE_WHITE := Color("eef5fa")
	const DIM := Color("8fa5b6")
	const AMBER := Color("e2be78")
	var slot_no := 1
	var slot_label := ""

	func _init(p_no: int) -> void:
		slot_no = p_no
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		focus_mode = Control.FOCUS_ALL
		flat = true
		custom_minimum_size = Vector2(220, 66)
		size_flags_horizontal = SIZE_EXPAND_FILL
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2(0.5, 0.5), size - Vector2(1, 1))
		var hov := is_hovered()
		var ec := Color(ACCENT, 0.75 if hov else 0.32)
		draw_colored_polygon(Surface.chamfer_path(r, 7.0), Color(0.03, 0.075, 0.12, 0.55 if hov else 0.30))
		# 虚线切角描边：沿轮廓分段绘制，呈现「虚位以待」的空槽质感
		var poly := Surface.chamfer_path(r, 7.0)
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var seg := a.distance_to(b)
			var t := 0.0
			while t < seg:
				var t1 := minf(seg, t + 7.0)
				draw_line(a.lerp(b, t / seg), a.lerp(b, t1 / seg), ec, 1.0)
				t += 12.0
		var cy := size.y * 0.5
		U.draw_text(self, Vector2(16.0, cy + 8.0), "＋", 22, Color(ACCENT, 0.85 if hov else 0.45), true)
		var label := "槽位 %02d" % slot_no
		U.draw_text(self, Vector2(50.0, cy - 3.0), label, 13, Color(ICE_WHITE, 0.8 if hov else 0.55), true)
		U.draw_text(self, Vector2(50.0, cy + 15.0), "点击新建舰队构成", 10, Color(DIM, 0.85 if hov else 0.55))
