extends Control

## 星舰万象棋 · 局内「战术速查板」浮层（只读速查，非模态）
##
## [定位] 区别于左上角「舰队构成」（切换/管理构成入口）：本面板专门服务局内快速查看——
##        1) 阵型：前/中/后阶段页签 + 4×11 站位棋盘（阶色框、印量条、关注星标、已拥有标记）+ 右侧独立备选栏；
##        2) 装备：首选（核心三件）/ 次选（构成内调配）/ 备选（对应锻造散件）三列对照，点击图标下方出完整属性；
##        3) 运营：与阵型页联动的当前阶段运营要点大字版 + 支援/效应牌图标（点击弹单牌详情）。
## [交互] 非模态：点面板外的商店/棋盘区域照常操作、面板不自动关；通过 Shift+Z、右上 × 或右下「速查」按钮收起。
## [热区] 不写 class_name / autoload；由 sc_fleet_battle_hud.gd preload 创建并挂为子节点。

const U := preload("res://scripts/starchess/sc_fleet_holo_util.gd")
const Holo := preload("res://scripts/starchess/sc_fleet_holo.gd")
const Surface := preload("res://scripts/starchess/sc_surface.gd")
const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
const ShipTable := preload("res://scripts/data/eve_ship_table.gd")
const EquipTable := preload("res://scripts/data/sc_equip_table.gd")
const SupportTable := preload("res://scripts/data/sc_support_table.gd")
const EffectTable := preload("res://scripts/data/sc_effect_card_table.gd")
const HARDWARE := preload("res://scripts/starchess/sc_hardware_icons.gd")

const PANEL_SIZE := Vector2(830, 452)
const ACCENT := Color("68b5d6")
const ICE_WHITE := Color("eef5fa")
const DIM := Color("8fa5b6")
const MUTED := Color("63798c")
const AMBER := Color("e2be78")
const BOLD := preload("res://assets/fonts/XingjianSansSC-Bold.otf")
const REGULAR := preload("res://assets/fonts/XingjianSansSC-Regular.otf")

const BOARD_ORIGIN := Vector2(42, 94)
const BOARD_CELL := Vector2(49, 52)
const BOARD_GAP := 3.0

const TAB_NAMES := ["阵型", "装备", "运营"]

var host_hud: Variant = null
var game: Variant = null

var _plan: Dictionary = {}
var _tab := 0
var _stage_idx := 2
var _stage_manual := false
var _sel_equip_id := ""
var _equip_rows: Array = []
var _hover_key := ""
var _refresh_clock := 0.0

var _btn_switch: Button
var _btn_guide: Button
var _btn_close: Button
var _tab_btns: Array = []
var _stage_btns: Array = []
var _hotspots: Array[Button] = []


func _ready() -> void:
	size = PANEL_SIZE
	mouse_filter = MOUSE_FILTER_STOP
	clip_contents = false

	_btn_switch = _make_hbtn("切换构成", _on_switch_pressed, 13)
	_btn_switch.tooltip_text = "打开舰队构成管理页切换/编辑（仅备战阶段可切换）"
	_btn_guide = _make_hbtn("攻略 ›", _on_guide_pressed, 13)
	_btn_guide.tooltip_text = "打开当前构成的完整详情页（思路 / 克制 / 推荐牌说明）"
	_btn_close = _make_hbtn("×", _on_close_pressed, 16)
	_btn_close.tooltip_text = "收起面板（Shift+Z）"

	for i in 3:
		var tb := _make_hbtn(TAB_NAMES[i], _on_tab_pressed.bind(i), 14)
		_tab_btns.append(tb)
		var sb := _make_hbtn("", _on_stage_pressed.bind(i), 12)
		_stage_btns.append(sb)

	set_process(true)


func _make_hbtn(text: String, cb: Callable, px: int) -> Button:
	var b := Holo.HoloBtn.new()
	b.font_px = px
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if cb.is_valid():
		b.pressed.connect(cb)
	add_child(b)
	return b


func _place_btn(b: Button, r: Rect2) -> void:
	b.position = r.position
	b.size = r.size
	b.custom_minimum_size = Vector2.ZERO


func setup(p_host_hud: Variant) -> void:
	host_hud = p_host_hud
	if host_hud != null and is_instance_valid(host_hud):
		game = host_hud.get("game")


func is_open() -> bool:
	return visible


func open_board() -> void:
	visible = true
	_sel_equip_id = ""
	_stage_manual = false
	_auto_stage_from_round()
	refresh_plan()
	_refresh_ui()


func close_board() -> void:
	visible = false
	_hover_key = ""


func _on_close_pressed() -> void:
	if host_hud != null and is_instance_valid(host_hud) and host_hud.has_method(&"close_quick_board"):
		host_hud.call(&"close_quick_board")
	else:
		close_board()


func toggle_board() -> void:
	if visible:
		close_board()
	else:
		open_board()


func refresh_plan() -> void:
	if host_hud != null and is_instance_valid(host_hud):
		var p: Variant = host_hud.get("_plan")
		_plan = (p as Dictionary).duplicate(true) if p is Dictionary else {}
	_equip_rows = _build_equip_rows()
	var still_valid := false
	for row_v in _equip_rows:
		var row_d: Dictionary = row_v
		for k in ["core", "sub", "basic"]:
			if (row_d.get(k, []) as Array).has(_sel_equip_id):
				still_valid = true
	if not still_valid:
		_sel_equip_id = ""
		if not _equip_rows.is_empty():
			var core0: Array = _equip_rows[0].get("core", [])
			if not core0.is_empty():
				_sel_equip_id = str(core0[0])
	_refresh_ui()


func _process(delta: float) -> void:
	if not visible:
		return
	if game == null and host_hud != null and is_instance_valid(host_hud):
		game = host_hud.get("game")
	if _btn_switch != null:
		var can_switch := not _is_prep_blocked()
		_btn_switch.disabled = not can_switch
		var want_label := "选择构成" if _plan.is_empty() else "切换构成"
		if _btn_switch.text != want_label:
			_btn_switch.text = want_label
			_btn_switch.queue_redraw()
		if not _stage_manual and game != null and is_instance_valid(game):
			var auto_idx := _round_stage_index()
			if auto_idx != _stage_idx:
				_stage_idx = auto_idx
				_refresh_ui()
	_refresh_clock += delta
	if _refresh_clock >= 0.25:
		_refresh_clock = 0.0
		queue_redraw()


# ───────────────────────── 状态与回调 ─────────────────────────

func _is_prep_blocked() -> bool:
	if game == null or not is_instance_valid(game):
		return false
	if game.has_method(&"_prep_blocked"):
		return bool(game.call(&"_prep_blocked"))
	return false


func _auto_stage_from_round() -> void:
	_stage_idx = _round_stage_index()


func _round_stage_index() -> int:
	if game == null or not is_instance_valid(game):
		return 2
	var r := int(game.get("_round") if game.get("_round") != null else 1)
	var bounds: Array = _plan.get("phase_bounds", Schema.DEFAULT_PHASE_BOUNDS) if _plan.get("phase_bounds") is Array else Schema.DEFAULT_PHASE_BOUNDS
	var b0 := int(bounds[0]) if bounds.size() > 0 else 3
	var b1 := int(bounds[1]) if bounds.size() > 1 else 11
	if r <= b0:
		return 0
	if r <= b1:
		return 1
	return 2


func _on_tab_pressed(i: int) -> void:
	_tab = clampi(i, 0, 2)
	_refresh_ui()


func _on_stage_pressed(i: int) -> void:
	_stage_idx = clampi(i, 0, 2)
	_stage_manual = true
	_refresh_ui()


func _on_switch_pressed() -> void:
	if _is_prep_blocked():
		return
	if host_hud != null and is_instance_valid(host_hud) and host_hud.has_method(&"_open_fleet_page"):
		host_hud.call(&"_open_fleet_page")


func _on_guide_pressed() -> void:
	if _plan.is_empty():
		_on_switch_pressed()
		return
	if host_hud != null and is_instance_valid(host_hud) and host_hud.has_method(&"_open_plan_guide"):
		host_hud.call(&"_open_plan_guide", _plan)


func _refresh_ui() -> void:
	if _btn_switch == null:
		return
	# 顶部按钮固定排布
	_place_btn(_btn_switch, Rect2(size.x - 250.0, 10.0, 102.0, 32.0))
	_place_btn(_btn_guide, Rect2(size.x - 140.0, 10.0, 78.0, 32.0))
	_place_btn(_btn_close, Rect2(size.x - 50.0, 10.0, 34.0, 32.0))

	# 底部三个原位切换页签（位置尺寸永不改变）
	for i in _tab_btns.size():
		var tb: Button = _tab_btns[i]
		_place_btn(tb, Rect2(16.0 + i * 134.0, size.y - 48.0, 124.0, 36.0))
		if tb is Holo.HoloBtn:
			(tb as Holo.HoloBtn).set_selected(i == _tab)

	# 阶段页签只在阵型与运营页出现
	var show_stage := _tab == 0 or _tab == 2
	var pbounds: Variant = _plan.get("phase_bounds", Schema.DEFAULT_PHASE_BOUNDS)
	var pk: Array = Schema.PHASE_KEYS
	for i in _stage_btns.size():
		var sb: Button = _stage_btns[i]
		sb.visible = show_stage
		_place_btn(sb, Rect2(16.0 + i * 158.0, 50.0, 150.0, 32.0))
		var key := str(pk[i])
		var label := str(Schema.PHASE_LABELS[key])
		var rounds := Schema.phase_rounds_text(pbounds, key)
		sb.text = "%s · %s" % [label, rounds]
		sb.tooltip_text = "查看%s（%s）" % [label, rounds]
		sb.queue_redraw()
		if sb is Holo.HoloBtn:
			(sb as Holo.HoloBtn).set_selected(i == _stage_idx)

	_rebuild_hotspots()
	queue_redraw()


# ───────────────────────── 数据辅助：印量 / 已拥有 / 关注 / 装备拆行 ─────────────────────────

func _stock_text(sid: String) -> String:
	if host_hud != null and is_instance_valid(host_hud):
		var bar_v: Variant = host_hud.get("_bar")
		if bar_v != null:
			return str(bar_v.display_text(Schema.KIND_SHIP, sid, game.get("_match") if game != null and is_instance_valid(game) else null))
	return ""


func _owned_set() -> Dictionary:
	var owned := {}
	if game != null and is_instance_valid(game):
		var uv: Variant = game.get("_units")
		if uv is Array:
			for u_v in (uv as Array):
				if u_v is Dictionary:
					var sid := str((u_v as Dictionary).get("id", ""))
					if host_hud != null and host_hud.has_method(&"_resolve_ship_id"):
						sid = str(host_hud.call(&"_resolve_ship_id", sid))
					if not sid.is_empty():
						owned[sid] = true
	# 手牌里的舰船也算已拥有
	if game != null and is_instance_valid(game):
		var hv: Variant = game.get("_hand")
		if hv is Array:
			for h_v in (hv as Array):
				if h_v is Dictionary:
					var sid2 := str((h_v as Dictionary).get("id", ""))
					if host_hud != null and host_hud.has_method(&"_resolve_ship_id"):
						sid2 = str(host_hud.call(&"_resolve_ship_id", sid2))
					if not sid2.is_empty():
						owned[sid2] = true
	return owned


func _followed_set() -> Dictionary:
	var out := {}
	if host_hud != null and is_instance_valid(host_hud):
		var bar_v: Variant = host_hud.get("_bar")
		if bar_v != null:
			for e_v in bar_v.entries():
				if e_v is Dictionary:
					var e: Dictionary = e_v
					if str(e.get("kind", "")) == Schema.KIND_SHIP:
						out[str(e.get("id", ""))] = true
	return out


func _phase_dict(idx: int) -> Dictionary:
	var pv: Variant = _plan.get("phases", [])
	if pv is Array and idx >= 0 and idx < (pv as Array).size() and (pv as Array)[idx] is Dictionary:
		return (pv as Array)[idx]
	return {}


func _board_entries(idx: int) -> Array:
	var out: Array = []
	var ph := _phase_dict(idx)
	for item_v in ph.get("board", []):
		if item_v is Dictionary:
			var sid := str((item_v as Dictionary).get("ship", ""))
			if not sid.is_empty():
				out.append({"ship": sid, "row": int((item_v as Dictionary).get("row", 7)), "col": int((item_v as Dictionary).get("col", 5))})
	return out


func _bench_ships(idx: int) -> Array:
	var out: Array = []
	var ph := _phase_dict(idx)
	for sid_v in ph.get("bench", []):
		var sid := str(sid_v)
		if not sid.is_empty() and ShipTable.find_row(sid).size() > 0:
			out.append(sid)
	return out


var _equip_name_to_id: Dictionary = {}


func _equip_id_by_name(nm: String) -> String:
	if _equip_name_to_id.is_empty():
		for row_v in EquipTable.all():
			if row_v is Dictionary:
				_equip_name_to_id[str((row_v as Dictionary).get("name", ""))] = str((row_v as Dictionary).get("id", ""))
	if _equip_name_to_id.has(nm):
		return str(_equip_name_to_id[nm])
	# 容忍文案末尾括号注释或少量后缀差异
	for k in _equip_name_to_id.keys():
		if str(k).length() >= 4 and (nm.begins_with(str(k)) or str(k).begins_with(nm)):
			return str(_equip_name_to_id[k])
	return ""


var _ship_name_to_id: Dictionary = {}


func _ship_id_lookup(nm: String) -> String:
	if _ship_name_to_id.is_empty():
		for rv in ShipTable.rows_as_dicts():
			_ship_name_to_id[str(rv.get("name", ""))] = str(rv.get("id", ""))
	if _ship_name_to_id.has(nm):
		return str(_ship_name_to_id[nm])
	for k in _ship_name_to_id.keys():
		var s := str(k)
		if (s.begins_with(nm) or nm.begins_with(s)) and not s.is_empty():
			return str(_ship_name_to_id[k])
	return ""


## 将 plan.thoughts.equip（形如「暴君级：A、B、C；先驱者级：D、E、F。」）拆成逐舰三档对照行
func _build_equip_rows() -> Array:
	var rows: Array = []
	var plan_eq: Array = []
	for e_v in _plan.get("equips", []):
		var eid := str(e_v)
		if not EquipTable.find(eid).is_empty() and not plan_eq.has(eid):
			plan_eq.append(eid)

	var text := str((_plan.get("thoughts", {}) as Dictionary).get("equip", "")) if _plan.get("thoughts") is Dictionary else ""
	text = text.strip_edges().replace("。", "").replace("\n", "；")
	var seen_ships := {}
	if not text.is_empty():
		for seg_raw in text.split("；"):
			var seg := seg_raw.strip_edges()
			if seg.is_empty():
				continue
			var sep_idx := seg.find("：")
			if sep_idx < 0:
				sep_idx = seg.find(":")
			if sep_idx <= 0:
				continue
			var sname := seg.substr(0, sep_idx).strip_edges()
			var sid := _ship_id_lookup(sname)
			if sid.is_empty() or seen_ships.has(sid):
				continue
			seen_ships[sid] = true
			var core: Array = []
			var list_part := seg.substr(sep_idx + 1).strip_edges()
			for nm_raw in list_part.split("、"):
				var eid := _equip_id_by_name(nm_raw.strip_edges())
				if not eid.is_empty() and not core.has(eid) and core.size() < 3:
					core.append(eid)
			if core.is_empty():
				continue
			# 次选：构成 equips 里未出现在本舰首选中的牌
			var sub: Array = []
			for eid2 in plan_eq:
				if not core.has(eid2) and not sub.has(eid2) and sub.size() < 3:
					sub.append(eid2)
			# 备选：首选装备对应的锻造散件（forge_from）
			var basics: Array = []
			for cid in core:
				var er: Dictionary = EquipTable.find(cid)
				for bf_v in er.get("forge_from", []):
					var bf := str(bf_v)
					if not EquipTable.find(bf).is_empty() and not basics.has(bf) and basics.size() < 3:
						basics.append(bf)
			rows.append({"sid": sid, "core": core, "sub": sub, "basic": basics})

	# 兜底：无文本拆解时把 plan.equips 作为一行展示
	if rows.is_empty() and not plan_eq.is_empty():
		var basics2: Array = []
		for cid2 in plan_eq:
			var er2: Dictionary = EquipTable.find(cid2)
			for bf2 in er2.get("forge_from", []):
				var b2 := str(bf2)
				if not basics2.has(b2) and basics2.size() < 3:
					basics2.append(b2)
		var cover_sid := str(_plan.get("cover", ""))
		rows.append({"sid": cover_sid if ShipTable.find_row(cover_sid).size() > 0 else "", "core": plan_eq.slice(0, 3), "sub": plan_eq.slice(3, 6) if plan_eq.size() > 3 else [], "basic": basics2})
	return rows


# ───────────────────────── 热区按钮（悬停 tooltip + 点击查看详情） ─────────────────────────

func _clear_hotspots() -> void:
	for b in _hotspots:
		if is_instance_valid(b):
			remove_child(b)
			b.queue_free()
	_hotspots.clear()


func _hotspot(r: Rect2, key: String, tip: String, cb: Callable) -> void:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.tooltip_text = tip
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, empty)
	b.position = r.position
	b.size = r.size
	b.mouse_entered.connect(func() -> void:
		_hover_key = key
		queue_redraw()
	)
	b.mouse_exited.connect(func() -> void:
		if _hover_key == key:
			_hover_key = ""
		queue_redraw()
	)
	if cb.is_valid():
		b.pressed.connect(cb)
	add_child(b)
	_hotspots.append(b)


func _rebuild_hotspots() -> void:
	_clear_hotspots()
	if not visible:
		return
	if _tab == 0:
		var owned := _owned_set()
		var followed := _followed_set()
		for item in _board_entries(_stage_idx):
			var r := _cell_rect(int(item["row"]), int(item["col"]))
			var sid := str(item["ship"])
			var extra := ""
			if owned.has(sid):
				extra += "  [已拥有]"
			if followed.has(sid):
				extra += "  [已关注]"
			var tip := U.ship_tip(sid) + "\n剩余/总印量：" + _stock_text(sid) + extra + "\n点击查看舰船详情"
			_hotspot(r, "ship_" + sid, tip, _open_ship_detail.bind(sid))
		for i in mini(6, _bench_ships(_stage_idx).size()):
			var sid2 := str(_bench_ships(_stage_idx)[i])
			var br := Rect2(642.0 + (i % 2) * 86.0, 124.0 + int(i / 2) * 70.0, 80.0, 62.0)
			_hotspot(br, "bench_" + sid2, U.ship_tip(sid2) + "\n备选舰 · 剩余/总印量：" + _stock_text(sid2) + "\n点击查看舰船详情", _open_ship_detail.bind(sid2))
	elif _tab == 1:
		for ri in mini(3, _equip_rows.size()):
			var row: Dictionary = _equip_rows[ri]
			var y := 84.0 + ri * 84.0
			var sid_r := str(row.get("sid", ""))
			if not sid_r.is_empty():
				_hotspot(Rect2(16.0, y, 168.0, 76.0), "eqship_" + sid_r, U.ship_tip(sid_r) + "\n点击查看舰船详情", _open_ship_detail.bind(sid_r))
			var cols: Array = [row.get("core", []), row.get("sub", []), row.get("basic", [])]
			for ci in 3:
				var arr: Array = cols[ci]
				for j in mini(3, arr.size()):
					var eid := str(arr[j])
					_hotspot(Rect2(194.0 + ci * 208.0 + j * 64.0, y + 2.0, 60.0, 72.0), "eq_" + eid + "_%d_%d" % [ri, j], _equip_tip(eid), _on_equip_clicked.bind(eid))
	elif _tab == 2:
		var supports_v: Variant = _plan.get("supports", [])
		if supports_v is Array:
			for i in mini(4, (supports_v as Array).size()):
				var sid_s := str((supports_v as Array)[i])
				var sr: Dictionary = SupportTable.find(sid_s)
				var r_s := Rect2(16.0 + (i % 2) * 198.0, 268.0 + int(i / 2) * 60.0, 190.0, 50.0)
				_hotspot(r_s, "sp_" + sid_s, "%s\n%s" % [str(sr.get("name", sid_s)), str(sr.get("desc", sr.get("text", "")))], _open_support_detail.bind(sid_s))
		var effects_v: Variant = _plan.get("effects", [])
		if effects_v is Array:
			for i2 in mini(4, (effects_v as Array).size()):
				var fid := str((effects_v as Array)[i2])
				var er: Dictionary = EffectTable.find(fid)
				var r_e := Rect2(424.0 + (i2 % 2) * 198.0, 268.0 + int(i2 / 2) * 60.0, 190.0, 50.0)
				_hotspot(r_e, "fx_" + fid, "%s\n%s" % [str(er.get("name", fid)), str(er.get("text", ""))], _open_effect_detail.bind(fid))


func _open_ship_detail(sid: String) -> void:
	if host_hud != null and is_instance_valid(host_hud):
		host_hud.call(&"_open_detail", Schema.KIND_SHIP, sid)


func _open_support_detail(sid: String) -> void:
	if host_hud != null and is_instance_valid(host_hud):
		host_hud.call(&"_open_detail", Schema.KIND_SUPPORT, sid)


func _open_effect_detail(fid: String) -> void:
	if host_hud != null and is_instance_valid(host_hud):
		host_hud.call(&"_open_detail", Schema.KIND_EFFECT, fid)


func _on_equip_clicked(eid: String) -> void:
	_sel_equip_id = eid
	queue_redraw()


func _equip_tip(eid: String) -> String:
	var row: Dictionary = EquipTable.find(eid)
	if row.is_empty():
		return ""
	var s := "%s（品质 %d · %s）\n%s" % [str(row.get("name", eid)), int(row.get("quality", 1)), str(row.get("category", "")), str(row.get("desc", ""))]
	if str(row.get("restrict", "")) != "":
		s += "\n限制：" + str(row.get("restrict"))
	var froms: Array = []
	for bf_v in row.get("forge_from", []):
		var br: Dictionary = EquipTable.find(str(bf_v))
		if not br.is_empty():
			froms.append(str(br.get("name", "")))
	if not froms.is_empty():
		s += "\n锻造散件：" + " + ".join(froms)
	s += "\n（点击在下方固定显示此说明）"
	return s


# ───────────────────────── 绘制 ─────────────────────────

func _cell_rect(r: int, c: int) -> Rect2:
	var lx := float(c - Schema.BOARD_COL_MIN)
	var ly := float(r - Schema.BOARD_ROW_MIN)
	return Rect2(BOARD_ORIGIN.x + lx * (BOARD_CELL.x + BOARD_GAP), BOARD_ORIGIN.y + ly * (BOARD_CELL.y + BOARD_GAP), BOARD_CELL.x, BOARD_CELL.y)


func _fit_rect(tex: Texture2D, area: Rect2) -> Rect2:
	if tex == null or tex.get_size().x <= 0.0:
		return Rect2()
	var ts := tex.get_size()
	var k := minf(area.size.x / ts.x, area.size.y / ts.y)
	var sz := ts * k
	return Rect2(area.position + (area.size - sz) * 0.5, sz)


func _panel_box(r: Rect2, fill: Color, edge: Color, cut := 6.0) -> void:
	var poly := Surface.chamfer_path(r, cut)
	draw_colored_polygon(poly, fill)
	var loop := poly.duplicate()
	loop.append(poly[0])
	draw_polyline(loop, edge, 1.0, true)


func _txt(pos: Vector2, text: String, px: int, col: Color, bold := false, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string(BOLD if bold else REGULAR, pos, text, align, w, px, col)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	# 半透明切角玻璃外壳（能看见下方战场，但不全屏压暗）
	var poly := Surface.chamfer_path(r, 12.0)
	draw_colored_polygon(poly, Color(0.012, 0.028, 0.05, 0.90))
	var loop := poly.duplicate()
	loop.append(poly[0])
	draw_polyline(loop, Color(ACCENT, 0.72), 1.3, true)
	Surface.holo_light_pipe(self, Rect2(18.0, 0.0, 160.0, 2.0), ACCENT)
	Surface.holo_brackets(self, Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color(ACCENT, 0.7), 11.0, false, 1.2)

	# 顶栏文字
	_txt(Vector2(16.0, 30.0), "阵容", 16, ACCENT, true)
	var pname := str(_plan.get("name", "")) if not _plan.is_empty() else "未启用目标构成"
	_txt(Vector2(64.0, 31.0), U.fit_text(pname, 18, 340.0, true), 18, ICE_WHITE if not _plan.is_empty() else DIM, true)
	if game != null and is_instance_valid(game):
		_txt(Vector2(size.x - 410.0, 29.0), "第 %d 回合" % int(game.get("_round") if game.get("_round") != null else 1), 12, DIM, false, HORIZONTAL_ALIGNMENT_LEFT)

	# 底部分隔线与快捷键提示
	draw_line(Vector2(14.0, size.y - 56.0), Vector2(size.x - 14.0, size.y - 56.0), Color(ACCENT, 0.24), 1.0)

	if _plan.is_empty():
		_txt(Vector2(0.0, 210.0), "当前还没有启用的目标构成", 18, ICE_WHITE, true, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_txt(Vector2(0.0, 244.0), "备战阶段点击右上「选择构成」挑一套阵容即可", 13, DIM, false, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		return

	match _tab:
		0:
			_draw_formation_tab()
		1:
			_draw_equip_tab()
		2:
			_draw_note_tab()


func _draw_ship_card(r: Rect2, sid: String, owned: Dictionary, followed: Dictionary, stock_fs := 10) -> void:
	var tc := U.ship_tier_color(sid)
	var poly := Surface.chamfer_path(r, 4.0)
	draw_colored_polygon(poly, Color(0.018, 0.042, 0.072, 0.97))
	draw_colored_polygon(poly, Color(tc.r, tc.g, tc.b, 0.10))
	var loop := poly.duplicate()
	loop.append(poly[0])
	draw_polyline(loop, Color(tc, 0.92), 1.2, true)
	# 立绘
	var art_r := Rect2(r.position.x + 3.0, r.position.y + 2.0, r.size.x - 6.0, r.size.y - 19.0)
	U.draw_ship_fit(self, sid, art_r)
	# 左上角阶标
	var t := U.ship_tier(sid)
	if t > 0 and r.size.x >= 36.0:
		draw_rect(Rect2(r.position.x + 1.5, r.position.y + 1.5, 13.0, 13.0), Color(0.01, 0.02, 0.035, 0.92), true)
		_txt(Vector2(r.position.x + 1.5, r.position.y + 11.5), str(t), 9, tc, true, HORIZONTAL_ALIGNMENT_CENTER, 13.0)
	# 右上关注星
	if followed.has(sid):
		_txt(Vector2(r.end.x - 15.0, r.position.y + 12.0), "★", 10, AMBER, true, HORIZONTAL_ALIGNMENT_CENTER, 14.0)
	# 底部印量条
	var sr := Rect2(r.position.x + 1.0, r.end.y - 15.0, r.size.x - 2.0, 14.0)
	draw_rect(sr, Color(0.008, 0.018, 0.032, 0.94), true)
	var st := _stock_text(sid)
	var depleted := st.begins_with("0/")
	_txt(Vector2(sr.position.x, sr.position.y + stock_fs + 1.0), st, stock_fs, Color("f08a80") if depleted else ICE_WHITE, true, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x)
	# 已拥有亮绿下沿
	if owned.has(sid):
		draw_rect(Rect2(r.position.x + 3.0, r.position.y - 1.5, r.size.x - 6.0, 2.5), Color("72d6b0"), true)


func _draw_formation_tab() -> void:
	# 棋盘网格
	for rr in range(Schema.BOARD_ROW_MIN, Schema.BOARD_ROW_MAX + 1):
		for cc in range(Schema.BOARD_COL_MIN, Schema.BOARD_COL_MAX + 1):
			var cr := _cell_rect(rr, cc)
			var bg := Color(0.024, 0.055, 0.09, 0.72) if (rr == 7 or rr == 8) else Color(0.018, 0.044, 0.074, 0.72)
			draw_rect(cr, bg, true)
			draw_rect(cr, Color(ACCENT, 0.14), false, 1.0)
	# 前排/后排标签
	_txt(Vector2(0.0, BOARD_ORIGIN.y + BOARD_CELL.y * 1.4), "前排", 11, DIM)
	_txt(Vector2(0.0, BOARD_ORIGIN.y + BOARD_CELL.y * 3.65), "后排", 11, DIM)
	# 前/后排分界虚线
	var split_y := BOARD_ORIGIN.y + 2.0 * (BOARD_CELL.y + BOARD_GAP) - BOARD_GAP * 0.5
	var x := BOARD_ORIGIN.x
	var x_end := BOARD_ORIGIN.x + 11.0 * BOARD_CELL.x + 10.0 * BOARD_GAP
	while x < x_end:
		draw_line(Vector2(x, split_y), Vector2(minf(x + 6.0, x_end), split_y), Color(ACCENT, 0.3), 1.0)
		x += 11.0

	var owned := _owned_set()
	var followed := _followed_set()
	for item in _board_entries(_stage_idx):
		_draw_ship_card(_cell_rect(int(item["row"]), int(item["col"])), str(item["ship"]), owned, followed, 10)

	# 底部图例与本阶段要点速览
	var by := BOARD_ORIGIN.y + 4.0 * BOARD_CELL.y + 3.0 * BOARD_GAP
	_txt(Vector2(42.0, by + 18.0), "左上=阶数  底栏=剩余/总印量  ★=关注  绿顶线=已拥有", 10, DIM)
	var pnote := str(_phase_dict(_stage_idx).get("note", "")).strip_edges()
	if not pnote.is_empty():
		_txt(Vector2(42.0, by + 40.0), U.fit_text("要点：" + pnote, 11, 560.0), 11, ICE_WHITE)

	# 右侧独立备选栏
	draw_line(Vector2(626.0, 92.0), Vector2(626.0, size.y - 64.0), Color(ACCENT, 0.26), 1.0)
	_txt(Vector2(642.0, 114.0), "备选", 14, ACCENT, true)
	var bench := _bench_ships(_stage_idx)
	_txt(Vector2(676.0, 114.0), "%d 艘" % bench.size(), 11, DIM)
	if bench.is_empty():
		_txt(Vector2(642.0, 152.0), "本阶段无备选", 12, MUTED)
	else:
		for i in mini(6, bench.size()):
			var br := Rect2(642.0 + (i % 2) * 86.0, 124.0 + int(i / 2) * 70.0, 80.0, 62.0)
			_draw_ship_card(br, str(bench[i]), owned, followed, 10)
	_txt(Vector2(642.0, size.y - 74.0), "缺舰时优先补备选", 10, MUTED)


func _draw_equip_tab() -> void:
	# 列头
	_txt(Vector2(16.0, 72.0), "舰船 / 定位", 12, DIM, true)
	_txt(Vector2(194.0, 72.0), "首选（核心三件）", 13, AMBER, true)
	_txt(Vector2(402.0, 72.0), "次选（构成内调配）", 13, ACCENT, true)
	_txt(Vector2(610.0, 72.0), "备选（锻造散件）", 13, Color("b8c8d4"), true)

	if _equip_rows.is_empty():
		_txt(Vector2(16.0, 130.0), "本构成未填写推荐装备", 14, DIM)
		return

	var cover_sid := str(_plan.get("cover", ""))
	for ri in mini(3, _equip_rows.size()):
		var row: Dictionary = _equip_rows[ri]
		var y := 84.0 + ri * 84.0
		# 行底板
		_panel_box(Rect2(16.0, y, 792.0, 76.0), Color(0.024, 0.052, 0.088, 0.88), Color(ACCENT, 0.22), 6.0)
		# 舰名列
		var sid := str(row.get("sid", ""))
		if not sid.is_empty():
			U.draw_ship_fit(self, sid, Rect2(22.0, y + 10.0, 46.0, 38.0))
			var nm := U.fit_text(U.ship_name(sid), 13, 98.0, true)
			_txt(Vector2(72.0, y + 30.0), nm, 13, ICE_WHITE, true)
		else:
			_txt(Vector2(26.0, y + 30.0), "通用装备", 13, ICE_WHITE, true)
		var tag := "核心输出" if ri == 0 else "副核心/前排"
		if sid == cover_sid and ri == 0:
			tag = "封面主核"
		_txt(Vector2(72.0, y + 52.0), tag, 10, AMBER if ri == 0 else DIM)


		var cols: Array = [row.get("core", []), row.get("sub", []), row.get("basic", [])]
		for ci in 3:
			var arr: Array = cols[ci]
			var cx := 194.0 + ci * 208.0
			for j in 3:
				var sr := Rect2(cx + j * 64.0, y + 2.0, 60.0, 72.0)
				if j < arr.size():
					var eid := str(arr[j])
					var er: Dictionary = EquipTable.find(eid)
					var q := int(er.get("quality", 1))
					var qc := Color("9cb4c8") if q <= 1 else (Color("d4b472") if q == 2 else (Color("62b09e") if q == 3 else Color("d38089")))
					if ci == 0:
						qc = qc.lerp(AMBER, 0.25)
					var hov := _hover_key.begins_with("eq_" + eid)
					_panel_box(sr, Color(0.03, 0.07, 0.11, 0.96) if not hov else Color(0.06, 0.13, 0.2, 0.98), Color(qc, 0.85 if not hov else 1.0), 4.0)
					var tex := HARDWARE.equip_texture(er)
					if tex == null:
						tex = HARDWARE.display_texture(HARDWARE.equip_texture(er))
					draw_texture_rect(tex, _fit_rect(tex, Rect2(sr.position.x + 5.0, sr.position.y + 4.0, sr.size.x - 10.0, 42.0)), false)
					var enm := U.fit_text(str(er.get("name", eid)), 10, sr.size.x - 4.0)
					_txt(Vector2(sr.position.x + 2.0, sr.end.y - 8.0), enm, 10, ICE_WHITE, false, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x - 4.0)
				else:
					draw_rect(sr, Color(ACCENT, 0.05), true)
					_txt(Vector2(sr.position.x, sr.position.y + 40.0), "—", 11, Color(MUTED, 0.5), false, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x)

	# 底部选中装备说明栏
	var box := Rect2(16.0, size.y - 102.0, 798.0, 42.0)
	_panel_box(box, Color(0.03, 0.07, 0.11, 0.95), Color(AMBER, 0.4), 5.0)
	draw_rect(Rect2(box.position.x, box.position.y + 4.0, 3.0, box.size.y - 8.0), AMBER, true)
	var er_sel: Dictionary = EquipTable.find(_sel_equip_id)
	if not er_sel.is_empty():
		_txt(Vector2(box.position.x + 12.0, box.position.y + 17.0), str(er_sel.get("name", "")), 12, AMBER, true)
		var desc := str(er_sel.get("desc", ""))
		_txt(Vector2(box.position.x + 12.0, box.position.y + 34.0), U.fit_text(desc, 11, box.size.x - 24.0), 11, ICE_WHITE)
	else:
		_txt(Vector2(box.position.x + 12.0, box.position.y + 26.0), "点击上方任意装备图标，在这里查看完整属性说明。", 12, DIM)


func _draw_note_tab() -> void:
	var ph := _phase_dict(_stage_idx)
	var key := str(Schema.PHASE_KEYS[_stage_idx])
	var pbounds: Variant = _plan.get("phase_bounds", Schema.DEFAULT_PHASE_BOUNDS)
	var label := str(ph.get("label", str(Schema.PHASE_LABELS[key])))
	var rounds := str(ph.get("rounds", Schema.phase_rounds_text(pbounds, key)))

	var box := Rect2(16.0, 94.0, 798.0, 148.0)
	_panel_box(box, Color(0.026, 0.06, 0.095, 0.90), Color(ACCENT, 0.32), 7.0)
	draw_rect(Rect2(box.position.x, box.position.y + 10.0, 3.5, box.size.y - 20.0), ACCENT, true)
	_txt(Vector2(30.0, box.position.y + 25.0), "%s · 运营要点（%s）" % [label, rounds], 15, ACCENT, true)
	var note := str(ph.get("note", "")).strip_edges()
	var lines := _wrap_text(note if not note.is_empty() else "本阶段暂无运营说明。", 14, box.size.x - 32.0, 3)
	for i in lines.size():
		_txt(Vector2(30.0, box.position.y + 54.0 + i * 25.0), str(lines[i]), 14, ICE_WHITE)

	# 下方双栏：支援牌 / 效应牌（真实贴图，点击弹单牌详情）
	_txt(Vector2(16.0, 254.0), "推荐支援牌（点击查看详情）", 13, ICE_WHITE, true)
	_txt(Vector2(424.0, 254.0), "推荐效应牌（点击查看详情）", 13, ICE_WHITE, true)

	var supports_v: Variant = _plan.get("supports", [])
	if supports_v is Array:
		for i in mini(4, (supports_v as Array).size()):
			var sid := str((supports_v as Array)[i])
			var sr: Dictionary = SupportTable.find(sid)
			var cr := Rect2(16.0 + (i % 2) * 198.0, 268.0 + int(i / 2) * 60.0, 190.0, 50.0)
			_draw_card_chip(cr, HARDWARE.display_texture(HARDWARE.support_texture(sr)), str(sr.get("name", sid)), "支援牌", AMBER if int(sr.get("quality", 1)) >= 3 else ACCENT)
	else:
		_txt(Vector2(16.0, 290.0), "无", 12, DIM)

	var effects_v: Variant = _plan.get("effects", [])
	if effects_v is Array:
		for i2 in mini(4, (effects_v as Array).size()):
			var fid := str((effects_v as Array)[i2])
			var er: Dictionary = EffectTable.find(fid)
			var cr2 := Rect2(424.0 + (i2 % 2) * 198.0, 268.0 + int(i2 / 2) * 60.0, 190.0, 50.0)
			_draw_card_chip(cr2, HARDWARE.tactic_texture(er), str(er.get("name", fid)), "T%s 效应牌" % str(er.get("tier", 1)), AMBER)
	else:
		_txt(Vector2(424.0, 290.0), "无", 12, DIM)


func _draw_card_chip(r: Rect2, tex: Texture2D, nm: String, sub: String, col: Color) -> void:
	_panel_box(r, Color(0.028, 0.062, 0.10, 0.92), Color(col, 0.42), 5.0)
	if tex != null:
		draw_texture_rect(tex, _fit_rect(tex, Rect2(r.position.x + 7.0, r.position.y + 7.0, 36.0, r.size.y - 14.0)), false)
	_txt(Vector2(r.position.x + 50.0, r.position.y + 23.0), U.fit_text(nm, 13, r.size.x - 58.0, true), 13, ICE_WHITE, true)
	_txt(Vector2(r.position.x + 50.0, r.position.y + 40.0), sub, 10, col)


func _wrap_text(text: String, px: int, max_w: float, max_lines: int) -> Array:
	var out: Array = []
	var cur := ""
	for i in text.length():
		var ch := text.substr(i, 1)
		if REGULAR.get_string_size(cur + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > max_w:
			out.append(cur)
			cur = ch
			if out.size() >= max_lines:
				break
		else:
			cur += ch
	if out.size() < max_lines and not cur.is_empty():
		out.append(cur)
	return out
