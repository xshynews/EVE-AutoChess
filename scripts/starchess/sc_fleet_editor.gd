extends "res://scripts/starchess/sc_surface.gd"

## 星舰万象棋 ·「舰队构成」编辑器（P3：主编辑页 + 进阶编辑抽屉 + 运营阶段弹窗 + 编辑构成说明长页）
##
## [WHY] 不写 class_name / autoload（热更铁律）；由构成页通过 open_overlay(self, opts) 挂载在页面之上。
## [口径] 文案统一「舰队构成 / 构成」，不出现「阵容 / 羁绊」；
##        主编辑页三阶段页签 + 我方 4 排 × 11 列棋盘（row 7–10 / col 0–10，上阵 ≤7）+ 备选 3 槽 + 底部卡池；
##        进阶编辑抽屉：推荐支援牌 ≤3、推荐效应牌 ≤3、关注区（初始为空不预设；舰船/效应/支援都能加，≤3；
##        新加在左、满 3 顶掉最右）+ 设置运营阶段 / 编辑构成说明入口；
##        保存：新建走 store.add_plan（占 1 槽，满 10 拒绝），编辑走 store.update_plan（不增槽）；统一走 Schema 校验。

const SCENE_PATH := "res://scenes/starchess/sc_fleet_editor.tscn"
const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
const Store := preload("res://scripts/starchess/sc_fleet_plans_store.gd")
const KITS := preload("res://scripts/starchess/sc_commander_kits.gd")
const ShipTable := preload("res://scripts/data/eve_ship_table.gd")
const SupportTable := preload("res://scripts/data/sc_support_table.gd")
const EffectTable := preload("res://scripts/data/sc_effect_card_table.gd")
const EquipTable := preload("res://scripts/data/sc_equip_table.gd")
const HARDWARE := preload("res://scripts/starchess/sc_hardware_icons.gd")
const AuctionSystem := preload("res://scripts/core/eve_auction_system.gd")

const FRAME_SIZE := Vector2(1780, 980)
const CELL := Vector2(96, 74)
const CELL_GAP := 6
const POOL_CARD := Vector2(90, 108)
const EQUIP_CARD := Vector2(108, 112)
const DRAWER_W := 504.0
const EMPIRES := ["", "艾玛", "加达里", "盖伦特", "米玛塔尔"]
const POOL_TABS := ["舰船", "装备", "其他"]
const DIM_MUTED := Color("63798c")
const CARD_BG := Color(0.035, 0.065, 0.105, 0.92)
const CARD_BG_HOVER := Color(0.06, 0.115, 0.165, 0.96)
const PANEL_BG := Color(0.015, 0.032, 0.055, 0.985)
const BAR_BG := Color(0.03, 0.055, 0.085, 0.95)
const AUTO_COLS := [5, 4, 6, 3, 7, 2, 8, 1, 9, 0, 10]


## 运营阶段时间轴：回合格 + 抢头彩锤标 + 双滑杆圆点（自绘 + 拖动）。
class PhaseTimeline extends Control:
	signal bounds_changed(b1: int, b2: int)
	const PITCH := 44.0
	const OX := 14.0
	const TOP := 10.0
	const CELL_H := 38.0
	const AXIS_Y := 106.0
	var max_round := 24
	var b1 := 3
	var b2 := 11
	var auction_after: Array = [3, 7, 11]
	var _drag := 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_build_labels()

	func _build_labels() -> void:
		for r in range(1, max_round + 1):
			var n := Label.new()
			n.text = str(r)
			n.add_theme_font_override("font", REGULAR)
			FONT.fs(n, 13)
			n.add_theme_color_override("font_color", TEXT)
			n.horizontal_alignment = CENTER
			n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			n.mouse_filter = Control.MOUSE_FILTER_IGNORE
			n.position = Vector2(OX + (r - 1) * PITCH, TOP)
			n.size = Vector2(PITCH - 6.0, CELL_H)
			add_child(n)
	func set_bounds(a: int, b: int) -> void:
		var na := clampi(a, 1, max_round - 2)
		var nb := clampi(b, na + 1, max_round - 1)
		if na == b1 and nb == b2:
			return
		b1 = na
		b2 = nb
		queue_redraw()
		bounds_changed.emit(b1, b2)

	func _handle_x(k: int) -> float:
		return OX + float(k) * PITCH - 3.0

	func _cell_cx(r: int) -> float:
		return OX + float(r - 1) * PITCH + (PITCH - 6.0) * 0.5

	func _x_to_k(x: float) -> int:
		return clampi(int(round((x - OX + 3.0) / PITCH)), 1, max_round - 1)

	func _apply_drag(k: int) -> void:
		var old1 := b1
		var old2 := b2
		if _drag == 1:
			b1 = clampi(k, 1, b2 - 1)
		elif _drag == 2:
			b2 = clampi(k, b1 + 1, max_round - 1)
		if b1 != old1 or b2 != old2:
			queue_redraw()
			bounds_changed.emit(b1, b2)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb: InputEventMouseButton = event
			if mb.pressed:
				var k := _x_to_k(mb.position.x)
				var d1: float = absf(mb.position.x - _handle_x(b1))
				var d2: float = absf(mb.position.x - _handle_x(b2))
				if d1 <= 26.0 or d2 <= 26.0:
					_drag = 1 if d1 <= d2 else 2
				else:
					_drag = 1 if mb.position.x < (_handle_x(b1) + _handle_x(b2)) * 0.5 else 2
				_apply_drag(k)
				queue_redraw()
				accept_event()
			elif _drag != 0:
				_drag = 0
				queue_redraw()
		elif event is InputEventMouseMotion and _drag != 0:
			_apply_drag(_x_to_k((event as InputEventMouseMotion).position.x))
			accept_event()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.065, 0.72), true)
		for r in range(1, max_round + 1):
			var rect := Rect2(OX + (r - 1) * PITCH + 1.0, TOP, PITCH - 6.0, CELL_H)
			var fill := Color(0.07, 0.2, 0.28, 0.96)
			if r > b2:
				fill = Color(0.15, 0.12, 0.24, 0.96)
			elif r > b1:
				fill = Color(0.08, 0.19, 0.17, 0.96)
			draw_rect(rect, fill, true)
			draw_rect(rect, Color(0.7, 0.85, 0.95, 0.32), false, 1.0)
		draw_line(Vector2(OX, AXIS_Y), Vector2(OX + float(max_round) * PITCH - 8.0, AXIS_Y), Color(0.6, 0.75, 0.9, 0.5), 2.0, true)
		for k_v in auction_after:
			var k := int(k_v)
			if k <= 0 or k >= max_round:
				continue
			var cx := _cell_cx(k)
			var cy := TOP + CELL_H + 15.0
			var pts := PackedVector2Array([Vector2(cx, cy - 7.0), Vector2(cx + 7.0, cy), Vector2(cx, cy + 7.0), Vector2(cx - 7.0, cy)])
			draw_colored_polygon(pts, AMBER)
			draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.08, 0.05, 0.01, 0.8), 1.0)
		draw_string(BOLD, Vector2(OX, AXIS_Y + 30.0), "◆ 抢头彩（对应回合结束后触发）", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
		for k_v in [b1, b2]:
			var k := int(k_v)
			var active := (_drag == 1 and k == b1) or (_drag == 2 and k == b2)
			var p := Vector2(_handle_x(k), AXIS_Y)
			var tip := PackedVector2Array([Vector2(p.x - 6.0, p.y - 16.0), Vector2(p.x + 6.0, p.y - 16.0), Vector2(p.x, p.y - 9.0)])
			draw_colored_polygon(tip, AMBER if active else HOLO_ICE)
			draw_circle(p, 12.0, Color(0.02, 0.05, 0.08, 1.0))
			draw_circle(p, 9.0, Color.WHITE if active else HOLO_ICE)
			draw_arc(p, 9.0, 0.0, TAU, 24, ACCENT, 2.0, true)
			if active:
				draw_arc(p, 13.0, 0.0, TAU, 24, Color(AMBER, 0.9), 1.5, true)


## 可选：由 open_overlay(parent, opts) 传入
##   opts = {
##     "commander_id": String,
##     "local_id": String,          # "" = 新建
##     "plan": Dictionary,          # 编辑时的原始 plan（可空，空则从 store 按 local_id 取）
##     "on_saved": Callable(cid, lid),
##     "on_closed": Callable(),
##   }
static func open_overlay(parent: Node, opts: Dictionary = {}) -> Control:
	var screen := (load(SCENE_PATH) as PackedScene).instantiate() as Control
	screen.name = "ScFleetEditor"
	screen.set_meta(&"opts", opts)
	screen.z_index = 40
	parent.add_child(screen)
	screen.move_to_front()
	screen.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return screen


var _store: RefCounted
var _commanders: Array = []
var _cmd_by_id: Dictionary = {}
var _ship_rows: Array = []
var _ship_by_id: Dictionary = {}
var _support_pool: Array = []
var _effect_pool: Array = []
var _equip_pool: Array = []

var _commander_id: String = ""
var _local_id: String = ""
var _plan: Dictionary = {}
var _phase_idx: int = 0
var _dirty: bool = false
var _on_saved: Callable = Callable()
var _on_closed: Callable = Callable()

# 底部卡池
var _pool_tab: int = 0
var _pool_filter_open: bool = false
var _pool_empire: String = ""
var _pool_tier: int = 0

# 当前选中的站位（{} / {"row":r,"col":c} / {"bench":i}）
var _picked_board: Dictionary = {}

# 主界面控件
var _frame: Control
var _title_label: Label
var _cmd_label: Label
var _dirty_label: Label
var _slot_label: Label
var _phase_tabs: Array[Button] = []
var _adv_btn: Button
var _board_area: VBoxContainer
var _board_grid: GridContainer
var _bench_row: HBoxContainer
var _hint_label: Label
var _funnel_btn: Button
var _pool_tab_btns: Array[Button] = []
var _pool_status: Label
var _pool_filter_row: HBoxContainer
var _empire_opt: OptionButton
var _tier_opt: OptionButton
var _pool_clear_btn: Button
var _pool_body: Control
var _pool_scroll: ScrollContainer
var _pool_box: HBoxContainer
var _other_scroll: ScrollContainer
var _other_box: VBoxContainer
var _save_btn: Button

# 进阶编辑抽屉
var _drawer_shade: ColorRect
var _drawer_panel: PanelContainer
var _drawer_scroll: ScrollContainer
var _drawer_body: VBoxContainer

# 弹窗层（选择库 / 运营阶段 / 未保存确认）
var _modal_holder: Control
var _modal_shade: ColorRect
var _modal_panel: PanelContainer
var _modal_kind: String = ""
var _picker_kind: String = ""
var _follow_tab: String = "ship"
var _picker_marks: Dictionary = {}
var _picker_footer_label: Label = null
var _follow_note: Label
var _phase_timeline: PhaseTimeline

# 编辑构成说明长页
var _desc_holder: Control

# Toast
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_tween: Tween


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	focus_behavior_recursive = FOCUS_BEHAVIOR_ENABLED
	FONT.load_from_settings()
	if not has_meta(&"opts"):
		set_meta(&"opts", {})
	var opts_v: Variant = get_meta(&"opts")
	var opts: Dictionary = opts_v if typeof(opts_v) == TYPE_DICTIONARY else {}
	_on_saved = opts.get("on_saved", Callable())
	_on_closed = opts.get("on_closed", Callable())

	_commanders = KITS.playable_commanders()
	for row_v in _commanders:
		var row: Dictionary = row_v
		_cmd_by_id[str(row.get("id", ""))] = row
	_store = Store.new()
	_load_pools()

	_commander_id = str(opts.get("commander_id", ""))
	_local_id = str(opts.get("local_id", ""))
	var plan_v: Variant = opts.get("plan", {})
	var plan: Dictionary = {}
	if typeof(plan_v) == TYPE_DICTIONARY and not (plan_v as Dictionary).is_empty():
		plan = (plan_v as Dictionary).duplicate(true)
	elif not _local_id.is_empty():
		plan = _store.find_plan(_commander_id, _local_id)
	if plan.is_empty():
		plan = {"source": "mine", "name": "", "phases": [], "follows": []}
	if _commander_id.is_empty():
		_commander_id = str(plan.get("commander_id", ""))
	if _commander_id.is_empty() or not _cmd_by_id.has(_commander_id):
		var ref: Dictionary = _store.get_active_ref()
		var cid := str(ref.get("commander_id", ""))
		if cid.is_empty() or not _cmd_by_id.has(cid):
			cid = str((_commanders[0] as Dictionary).get("id", "")) if not _commanders.is_empty() else ""
		_commander_id = cid
	_plan = Schema.normalize_plan(plan)
	_plan["commander_id"] = _commander_id
	_plan["source"] = "mine"

	_build_ui()
	_layout()
	resized.connect(_layout)
	_rebuild_all_main()


func _load_pools() -> void:
	var ships: Array = []
	for row_v in ShipTable.rows_as_dicts():
		var row: Dictionary = row_v
		ships.append(row)
		_ship_by_id[str(row.get("id", ""))] = row
	ships.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca := int(a.get("cost", 0))
		var cb := int(b.get("cost", 0))
		if ca != cb:
			return ca < cb
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	_ship_rows = ships

	var sups: Array = []
	for row_v in SupportTable.all():
		if typeof(row_v) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_v
		if Schema.is_valid_support_id(str(row.get("id", ""))):
			sups.append(row)
	sups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var qa := int(a.get("quality", 0))
		var qb := int(b.get("quality", 0))
		if qa != qb:
			return qa < qb
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	_support_pool = sups

	var effs: Array = []
	for row_v in EffectTable.CARDS:
		if typeof(row_v) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_v
		if bool(row.get("implemented", false)):
			effs.append(row)
	effs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := int(a.get("tier", 0))
		var tb := int(b.get("tier", 0))
		if ta != tb:
			return ta < tb
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	_effect_pool = effs

	var eqs: Array = []
	for row_v in EquipTable.ITEMS.values():
		if typeof(row_v) == TYPE_DICTIONARY:
			eqs.append(row_v)
	eqs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var qa := int(a.get("quality", 0))
		var qb := int(b.get("quality", 0))
		if qa != qb:
			return qa < qb
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	_equip_pool = eqs


# ───────────────────────── 样式 / 控件工具 ─────────────────────────

static func _box(fill: Color, stroke: Color, pad: int = 0, radius: int = 4, border: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = stroke
	sb.set_border_width_all(border)
	sb.set_corner_radius_all(radius)
	if pad > 0:
		sb.content_margin_left = pad
		sb.content_margin_right = pad
		sb.content_margin_top = pad
		sb.content_margin_bottom = pad
	return sb


func _label(text: String, px: int, ink: Color, bold := false, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", BOLD if bold else REGULAR)
	FONT.fs(l, px)
	l.add_theme_color_override("font_color", ink)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = SIZE_EXPAND_FILL
	return l


func _btn(text: String, cb: Callable, min_size := Vector2(92, 36), primary := false, px := 15) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", REGULAR)
	FONT.fs(b, px)
	b.add_theme_color_override("font_color", HOLO_ICE if primary else Color("f4e7cd"))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(DIM, .55))
	var normal := _box(Color(0.07, 0.24, 0.32, 0.96), Color("9fdcf2"), 0, 3, 1) if primary else _box(Color(0.05, 0.095, 0.14, 0.95), Color(0.65, 0.78, 0.88, 0.38), 0, 3, 1)
	var hover := _box(Color(0.10, 0.30, 0.39, 0.98), Color("e6f7ff"), 0, 3, 1) if primary else _box(Color(0.085, 0.155, 0.215, 0.98), Color(0.82, 0.92, 1.0, 0.7), 0, 3, 1)
	var press := _box(Color(0.04, 0.15, 0.21, 0.98), Color("9fdcf2"), 0, 3, 1)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", press)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("disabled", _box(Color(0.04, 0.07, 0.10, 0.7), Color(0.4, 0.5, 0.6, 0.22), 0, 3, 1))
	b.pressed.connect(cb)
	return b


func _tab_style(selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.22, 0.30, 0.55) if selected else Color(0, 0, 0, 0)
	sb.border_color = Color(ACCENT, 0.95) if selected else Color(0, 0, 0, 0)
	sb.border_width_bottom = 2 if selected else 0
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	return sb


static func _clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _hsep(ink: Color = EDGE, h := 1) -> ColorRect:
	var r := ColorRect.new()
	r.color = ink
	r.custom_minimum_size.y = h
	r.mouse_filter = MOUSE_FILTER_IGNORE
	return r


func _vsep(ink: Color = EDGE, w := 1) -> ColorRect:
	var r := ColorRect.new()
	r.color = ink
	r.custom_minimum_size.x = w
	r.mouse_filter = MOUSE_FILTER_IGNORE
	return r


func _pass_mouse(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = MOUSE_FILTER_IGNORE
	for c in node.get_children():
		_pass_mouse(c)


func _make_option(min_size: Vector2) -> OptionButton:
	var opt := OptionButton.new()
	opt.custom_minimum_size = min_size
	opt.focus_mode = Control.FOCUS_NONE
	opt.add_theme_font_override("font", REGULAR)
	FONT.fs(opt, 14)
	opt.add_theme_color_override("font_color", TEXT)
	opt.add_theme_color_override("font_hover_color", Color.WHITE)
	opt.add_theme_stylebox_override("normal", _box(Color("07111d"), Color(0.65, 0.78, 0.88, 0.38), 8, 4, 1))
	opt.add_theme_stylebox_override("hover", _box(Color(0.085, 0.155, 0.215, 0.98), Color(0.82, 0.92, 1.0, 0.7), 8, 4, 1))
	opt.add_theme_stylebox_override("pressed", _box(Color(0.05, 0.11, 0.16, 0.98), ACCENT, 8, 4, 1))
	var popup := opt.get_popup()
	if popup != null:
		popup.add_theme_stylebox_override("panel", _box(Color("07111d"), Color(0.65, 0.78, 0.88, 0.42), 6, 4, 1))
		popup.add_theme_color_override("font_color", TEXT)
		popup.add_theme_color_override("font_hover_color", Color.WHITE)
	return opt


func _icon_rect(tex: Texture2D, sz: float, h: float = -1.0, dim := false) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(sz, sz if h <= 0.0 else h)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tr.texture = tex
	tr.mouse_filter = MOUSE_FILTER_IGNORE
	if dim:
		tr.modulate = Color(0.62, 0.68, 0.72, 1)
	return tr


# ───────────────────────── 数据辅助 ─────────────────────────

func _cmd_row() -> Dictionary:
	return _cmd_by_id.get(_commander_id, {})


func _ship_row(sid: String) -> Dictionary:
	if _ship_by_id.has(sid):
		return _ship_by_id[sid]
	return ShipTable.find_row(sid)


func _ship_name(sid: String) -> String:
	if sid.is_empty():
		return "—"
	var row := _ship_row(sid)
	return str(row.get("name", sid)) if not row.is_empty() else sid


func _ship_cost(sid: String) -> int:
	return int(_ship_row(sid).get("cost", 0))


func _ship_faction(sid: String) -> String:
	return str(_ship_row(sid).get("faction", ""))


func _card_name(id: String) -> String:
	if SupportTable.CARDS.has(id):
		return str((SupportTable.CARDS[id] as Dictionary).get("name", id))
	var er: Dictionary = EffectTable.find(id)
	if not er.is_empty():
		return str(er.get("name", id))
	var sr: Dictionary = ShipTable.find_row(id)
	if not sr.is_empty():
		return str(sr.get("name", id))
	var eq_v: Variant = EquipTable.ITEMS.get(id, {})
	if typeof(eq_v) == TYPE_DICTIONARY and not (eq_v as Dictionary).is_empty():
		return str((eq_v as Dictionary).get("name", id))
	return id


func _phase_dict(idx: int) -> Dictionary:
	var phases_v: Variant = _plan.get("phases", [])
	if typeof(phases_v) == TYPE_ARRAY and idx >= 0 and idx < (phases_v as Array).size() and typeof((phases_v as Array)[idx]) == TYPE_DICTIONARY:
		return (phases_v as Array)[idx]
	return {}


func _touch() -> void:
	if not _dirty:
		_dirty = true
	_update_header()


func _fire_saved() -> void:
	if _on_saved.is_valid():
		_on_saved.call(_commander_id, _local_id)


func _fire_closed() -> void:
	if _on_closed.is_valid():
		_on_closed.call()


# ───────────────────────── 页面骨架 ─────────────────────────

func _build_ui() -> void:
	_frame = Control.new()
	_frame.name = "Frame"
	add_child(_frame)
	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override("panel", _box(PANEL_BG, Color(0.62, 0.8, 0.92, 0.26), 0, 6, 1))
	_frame.add_child(bg)

	var main := VBoxContainer.new()
	main.name = "Main"
	main.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	main.offset_left = 24
	main.offset_right = -24
	main.offset_top = 14
	main.offset_bottom = -14
	main.add_theme_constant_override("separation", 10)
	_frame.add_child(main)

	# 顶栏
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	main.add_child(header)
	header.add_child(_btn("‹  返回  Esc", _back, Vector2(124, 40), false, 16))
	_title_label = _label("", 28, HOLO_ICE, true)
	_title_label.add_theme_color_override("font_outline_color", Color(ETCH_INK, .76))
	_title_label.add_theme_constant_override("outline_size", 1)
	header.add_child(_title_label)
	var header_gap := Control.new()
	header_gap.custom_minimum_size.x = 14
	header.add_child(header_gap)
	_cmd_label = _label("", 14, DIM)
	_cmd_label.size_flags_vertical = SIZE_SHRINK_CENTER
	header.add_child(_cmd_label)
	_dirty_label = _label("● 未保存改动", 14, AMBER, true)
	_dirty_label.size_flags_vertical = SIZE_SHRINK_CENTER
	header.add_child(_dirty_label)
	var sp := Control.new()
	sp.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(sp)
	_slot_label = _label("", 14, DIM)
	_slot_label.size_flags_vertical = SIZE_SHRINK_CENTER
	header.add_child(_slot_label)
	main.add_child(_hsep())

	# 阶段页签
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	main.add_child(tabs)
	for i in 3:
		var tb := Button.new()
		tb.focus_mode = Control.FOCUS_NONE
		tb.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		tb.custom_minimum_size = Vector2(256, 44)
		tb.add_theme_font_override("font", REGULAR)
		FONT.fs(tb, 18)
		tb.pressed.connect(_on_phase_tab_pressed.bind(i))
		tabs.add_child(tb)
		_phase_tabs.append(tb)
	var t_sp := Control.new()
	t_sp.size_flags_horizontal = SIZE_EXPAND_FILL
	tabs.add_child(t_sp)

	# 棋盘区
	_board_area = VBoxContainer.new()
	_board_area.size_flags_vertical = SIZE_EXPAND_FILL
	_board_area.size_flags_horizontal = SIZE_EXPAND_FILL
	_board_area.alignment = BoxContainer.ALIGNMENT_CENTER
	_board_area.add_theme_constant_override("separation", 8)
	main.add_child(_board_area)
	var board_frame := PanelContainer.new()
	board_frame.size_flags_horizontal = SIZE_SHRINK_CENTER
	board_frame.add_theme_stylebox_override("panel", _box(Color(0.022, 0.048, 0.082, 0.72), Color(0.55, 0.78, 0.92, 0.26), 12, 6, 1))
	_board_area.add_child(board_frame)
	var grid_center := CenterContainer.new()
	board_frame.add_child(grid_center)
	_board_grid = GridContainer.new()
	_board_grid.columns = Schema.BOARD_COL_MAX - Schema.BOARD_COL_MIN + 1
	_board_grid.add_theme_constant_override("h_separation", CELL_GAP)
	_board_grid.add_theme_constant_override("v_separation", CELL_GAP)
	grid_center.add_child(_board_grid)
	var bench_center := CenterContainer.new()
	_board_area.add_child(bench_center)
	_bench_row = HBoxContainer.new()
	_bench_row.custom_minimum_size.x = 11.0 * CELL.x + 10.0 * CELL_GAP
	_bench_row.add_theme_constant_override("separation", CELL_GAP)
	bench_center.add_child(_bench_row)
	_hint_label = _label("", 13, DIM, false, true)
	_hint_label.horizontal_alignment = CENTER
	_board_area.add_child(_hint_label)

	# 底部卡片库
	var pool_panel := PanelContainer.new()
	pool_panel.add_theme_stylebox_override("panel", _box(BAR_BG, Color(0.65, 0.78, 0.88, 0.24), 12, 5, 1))
	main.add_child(pool_panel)
	var pool_v := VBoxContainer.new()
	pool_v.add_theme_constant_override("separation", 8)
	pool_panel.add_child(pool_v)

	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 8)
	pool_v.add_child(toolbar)
	_funnel_btn = _btn("筛选", _toggle_pool_filter, Vector2(72, 36), false, 14)
	_funnel_btn.tooltip_text = "按势力 / 阶级筛选舰船"
	toolbar.add_child(_funnel_btn)
	for i in 3:
		var pb := Button.new()
		pb.focus_mode = Control.FOCUS_NONE
		pb.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		pb.custom_minimum_size = Vector2(92, 38)
		pb.add_theme_font_override("font", REGULAR)
		FONT.fs(pb, 17)
		pb.pressed.connect(_on_pool_tab_pressed.bind(i))
		toolbar.add_child(pb)
		_pool_tab_btns.append(pb)
	_pool_status = _label("", 13, DIM)
	_pool_status.size_flags_vertical = SIZE_SHRINK_CENTER
	toolbar.add_child(_pool_status)
	var psp := Control.new()
	psp.size_flags_horizontal = SIZE_EXPAND_FILL
	toolbar.add_child(psp)
	_save_btn = _btn("保存", _on_save_pressed, Vector2(160, 44), true, 17)
	toolbar.add_child(_save_btn)

	_pool_filter_row = HBoxContainer.new()
	_pool_filter_row.add_theme_constant_override("separation", 8)
	pool_v.add_child(_pool_filter_row)
	_pool_filter_row.add_child(_label("势力", 13, DIM))
	_empire_opt = _make_option(Vector2(124, 34))
	for e in EMPIRES:
		_empire_opt.add_item("全部势力" if e.is_empty() else e)
	_empire_opt.item_selected.connect(_on_pool_empire_selected)
	_pool_filter_row.add_child(_empire_opt)
	_pool_filter_row.add_child(_label("阶级", 13, DIM))
	_tier_opt = _make_option(Vector2(124, 34))
	_tier_opt.add_item("全部阶级")
	for t in range(1, 6):
		_tier_opt.add_item("%d 阶" % t)
	_tier_opt.item_selected.connect(_on_pool_tier_selected)
	_pool_filter_row.add_child(_tier_opt)
	_pool_clear_btn = _btn("清除筛选", _clear_pool_filters, Vector2(88, 34), false, 13)
	_pool_filter_row.add_child(_pool_clear_btn)
	_pool_filter_row.hide()

	_pool_body = Control.new()
	_pool_body.custom_minimum_size = Vector2(0, 136)
	_pool_body.size_flags_horizontal = SIZE_EXPAND_FILL
	pool_v.add_child(_pool_body)

	_pool_scroll = ScrollContainer.new()
	_pool_scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_pool_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_pool_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pool_scroll.gui_input.connect(_on_pool_scroll_input)
	_pool_body.add_child(_pool_scroll)
	_pool_box = HBoxContainer.new()
	_pool_box.add_theme_constant_override("separation", 6)
	_pool_scroll.add_child(_pool_box)

	_other_scroll = ScrollContainer.new()
	_other_scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_other_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_other_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_other_scroll.visible = false
	_pool_body.add_child(_other_scroll)
	_other_box = VBoxContainer.new()
	_other_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_other_box.add_theme_constant_override("separation", 6)
	_other_scroll.add_child(_other_box)

	# 右侧竖排胶囊：进阶编辑
	_adv_btn = Button.new()
	_adv_btn.text = "进\n阶\n编\n辑\n‹"
	_adv_btn.position = Vector2(FRAME_SIZE.x - 50, 400)
	_adv_btn.size = Vector2(44, 188)
	_adv_btn.focus_mode = Control.FOCUS_NONE
	_adv_btn.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_adv_btn.add_theme_font_override("font", BOLD)
	FONT.fs(_adv_btn, 16)
	_adv_btn.add_theme_color_override("font_color", Color("d7ecf7"))
	_adv_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	var adv_normal := _box(Color(0.05, 0.11, 0.17, 0.94), Color(0.7, 0.86, 0.95, 0.42), 0, 22, 1)
	var adv_hover := _box(Color(0.09, 0.24, 0.33, 0.98), Color("e6f7ff"), 0, 22, 1)
	_adv_btn.add_theme_stylebox_override("normal", adv_normal)
	_adv_btn.add_theme_stylebox_override("hover", adv_hover)
	_adv_btn.add_theme_stylebox_override("pressed", adv_hover)
	_adv_btn.add_theme_stylebox_override("focus", adv_normal)
	_adv_btn.tooltip_text = "推荐支援牌 / 推荐效应牌 / 关注 / 运营阶段 / 构成说明"
	_adv_btn.pressed.connect(_open_drawer)
	_frame.add_child(_adv_btn)

	# 抽屉层
	_drawer_shade = ColorRect.new()
	_drawer_shade.color = Color(0.0, 0.008, 0.02, 0.55)
	_drawer_shade.position = Vector2.ZERO
	_drawer_shade.size = FRAME_SIZE
	_drawer_shade.mouse_filter = MOUSE_FILTER_STOP
	_drawer_shade.visible = false
	_drawer_shade.gui_input.connect(_on_drawer_shade_input)
	_frame.add_child(_drawer_shade)

	_drawer_panel = PanelContainer.new()
	_drawer_panel.name = "Drawer"
	_drawer_panel.position = Vector2(FRAME_SIZE.x - DRAWER_W, 0.0)
	_drawer_panel.size = Vector2(DRAWER_W, FRAME_SIZE.y)
	_drawer_panel.add_theme_stylebox_override("panel", _box(Color(0.02, 0.042, 0.072, 0.99), Color(0.62, 0.8, 0.92, 0.42), 18, 6, 1))
	_drawer_panel.mouse_filter = MOUSE_FILTER_STOP
	_drawer_panel.visible = false
	_frame.add_child(_drawer_panel)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	_drawer_panel.add_child(dv)
	_drawer_scroll = ScrollContainer.new()
	_drawer_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_drawer_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	_drawer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dv.add_child(_drawer_scroll)
	_drawer_body = VBoxContainer.new()
	_drawer_body.size_flags_horizontal = SIZE_EXPAND_FILL
	_drawer_body.add_theme_constant_override("separation", 12)
	_drawer_scroll.add_child(_drawer_body)
	dv.add_child(_hsep())
	var b_phase := _btn("设置运营阶段", _open_phase_modal, Vector2(0, 44), false, 16)
	b_phase.size_flags_horizontal = SIZE_EXPAND_FILL
	dv.add_child(b_phase)
	var b_desc := _btn("编辑构成说明", _open_desc_page, Vector2(0, 44), true, 16)
	b_desc.size_flags_horizontal = SIZE_EXPAND_FILL
	dv.add_child(b_desc)

	# 弹窗层
	_modal_holder = Control.new()
	_modal_holder.name = "ModalHolder"
	_modal_holder.mouse_filter = MOUSE_FILTER_IGNORE
	_modal_holder.hide()
	add_child(_modal_holder)
	_modal_shade = ColorRect.new()
	_modal_shade.color = Color(0.004, 0.01, 0.022, 0.88)
	_modal_shade.size = FRAME_SIZE
	_modal_shade.mouse_filter = MOUSE_FILTER_STOP
	_modal_shade.gui_input.connect(_on_modal_shade_input)
	_modal_holder.add_child(_modal_shade)
	_modal_panel = PanelContainer.new()
	_modal_panel.add_theme_stylebox_override("panel", _box(Color(0.02, 0.042, 0.072, 0.99), Color(0.62, 0.8, 0.92, 0.42), 18, 6, 1))
	_modal_panel.mouse_filter = MOUSE_FILTER_STOP
	_modal_holder.add_child(_modal_panel)

	# Toast
	_toast_panel = PanelContainer.new()
	_toast_panel.name = "Toast"
	_toast_panel.mouse_filter = MOUSE_FILTER_IGNORE
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.anchor_top = 1.0
	_toast_panel.anchor_bottom = 1.0
	_toast_panel.offset_left = -360
	_toast_panel.offset_right = 360
	_toast_panel.offset_top = -116
	_toast_panel.offset_bottom = -62
	_toast_panel.add_theme_stylebox_override("panel", _box(Color(0.01, 0.02, 0.035, 0.95), ACCENT, 8, 12, 1))
	add_child(_toast_panel)
	_toast_label = _label("", 16, HOLO_ICE)
	_toast_label.horizontal_alignment = CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_panel.add_child(_toast_label)
	_toast_panel.hide()


func _layout() -> void:
	if size.x <= 0.0 or size.y <= 0.0 or _frame == null:
		return
	var factor := minf(1.0, minf(size.x / 1860.0, size.y / 1040.0))
	_frame.size = FRAME_SIZE
	_frame.scale = Vector2.ONE * factor
	_frame.position = ((size - FRAME_SIZE * factor) * 0.5).round()
	for holder in [_desc_holder, _modal_holder]:
		if holder == null:
			continue
		var c := holder as Control
		c.size = FRAME_SIZE
		c.scale = Vector2.ONE * factor
		c.position = _frame.position
	if _modal_shade != null:
		_modal_shade.position = Vector2.ZERO
		_modal_shade.size = FRAME_SIZE
	_place_modal_panel()
	queue_redraw()


func _place_modal_panel() -> void:
	if _modal_panel == null:
		return
	var panel_size := Vector2(960, 740)
	if _modal_kind == "phase":
		panel_size = Vector2(1190, 484)
	elif _modal_kind == "confirm":
		panel_size = Vector2(580, 320)
	_modal_panel.size = panel_size
	_modal_panel.position = ((FRAME_SIZE - panel_size) * 0.5).round()


func _reflow_modal_panel() -> void:
	if _modal_panel == null or _modal_holder == null or not _modal_holder.visible:
		return
	_place_modal_panel()
	_place_modal_panel.call_deferred()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.006, 0.014, 0.028, 0.86))


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel") or (
			event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		if _modal_holder != null and _modal_holder.visible:
			_close_modal()
		elif _desc_holder != null:
			_close_desc_page()
		elif _drawer_panel != null and _drawer_panel.visible:
			_close_drawer()
		elif not _picked_board.is_empty():
			_picked_board = {}
			_rebuild_board()
		else:
			_back()


func _back() -> void:
	if _dirty:
		_open_unsaved_confirm()
	else:
		_close()


func _close() -> void:
	_fire_closed()
	queue_free()


func _close_drawer() -> void:
	if _drawer_panel != null:
		_drawer_panel.hide()
	if _drawer_shade != null:
		_drawer_shade.hide()


# ───────────────────────── 顶栏 / 阶段页签 / 主界面刷新 ─────────────────────────

func _update_header() -> void:
	if _title_label == null:
		return
	_title_label.text = "编辑舰队构成" if not _local_id.is_empty() else "新建舰队构成"
	var cmd := _cmd_row()
	_cmd_label.text = "指挥官：%s ｜ %s · %s" % [str(cmd.get("name", "—")), str(cmd.get("empire_cn", "")), str(cmd.get("bias", ""))]
	_cmd_label.add_theme_color_override("font_color", DIM)
	_dirty_label.visible = _dirty
	_slot_label.text = "构成板 %d / %d%s" % [int(_store.slot_count(_commander_id)), _store.slot_limit(), " ｜ 已有条目，保存后覆盖" if not _local_id.is_empty() else " ｜ 新建，保存占 1 槽"]


func _refresh_phase_tabs() -> void:
	var bounds: Array = _plan.get("phase_bounds", Schema.DEFAULT_PHASE_BOUNDS)
	for i in _phase_tabs.size():
		var b := _phase_tabs[i]
		var key := str(Schema.PHASE_KEYS[i])
		var label := str(Schema.PHASE_LABELS[key])
		var rounds := Schema.phase_rounds_text(bounds, key)
		var sel := i == _phase_idx
		b.text = "%s ｜ %s" % [label, rounds]
		b.tooltip_text = "%s（%s）" % [label, rounds]
		b.add_theme_font_override("font", BOLD if sel else REGULAR)
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, _tab_style(sel))
		b.add_theme_color_override("font_color", Color.WHITE if sel else DIM)
		b.add_theme_color_override("font_hover_color", Color.WHITE)


func _rebuild_all_main() -> void:
	_update_header()
	_refresh_phase_tabs()
	_rebuild_board()
	_rebuild_pool()


func _on_phase_tab_pressed(index: int) -> void:
	if index == _phase_idx:
		return
	_phase_idx = clampi(index, 0, 2)
	_picked_board = {}
	_refresh_phase_tabs()
	_rebuild_board()
	_rebuild_pool()


# ───────────────────────── 棋盘 / 备选 ─────────────────────────

func _rebuild_board() -> void:
	if _board_grid == null:
		return
	_clear_children(_board_grid)
	var ph := _phase_dict(_phase_idx)
	var occupied: Dictionary = {}
	var board_v: Variant = ph.get("board", [])
	if typeof(board_v) == TYPE_ARRAY:
		for item_v in (board_v as Array):
			if typeof(item_v) == TYPE_DICTIONARY:
				var item: Dictionary = item_v
				occupied["%d:%d" % [int(item.get("row", -1)), int(item.get("col", -1))]] = item
	for r in range(Schema.BOARD_ROW_MIN, Schema.BOARD_ROW_MAX + 1):
		for c in range(Schema.BOARD_COL_MIN, Schema.BOARD_COL_MAX + 1):
			var item: Dictionary = occupied.get("%d:%d" % [r, c], {})
			_board_grid.add_child(_make_board_cell(r, c, item))
	_rebuild_bench_row()
	_update_hint()


func _make_board_cell(r: int, c: int, item: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = CELL
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var picked := not _picked_board.is_empty() and int(_picked_board.get("row", -1)) == r and int(_picked_board.get("col", -1)) == c
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	if not item.is_empty():
		normal = _box(Color(0.06, 0.15, 0.22, 0.96), Color(AMBER, 0.95) if picked else Color(ACCENT, 0.55), 0, 4, 2 if picked else 1)
		hover = _box(Color(0.08, 0.2, 0.28, 0.98), Color(AMBER) if picked else Color("e6f7ff"), 0, 4, 2 if picked else 1)
	else:
		normal = _box(Color(0.03, 0.06, 0.095, 0.9), Color(AMBER, 0.7) if picked else Color(0.55, 0.72, 0.85, 0.16), 0, 4, 2 if picked else 1)
		hover = _box(Color(0.06, 0.12, 0.17, 0.95), Color(ACCENT, 0.85), 0, 4, 1)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.pressed.connect(_on_cell_pressed.bind(r, c))
	b.gui_input.connect(_on_cell_gui_input.bind(r, c))
	if not item.is_empty():
		var sid := str(item.get("ship", ""))
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		v.offset_left = 2
		v.offset_right = -2
		v.offset_top = 2
		v.offset_bottom = -2
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		var tr := _icon_rect(ship_thumb(sid, 160), 76, 46)
		tr.size_flags_horizontal = SIZE_SHRINK_CENTER
		v.add_child(tr)
		var nm := _label(_ship_name(sid), 11, TEXT, false, false)
		nm.horizontal_alignment = CENTER
		nm.clip_text = true
		v.add_child(nm)
		_pass_mouse(v)
		b.add_child(v)
		b.tooltip_text = "%s · %d 阶 · %s\n左键选中后可移动；右键移除" % [_ship_name(sid), _ship_cost(sid), _ship_faction(sid)]
	else:
		b.tooltip_text = "空格（第 %d 排 · 第 %d 列）" % [r, c]
	return b


func _rebuild_bench_row() -> void:
	_clear_children(_bench_row)
	var lab := _label("备选", 15, DIM, true)
	lab.custom_minimum_size.x = 42
	_bench_row.add_child(lab)
	var ph := _phase_dict(_phase_idx)
	var bench: Array = []
	var bv: Variant = ph.get("bench", [])
	if typeof(bv) == TYPE_ARRAY:
		for raw in (bv as Array):
			var sid := str(raw).strip_edges()
			if not sid.is_empty():
				bench.append(sid)
	for i in Schema.MAX_BENCH:
		_bench_row.add_child(_make_bench_slot(i, str(bench[i]) if i < bench.size() else ""))


func _make_bench_slot(i: int, sid: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = CELL
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var picked := not _picked_board.is_empty() and int(_picked_board.get("bench", -1)) == i
	if not sid.is_empty():
		var normal := _box(Color(0.05, 0.11, 0.17, 0.94), Color(AMBER, 0.95) if picked else Color(0.65, 0.78, 0.88, 0.38), 0, 4, 2 if picked else 1)
		var hover := _box(Color(0.08, 0.17, 0.24, 0.98), Color("e6f7ff"), 0, 4, 1)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", hover)
		b.add_theme_stylebox_override("focus", hover)
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		v.offset_top = 3
		v.offset_bottom = -3
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		var tr := _icon_rect(ship_thumb(sid, 160), 72, 44)
		tr.size_flags_horizontal = SIZE_SHRINK_CENTER
		v.add_child(tr)
		var nm := _label(_ship_name(sid), 11, TEXT)
		nm.horizontal_alignment = CENTER
		nm.clip_text = true
		v.add_child(nm)
		_pass_mouse(v)
		b.add_child(v)
		b.tooltip_text = "备选：%s\n左键选中后可移上棋盘或与其他备选互换；右键移除" % _ship_name(sid)
	else:
		var normal_e := _box(Color(0.025, 0.05, 0.08, 0.7), Color(AMBER, 0.7) if picked else Color(0.55, 0.72, 0.85, 0.2), 0, 4, 2 if picked else 1)
		var hover_e := _box(Color(0.06, 0.12, 0.17, 0.95), Color(ACCENT, 0.85), 0, 4, 1)
		b.add_theme_stylebox_override("normal", normal_e)
		b.add_theme_stylebox_override("hover", hover_e)
		b.add_theme_stylebox_override("pressed", hover_e)
		b.add_theme_stylebox_override("focus", hover_e)
		b.text = "备选 %d" % (i + 1)
		b.add_theme_font_override("font", REGULAR)
		FONT.fs(b, 12)
		b.add_theme_color_override("font_color", DIM_MUTED)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.tooltip_text = "备选槽（最多 3 艘）"
	b.pressed.connect(_on_bench_pressed.bind(i))
	b.gui_input.connect(_on_bench_gui_input.bind(i))
	return b


func _update_hint() -> void:
	if _hint_label == null:
		return
	if _picked_board.is_empty():
		_hint_label.text = "当前阶段：%s ｜ 上阵 %d/%d ｜ 从下方卡池点击舰船上阵（满员自动进备选）；点棋盘上的舰船再点空格可移动，右键移除。" % [
			str(Schema.PHASE_LABELS[str(Schema.PHASE_KEYS[_phase_idx])]),
			_phase_board_size(), Schema.MAX_BOARD_SHIPS]
		_hint_label.add_theme_color_override("font_color", DIM)
		return
	var pname := ""
	if _picked_board.has("row"):
		var ph := _phase_dict(_phase_idx)
		var board_v: Variant = ph.get("board", [])
		if typeof(board_v) == TYPE_ARRAY:
			for item_v in (board_v as Array):
				if typeof(item_v) == TYPE_DICTIONARY:
					var it: Dictionary = item_v
					if int(it.get("row", -1)) == int(_picked_board["row"]) and int(it.get("col", -1)) == int(_picked_board["col"]):
						pname = _ship_name(str(it.get("ship", "")))
						break
	else:
		var ph2 := _phase_dict(_phase_idx)
		var bv: Variant = ph2.get("bench", [])
		var bi := int(_picked_board.get("bench", -1))
		if typeof(bv) == TYPE_ARRAY and bi >= 0 and bi < (bv as Array).size():
			pname = _ship_name(str((bv as Array)[bi]))
	_hint_label.text = "已选中「%s」：点棋盘空格 / 备选槽移动或互换；再点它一次或右键取消；Esc 取消选中" % pname
	_hint_label.add_theme_color_override("font_color", AMBER)


func _phase_board_size() -> int:
	var ph := _phase_dict(_phase_idx)
	var bv: Variant = ph.get("board", [])
	return (bv as Array).size() if typeof(bv) == TYPE_ARRAY else 0


func _auto_cell(board: Array) -> Dictionary:
	var used: Dictionary = {}
	for item_v in board:
		if typeof(item_v) == TYPE_DICTIONARY:
			var it: Dictionary = item_v
			used["%d:%d" % [int(it.get("row", 0)), int(it.get("col", 0))]] = true
	for r in [10, 9, 8, 7]:
		for c_v in AUTO_COLS:
			var c := int(c_v)
			if not used.has("%d:%d" % [r, c]):
				return {"row": r, "col": c}
	return {}


func _board_index_at(board: Array, r: int, c: int) -> int:
	for i in board.size():
		var it_v: Variant = board[i]
		if typeof(it_v) == TYPE_DICTIONARY:
			var it: Dictionary = it_v
			if int(it.get("row", -1)) == r and int(it.get("col", -1)) == c:
				return i
	return -1


func _board_index_of_ship(board: Array, sid: String) -> int:
	for i in board.size():
		var it_v: Variant = board[i]
		if typeof(it_v) == TYPE_DICTIONARY and str((it_v as Dictionary).get("ship", "")) == sid:
			return i
	return -1


func _on_cell_gui_input(event: InputEvent, r: int, c: int) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_remove_board_cell(r, c)
		accept_event()


func _on_bench_gui_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_remove_bench_slot(i)
		accept_event()


func _remove_board_cell(r: int, c: int) -> void:
	var ph := _phase_dict(_phase_idx)
	var board_v: Variant = ph.get("board", [])
	if typeof(board_v) != TYPE_ARRAY:
		return
	var board: Array = board_v
	var idx := _board_index_at(board, r, c)
	if idx < 0:
		return
	var sid := str((board[idx] as Dictionary).get("ship", ""))
	board.remove_at(idx)
	ph["board"] = board
	if not _picked_board.is_empty() and int(_picked_board.get("row", -1)) == r and int(_picked_board.get("col", -1)) == c:
		_picked_board = {}
	_touch()
	_rebuild_board()
	_rebuild_pool()
	_toast("已从%s站位移除「%s」" % [str(Schema.PHASE_LABELS[str(Schema.PHASE_KEYS[_phase_idx])]), _ship_name(sid)])


func _remove_bench_slot(i: int) -> void:
	var ph := _phase_dict(_phase_idx)
	var bv: Variant = ph.get("bench", [])
	if typeof(bv) != TYPE_ARRAY:
		return
	var bench: Array = bv
	if i < 0 or i >= bench.size():
		return
	var sid := str(bench[i])
	bench.remove_at(i)
	ph["bench"] = bench
	var selected := int(_picked_board.get("bench", -1))
	if selected == i:
		_picked_board = {}
	elif selected > i:
		_picked_board["bench"] = selected - 1
	_touch()
	_rebuild_board()
	_rebuild_pool()
	_toast("已从备选移除「%s」" % _ship_name(sid))


func _on_cell_pressed(r: int, c: int) -> void:
	var ph := _phase_dict(_phase_idx)
	var board: Array = ph.get("board", []) if typeof(ph.get("board", [])) == TYPE_ARRAY else []
	var occ_idx := _board_index_at(board, r, c)
	if _picked_board.is_empty():
		if occ_idx < 0:
			return
		_picked_board = {"row": r, "col": c}
		_rebuild_board()
		return
	if _picked_board.has("row"):
		var pr := int(_picked_board["row"])
		var pc := int(_picked_board["col"])
		if pr == r and pc == c:
			_picked_board = {}
			_rebuild_board()
			return
		var pi := _board_index_at(board, pr, pc)
		if pi < 0:
			_picked_board = {}
			_rebuild_board()
			return
		var moving: Dictionary = board[pi]
		if occ_idx >= 0:
			var other: Dictionary = board[occ_idx]
			board[occ_idx] = {"ship": str(moving.get("ship", "")), "row": r, "col": c}
			board[pi] = {"ship": str(other.get("ship", "")), "row": pr, "col": pc}
		else:
			board[pi] = {"ship": str(moving.get("ship", "")), "row": r, "col": c}
	else:
		var bi := int(_picked_board.get("bench", -1))
		var bv: Variant = ph.get("bench", [])
		var bench: Array = bv if typeof(bv) == TYPE_ARRAY else []
		if bi < 0 or bi >= bench.size():
			_picked_board = {}
			_rebuild_board()
			return
		var ship := str(bench[bi])
		if occ_idx >= 0:
			# 棋盘舰船与备选互换
			var other2: Dictionary = board[occ_idx]
			board[occ_idx] = {"ship": ship, "row": r, "col": c}
			bench[bi] = str(other2.get("ship", ""))
		else:
			if board.size() >= Schema.MAX_BOARD_SHIPS:
				_toast("上阵已满 %d 艘，不能再从备选移上棋盘" % Schema.MAX_BOARD_SHIPS, true)
				return
			board.append({"ship": ship, "row": r, "col": c})
			bench.remove_at(bi)
		ph["bench"] = bench
	ph["board"] = board
	_picked_board = {}
	_touch()
	_rebuild_board()
	_rebuild_pool()


func _on_bench_pressed(i: int) -> void:
	var ph := _phase_dict(_phase_idx)
	var board: Array = ph.get("board", []) if typeof(ph.get("board", [])) == TYPE_ARRAY else []
	var bv: Variant = ph.get("bench", [])
	var bench: Array = bv if typeof(bv) == TYPE_ARRAY else []
	if _picked_board.is_empty():
		if i >= bench.size():
			_toast("请先在棋盘上选中一艘舰船，再点备选槽移下来", true)
			return
		_picked_board = {"bench": i}
		_rebuild_board()
		return
	if _picked_board.has("bench"):
		var bi := int(_picked_board["bench"])
		if bi == i:
			_picked_board = {}
			_rebuild_board()
			return
		if bi < bench.size() and i < bench.size():
			var tmp: Variant = bench[bi]
			bench[bi] = bench[i]
			bench[i] = tmp
			ph["bench"] = bench
			_picked_board = {}
			_touch()
			_rebuild_board()
		else:
			_picked_board = {}
			_rebuild_board()
		return
	# 从棋盘移到备选（目标有船则互换）
	var pr := int(_picked_board.get("row", -1))
	var pc := int(_picked_board.get("col", -1))
	var pi := _board_index_at(board, pr, pc)
	if pi < 0:
		_picked_board = {}
		_rebuild_board()
		return
	var moving: Dictionary = board[pi]
	if i < bench.size():
		var other_ship := str(bench[i])
		board[pi] = {"ship": other_ship, "row": pr, "col": pc}
		bench[i] = str(moving.get("ship", ""))
		ph["board"] = board
		ph["bench"] = bench
	elif bench.size() < Schema.MAX_BENCH:
		bench.append(str(moving.get("ship", "")))
		board.remove_at(pi)
		ph["board"] = board
		ph["bench"] = bench
	else:
		_toast("备选槽已满（%d 个），请先移除一个" % Schema.MAX_BENCH, true)
		return
	_picked_board = {}
	_touch()
	_rebuild_board()
	_rebuild_pool()


func _on_ship_card_pressed(sid: String) -> void:
	var ph := _phase_dict(_phase_idx)
	var board: Array = ph.get("board", []) if typeof(ph.get("board", [])) == TYPE_ARRAY else []
	var bv: Variant = ph.get("bench", [])
	var bench: Array = bv if typeof(bv) == TYPE_ARRAY else []
	var bidx := _board_index_of_ship(board, sid)
	if bidx >= 0:
		board.remove_at(bidx)
		ph["board"] = board
		_picked_board = {}
		_touch()
		_rebuild_board()
		_rebuild_pool()
		return
	var fidx := bench.find(sid)
	if fidx >= 0:
		bench.remove_at(fidx)
		ph["bench"] = bench
		_picked_board = {}
		_touch()
		_rebuild_board()
		_rebuild_pool()
		return
	if board.size() < Schema.MAX_BOARD_SHIPS:
		var cell := _auto_cell(board)
		if cell.is_empty():
			_toast("棋盘没有空位了", true)
			return
		board.append({"ship": sid, "row": int(cell["row"]), "col": int(cell["col"])})
		ph["board"] = board
		if str(_plan.get("cover", "")).is_empty():
			_plan["cover"] = sid
	elif bench.size() < Schema.MAX_BENCH:
		bench.append(sid)
		ph["bench"] = bench
	else:
		_toast("上阵已满 %d 艘、备选已满 %d 艘，请先移除一艘" % [Schema.MAX_BOARD_SHIPS, Schema.MAX_BENCH], true)
		return
	_picked_board = {}
	_touch()
	_rebuild_board()
	_rebuild_pool()


# ───────────────────────── 底部卡池 ─────────────────────────

func _toggle_pool_filter() -> void:
	_pool_filter_open = not _pool_filter_open
	_pool_filter_row.visible = _pool_filter_open and _pool_tab == 0


func _on_pool_tab_pressed(index: int) -> void:
	_pool_tab = clampi(index, 0, 2)
	_picked_board = {}
	_rebuild_pool()
	_rebuild_board()


func _on_pool_empire_selected(index: int) -> void:
	_pool_empire = str(EMPIRES[index]) if index >= 0 and index < EMPIRES.size() else ""
	_rebuild_pool()


func _on_pool_tier_selected(index: int) -> void:
	_pool_tier = clampi(index, 0, 5)
	_rebuild_pool()


func _clear_pool_filters() -> void:
	_pool_empire = ""
	_pool_tier = 0
	if _empire_opt != null:
		_empire_opt.select(0)
	if _tier_opt != null:
		_tier_opt.select(0)
	_rebuild_pool()


func _on_pool_scroll_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_pool_scroll.scroll_horizontal += 180
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_pool_scroll.scroll_horizontal -= 180


func _filtered_ships() -> Array:
	var out: Array = []
	for row_v in _ship_rows:
		var row: Dictionary = row_v
		if not _pool_empire.is_empty() and str(row.get("faction", "")) != _pool_empire:
			continue
		if _pool_tier > 0 and int(row.get("cost", 0)) != _pool_tier:
			continue
		out.append(row)
	return out


func _refresh_pool_tab_styles() -> void:
	for i in _pool_tab_btns.size():
		var b := _pool_tab_btns[i]
		var sel := i == _pool_tab
		b.text = str(POOL_TABS[i])
		b.add_theme_font_override("font", BOLD if sel else REGULAR)
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, _tab_style(sel))
		b.add_theme_color_override("font_color", Color.WHITE if sel else DIM)
		b.add_theme_color_override("font_hover_color", Color.WHITE)


func _rebuild_pool() -> void:
	if _pool_box == null:
		return
	_refresh_pool_tab_styles()
	_pool_filter_row.visible = _pool_filter_open and _pool_tab == 0
	_pool_scroll.visible = _pool_tab != 2
	_other_scroll.visible = _pool_tab == 2
	_clear_children(_pool_box)
	_clear_children(_other_box)
	if _pool_tab == 0:
		var ph := _phase_dict(_phase_idx)
		var present: Dictionary = {}
		var bv: Variant = ph.get("board", [])
		if typeof(bv) == TYPE_ARRAY:
			for it_v in (bv as Array):
				if typeof(it_v) == TYPE_DICTIONARY:
					present[str((it_v as Dictionary).get("ship", ""))] = true
		var bnv: Variant = ph.get("bench", [])
		if typeof(bnv) == TYPE_ARRAY:
			for raw in (bnv as Array):
				present[str(raw)] = true
		var list := _filtered_ships()
		for row_v in list:
			var row: Dictionary = row_v
			_pool_box.add_child(_make_pool_ship_card(row, present.has(str(row.get("id", "")))))
		var bench_n := 0
		if typeof(bnv) == TYPE_ARRAY:
			bench_n = (bnv as Array).size()
		_pool_status.text = "舰船 %d / %d ｜ 当前阶段已上阵 %d、备选 %d" % [list.size(), _ship_rows.size(), _phase_board_size(), bench_n]
	elif _pool_tab == 1:
		var eqs: Array = _plan.get("equips", []) if typeof(_plan.get("equips", [])) == TYPE_ARRAY else []
		for row_v in _equip_pool:
			var row: Dictionary = row_v
			_pool_box.add_child(_make_pool_equip_card(row, eqs.has(str(row.get("id", "")))))
		_pool_status.text = "推荐装备 %d / %d ｜ 点击加入或取消（最多 %d 件，仅作构成标注）" % [eqs.size(), _equip_pool.size(), Schema.MAX_EQUIPS]
	else:
		_rebuild_other_tab()
		_pool_status.text = "其他：推荐支援牌 / 推荐效应牌 / 关注的牌的快捷入口"
	_pool_scroll.scroll_horizontal = 0


func _make_pool_ship_card(row: Dictionary, present: bool) -> Button:
	var sid := str(row.get("id", ""))
	var b := Button.new()
	b.custom_minimum_size = POOL_CARD
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.tooltip_text = "%s · %d 阶 · %s\n武器：%s ｜ 定位：%s\n点击%s当前阶段的站位" % [
		str(row.get("name", sid)), int(row.get("cost", 0)), str(row.get("faction", "")),
		str(row.get("weapon", "")), str(row.get("role", "")), "从" if present else "加入"]
	var normal := _box(Color(0.07, 0.17, 0.24, 0.96), Color(AMBER, 0.9), 0, 4, 2) if present else _box(Color(0.035, 0.07, 0.11, 0.94), Color(0.65, 0.78, 0.88, 0.24), 0, 4, 1)
	var hover := _box(Color(0.085, 0.2, 0.28, 0.98), Color("e6f7ff"), 0, 4, 2 if present else 1)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.pressed.connect(_on_ship_card_pressed.bind(sid))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	v.offset_left = 3
	v.offset_right = -3
	v.offset_top = 3
	v.offset_bottom = -2
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	var tr := _icon_rect(ship_thumb(sid, 160), 78, 48)
	tr.size_flags_horizontal = SIZE_SHRINK_CENTER
	v.add_child(tr)
	var nm := _label(str(row.get("name", sid)), 12, TEXT, false, false)
	nm.horizontal_alignment = CENTER
	nm.clip_text = true
	v.add_child(nm)
	var cost_txt := "%d 阶" % int(row.get("cost", 0))
	if present:
		cost_txt = "● %d 阶" % int(row.get("cost", 0))
	var cl := _label(cost_txt, 11, AMBER if present else DIM)
	cl.horizontal_alignment = CENTER
	v.add_child(cl)
	_pass_mouse(v)
	b.add_child(v)
	return b


func _make_pool_equip_card(row: Dictionary, selected: bool) -> Button:
	var eid := str(row.get("id", ""))
	var b := Button.new()
	b.custom_minimum_size = EQUIP_CARD
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.tooltip_text = "%s · 品质 %d · %s\n%s\n点击%s推荐装备（最多 %d 件）" % [
		str(row.get("name", eid)), int(row.get("quality", 0)), str(row.get("category", "")),
		str(row.get("desc", "")), "取消" if selected else "加入", Schema.MAX_EQUIPS]
	var qcolor: Color = TINTS[clampi(int(row.get("quality", 1)) - 1, 0, TINTS.size() - 1)]
	var normal := _box(Color(0.09, 0.12, 0.16, 0.96), Color(qcolor, 0.95), 0, 4, 2) if selected else _box(Color(0.035, 0.07, 0.11, 0.94), Color(qcolor, 0.45), 0, 4, 1)
	var hover := _box(Color(0.09, 0.14, 0.2, 0.98), Color("e6f7ff"), 0, 4, 2 if selected else 1)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.pressed.connect(_on_equip_card_pressed.bind(eid))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	v.offset_left = 5
	v.offset_right = -5
	v.offset_top = 4
	v.offset_bottom = -4
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 3)
	var icon_box := PanelContainer.new()
	icon_box.size_flags_horizontal = SIZE_SHRINK_CENTER
	icon_box.add_theme_stylebox_override("panel", _box(Color(0.02, 0.04, 0.07, 0.95), Color(qcolor, 0.8), 3, 5, 1))
	var eq_tex := TextureRect.new()
	eq_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	eq_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	eq_tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	eq_tex.custom_minimum_size = Vector2(44, 40)
	eq_tex.texture = HARDWARE.equip_texture(row)
	eq_tex.mouse_filter = MOUSE_FILTER_IGNORE
	icon_box.add_child(eq_tex)
	v.add_child(icon_box)
	var nm := _label(str(row.get("name", eid)), 12, TEXT, true, true)
	nm.horizontal_alignment = CENTER
	nm.max_lines_visible = 2
	v.add_child(nm)
	var ty := _label(("✓ " if selected else "") + "%s · 品%d" % [str(row.get("type", "")), int(row.get("quality", 0))], 10, AMBER if selected else qcolor, false, false)
	ty.horizontal_alignment = CENTER
	ty.clip_text = true
	v.add_child(ty)
	_pass_mouse(v)
	b.add_child(v)
	return b


func _on_equip_card_pressed(eid: String) -> void:
	var eqs: Array = _plan.get("equips", []) if typeof(_plan.get("equips", [])) == TYPE_ARRAY else []
	var arr: Array = eqs.duplicate()
	if arr.has(eid):
		arr.erase(eid)
	else:
		if arr.size() >= Schema.MAX_EQUIPS:
			_toast("推荐装备最多 %d 件，请先取消一件" % Schema.MAX_EQUIPS, true)
			return
		arr.append(eid)
	_plan["equips"] = arr
	_touch()
	_rebuild_pool()


func _rebuild_other_tab() -> void:
	_clear_children(_other_box)
	var sup_col := _make_other_col("推荐支援牌", _plan.get("supports", []), "support")
	var eff_col := _make_other_col("推荐效应牌", _plan.get("effects", []), "effect")
	var fol_col := _make_other_col("关注牌（左新右旧）", _plan.get("follows", []), "follow")
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	cols.size_flags_horizontal = SIZE_EXPAND_FILL
	cols.add_child(sup_col)
	cols.add_child(_vsep(EDGE, 1))
	cols.add_child(eff_col)
	cols.add_child(_vsep(EDGE, 1))
	cols.add_child(fol_col)
	_other_box.add_child(cols)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 8)
	btns.add_child(_btn("＋ 添加支援牌", _open_picker.bind("support"), Vector2(132, 34), false, 14))
	btns.add_child(_btn("＋ 添加效应牌", _open_picker.bind("effect"), Vector2(132, 34), false, 14))
	btns.add_child(_btn("＋ 添加关注牌", _open_picker.bind("follow"), Vector2(132, 34), false, 14))
	var sp := Control.new()
	sp.size_flags_horizontal = SIZE_EXPAND_FILL
	btns.add_child(sp)
	btns.add_child(_btn("打开进阶编辑 ›", _open_drawer, Vector2(148, 34), true, 14))
	_other_box.add_child(btns)


func _make_other_col(title: String, arr_v: Variant, kind: String) -> VBoxContainer:
	var arr: Array = arr_v if typeof(arr_v) == TYPE_ARRAY else []
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	var lim := Schema.MAX_FOLLOWS
	if kind == "support":
		lim = Schema.MAX_SUPPORTS
	elif kind == "effect":
		lim = Schema.MAX_EFFECTS
	col.add_child(_label("%s  %d/%d" % [title, arr.size(), lim], 14, ACCENT, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	if arr.is_empty():
		row.add_child(_label("未选择", 13, DIM_MUTED))
	else:
		for id_v in arr:
			row.add_child(_make_badge_holder(kind, str(id_v), false, 34.0))
	return col


# ───────────────────────── 徽章 / 槽位（抽屉、其他、说明页共用） ─────────────────────────

func _cmd_face_index() -> int:
	var all := KITS.playable_commanders()
	for i in all.size():
		if str(all[i].get("id", "")) == _commander_id:
			return i
	return 0


func _make_commander_face(sz: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(sz, sz)
	p.size_flags_horizontal = SIZE_SHRINK_CENTER
	p.size_flags_vertical = SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", _box(Color(0.05, 0.1, 0.15, 0.98), Color(ACCENT, 0.8), 6, int(sz * 0.18), 1))
	var tr := TextureRect.new()
	tr.texture = commander_face_tex(_cmd_face_index())
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.custom_minimum_size = Vector2(sz - 6, sz - 6)
	tr.mouse_filter = MOUSE_FILTER_IGNORE
	p.add_child(tr)
	return p


func _support_badge(row: Dictionary, sz: float, round_badge := true) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(sz, sz)
	p.size_flags_horizontal = SIZE_SHRINK_CENTER
	p.size_flags_vertical = SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("panel", _box(Color(0.035, 0.085, 0.13, 0.96), Color(ACCENT, 0.75), 4, int(sz * 0.5) if round_badge else 5, 1))
	var tex := HARDWARE.support_texture(row)
	var tr := _icon_rect(tex, sz - 12.0)
	tr.size_flags_horizontal = SIZE_SHRINK_CENTER
	tr.size_flags_vertical = SIZE_SHRINK_CENTER
	p.add_child(tr)
	return p


func _effect_badge(row: Dictionary, sz: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(sz, sz)
	p.size_flags_horizontal = SIZE_SHRINK_CENTER
	p.size_flags_vertical = SIZE_SHRINK_CENTER
	p.tooltip_text = "%s · T%d\n%s" % [str(row.get("name", "")), int(row.get("tier", 0)), str(row.get("text", ""))]
	p.add_theme_stylebox_override("panel", _box(Color(0.13, 0.09, 0.035, 0.96), Color(AMBER, 0.8), 2, 5, 1))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = MOUSE_FILTER_IGNORE
	var tr := _icon_rect(HARDWARE.tactic_texture(row), sz - 14.0, sz - 20.0)
	tr.size_flags_horizontal = SIZE_SHRINK_CENTER
	v.add_child(tr)
	var t := _label("T%d" % int(row.get("tier", 0)), maxi(10, int(sz * 0.2)), AMBER, true)
	t.horizontal_alignment = CENTER
	v.add_child(t)
	p.add_child(v)
	return p


func _follow_badge(id: String, sz: float) -> PanelContainer:
	var kind := Schema.kind_of_id(id)
	if kind == Schema.KIND_SHIP:
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(sz, sz)
		p.size_flags_horizontal = SIZE_SHRINK_CENTER
		p.size_flags_vertical = SIZE_SHRINK_CENTER
		p.tooltip_text = "%s · %d 阶 · 舰船牌" % [_ship_name(id), _ship_cost(id)]
		p.add_theme_stylebox_override("panel", _box(Color(0.045, 0.1, 0.15, 0.96), Color(ACCENT, 0.7), 2, 5, 1))
		var tr := _icon_rect(ship_thumb(id, 160), sz - 8.0)
		tr.size_flags_horizontal = SIZE_SHRINK_CENTER
		tr.size_flags_vertical = SIZE_SHRINK_CENTER
		p.add_child(tr)
		return p
	if kind == Schema.KIND_SUPPORT:
		var row: Dictionary = SupportTable.find(id)
		var ps := _support_badge(row, sz, false)
		ps.tooltip_text = "%s · 支援牌" % str(row.get("name", id))
		return ps
	var er: Dictionary = EffectTable.find(id)
	if not er.is_empty():
		return _effect_badge(er, sz)
	var ph := PanelContainer.new()
	ph.custom_minimum_size = Vector2(sz, sz)
	ph.add_theme_stylebox_override("panel", _box(Color(0.08, 0.08, 0.1, 0.9), Color(0.6, 0.7, 0.8, 0.4), 2, 5, 1))
	ph.add_child(_label("?", 14, DIM))
	return ph


func _make_badge_holder(kind: String, id: String, removable: bool, sz: float = 60.0) -> Control:
	var holder := Control.new()
	var width := maxf(64.0, sz + 22.0)
	holder.custom_minimum_size = Vector2(width, sz + 26.0)
	var badge: Control
	if kind == "support":
		var row: Dictionary = SupportTable.find(id)
		badge = _support_badge(row, sz, true)
		badge.tooltip_text = "%s\n%s" % [str(row.get("name", id)), str(row.get("desc", ""))]
	elif kind == "effect":
		var er: Dictionary = EffectTable.find(id)
		badge = _effect_badge(er, sz)
	else:
		badge = _follow_badge(id, sz)
	var bx := (width - sz) * 0.5
	badge.position = Vector2(bx, 2.0)
	badge.size = Vector2(sz, sz)
	holder.add_child(badge)
	if removable:
		var xb := Button.new()
		xb.text = "×"
		xb.focus_mode = Control.FOCUS_NONE
		xb.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		xb.position = Vector2(width - 23.0, 0.0)
		xb.size = Vector2(23, 23)
		xb.add_theme_font_override("font", BOLD)
		FONT.fs(xb, 14)
		xb.add_theme_color_override("font_color", Color.WHITE)
		xb.add_theme_color_override("font_hover_color", Color.WHITE)
		xb.add_theme_stylebox_override("normal", _box(Color(0.32, 0.07, 0.09, 0.96), Color(RED, 0.85), 0, 11, 1))
		xb.add_theme_stylebox_override("hover", _box(Color(0.55, 0.1, 0.13, 0.98), Color.WHITE, 0, 11, 1))
		xb.add_theme_stylebox_override("pressed", _box(Color(0.4, 0.08, 0.1, 0.98), Color.WHITE, 0, 11, 1))
		xb.add_theme_stylebox_override("focus", _box(Color(0.32, 0.07, 0.09, 0.96), Color(RED, 0.85), 0, 11, 1))
		xb.tooltip_text = "移除"
		xb.pressed.connect(_on_remove_badge.bind(kind, id))
		holder.add_child(xb)
	var nm := _label(_card_name(id), 12, TEXT, false, false)
	nm.position = Vector2(0.0, sz + 6.0)
	nm.size = Vector2(width, 16.0)
	nm.horizontal_alignment = CENTER
	nm.clip_text = true
	nm.tooltip_text = _card_name(id)
	holder.add_child(nm)
	return holder


func _make_add_slot(kind: String) -> Control:
	var holder := Control.new()
	var width := 84.0
	holder.custom_minimum_size = Vector2(width, 86.0)
	var b := Button.new()
	b.text = "＋"
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.position = Vector2((width - 62.0) * 0.5, 2.0)
	b.size = Vector2(62, 62)
	b.add_theme_font_override("font", REGULAR)
	FONT.fs(b, 26)
	b.add_theme_color_override("font_color", DIM)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _box(Color(0.04, 0.075, 0.11, 0.8), Color(0.65, 0.78, 0.88, 0.35), 0, 31, 1))
	b.add_theme_stylebox_override("hover", _box(Color(0.09, 0.17, 0.24, 0.96), Color("e6f7ff"), 0, 31, 1))
	b.add_theme_stylebox_override("pressed", _box(Color(0.05, 0.11, 0.16, 0.98), ACCENT, 0, 31, 1))
	b.add_theme_stylebox_override("focus", _box(Color(0.04, 0.075, 0.11, 0.8), Color(0.65, 0.78, 0.88, 0.35), 0, 31, 1))
	b.tooltip_text = "添加"
	b.pressed.connect(_open_picker.bind(kind))
	holder.add_child(b)
	var nm := _label("添加", 12, DIM)
	nm.position = Vector2(0, 68.0)
	nm.size = Vector2(width, 16.0)
	nm.horizontal_alignment = CENTER
	holder.add_child(nm)
	return holder


func _on_remove_badge(kind: String, id: String) -> void:
	if kind == "support":
		var arr: Array = _plan.get("supports", [])
		arr.erase(id)
		_plan["supports"] = arr
	elif kind == "effect":
		var arr2: Array = _plan.get("effects", [])
		arr2.erase(id)
		_plan["effects"] = arr2
	else:
		_plan["follows"] = Schema.remove_follow(_plan.get("follows", []), id)
	_touch()
	_rebuild_drawer()
	if _pool_tab == 2:
		_rebuild_other_tab()


# ───────────────────────── 进阶编辑抽屉 ─────────────────────────

func _on_drawer_shade_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_close_drawer()


func _open_drawer() -> void:
	if _drawer_panel == null:
		return
	_rebuild_drawer()
	_drawer_shade.show()
	_drawer_panel.show()
	_drawer_scroll.scroll_vertical = 0


func _rebuild_drawer() -> void:
	if _drawer_body == null:
		return
	_clear_children(_drawer_body)
	var cmd := _cmd_row()
	# 顶：指挥官
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	_drawer_body.add_child(top)
	top.add_child(_make_commander_face(56))
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 2)
	tv.add_child(_label("%s｜指挥官" % str(cmd.get("name", "—")), 21, HOLO_ICE, true))
	tv.add_child(_label("%s · %s" % [str(cmd.get("empire_cn", "")), str(cmd.get("bias", ""))], 13, DIM))
	top.add_child(tv)
	top.add_child(_btn("关闭 ×", _close_drawer, Vector2(80, 34), false, 13))
	_drawer_body.add_child(_hsep())

	# 推荐支援牌
	_drawer_body.add_child(_make_drawer_section("推荐支援牌", "support", _plan.get("supports", []), Schema.MAX_SUPPORTS, "展示在详情页「推荐支援牌」，最多 3 张。"))
	# 推荐效应牌
	_drawer_body.add_child(_make_drawer_section("推荐效应牌", "effect", _plan.get("effects", []), Schema.MAX_EFFECTS, "展示在详情页「推荐效应牌」，最多 3 张。"))
	# 关注区
	var follow_box := VBoxContainer.new()
	follow_box.add_theme_constant_override("separation", 6)
	_drawer_body.add_child(follow_box)
	var fv: Array = _plan.get("follows", []) if typeof(_plan.get("follows", [])) == TYPE_ARRAY else []
	var fhead := HBoxContainer.new()
	fhead.add_theme_constant_override("separation", 8)
	fhead.add_child(_label("关注", 17, ACCENT, true))
	fhead.add_child(_label("%d / %d ｜ 舰船牌 / 效应牌 / 支援牌都可关注" % [fv.size(), Schema.MAX_FOLLOWS], 12, DIM))
	follow_box.add_child(fhead)
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 6)
	follow_box.add_child(frow)
	for id_v in fv:
		frow.add_child(_make_badge_holder("follow", str(id_v), true, 60.0))
	if fv.size() < Schema.MAX_FOLLOWS:
		frow.add_child(_make_add_slot("follow"))
	var fhint := _label("新关注排最左，满 3 张再关注会顶掉最右一张；点 × 移除。只随本构成保存，不跨局。", 12, DIM, false, true)
	follow_box.add_child(fhint)
	_drawer_body.add_child(_hsep(Color(0.72, 0.84, 0.93, 0.12)))
	_drawer_body.add_child(_label("抽屉里的改动关闭后自动留在编辑工作区，点主界面底部「保存」后正式写入构成板。", 12, DIM_MUTED, false, true))


func _make_drawer_section(title: String, kind: String, arr_v: Variant, limit: int, hint: String) -> VBoxContainer:
	var arr: Array = arr_v if typeof(arr_v) == TYPE_ARRAY else []
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.add_child(_label(title, 17, ACCENT, true))
	head.add_child(_label("%d / %d" % [arr.size(), limit], 12, DIM))
	box.add_child(head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	for id_v in arr:
		row.add_child(_make_badge_holder(kind, str(id_v), true, 60.0))
	if arr.size() < limit:
		row.add_child(_make_add_slot(kind))
	box.add_child(_label(hint, 12, DIM, false, true))
	return box


# ───────────────────────── 弹窗（选择库 / 运营阶段 / 确认） ─────────────────────────

func _build_modal_shell() -> void:
	_clear_children(_modal_panel)
	_place_modal_panel()


func _on_modal_shade_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if _modal_kind != "confirm":
			_close_modal()


func _close_modal() -> void:
	if _modal_holder == null:
		return
	_modal_holder.hide()
	_modal_kind = ""
	_picker_kind = ""
	_phase_timeline = null
	_picker_marks.clear()
	_follow_note = null
	_picker_footer_label = null
	_clear_children(_modal_panel)


func _open_picker(kind: String, reset_tab := true) -> void:
	_modal_kind = "picker"
	_picker_kind = kind
	if kind == "follow" and reset_tab:
		_follow_tab = "ship"
	_build_modal_shell()
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_modal_panel.add_child(root)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)
	var title_text := "选择推荐支援牌"
	if kind == "effect":
		title_text = "选择推荐效应牌"
	elif kind == "follow":
		title_text = "选择关注的牌"
	var ttl := _label(title_text, 24, HOLO_ICE, true)
	ttl.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(ttl)
	top.add_child(_label("已上阵/已选中的牌也可以关注；关注不预设，仅随构成保存", 13, DIM) if kind == "follow" else _label("最多 3 张", 13, DIM))
	top.add_child(_btn("关闭 ×", _close_modal, Vector2(84, 34), false, 14))
	_follow_note = null
	if kind == "follow":
		var frow := HBoxContainer.new()
		frow.add_theme_constant_override("separation", 8)
		root.add_child(frow)
		for pair in [["ship", "舰船牌"], ["effect", "效应牌"], ["support", "支援牌"]]:
			var tab := str(pair[0])
			var selected := _follow_tab == tab
			var fb := _btn(str(pair[1]), _switch_follow_tab.bind(tab), Vector2(104, 36), selected, 15)
			if selected:
				fb.add_theme_font_override("font", BOLD)
			frow.add_child(fb)
		var fn := _label("", 13, AMBER, false, true)
		fn.size_flags_vertical = SIZE_SHRINK_CENTER
		frow.add_child(fn)
		_follow_note = fn
	root.add_child(_hsep())
	var sc := ScrollContainer.new()
	sc.name = "PickerScroll"
	sc.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(sc)
	var list_margin := MarginContainer.new()
	list_margin.size_flags_horizontal = SIZE_EXPAND_FILL
	list_margin.add_theme_constant_override("margin_bottom", 12)
	list_margin.add_theme_constant_override("margin_right", 10)
	sc.add_child(list_margin)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	list_margin.add_child(list)
	root.add_child(_hsep())
	var foot := HBoxContainer.new()
	root.add_child(foot)
	var foot_tip := "点击条目关注 / 取消关注；新关注排最左，满 3 顶最右" if kind == "follow" else "点击条目加入推荐列表；同名牌不会重复添加"
	var tip_l := _label(foot_tip, 12, DIM_MUTED)
	tip_l.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(tip_l)
	_picker_footer_label = _label("", 13, ACCENT, true)
	foot.add_child(_picker_footer_label)
	_picker_marks.clear()
	match kind:
		"support":
			_fill_picker_supports(list)
		"effect":
			_fill_picker_effects(list)
		_:
			match _follow_tab:
				"effect":
					_fill_picker_effects(list)
				"support":
					_fill_picker_supports(list)
				_:
					_fill_picker_ships(list)
	_update_picker_marks()
	_modal_holder.show()
	_place_modal_panel()
	_reflow_modal_panel.call_deferred()


func _switch_follow_tab(tab: String) -> void:
	if _follow_tab == tab:
		return
	_follow_tab = tab
	_open_picker("follow", false)


func _fill_picker_supports(list: VBoxContainer) -> void:
	if _support_pool.is_empty():
		list.add_child(_label("暂无可用的支援牌", 15, DIM_MUTED))
		return
	for row_v in _support_pool:
		var row: Dictionary = row_v
		var id := str(row.get("id", ""))
		var sub := "%s · %d 阶卡" % [str(row.get("rank", "")), int(row.get("quality", 0))]
		list.add_child(_make_picker_row(id, _support_badge(row, 52, true), str(row.get("name", id)), sub, str(row.get("desc", ""))))


func _fill_picker_effects(list: VBoxContainer) -> void:
	if _effect_pool.is_empty():
		list.add_child(_label("暂无可用的效应牌", 15, DIM_MUTED))
		return
	for row_v in _effect_pool:
		var row: Dictionary = row_v
		var id := str(row.get("id", ""))
		var sub := "%s · T%d · %d 费" % [str(row.get("type", "通用")), int(row.get("tier", 0)), int(row.get("buy_cost", 0))]
		list.add_child(_make_picker_row(id, _effect_badge(row, 52), str(row.get("name", id)), sub, str(row.get("text", ""))))


func _fill_picker_ships(list: VBoxContainer) -> void:
	if _ship_rows.is_empty():
		list.add_child(_label("暂无舰船数据", 15, DIM_MUTED))
		return
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	list.add_child(grid)
	for row_v in _ship_rows:
		var row: Dictionary = row_v
		var sid := str(row.get("id", ""))
		var sub := "%d 阶 · %s · %s" % [int(row.get("cost", 0)), str(row.get("faction", "")), str(row.get("role", ""))]
		var btn := _make_picker_row(sid, _icon_rect(ship_thumb(sid, 160), 56, 40), str(row.get("name", sid)), sub, "", 68.0)
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		grid.add_child(btn)


func _make_picker_row(id: String, icon: Control, title: String, subtitle: String, desc: String, row_h: float = 78.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, row_h)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.add_theme_stylebox_override("normal", _box(CARD_BG, Color(0.65, 0.78, 0.88, 0.24), 0, 4, 1))
	b.add_theme_stylebox_override("hover", _box(CARD_BG_HOVER, Color(ACCENT, 0.85), 0, 4, 1))
	b.add_theme_stylebox_override("pressed", _box(Color(0.05, 0.13, 0.19, 0.98), Color(ACCENT), 0, 4, 1))
	b.add_theme_stylebox_override("focus", _box(CARD_BG_HOVER, Color(ACCENT, 0.85), 0, 4, 1))
	b.pressed.connect(_picker_pick.bind(id))
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	h.offset_left = 10
	h.offset_right = -12
	h.offset_top = 5
	h.offset_bottom = -5
	h.add_theme_constant_override("separation", 12)
	if icon != null:
		if icon.get_parent() != null:
			icon.get_parent().remove_child(icon)
		icon.size_flags_vertical = SIZE_SHRINK_CENTER
		h.add_child(icon)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.size_flags_vertical = SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", 2)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.add_child(_label(title, 17, TEXT, true))
	if not subtitle.is_empty():
		head.add_child(_label(subtitle, 13, DIM))
	v.add_child(head)
	if not desc.is_empty():
		var dl := _label(desc, 13, DIM, false, true)
		dl.max_lines_visible = 2
		v.add_child(dl)
	h.add_child(v)
	var mark := _label("", 14, ACCENT, true)
	mark.custom_minimum_size.x = 112
	mark.horizontal_alignment = RIGHT
	mark.size_flags_vertical = SIZE_SHRINK_CENTER
	h.add_child(mark)
	_pass_mouse(h)
	b.add_child(h)
	_picker_marks[id] = mark
	return b


func _update_picker_marks() -> void:
	if _picker_kind == "support":
		var sups: Array = _plan.get("supports", [])
		for id_v in _picker_marks.keys():
			var m: Label = _picker_marks[id_v]
			if sups.has(str(id_v)):
				m.text = "已添加"
				m.add_theme_color_override("font_color", ACCENT)
			else:
				m.text = "点击添加"
				m.add_theme_color_override("font_color", DIM_MUTED)
	elif _picker_kind == "effect":
		var effs: Array = _plan.get("effects", [])
		for id_v in _picker_marks.keys():
			var m2: Label = _picker_marks[id_v]
			if effs.has(str(id_v)):
				m2.text = "已添加"
				m2.add_theme_color_override("font_color", AMBER)
			else:
				m2.text = "点击添加"
				m2.add_theme_color_override("font_color", DIM_MUTED)
	elif _picker_kind == "follow":
		var fs: Array = _plan.get("follows", [])
		for id_v in _picker_marks.keys():
			var m3: Label = _picker_marks[id_v]
			var idx := fs.find(str(id_v))
			if idx >= 0:
				m3.text = "已关注 第%d位" % (idx + 1)
				m3.add_theme_color_override("font_color", ACCENT)
			else:
				m3.text = "点击关注"
				m3.add_theme_color_override("font_color", DIM_MUTED)
		if _follow_note != null:
			if fs.is_empty():
				_follow_note.text = "当前未关注任何牌；新关注的排最左，最多 3 张。"
			else:
				var names: Array = []
				for id_v in fs:
					names.append(_card_name(str(id_v)))
				_follow_note.text = "当前关注（左→右）：%s%s" % ["、".join(PackedStringArray(names)), "　已满 3 张，再关注会顶掉最右一张" if fs.size() >= Schema.MAX_FOLLOWS else ""]
	if _picker_footer_label != null:
		if _picker_kind == "support":
			_picker_footer_label.text = "已添加 %d / %d" % [(_plan.get("supports", []) as Array).size(), Schema.MAX_SUPPORTS]
		elif _picker_kind == "effect":
			_picker_footer_label.text = "已添加 %d / %d" % [(_plan.get("effects", []) as Array).size(), Schema.MAX_EFFECTS]
		else:
			_picker_footer_label.text = "已关注 %d / %d" % [(_plan.get("follows", []) as Array).size(), Schema.MAX_FOLLOWS]


func _picker_pick(id: String) -> void:
	var kind := _picker_kind
	var nm := _card_name(id)
	if kind == "support":
		var arr: Array = _plan.get("supports", []) if typeof(_plan.get("supports", [])) == TYPE_ARRAY else []
		if arr.has(id):
			_toast("推荐支援牌里已有「%s」" % nm)
			return
		if arr.size() >= Schema.MAX_SUPPORTS:
			_toast("推荐支援牌最多 %d 张，请先移除一张" % Schema.MAX_SUPPORTS, true)
			return
		arr.append(id)
		_plan["supports"] = arr
		_touch()
		_toast("已添加推荐支援牌「%s」" % nm)
	elif kind == "effect":
		var arr2: Array = _plan.get("effects", []) if typeof(_plan.get("effects", [])) == TYPE_ARRAY else []
		if arr2.has(id):
			_toast("推荐效应牌里已有「%s」" % nm)
			return
		if arr2.size() >= Schema.MAX_EFFECTS:
			_toast("推荐效应牌最多 %d 张，请先移除一张" % Schema.MAX_EFFECTS, true)
			return
		arr2.append(id)
		_plan["effects"] = arr2
		_touch()
		_toast("已添加推荐效应牌「%s」" % nm)
	else:
		var old: Array = (_plan.get("follows", []) if typeof(_plan.get("follows", [])) == TYPE_ARRAY else []).duplicate()
		var had := old.has(id)
		var new_arr: Array = Schema.remove_follow(old, id) if had else Schema.push_follow_front(old, id)
		if new_arr == old:
			_toast("无法关注该牌", true)
			return
		_plan["follows"] = new_arr
		_touch()
		if not had and old.size() >= Schema.MAX_FOLLOWS:
			_toast("已关注「%s」，顶掉最右的「%s」" % [nm, _card_name(str(old[old.size() - 1]))])
		elif had:
			_toast("已取消关注「%s」" % nm)
		else:
			_toast("已关注「%s」" % nm)
	_update_picker_marks()
	if _drawer_panel != null and _drawer_panel.visible:
		_rebuild_drawer()
	if _pool_tab == 2:
		_rebuild_other_tab()


# ───────────────────────── 运营阶段设置弹窗 ─────────────────────────

func _open_phase_modal() -> void:
	if _modal_holder == null:
		return
	_modal_kind = "phase"
	_build_modal_shell()
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_modal_panel.add_child(root)
	var top := HBoxContainer.new()
	root.add_child(top)
	var ttl := _label("运营阶段设置", 24, HOLO_ICE, true)
	ttl.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(ttl)
	top.add_child(_btn("关闭 ×", _close_modal, Vector2(84, 34), false, 14))
	root.add_child(_hsep())

	var titles := HBoxContainer.new()
	root.add_child(titles)
	var title_labels: Array[Label] = []
	for i in 3:
		var l := _label("", 18, ACCENT, true)
		l.horizontal_alignment = CENTER
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		titles.add_child(l)
		title_labels.append(l)

	var bounds: Array = _plan.get("phase_bounds", Schema.DEFAULT_PHASE_BOUNDS)
	var cur_b1 := int(bounds[0])
	var cur_b2 := int(bounds[1])
	var max_round := clampi(cur_b2 + 6, 24, Schema.MAX_PHASE_BOUND + 1)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 164)
	sc.size_flags_horizontal = SIZE_EXPAND_FILL
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	root.add_child(sc)
	var tl := PhaseTimeline.new()
	tl.max_round = max_round
	tl.b1 = cur_b1
	tl.b2 = cur_b2
	tl.auction_after = AuctionSystem.ROUNDS
	tl.custom_minimum_size = Vector2(PhaseTimeline.OX * 2.0 + float(max_round) * PhaseTimeline.PITCH, 148.0)
	sc.add_child(tl)
	_phase_timeline = tl

	var info := _label("", 15, TEXT, false, true)
	root.add_child(info)
	var note := _label("拖动白色圆点在格间缝隙处调整分界（每段至少 1 回合）；◆ 为抢头彩回合，回合战斗结束后触发。", 12, DIM, false, true)
	root.add_child(note)

	var refresh := func(a: int, b: int) -> void:
		for i in 3:
			var key := str(Schema.PHASE_KEYS[i])
			title_labels[i].text = "%s｜%s" % [str(Schema.PHASE_LABELS[key]), Schema.phase_rounds_text([a, b], key)]
		info.text = "当前划分：前期 1-%d 回合　→　中期 %d-%d 回合　→　后期 %d 回合以上" % [a, a + 1, b, b + 1]
	refresh.call(cur_b1, cur_b2)
	tl.bounds_changed.connect(refresh)

	var sp := Control.new()
	sp.size_flags_vertical = SIZE_EXPAND_FILL
	root.add_child(sp)
	root.add_child(_hsep())
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	root.add_child(bottom)
	bottom.add_child(_btn("重置为默认", _reset_phase_bounds, Vector2(132, 42), false, 15))
	var bsp := Control.new()
	bsp.size_flags_horizontal = SIZE_EXPAND_FILL
	bottom.add_child(bsp)
	bottom.add_child(_btn("取消", _close_modal, Vector2(104, 42), false, 16))
	bottom.add_child(_btn("确认", _confirm_phase_bounds, Vector2(132, 42), true, 16))

	_modal_holder.show()
	_place_modal_panel()
	_reflow_modal_panel.call_deferred()


func _reset_phase_bounds() -> void:
	if _phase_timeline != null:
		_phase_timeline.set_bounds(int(Schema.DEFAULT_PHASE_BOUNDS[0]), int(Schema.DEFAULT_PHASE_BOUNDS[1]))


func _confirm_phase_bounds() -> void:
	if _phase_timeline == null:
		_close_modal()
		return
	var nb: Array = [_phase_timeline.b1, _phase_timeline.b2]
	var old: Array = _plan.get("phase_bounds", Schema.DEFAULT_PHASE_BOUNDS)
	_close_modal()
	if int(old[0]) == int(nb[0]) and int(old[1]) == int(nb[1]):
		return
	if not Schema.validate_phase_bounds(nb).is_empty():
		_toast("运营阶段边界不合法：%s" % str(Schema.validate_phase_bounds(nb)[0]), true)
		return
	_plan = Schema.apply_phase_bounds(_plan, nb)
	_touch()
	_refresh_phase_tabs()
	_rebuild_board()
	_rebuild_pool()
	if _drawer_panel != null and _drawer_panel.visible:
		_rebuild_drawer()
	_toast("运营阶段已更新：前期 1-%d 回合 ｜ 中期 %d-%d 回合 ｜ 后期 %d 回合以上" % [int(nb[0]), int(nb[0]) + 1, int(nb[1]), int(nb[1]) + 1])


# ───────────────────────── 未保存离开确认 ─────────────────────────

func _open_unsaved_confirm() -> void:
	_modal_kind = "confirm"
	_build_modal_shell()
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_modal_panel.add_child(root)
	root.add_child(_label("放弃未保存的改动？", 24, HOLO_ICE, true))
	root.add_child(_hsep())
	root.add_child(_label("当前构成有未保存的改动，直接离开会丢失这些修改。", 15, DIM, false, true))
	var sp := Control.new()
	sp.size_flags_vertical = SIZE_EXPAND_FILL
	root.add_child(sp)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 12)
	btns.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(btns)
	btns.add_child(_btn("继续编辑", _close_modal, Vector2(112, 42), false, 16))
	btns.add_child(_btn("放弃修改并离开", _discard_and_close, Vector2(164, 42), true, 16))
	_modal_holder.show()
	_place_modal_panel()
	_reflow_modal_panel.call_deferred()


func _discard_and_close() -> void:
	_close_modal()
	_close()


# ───────────────────────── 保存 ─────────────────────────

func _on_save_pressed() -> void:
	_save()


func _default_cover(plan: Dictionary) -> String:
	var cover := str(plan.get("cover", "")).strip_edges()
	var valid_cover := not cover.is_empty() and Schema.is_valid_ship_id(cover)
	var fallback := ""
	var phases: Variant = plan.get("phases", [])
	if not phases is Array:
		return ""
	for idx in range(phases.size() - 1, -1, -1):
		var phase: Variant = phases[idx]
		if not phase is Dictionary:
			continue
		var bench: Variant = phase.get("bench", [])
		if valid_cover and bench is Array and cover in bench:
			return cover
		var board: Variant = phase.get("board", [])
		if not board is Array:
			continue
		for slot in board:
			if not slot is Dictionary:
				continue
			var sid := str(slot.get("ship", ""))
			if valid_cover and sid == cover:
				return cover
			if fallback.is_empty() and Schema.is_valid_ship_id(sid):
				fallback = sid
	return fallback


## 返回 true = 已写入本地存储。
func _save() -> bool:
	var plan := Schema.normalize_plan(_plan)
	plan["commander_id"] = _commander_id
	plan["source"] = "mine"
	plan["name"] = str(plan.get("name", "")).strip_edges()
	if plan["name"].is_empty():
		_open_desc_page()
		_toast("请先填写构成名（8 字以内）", true)
		return false
	plan["cover"] = _default_cover(plan)
	var problems := Schema.validate_plan(plan)
	if not problems.is_empty():
		_toast("保存失败：%s" % str(problems[0]), true)
		return false
	var res: Dictionary
	if _local_id.is_empty():
		res = _store.add_plan(_commander_id, plan, "mine_new", "")
	else:
		res = _store.update_plan(_commander_id, _local_id, plan)
	if not bool(res.get("ok", false)):
		match str(res.get("reason", "")):
			"slots_full":
				_toast("该指挥官的构成板已满（%d/%d），请先删除一个再新建" % [_store.slot_limit(), _store.slot_limit()], true)
			"write_failed":
				_toast("写入失败，草稿仍在，请检查存储空间后重试", true)
			"invalid_plan":
				var probs_v: Variant = res.get("problems", PackedStringArray())
				var first := "构成数据不合法"
				if probs_v is PackedStringArray and (probs_v as PackedStringArray).size() > 0:
					first = str((probs_v as PackedStringArray)[0])
				_toast("保存失败：%s" % first, true)
			_:
				_toast("保存失败：找不到该本地构成", true)
		return false
	_local_id = str(res.get("local_id", _local_id))
	_plan = Schema.normalize_plan(plan)
	_plan["commander_id"] = _commander_id
	_plan["source"] = "mine"
	_dirty = false
	_rebuild_all_main()
	_fire_saved()
	_toast("已保存「%s」到「%s」的构成板（%d/%d）" % [str(plan["name"]), str(_cmd_row().get("name", "")), int(res.get("slot_count", 0)), _store.slot_limit()])
	return true


# ───────────────────────── 编辑构成说明长页 ─────────────────────────

func _open_desc_page() -> void:
	if _desc_holder != null:
		_close_desc_page()
	if _drawer_panel != null and _drawer_panel.visible:
		_close_drawer()
	_desc_holder = Control.new()
	_desc_holder.name = "DescHolder"
	_desc_holder.mouse_filter = MOUSE_FILTER_STOP
	add_child(_desc_holder)
	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override("panel", _box(Color(0.012, 0.026, 0.046, 0.995), Color(0.62, 0.8, 0.92, 0.24), 0, 6, 1))
	_desc_holder.add_child(bg)
	var main := VBoxContainer.new()
	main.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	main.offset_left = 26
	main.offset_right = -26
	main.offset_top = 16
	main.offset_bottom = -16
	main.add_theme_constant_override("separation", 10)
	_desc_holder.add_child(main)

	# 顶栏
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	main.add_child(header)
	header.add_child(_btn("‹  返回编辑", _close_desc_page, Vector2(132, 40), false, 16))
	var ttl := _label("编辑构成说明", 28, HOLO_ICE, true)
	ttl.add_theme_color_override("font_outline_color", Color(ETCH_INK, .76))
	ttl.add_theme_constant_override("outline_size", 1)
	header.add_child(ttl)
	var hint := _label("本地保存可留空 · 投稿 / 分享时指挥官描述必填", 13, DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.size_flags_vertical = SIZE_SHRINK_CENTER
	header.add_child(hint)
	main.add_child(_hsep())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 12)
	scroll.add_child(content)

	var th: Dictionary = _plan.get("thoughts", {}) if typeof(_plan.get("thoughts", {})) == TYPE_DICTIONARY else {}
	var bounds: Array = _plan.get("phase_bounds", Schema.DEFAULT_PHASE_BOUNDS)

	# 1) 顶部：站位总览 + 构成名 / 一句话简介
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 22)
	content.add_child(top)
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 6)
	ov.add_child(_label("「%s」站位总览" % str(Schema.PHASE_LABELS[str(Schema.PHASE_KEYS[_phase_idx])]), 16, ACCENT, true))
	ov.add_child(_make_overview_grid(_phase_idx))
	top.add_child(ov)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	top.add_child(right)
	var name_box := VBoxContainer.new()
	name_box.add_theme_constant_override("separation", 4)
	name_box.add_child(_label("构成名（列表大字，最多 %d 字）" % int(Schema.LIMITS["name"]), 16, ACCENT, true))
	name_box.add_child(_make_input(str(_plan.get("name", "")), int(Schema.LIMITS["name"]), "请输入构成名（例如：艾玛皇权封爵）", _set_text_field.bind("name")))
	right.add_child(name_box)
	var sum_box := VBoxContainer.new()
	sum_box.add_theme_constant_override("separation", 4)
	sum_box.add_child(_label("一句话简介（列表卡片副标题，最多 %d 字）" % int(Schema.LIMITS["summary"]), 16, ACCENT, true))
	sum_box.add_child(_make_input(str(_plan.get("summary", "")), int(Schema.LIMITS["summary"]), "一句话说清这套构成怎么玩", _set_text_field.bind("summary")))
	right.add_child(sum_box)
	right.add_child(_label("站位总览跟随主编辑页当前选中的阶段；摆位请回主编辑页调整。", 13, DIM_MUTED, false, true))

	# 2) 四段解读
	for pair in [
		["idea", "【舰队思路】", "中期开始发力，核心舰是谁、为什么这样组……", int(Schema.LIMITS["idea"])],
		["position", "【站位解读】", "谁顶前排、谁放后排、相邻光环怎么摆……", int(Schema.LIMITS["position"])],
		["equip", "【装备解读】", "装备优先给谁、优先拿什么类型……", int(Schema.LIMITS["equip"])],
		["counter", "【克制关系】（有内容才在详情页显示）", "怕什么、克制什么……", int(Schema.LIMITS["counter"])],
	]:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		box.add_child(_label(str(pair[1]), 16, ACCENT, true))
		box.add_child(_make_textarea(str(th.get(str(pair[0]), "")), int(pair[3]), str(pair[2]), _set_thought.bind(str(pair[0])), 62.0))
		content.add_child(box)

	content.add_child(_hsep(Color(0.72, 0.84, 0.93, 0.16)))

	# 3) 三阶段说明块
	for i in 3:
		var key := str(Schema.PHASE_KEYS[i])
		var ph := _phase_dict(i)
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel", _box(Color(0.028, 0.055, 0.09, 0.9), Color(0.65, 0.78, 0.88, 0.22), 12, 4, 1))
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 8)
		panel.add_child(pv)
		pv.add_child(_label("%s｜%s" % [str(Schema.PHASE_LABELS[key]), Schema.phase_rounds_text(bounds, key)], 17, ACCENT, true))
		var board: Array = ph.get("board", []) if typeof(ph.get("board", [])) == TYPE_ARRAY else []
		var bench: Array = ph.get("bench", []) if typeof(ph.get("bench", [])) == TYPE_ARRAY else []
		var bnames: Array = []
		for it_v in board:
			if typeof(it_v) == TYPE_DICTIONARY:
				bnames.append(_ship_name(str((it_v as Dictionary).get("ship", ""))))
		var bch_names: Array = []
		for sb_v in bench:
			bch_names.append(_ship_name(str(sb_v)))
		var sum_txt := "上阵 %d 艘：%s ｜ 备选：%s" % [board.size(), "、".join(bnames) if not bnames.is_empty() else "无", "、".join(bch_names) if not bch_names.is_empty() else "无"]
		pv.add_child(_label(sum_txt, 13, DIM, false, true))
		pv.add_child(_make_textarea(str(ph.get("note", "")), int(Schema.LIMITS["phase_note"]), "这一阶段怎么过渡、留什么牌、什么时候升阶……", _set_phase_note.bind(i), 58.0))
		content.add_child(panel)

	content.add_child(_hsep(Color(0.72, 0.84, 0.93, 0.16)))

	# 4) 推荐支援牌
	var sup_box := VBoxContainer.new()
	sup_box.add_theme_constant_override("separation", 6)
	sup_box.add_child(_label("推荐支援牌", 17, ACCENT, true))
	var sup_row := HBoxContainer.new()
	sup_row.add_theme_constant_override("separation", 8)
	var sups: Array = _plan.get("supports", []) if typeof(_plan.get("supports", [])) == TYPE_ARRAY else []
	if sups.is_empty():
		sup_row.add_child(_label("未选择推荐支援牌（在「进阶编辑」抽屉里添加）", 14, DIM_MUTED))
	else:
		for sid_v in sups:
			sup_row.add_child(_make_badge_holder("support", str(sid_v), false, 48.0))
	sup_box.add_child(sup_row)
	sup_box.add_child(_make_textarea(str(_plan.get("supports_note", "")), int(Schema.LIMITS["supports_note"]), "请输入推荐支援牌描述", _set_text_field.bind("supports_note"), 54.0))
	content.add_child(sup_box)

	# 5) 推荐效应牌
	var eff_box := VBoxContainer.new()
	eff_box.add_theme_constant_override("separation", 6)
	eff_box.add_child(_label("推荐效应牌", 17, ACCENT, true))
	var eff_row := HBoxContainer.new()
	eff_row.add_theme_constant_override("separation", 8)
	var effs: Array = _plan.get("effects", []) if typeof(_plan.get("effects", [])) == TYPE_ARRAY else []
	if effs.is_empty():
		eff_row.add_child(_label("未选择推荐效应牌（在「进阶编辑」抽屉里添加）", 14, DIM_MUTED))
	else:
		for eid_v in effs:
			eff_row.add_child(_make_badge_holder("effect", str(eid_v), false, 48.0))
	eff_box.add_child(eff_row)
	eff_box.add_child(_make_textarea(str(_plan.get("effects_note", "")), int(Schema.LIMITS["effects_note"]), "请输入推荐效应牌描述", _set_text_field.bind("effects_note"), 54.0))
	content.add_child(eff_box)

	content.add_child(_hsep(Color(0.72, 0.84, 0.93, 0.16)))

	# 6) 指挥官区
	var cmd := _cmd_row()
	var cpanel := PanelContainer.new()
	cpanel.add_theme_stylebox_override("panel", _box(Color(0.028, 0.055, 0.09, 0.9), Color(0.65, 0.78, 0.88, 0.22), 12, 4, 1))
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 14)
	cpanel.add_child(ch)
	var cnm := str(cmd.get("name", "—"))
	ch.add_child(_make_commander_face(64))
	var cv := VBoxContainer.new()
	cv.custom_minimum_size.x = 330
	cv.add_theme_constant_override("separation", 4)
	cv.add_child(_label("%s｜%s · %s" % [cnm, str(cmd.get("empire_cn", "")), str(cmd.get("bias", ""))], 17, HOLO_ICE, true))
	for kp in [["skill", "技能"], ["secret", "秘技"], ["exclusive", "专属"]]:
		var kd_v: Variant = cmd.get(str(kp[0]), {})
		var kd: Dictionary = kd_v if typeof(kd_v) == TYPE_DICTIONARY else {}
		cv.add_child(_label("%s：%s" % [str(kp[1]), str(kd.get("name", "—"))], 13, TEXT))
	ch.add_child(cv)
	var nv := VBoxContainer.new()
	nv.size_flags_horizontal = SIZE_EXPAND_FILL
	nv.add_theme_constant_override("separation", 4)
	nv.add_child(_label("【指挥官描述】（投稿 / 分享必填）", 16, ACCENT, true))
	nv.add_child(_make_textarea(str(_plan.get("commander_note", "")), int(Schema.LIMITS["commander_note"]), "请输入指挥官描述（投稿与分享时必填）", _set_text_field.bind("commander_note"), 64.0))
	ch.add_child(nv)
	content.add_child(cpanel)

	# 底栏
	main.add_child(_hsep())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	main.add_child(footer)
	var fl := _label("保存后写回本地构成（新建占 1 槽 / 编辑覆盖原条目）", 13, DIM)
	fl.size_flags_horizontal = SIZE_EXPAND_FILL
	fl.size_flags_vertical = SIZE_SHRINK_CENTER
	footer.add_child(fl)
	footer.add_child(_btn("返回编辑", _close_desc_page, Vector2(112, 46), false, 16))
	footer.add_child(_btn("保存", _desc_save, Vector2(164, 46), true, 17))

	_layout()
	if _toast_panel != null:
		move_child(_toast_panel, -1)
	scroll.scroll_vertical = 0


func _close_desc_page() -> void:
	if _desc_holder != null:
		_desc_holder.queue_free()
		_desc_holder = null


func _desc_save() -> void:
	var nm := str(_plan.get("name", "")).strip_edges()
	if nm.is_empty():
		_toast("请先填写构成名（8 字以内）", true)
		return
	_plan["name"] = nm
	_plan = Schema.normalize_plan(_plan)
	_plan["commander_id"] = _commander_id
	_plan["source"] = "mine"
	if _save():
		_close_desc_page()
		_rebuild_all_main()
		if _toast_panel != null:
			move_child(_toast_panel, -1)


func _make_overview_grid(phase_idx: int) -> Control:
	var grid := GridContainer.new()
	grid.columns = Schema.BOARD_COL_MAX - Schema.BOARD_COL_MIN + 1
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	var occupied: Dictionary = {}
	var ph := _phase_dict(phase_idx)
	var bv: Variant = ph.get("board", [])
	if typeof(bv) == TYPE_ARRAY:
		for it_v in (bv as Array):
			if typeof(it_v) == TYPE_DICTIONARY:
				var it: Dictionary = it_v
				occupied["%d:%d" % [int(it.get("row", -1)), int(it.get("col", -1))]] = str(it.get("ship", ""))
	for r in range(Schema.BOARD_ROW_MIN, Schema.BOARD_ROW_MAX + 1):
		for c in range(Schema.BOARD_COL_MIN, Schema.BOARD_COL_MAX + 1):
			var cell := PanelContainer.new()
			cell.custom_minimum_size = Vector2(38, 32)
			var sid := str(occupied.get("%d:%d" % [r, c], ""))
			if not sid.is_empty():
				cell.add_theme_stylebox_override("panel", _box(Color(0.055, 0.14, 0.21, 0.95), Color(ACCENT, 0.65), 1, 2, 1))
				cell.add_child(_icon_rect(ship_thumb(sid, 120), 32, 24))
				cell.tooltip_text = "%s（第 %d 排 第 %d 列）" % [_ship_name(sid), r, c]
			else:
				cell.add_theme_stylebox_override("panel", _box(Color(0.02, 0.04, 0.065, 0.55), Color(0.55, 0.72, 0.85, 0.12), 0, 2, 1))
			grid.add_child(cell)
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 4)
	wrap.add_child(grid)
	var bench: Array = ph.get("bench", []) if typeof(ph.get("bench", [])) == TYPE_ARRAY else []
	var names: Array = []
	for sid_v in bench:
		names.append(_ship_name(str(sid_v)))
	wrap.add_child(_label("备选：%s" % ("、".join(PackedStringArray(names)) if not names.is_empty() else "空"), 13, DIM))
	return wrap


# ───────────────────────── 文本框（字数限制 + 计数） ─────────────────────────

func _set_text_field(t: String, field: String) -> void:
	_plan[field] = t
	_touch()


func _set_thought(t: String, key: String) -> void:
	if typeof(_plan.get("thoughts", {})) != TYPE_DICTIONARY:
		_plan["thoughts"] = {}
	_plan["thoughts"][key] = t
	_touch()


func _set_phase_note(t: String, idx: int) -> void:
	var ph := _phase_dict(idx)
	if ph.is_empty():
		return
	ph["note"] = t
	_touch()


func _make_input(initial: String, limit: int, placeholder: String, on_change: Callable) -> Control:
	var le := LineEdit.new()
	le.text = initial
	le.placeholder_text = placeholder
	le.max_length = limit
	le.custom_minimum_size = Vector2(260, 42)
	le.size_flags_horizontal = SIZE_EXPAND_FILL
	le.add_theme_font_override("font", REGULAR)
	FONT.fs(le, 16)
	var nrm := _box(Color("07111d"), Color(0.65, 0.78, 0.88, 0.38), 8, 4, 1)
	nrm.content_margin_right = 64.0
	var foc := _box(Color("07111d"), ACCENT, 8, 4, 1)
	foc.content_margin_right = 64.0
	le.add_theme_stylebox_override("normal", nrm)
	le.add_theme_stylebox_override("focus", foc)
	le.add_theme_color_override("font_color", TEXT)
	le.add_theme_color_override("font_placeholder_color", DIM_MUTED)
	le.add_theme_color_override("caret_color", ACCENT)
	var cnt := _label("%d/%d" % [initial.length(), limit], 11, DIM_MUTED)
	cnt.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
	cnt.offset_right = -12
	cnt.offset_left = -60
	cnt.horizontal_alignment = RIGHT
	le.add_child(cnt)
	le.text_changed.connect(func(t: String) -> void:
		cnt.text = "%d/%d" % [t.length(), limit]
		on_change.call(t)
	)
	return le


func _make_textarea(initial: String, limit: int, placeholder: String, on_change: Callable, min_h: float = 66.0) -> Control:
	var te := TextEdit.new()
	te.text = initial
	te.placeholder_text = placeholder
	te.custom_minimum_size = Vector2(0, min_h + 14.0)
	te.size_flags_horizontal = SIZE_EXPAND_FILL
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.add_theme_font_override("font", REGULAR)
	FONT.fs(te, 15)
	te.add_theme_color_override("font_color", TEXT)
	te.add_theme_color_override("font_placeholder_color", DIM_MUTED)
	te.add_theme_color_override("caret_color", ACCENT)
	var nrm := _box(Color("07111d"), Color(0.65, 0.78, 0.88, 0.32), 8, 4, 1)
	nrm.content_margin_top = 24.0
	var foc := _box(Color("07111d"), ACCENT, 8, 4, 1)
	foc.content_margin_top = 24.0
	te.add_theme_stylebox_override("normal", nrm)
	te.add_theme_stylebox_override("focus", foc)
	var cnt := _label("%d/%d" % [initial.length(), limit], 11, DIM_MUTED)
	cnt.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	cnt.offset_right = -12
	cnt.offset_left = -80
	cnt.offset_top = 4
	cnt.offset_bottom = 22
	cnt.horizontal_alignment = RIGHT
	te.add_child(cnt)
	var wrap := te
	var apply := func() -> void:
		var t := te.text
		if t.length() > limit:
			t = t.substr(0, limit)
			te.set_block_signals(true)
			te.text = t
			te.set_block_signals(false)
			var last_line := te.get_line_count() - 1
			te.set_caret_line(last_line)
			te.set_caret_column(te.get_line(last_line).length())
		cnt.text = "%d/%d" % [t.length(), limit]
		on_change.call(t)
	te.text_changed.connect(apply)
	return wrap


# ───────────────────────── Toast ─────────────────────────

func _hide_toast() -> void:
	if _toast_panel == null:
		return
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_panel.hide()


func _toast(text: String, error := false) -> void:
	if _toast_panel == null:
		return
	_toast_label.text = text
	_toast_panel.add_theme_stylebox_override("panel", _box(Color(0.16, 0.035, 0.045, 0.95) if error else Color(0.01, 0.02, 0.035, 0.94), RED if error else ACCENT, 10, 12, 1))
	_toast_panel.modulate.a = 1.0
	_toast_panel.show()
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.6)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func() -> void: _toast_panel.hide())
