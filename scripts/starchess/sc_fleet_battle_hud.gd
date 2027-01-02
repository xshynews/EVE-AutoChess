extends "res://scripts/starchess/sc_surface.gd"

## 星舰万象棋 · 局内「舰队构成」HUD（P4）
##
## [职责]
##   1) 左上角「舰队构成」入口 + 目标追踪条（构成名 + 上阵舰收集进度 n/m）；
##      整备期点击入口 → 打开构成页（限定本局指挥官），应用构成后按新 follows 重建关注栏。
##   2) 提醒动效 overlay：商店舰船牌 / 商店效应牌 / 支援牌三选一命中推荐即亮
##      「亮白冷色外框 + 约每 1.8 秒一次向外扩散 15–20px / 约 0.12s 淡出的细光环」；
##      不加卡底标签、不位移不缩放、不挡点击；只本机显示、不写联机同步包。
##   3) 右下关注栏：方形头像 ≤3（新左旧右，满 3 顶最右）；舰船头像下显示 剩余/总印量，
##      余量 0 置灰；效应牌 / 支援牌只画头像；空隐藏；点击头像打开本牌详情。
##   4) 牌详情底部「剩余印量 + ★ 关注」：
##      - 舰船固定页（inspector 的 _pinned）下沿挂一条关注条（直接读 pool，实时刷新）；
##      - 效应牌 / 支援牌 / 关注头像点击 → 本 HUD 的详情弹窗（同样带印量行与星标按钮）；
##      - 右键商店牌或支援三选一牌也可打开详情弹窗（不改左键买卖/选牌逻辑）。
##
## [WHY] 不写 class_name / autoload；调用方 preload 本路径。只读 active_plan 与 match.pool，
##       不写本地存档、不改商店买卖逻辑、不改联机同步包。

const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
const Store := preload("res://scripts/starchess/sc_fleet_plans_store.gd")
const FollowBar := preload("res://scripts/starchess/sc_follow_bar.gd")
const ShipTable := preload("res://scripts/data/eve_ship_table.gd")
const SupportTable := preload("res://scripts/data/sc_support_table.gd")
const EffectTable := preload("res://scripts/data/sc_effect_card_table.gd")
const HARDWARE := preload("res://scripts/starchess/sc_hardware_icons.gd")
const META := preload("res://scripts/starchess/sc_card_meta_view.gd")
const SHOP_CARD := preload("res://scripts/starchess/sc_shop_card.gd")
const SHIP_ART := preload("res://scripts/visual/eve_ship_art.gd")
const FLEET_PAGE_SCRIPT := preload("res://scripts/starchess/sc_fleet_page.gd")
const QUICK_BOARD := preload("res://scripts/starchess/sc_fleet_quick_board.gd")
const HUD := preload("res://scripts/starchess/sc_instruments.gd")

# 左上入口与追踪条放在 y=80..114：避开开发调参条（y≤72）与轨道侧栏 RAIL（y=118 起）
const ENTRY_RECT := Rect2(24, 80, 46, 64)
const QB_TOGGLE_RECT := Rect2(1868, 796, 44, 64)
const TRACKER_RECT := Rect2(80, 95, 196, 34)


func _entry_visual_rect() -> Rect2:
	var k := mobile_ui_k()
	if k <= 1.001:
		return ENTRY_RECT
	return Rect2(ENTRY_RECT.position, ENTRY_RECT.size * k)


func _qb_visual_rect() -> Rect2:
	var k := mobile_ui_k()
	if k <= 1.001:
		return QB_TOGGLE_RECT
	var s := QB_TOGGLE_RECT.size * k
	# 手机横屏：阵容入口收到右上角（暂停/设置下方），不和右下开战/能量球挤在一起。
	return Rect2(QB_TOGGLE_RECT.end.x - s.x, 116.0, s.x, s.y)


func _tracker_visual_rect() -> Rect2:
	var k := mobile_ui_k()
	if k <= 1.001:
		return TRACKER_RECT
	var e := _entry_visual_rect()
	var s := TRACKER_RECT.size * k
	return Rect2(e.end.x + 10.0 * k, TRACKER_RECT.position.y, s.x, s.y)
const RING_PERIOD := 1.8
const RING_SEC := 0.12
const RING_GROW := 18.0

const AVATAR_SIDE := 52.0
const AVATAR_GAP := 10.0
const AVATAR_RIGHT := 1898.0
const AVATAR_TOP := 872.0

const POPUP_RECT := Rect2(700, 250, 520, 360)
const TOGGLE_SIZE := Vector2(124.0, 34.0)
const PINNED_H := 44.0
const PINNED_TOGGLE_W := 116.0

var game: Variant = null
var _store: RefCounted = null
var _bar: RefCounted = null
var _plan: Dictionary = {}
var _commander_id: String = ""

var _ship_targets: Array[String] = []
var _target_ships: Dictionary = {}
var _target_effects: Dictionary = {}
var _target_supports: Dictionary = {}

var _clock := 0.0
var _entry_btn: Button
var _qb_btn: Button
var _status_layer := preload("res://scripts/starchess/sc_surface.gd").new()
var _quick_board: Control
var _qb_open := false
var _avatar_btns: Array[Button] = []
var _click_catcher: Control
var _page: Control = null

var _detail: Dictionary = {}
var _detail_open := false
var _detail_toggle_rect := Rect2()

var _pinned_strip_visible := false
var _pinned_strip_rect := Rect2()
var _pinned_toggle_rect := Rect2()
var _pinned_ship := ""

var _flash := ""
var _flash_until := 0.0
var _active_key := ""
var _reminder_layer: Control = null


class ReminderLayer extends Control:
	## 独立子层：支援三选一 / 锻造时轨道 UI 的 z_index 较高且有整屏压暗，
	## 提醒外框与扩散光环画在这一层并临时抬高 z，才不会被压暗盖掉。
	var host_hud: Variant = null

	func _draw() -> void:
		if host_hud != null and is_instance_valid(host_hud):
			host_hud._draw_reminders(self)


func _init() -> void:
	super()
	size = BASE
	setup_tips()
	mouse_filter = MOUSE_FILTER_IGNORE
	_click_catcher = Control.new()
	_click_catcher.name = "ClickCatcher"
	_click_catcher.mouse_filter = MOUSE_FILTER_STOP
	_click_catcher.visible = false
	_click_catcher.gui_input.connect(_on_catcher_input)
	add_child(_click_catcher)
	var layer := ReminderLayer.new()
	layer.name = "ReminderLayer"
	layer.host_hud = self
	layer.mouse_filter = MOUSE_FILTER_IGNORE
	layer.position = Vector2.ZERO
	layer.size = BASE
	add_child(layer)
	_reminder_layer = layer
	_status_layer.name = "FleetStatus"
	_status_layer.mouse_filter = MOUSE_FILTER_IGNORE
	_status_layer.size = BASE
	_status_layer.z_index = 15
	_status_layer.draw.connect(_draw_status)
	add_child(_status_layer)
	_entry_btn = _make_hot_button("FleetEntry", _entry_visual_rect(), "查看当前阵容（阵型 / 装备 / 运营） · 快捷键 Shift+Z", toggle_quick_board)
	_qb_btn = _make_hot_button("QuickBoardToggle", _qb_visual_rect(), "查看当前阵容（阵型 / 装备 / 运营） · 快捷键 Shift+Z", toggle_quick_board)
	_quick_board = QUICK_BOARD.new()
	_quick_board.name = "FleetQuickBoard"
	_quick_board.position = Vector2(790, 402)
	_quick_board.size = Vector2(830, 452)
	_quick_board.z_index = 2
	_quick_board.visible = false
	add_child(_quick_board)
	for i in FollowBar.MAX_ITEMS:
		var b := _make_hot_button("Follow%d" % i, Rect2(0, 0, 10, 10), "查看详情", _on_avatar_pressed.bind(i))
		b.visible = false
		_avatar_btns.append(b)


func _make_hot_button(node_name: String, rect: Rect2, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = tip
	b.accessibility_name = tip
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, empty)
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(cb)
	add_child(b)
	return b


func _ready() -> void:
	get_viewport().size_changed.connect(_fit_click_catcher, CONNECT_DEFERRED)


func _fit_click_catcher() -> void:
	if _detail_open:
		var bounds := sky_bounds()
		_click_catcher.position = bounds.position
		_click_catcher.size = bounds.size


## 由对局脚本在 _ready 中调用（挂到 _canvas 之后）。
func setup(battle: Variant) -> void:
	game = battle
	_quick_board.setup(self)
	if _store == null:
		_store = Store.new()
	if _bar == null:
		_bar = FollowBar.new()
	_commander_id = str(game.fleet_commander_id()) if game != null and game.has_method(&"fleet_commander_id") else ""
	_reload_active_plan()
	set_process(true)


# ───────────────────────── 构成 / 关注数据 ─────────────────────────

func _ref_key(ref: Dictionary) -> String:
	if ref.is_empty():
		return ""
	return str(ref.get("commander_id", "")) + "|" + str(ref.get("local_id", ""))


func _reload_active_plan() -> void:
	if _store == null:
		_store = Store.new()
	_store.reload()
	var plan := {}
	var key := ""
	if not _commander_id.is_empty():
		var ref: Dictionary = _store.get_active_ref()
		if str(ref.get("commander_id", "")) == _commander_id:
			key = _ref_key(ref)
			var active: Variant = _store.get_active_plan()
			if active is Dictionary and not (active as Dictionary).is_empty() \
					and str((active as Dictionary).get("commander_id", "")) == _commander_id:
				plan = (active as Dictionary).duplicate(true)
	_active_key = key
	_apply_plan(plan)


func _apply_plan(plan: Dictionary) -> void:
	_plan = plan.duplicate(true)
	_rebuild_targets()
	_load_follows()
	if _quick_board != null and is_instance_valid(_quick_board) and _quick_board.has_method(&"refresh_plan"):
		_quick_board.call(&"refresh_plan")


func _rebuild_targets() -> void:
	_ship_targets.clear()
	_target_ships.clear()
	_target_effects.clear()
	_target_supports.clear()
	var phases: Variant = _plan.get("phases", [])
	if phases is Array:
		for phase_v in phases:
			if not (phase_v is Dictionary):
				continue
			var phase: Dictionary = phase_v
			for item_v in phase.get("board", []):
				var raw := ""
				if item_v is Dictionary:
					raw = str((item_v as Dictionary).get("ship", ""))
				else:
					raw = str(item_v)
				_add_ship_target(raw)
			for b_v in phase.get("bench", []):
				_add_ship_target(str(b_v))
	var effects: Variant = _plan.get("effects", [])
	if effects is Array:
		for e_v in effects:
			var eid := str(e_v).strip_edges()
			if not eid.is_empty():
				_target_effects[eid] = true
	var supports: Variant = _plan.get("supports", [])
	if supports is Array:
		for s_v in supports:
			var sid := str(s_v).strip_edges()
			if not sid.is_empty():
				_target_supports[sid] = true


func _add_ship_target(raw: String) -> void:
	var sid := _resolve_ship_id(raw)
	if sid.is_empty() or _target_ships.has(sid):
		return
	_target_ships[sid] = true
	_ship_targets.append(sid)


func _resolve_ship_id(raw: String) -> String:
	var id := raw.strip_edges()
	if id.is_empty():
		return ""
	id = META.canonical_id(id)
	if Schema.is_valid_ship_id(id):
		return id
	var alt := id.replace("-", "_")
	if Schema.is_valid_ship_id(alt):
		return alt
	return ""


func _load_follows() -> void:
	if _bar == null:
		return
	var follows: Variant = _plan.get("follows", [])
	_bar.load_from_follows(follows if follows is Array else [])
	_update_avatar_buttons()


func _update_avatar_buttons() -> void:
	var count: int = int(_bar.size()) if _bar != null else 0
	for i in _avatar_btns.size():
		var b := _avatar_btns[i]
		if b == null or not is_instance_valid(b):
			continue
		if i < count:
			var r := _avatar_rect(i, count)
			b.position = r.position
			b.size = r.size
			b.visible = _hud_allowed()
		else:
			b.visible = false


func _avatar_rect(i: int, count: int) -> Rect2:
	var total := count * AVATAR_SIDE + maxi(0, count - 1) * AVATAR_GAP
	var x := AVATAR_RIGHT - total + i * (AVATAR_SIDE + AVATAR_GAP)
	return Rect2(x, AVATAR_TOP, AVATAR_SIDE, AVATAR_SIDE)


func _hud_allowed() -> bool:
	if game == null or not is_instance_valid(game):
		return false
	if is_instance_valid(_page) or bool(game.get("_match_ended")):
		return false
	if game.get("_desk") != null:
		return false
	return true


# ───────────────────────── 生命周期 ─────────────────────────

func _process(delta: float) -> void:
	_clock += delta
	# 对局 _ready 里 HUD 早于 _seats/commanders 构建，指挥官 id 首帧可能还没出来：拿到后补一次载入
	if game != null and is_instance_valid(game) and game.has_method(&"fleet_commander_id"):
		var cid := str(game.fleet_commander_id())
		if not cid.is_empty() and cid != _commander_id:
			_commander_id = cid
			_reload_active_plan()
	if _flash != "" and Time.get_ticks_msec() / 1000.0 > _flash_until:
		_flash = ""
	_update_pinned_strip()
	_status_layer.queue_redraw()
	var allowed := _hud_allowed()
	if not allowed and _detail_open:
		_close_detail()
	if _entry_btn != null and is_instance_valid(_entry_btn):
		_entry_btn.visible = allowed
	if _qb_btn != null and is_instance_valid(_qb_btn):
		_qb_btn.visible = allowed and not _detail_open and game.get("_fleet_panel_open") != true
	_refresh_qb_visibility()
	_update_avatar_buttons()
	if _reminder_layer != null and is_instance_valid(_reminder_layer):
		_reminder_layer.visible = allowed and not _detail_open
		_reminder_layer.z_index = 18 if _rail_modal() else 0
		_reminder_layer.queue_redraw()
	queue_redraw()


func _on_catcher_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_close_detail()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventMouseButton or event.is_action_pressed("ui_cancel")):
		return
	if _detail_open and event.is_action_pressed("ui_cancel"):
		_close_detail()
		get_viewport().set_input_as_handled()
		return
	if not _hud_allowed() or HUD.modal_blocks_input(game, self):
		return
	# 战术速查快捷键：Shift+Z（战斗期也可查看，管理页/检视器/指挥官选择窗打开时不抢占）
	var inspector_open: bool = is_instance_valid(game.get("_inspector")) and bool(game._inspector._focused_page())
	var cmdr_open: bool = is_instance_valid(game.get("_commander_hud")) and bool(game._commander_hud.is_selector_open())
	if not _detail_open and not inspector_open and not cmdr_open and event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if (k.keycode == KEY_Z or k.physical_keycode == KEY_Z) and k.shift_pressed:
			toggle_quick_board()
			get_viewport().set_input_as_handled()
			return
	if _detail_open:
		if event.is_action_pressed("ui_cancel"):
			_close_detail()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton:
			if event.pressed:
				var mpos := _to_canvas(event.position)
				if event.button_index == MOUSE_BUTTON_LEFT and _detail_toggle_rect.has_point(mpos):
					_toggle_follow_detail()
				elif event.button_index == MOUSE_BUTTON_RIGHT or not POPUP_RECT.has_point(mpos):
					_close_detail()
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	var at := _to_canvas(event.position)
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if game._prep_blocked() or inspector_open or cmdr_open:
			return
		var hit := _card_under(at)
		if not hit.is_empty():
			_open_detail(str(hit.get("kind", "")), str(hit.get("id", "")))
			get_viewport().set_input_as_handled()
		return
	# 支援三选一 / 锻造面板弹出时轨道 UI 在最上层且带全屏守卫：只允许右键查看草稿牌详情，其余不抢输入
	if _rail_modal():
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if _pinned_strip_visible and _pinned_toggle_rect.has_point(at):
			_toggle_follow(Schema.KIND_SHIP, _pinned_ship)
			get_viewport().set_input_as_handled()
		return


func _rail_modal() -> bool:
	if game == null or not is_instance_valid(game):
		return false
	var rail: Variant = game.get("_tactical_rail")
	if rail == null or not is_instance_valid(rail):
		return false
	var guard: Variant = rail.get("_guard")
	return guard != null and is_instance_valid(guard) and guard.visible


func _to_canvas(viewport_pos: Vector2) -> Vector2:
	var canvas_xf: Transform2D = game._canvas.get_global_transform_with_canvas()
	return canvas_xf.affine_inverse() * viewport_pos


# ───────────────────────── 命中检测（卡片位置）─────────────────────────

func _offer_target_id(offer: Dictionary) -> String:
	if offer.is_empty():
		return ""
	if offer.get("is_effect_card", false):
		var fid := str(offer.get("effect_card_id", "")).strip_edges()
		if fid.is_empty():
			fid = str(offer.get("id", "")).strip_edges()
		return fid
	return _resolve_ship_id(str(offer.get("id", "")))


func _is_reminder_target(card_id: String) -> bool:
	if card_id.is_empty():
		return false
	return _target_ships.has(card_id) or _target_effects.has(card_id) or _target_supports.has(card_id)


func _reminder_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not _hud_allowed() or game._prep_blocked():
		return out
	var inv_canvas: Transform2D = game._canvas.get_global_transform_with_canvas().affine_inverse()
	var deck: Variant = game._deck
	# 支援三选一 / 锻造弹窗是模态的：只亮弹窗里的牌，不在被压暗的商店牌上画外框
	if not _rail_modal() and deck != null and is_instance_valid(deck) and deck.visible and deck.shop_open and deck.shop_layer.is_visible_in_tree():
		var offers: Array = game._offers
		var n: int = mini(deck.offers.size(), offers.size())
		for i in n:
			var card: Variant = deck.offers[i]
			if card == null or not is_instance_valid(card) or not card.visible or not card.is_visible_in_tree():
				continue
			var cid := _offer_target_id(offers[i])
			if not _is_reminder_target(cid):
				continue
			var xf: Transform2D = inv_canvas * card.get_global_transform_with_canvas()
			out.append(xf * Rect2(Vector2.ZERO, SHOP_CARD.SHOP_FACE).grow(2.0))
	var rail: Variant = game._tactical_rail
	if rail != null and is_instance_valid(rail) and rail.is_visible_in_tree() \
			and rail._offers.size() == 3 and rail._expanded():
		var rxf: Transform2D = inv_canvas * rail.get_global_transform_with_canvas()
		for i in 3:
			var key := "Offer%d" % i
			if not rail._hits.has(key):
				continue
			var cid2 := str((rail._offers[i] as Dictionary).get("id", ""))
			if not _target_supports.has(cid2):
				continue
			out.append((rxf * rail._rect(key)).grow(2.0))
	return out


func _card_under(canvas_pos: Vector2) -> Dictionary:
	var inv_canvas: Transform2D = game._canvas.get_global_transform_with_canvas().affine_inverse()
	var rail: Variant = game._tactical_rail
	if rail != null and is_instance_valid(rail) and rail.is_visible_in_tree() \
			and rail._offers.size() == 3 and rail._expanded():
		var rxf: Transform2D = inv_canvas * rail.get_global_transform_with_canvas()
		for i in 3:
			var key := "Offer%d" % i
			if not rail._hits.has(key):
				continue
			if not (rxf * rail._rect(key)).has_point(canvas_pos):
				continue
			var cid := str((rail._offers[i] as Dictionary).get("id", ""))
			if not cid.is_empty() and Schema.kind_of_id(cid) == Schema.KIND_SUPPORT:
				return {"kind": Schema.KIND_SUPPORT, "id": cid}
	var deck: Variant = game._deck
	if deck != null and is_instance_valid(deck) and deck.visible and deck.shop_open and deck.shop_layer.is_visible_in_tree():
		var offers: Array = game._offers
		var n: int = mini(deck.offers.size(), offers.size())
		for i in n:
			var card: Variant = deck.offers[i]
			if card == null or not is_instance_valid(card) or not card.visible or not card.is_visible_in_tree():
				continue
			var xf: Transform2D = inv_canvas * card.get_global_transform_with_canvas()
			if not (xf * Rect2(Vector2.ZERO, SHOP_CARD.SHOP_FACE)).has_point(canvas_pos):
				continue
			var offer: Dictionary = offers[i]
			if offer.is_empty():
				continue
			if offer.get("is_effect_card", false):
				var fid := str(offer.get("effect_card_id", offer.get("id", "")))
				if not fid.is_empty():
					return {"kind": Schema.KIND_EFFECT, "id": fid}
			else:
				var sid := _resolve_ship_id(str(offer.get("id", "")))
				if not sid.is_empty():
					return {"kind": Schema.KIND_SHIP, "id": sid}
	return {}


# ───────────────────────── 入口 / 构成页 ─────────────────────────

# ── 局内战术速查板（只读速查不锁阶段；切换构成仍走整备期限制） ──

func is_quick_board_open() -> bool:
	return _qb_open


func open_quick_board() -> void:
	if game == null or not is_instance_valid(game):
		return
	if game.get("_fleet_panel_open") == true:
		return
	_qb_open = true
	if _quick_board != null and is_instance_valid(_quick_board):
		_quick_board.call("open_board")
	_refresh_qb_visibility()


func close_quick_board() -> void:
	_qb_open = false
	if _quick_board != null and is_instance_valid(_quick_board):
		_quick_board.call("close_board")
	_refresh_qb_visibility()


func toggle_quick_board() -> void:
	if _qb_open:
		close_quick_board()
	else:
		if _detail_open:
			_close_detail()
		open_quick_board()


func _refresh_qb_visibility() -> void:
	if _quick_board == null or not is_instance_valid(_quick_board):
		return
	var show_qb := _qb_open and _hud_allowed() and not _detail_open and not _rail_modal()
	if game != null and is_instance_valid(game):
		show_qb = show_qb and game.get("_fleet_panel_open") != true
	if _quick_board.visible != show_qb:
		_quick_board.visible = show_qb
		if show_qb:
			_quick_board.call(&"refresh_plan")


func _open_plan_guide(plan: Dictionary) -> void:
	# 从速查板「攻略 ›」直接打开管理页并立即弹出该构成详情（只读深读，不限制整备/战斗）
	if plan.is_empty() or not _open_page(true):
		return
	var entry := {}
	if _store != null:
		var ref: Dictionary = _store.get_active_ref()
		if ref is Dictionary:
			entry = ref.duplicate(true)
	entry["plan"] = plan.duplicate(true)
	if not entry.has("source") or str(entry.get("source", "")).is_empty():
		entry["source"] = "mine" if entry.has("local_id") else "official"
	if _page.has_method(&"open_plan_detail"):
		_page.call(&"open_plan_detail", entry)


func _open_fleet_page() -> void:
	if not _hud_allowed():
		return
	if game._prep_blocked():
		_flash_msg("备战阶段才能切换舰队构成")
		return
	_open_page(false)


func _open_page(guide_only: bool) -> bool:
	if not _hud_allowed() or HUD.modal_blocks_input(game, self):
		return false
	if game.get_node_or_null("ScFleetPage") != null:
		return false
	_close_detail()
	# 支援三选一未选完时轨道 UI 的 z_index=16 会盖过构成页：先最小化草稿再打开
	var rail: Variant = game.get("_tactical_rail")
	if rail != null and is_instance_valid(rail) and rail.get("_offers") != null \
			and rail._offers.size() == 3 and not bool(rail.get("_minimized")):
		game._minimize_support(true)
	_page = FLEET_PAGE_SCRIPT.open_overlay(game, {"commander_id": _commander_id, "guide_only": guide_only})
	if _page == null:
		return false
	if is_instance_valid(game.get("_inspector")):
		game._inspector.dismiss()
	game.set("_fleet_panel_open", true)
	if not guide_only and _page.has_signal(&"plan_applied"):
		_page.connect(&"plan_applied", _on_plan_applied)
	_page.tree_exiting.connect(_on_page_closed.bind(guide_only))
	return true


func _on_plan_applied(plan: Dictionary) -> void:
	if plan.is_empty():
		return
	if not str(plan.get("commander_id", "")).is_empty() and str(plan.get("commander_id", "")) != _commander_id:
		return
	if _store != null:
		_store.reload()
		_active_key = _ref_key(_store.get_active_ref())
	_apply_plan(plan)
	_flash_msg("已切换舰队构成「%s」" % str(plan.get("name", "未命名构成")))


func _on_page_closed(guide_only := false) -> void:
	_page = null
	if game != null and is_instance_valid(game):
		game.set("_fleet_panel_open", false)
	if guide_only:
		return
	if _store == null:
		_store = Store.new()
	_store.reload()
	var ref: Dictionary = _store.get_active_ref()
	var ref_match := not _commander_id.is_empty() and str(ref.get("commander_id", "")) == _commander_id
	var key := _ref_key(ref) if ref_match else ""
	if key != _active_key:
		# 构成页里切了目标构成 → 按新 follows 重建关注栏与追踪条
		_reload_active_plan()
		return
	# 当前使用构成没变：保留局内手动改过的关注；若构成内容被编辑（推荐牌 / 关注变化）则刷新目标集合
	var active: Variant = _store.get_active_plan()
	if ref_match and active is Dictionary and not (active as Dictionary).is_empty():
		var old_follows: Variant = _plan.get("follows", [])
		_plan = (active as Dictionary).duplicate(true)
		_rebuild_targets()
		if is_instance_valid(_quick_board):
			_quick_board.call(&"refresh_plan")
		if _plan.get("follows", []) != old_follows:
			_load_follows()
		queue_redraw()


# ───────────────────────── 关注 / 详情 ─────────────────────────

func _on_avatar_pressed(i: int) -> void:
	if _bar == null:
		return
	var entries: Array = _bar.entries()
	if i < 0 or i >= entries.size():
		return
	var e: Dictionary = entries[i]
	_open_detail(str(e.get("kind", "")), str(e.get("id", "")))


func _detail_data(kind: String, id: String) -> Dictionary:
	if kind == Schema.KIND_SHIP:
		var sid := _resolve_ship_id(id)
		if sid.is_empty():
			return {}
		var row: Dictionary = ShipTable.find_row(sid)
		var meta: Dictionary = META.ship(sid)
		var title := str(row.get("name", meta.get("name", sid)))
		var tier := int(row.get("cost", Schema.ship_tier(sid)))
		var faction := str(row.get("faction", ""))
		var role := str(row.get("role", ""))
		var sub := "%d 阶" % tier
		if not faction.is_empty():
			sub += " · " + faction
		if not role.is_empty():
			sub += " · " + role
		var skill_name := str(meta.get("skill_name", ""))
		var skill_text := str(meta.get("skill_text", ""))
		var desc := skill_text
		if not skill_name.is_empty():
			desc = ("【%s】%s" % [skill_name, skill_text]) if not skill_text.is_empty() else "【%s】" % skill_name
		return {"kind": kind, "id": sid, "name": title, "sub": sub, "desc": desc,
				"tex": ship_thumb(sid, 120), "is_ship": true}
	if kind == Schema.KIND_EFFECT:
		var row2: Dictionary = EffectTable.find(id)
		if row2.is_empty():
			return {}
		var tier2 := clampi(int(row2.get("tier", 1)), 1, 6)
		var typ := str(row2.get("type", "通用"))
		return {"kind": kind, "id": id, "name": str(row2.get("name", id)),
				"sub": "效应牌 · %d 阶 · %s" % [tier2, typ], "desc": str(row2.get("text", "")),
				"tex": HARDWARE.tactic_texture(row2), "is_ship": false}
	if kind == Schema.KIND_SUPPORT:
		var row3: Dictionary = SupportTable.find(id)
		if row3.is_empty():
			return {}
		var quality := int(row3.get("quality", 1))
		var rank := str(row3.get("rank", ""))
		var sub3 := "支援牌 · %d 阶" % quality
		if not rank.is_empty():
			sub3 += " · " + rank
		return {"kind": kind, "id": id, "name": str(row3.get("name", id)), "sub": sub3,
				"desc": str(row3.get("desc", "")), "tex": HARDWARE.support_texture(row3), "is_ship": false}
	return {}


func _open_detail(kind: String, id: String) -> void:
	var data := _detail_data(kind, id)
	if data.is_empty():
		return
	_detail = data
	_detail_open = true
	_fit_click_catcher()
	# 支援三选一时轨道 UI 的 z_index=16：详情弹窗要压在它和前景栏上面
	move_to_front()
	z_index = 24
	_detail_toggle_rect = Rect2(POPUP_RECT.end.x - 24.0 - TOGGLE_SIZE.x,
			POPUP_RECT.end.y - 20.0 - TOGGLE_SIZE.y, TOGGLE_SIZE.x, TOGGLE_SIZE.y)
	_click_catcher.move_to_front()
	_click_catcher.visible = true
	queue_redraw()


func _close_detail() -> void:
	if not _detail_open:
		return
	_detail_open = false
	_detail = {}
	z_index = 0
	_click_catcher.visible = false
	queue_redraw()


func _toggle_follow_detail() -> void:
	if _detail.is_empty():
		return
	_toggle_follow(str(_detail.get("kind", "")), str(_detail.get("id", "")))


func _toggle_follow(kind: String, id: String) -> void:
	if _bar == null or id.is_empty():
		return
	var card_name := _card_name(id)
	var res: Dictionary = _bar.toggle(kind, id)
	_update_avatar_buttons()
	if bool(res.get("followed", false)):
		var dropped := str(res.get("dropped", ""))
		if not dropped.is_empty():
			_flash_msg("关注已满 3 张，已顶掉「%s」" % _card_name(dropped))
		else:
			_flash_msg("已关注「%s」" % card_name)
	else:
		_flash_msg("已取消关注「%s」" % card_name)
	queue_redraw()


func _card_name(id: String) -> String:
	var kind := Schema.kind_of_id(id)
	if kind == Schema.KIND_SHIP:
		var row: Dictionary = ShipTable.find_row(_resolve_ship_id(id))
		return str(row.get("name", id))
	if kind == Schema.KIND_EFFECT:
		return str(EffectTable.find(id).get("name", id))
	if kind == Schema.KIND_SUPPORT:
		return str(SupportTable.find(id).get("name", id))
	return id


func _flash_msg(text: String) -> void:
	_flash = text
	_flash_until = Time.get_ticks_msec() / 1000.0 + 2.2
	queue_redraw()


# ───────────────────────── 舰船固定页下沿关注条 ─────────────────────────

func _update_pinned_strip() -> void:
	_pinned_strip_visible = false
	_pinned_ship = ""
	if not _hud_allowed():
		return
	var insp: Variant = game.get("_inspector")
	if insp == null or not is_instance_valid(insp) or not insp.visible:
		return
	var pinned: Variant = insp.get("_pinned")
	if pinned == null or not is_instance_valid(pinned) or not pinned.visible:
		return
	var raw := ""
	var selected := int(insp.selected)
	if selected >= 0:
		var ship: Variant = insp.get("_ship")
		if ship == null:
			return
		var ref: Variant = ship.get_meta(&"sc_card_ref", {})
		if ref is Dictionary:
			raw = str((ref as Dictionary).get("id", ""))
		if raw.is_empty() and ship.get("ship_key") != null:
			raw = str(ship.get("ship_key"))
	else:
		var hand_ref: Variant = insp.get("_hand_ref")
		if hand_ref is Dictionary and not (hand_ref as Dictionary).is_empty():
			raw = str((hand_ref as Dictionary).get("id", ""))
			if raw.is_empty():
				raw = str((hand_ref as Dictionary).get("ship_key", ""))
	var sid := _resolve_ship_id(raw)
	if sid.is_empty():
		sid = _resolve_ship_id(str(pinned.get("key")))
	if sid.is_empty():
		return
	var local := Rect2(Vector2.ZERO, pinned.size)
	var wing: Variant = pinned.get("_wing")
	if wing != null and is_instance_valid(wing) and wing.visible:
		local = local.merge(Rect2(wing.position, wing.size))
	var drawer: Variant = pinned.get("_drawer")
	if drawer != null and is_instance_valid(drawer) and drawer.visible:
		local = local.merge(Rect2(drawer.position, drawer.size))
	var canvas_xf: Transform2D = game._canvas.get_global_transform_with_canvas()
	var xf: Transform2D = canvas_xf.affine_inverse() * pinned.get_global_transform_with_canvas()
	var r: Rect2 = xf * local
	var strip_w := clampf(r.size.x, 300.0, 460.0)
	var sx := clampf(r.position.x, 16.0, 1904.0 - strip_w)
	var sy := r.end.y + 8.0
	if sy + PINNED_H > 1062.0:
		sy = r.position.y - PINNED_H - 8.0
	sy = clampf(sy, 8.0, 1062.0 - PINNED_H)
	_pinned_strip_rect = Rect2(sx, sy, strip_w, PINNED_H)
	_pinned_toggle_rect = Rect2(_pinned_strip_rect.end.x - 12.0 - PINNED_TOGGLE_W,
			_pinned_strip_rect.position.y + 6.0, PINNED_TOGGLE_W, PINNED_H - 12.0)
	_pinned_ship = sid
	_pinned_strip_visible = true


# ───────────────────────── 绘制 ─────────────────────────

func _draw() -> void:
	if not _hud_allowed():
		return
	_draw_entry_and_tracker()
	_draw_quick_board_toggle()
	_draw_follow_bar()
	_draw_detail_popup()


func _draw_status() -> void:
	if _hud_allowed():
		_draw_pinned_strip()
		_draw_flash()


func _draw_quick_board_toggle() -> void:
	if _detail_open:
		return
	var r := _qb_visual_rect()
	var q := r.size.y / 64.0
	var hot := _qb_btn != null and _qb_btn.is_hovered()
	var edge := Color(AMBER, 0.92) if _qb_open else Color(ACCENT, 0.82 if hot else 0.58)
	var ink := AMBER if _qb_open else (HOLO_ICE if hot else ACCENT)
	var poly := chamfer_path(r, 6.0 * q)
	draw_colored_polygon(poly, Color(0.06, 0.16, 0.22, 0.95) if _qb_open else Color(0.03, 0.06, 0.10, 0.92))
	draw_polyline(_closed_path(poly), edge, 1.4 * q, true)
	UI_ICONS.draw_t2(self, Rect2(r.position.x + 10.0 * q, r.position.y + 7.0 * q, 24.0 * q, 24.0 * q), &"fleet", ink)
	txt(r.position.x + 2.0, r.position.y + 47.0 * q, r.size.x - 4.0, "阵容", roundi(14.0 * q), ink, true, HORIZONTAL_ALIGNMENT_CENTER)


static func _closed_path(points: PackedVector2Array) -> PackedVector2Array:
	var loop := PackedVector2Array(points)
	if loop.size() > 0:
		loop.append(loop[0])
	return loop


func _plate(rect: Rect2, fill: Color, edge: Color, radius := 6.0, width := 1.4, target: CanvasItem = self) -> void:
	var path := rounded_path(rect, radius)
	target.draw_colored_polygon(path, fill)
	target.draw_polyline(_closed_path(path), edge, width, true)


func _draw_entry_and_tracker() -> void:
	var ready: bool = not bool(game._prep_blocked())
	var hot := _entry_btn != null and _entry_btn.is_hovered()
	var edge := Color(ACCENT, 0.86) if ready else Color(STEEL, 0.55)
	var ink := HOLO_ICE if ready else DIM
	var er := _entry_visual_rect()
	var q := er.size.y / 64.0
	_plate(er, Color(0.03, 0.06, 0.10, 0.92), edge.lerp(HOLO_ICE, .35 * float(hot)), 6.0 * q, 1.4 * q)
	UI_ICONS.draw_t2(self, Rect2(er.position.x + 12.0 * q, er.position.y + 5.0 * q, 22.0 * q, 22.0 * q), &"fleet", ink)
	txt(er.position.x + 2.0, er.position.y + 39.5 * q, er.size.x - 4.0,
			"舰队", roundi(12.0 * q), ink, true, CENTER)
	txt(er.position.x + 2.0, er.position.y + 53.5 * q, er.size.x - 4.0,
			"构成", roundi(12.0 * q), ink, true, CENTER)
	if _plan.is_empty():
		return
	var name_s := str(_plan.get("name", "未命名构成"))
	var total := mini(Schema.MAX_BOARD_SHIPS, _ship_targets.size())
	var have := 0
	if total > 0 and game.get("_units") is Array:
		var owned := {}
		for u_v in game._units:
			if u_v is Dictionary:
				var sid := _resolve_ship_id(str((u_v as Dictionary).get("id", "")))
				if not sid.is_empty():
					owned[sid] = true
		for sid2 in _ship_targets:
			if owned.has(sid2):
				have += 1
	var tr := _tracker_visual_rect()
	_plate(tr, Color(0.03, 0.06, 0.10, 0.88), Color(ACCENT, 0.42), 6.0, 1.2)
	var tx := tr.position.x + 10.0 * q
	txt(tx, tr.position.y + 10.5 * q, tr.size.x - 20.0 * q, name_s, roundi(13.0 * q), HOLO_ICE, true, LEFT)
	var done := total > 0 and have >= total
	txt(tx, tr.position.y + 24.5 * q, 98.0 * q, "上阵舰 %d/%d" % [have, total], roundi(11.0 * q),
			AMBER if done else Color("9fd8f0"), true, LEFT)
	var bar := Rect2(tr.end.x - 82.0 * q, tr.position.y + 23.5 * q, 72.0 * q, 2.0 * q)
	draw_rect(bar, Color(0.45, 0.62, 0.76, 0.26), true)
	if total > 0 and have > 0:
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(have) / float(total), bar.size.y)),
				AMBER if done else Color("8fd4f2"), true)


## 由 ReminderLayer 的 _draw 调用（target 必须是正在 _draw 的那一层，才能画到它身上）。
func _draw_reminders(target: CanvasItem) -> void:
	var rects := _reminder_rects()
	if rects.is_empty():
		return
	var t := fmod(_clock, RING_PERIOD)
	var ring_on := t < RING_SEC
	var k := clampf(t / RING_SEC, 0.0, 1.0)
	for r in rects:
		var outline := rounded_path(r, 8.0)
		target.draw_polyline(_closed_path(outline), Color(0.42, 0.70, 0.94, 0.30), 4.0, true)
		target.draw_polyline(_closed_path(outline), Color(0.88, 0.96, 1.0, 0.96), 2.0, true)
		if ring_on:
			var grown := r.grow(1.0 + RING_GROW * k)
			var ring := rounded_path(grown, 8.0 + 4.0 * k)
			target.draw_polyline(_closed_path(ring), Color(0.82, 0.94, 1.0, (1.0 - k) * 0.66), 1.3, true)


func _avatar_texture(kind: String, id: String) -> Texture2D:
	if kind == Schema.KIND_SHIP:
		return ship_thumb(id, 120)
	if kind == Schema.KIND_EFFECT:
		return HARDWARE.tactic_texture(EffectTable.find(id))
	return HARDWARE.support_texture(SupportTable.find(id))


func _draw_tex_contain(tex: Texture2D, area: Rect2, tint: Color) -> void:
	if tex == null:
		return
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return
	var k := minf(area.size.x / ts.x, area.size.y / ts.y)
	var size := ts * k
	var pos := area.position + (area.size - size) * 0.5
	draw_texture_rect(tex, Rect2(pos.round(), size.round()), false, tint)


func _draw_follow_bar() -> void:
	if _bar == null:
		return
	var entries: Array = _bar.entries()
	var count := entries.size()
	if count <= 0:
		return
	for i in count:
		var e: Dictionary = entries[i]
		var kind := str(e.get("kind", ""))
		var id := str(e.get("id", ""))
		var r := _avatar_rect(i, count)
		var text: String = str(_bar.display_text(kind, id, game.get("_match")))
		var depleted := kind == Schema.KIND_SHIP and text.begins_with("0/")
		var bg := Color(0.03, 0.06, 0.10, 0.92)
		draw_rect(r, bg, true)
		var inner := r.grow(-4.0)
		draw_rect(inner, Color(0.05, 0.09, 0.14, 0.96), true)
		var tint := Color(0.52, 0.58, 0.64, 0.85) if depleted else Color.WHITE
		_draw_tex_contain(_avatar_texture(kind, id), inner.grow(-2.0), tint)
		var border := Color(0.46, 0.50, 0.55, 0.7) if depleted else Color(ACCENT, 0.9)
		draw_rect(r, border, false, 1.6)
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2.0),
				Color(0.46, 0.50, 0.55, 0.7) if depleted else Color(0.86, 0.95, 1.0, 0.9), true)
		if not text.is_empty():
			txt(r.position.x - 8.0, r.end.y + 10.0, r.size.x + 16.0, text, 13,
					DIM if depleted else HOLO_ICE, true, CENTER)


func _draw_toggle_pill(rect: Rect2, followed: bool, target = self) -> void:
	var edge := AMBER if followed else Color(ACCENT, 0.9)
	var label := "★ 取消关注" if followed else "★ 关注"
	_plate(rect, Color(0.05, 0.09, 0.14, 0.96) if followed else Color(0.04, 0.08, 0.13, 0.92), edge, rect.size.y * 0.5, 1.4, target)
	target.txt(rect.position.x, rect.position.y + rect.size.y * 0.5, rect.size.x, label, 14,
			AMBER if followed else HOLO_ICE, true, CENTER)


func _draw_pinned_strip() -> void:
	if not _pinned_strip_visible or _pinned_ship.is_empty():
		return
	var followed: bool = _bar.has_id(_pinned_ship)
	var text: String = str(_bar.display_text(Schema.KIND_SHIP, _pinned_ship, game.get("_match")))
	_plate(_pinned_strip_rect, Color(0.025, 0.05, 0.085, 0.95), Color(ACCENT, 0.62), 8.0, 1.3, _status_layer)
	var label := "剩余印量：%s" % text if not text.is_empty() else "剩余印量：—"
	var tw := _pinned_toggle_rect.position.x - _pinned_strip_rect.position.x - 18.0
	_status_layer.txt(_pinned_strip_rect.position.x + 14.0, _pinned_strip_rect.position.y + _pinned_strip_rect.size.y * 0.5,
			tw, label, 15, HOLO_ICE, true, LEFT)
	_draw_toggle_pill(_pinned_toggle_rect, followed, _status_layer)


func _draw_detail_popup() -> void:
	if not _detail_open or _detail.is_empty():
		return
	var r := POPUP_RECT
	_plate(r, Color(0.022, 0.042, 0.072, 0.985), Color(ACCENT, 0.72), 10.0, 1.5)
	draw_line(Vector2(r.position.x + 18.0, r.position.y + 1.5), Vector2(r.end.x - 18.0, r.position.y + 1.5),
			Color(0.80, 0.93, 1.0, 0.75), 1.4, false)
	# 左侧图区
	var art := Rect2(r.position.x + 24.0, r.position.y + 44.0, 120.0, 120.0)
	draw_rect(art, Color(0.04, 0.075, 0.12, 0.96), true)
	draw_rect(art, Color(ACCENT, 0.36), false, 1.2)
	_draw_tex_contain(_detail.get("tex") as Texture2D, art.grow(-8.0), Color.WHITE)
	# 右侧标题 + 描述（自动换行）
	var tx := art.end.x + 20.0
	var tw := r.end.x - 24.0 - tx
	draw_string(_font_display, Vector2(tx, r.position.y + 58.0), str(_detail.get("name", "")),
			HORIZONTAL_ALIGNMENT_LEFT, tw, FONT.s(26), HOLO_ICE)
	draw_string(_font_body, Vector2(tx, r.position.y + 82.0), str(_detail.get("sub", "")),
			HORIZONTAL_ALIGNMENT_LEFT, tw, FONT.s(14), Color("8fb6cc"))
	var desc := str(_detail.get("desc", "")).strip_edges()
	if desc.is_empty():
		desc = "暂无详细说明。"
	var desc_top := r.position.y + 102.0
	var desc_bottom := r.end.y - 78.0
	draw_multiline_string(_font_body, Vector2(tx, desc_top), desc,
			HORIZONTAL_ALIGNMENT_LEFT, tw, FONT.s(14), 10, Color("cadbe5"))
	draw_line(Vector2(r.position.x + 20.0, desc_bottom), Vector2(r.end.x - 20.0, desc_bottom),
			Color(ACCENT, 0.28), 1.0, false)
	# 底部：剩余印量（仅舰船）+ 星标按钮
	var mid_y := (desc_bottom + r.end.y - 20.0) * 0.5
	if bool(_detail.get("is_ship", false)):
		var id := str(_detail.get("id", ""))
		var text: String = str(_bar.display_text(Schema.KIND_SHIP, id, game.get("_match")))
		var label := "剩余印量：%s" % text if not text.is_empty() else "剩余印量：—"
		txt(r.position.x + 24.0, mid_y, _detail_toggle_rect.position.x - r.position.x - 34.0,
				label, 16, HOLO_ICE, true, LEFT)
	_draw_toggle_pill(_detail_toggle_rect, _bar.has_id(str(_detail.get("id", ""))))


func _draw_flash() -> void:
	if _flash.is_empty():
		return
	if Time.get_ticks_msec() / 1000.0 > _flash_until:
		return
	var w := clampf(22.0 + float(_flash.length()) * 15.0, 180.0, 420.0)
	var r := Rect2(AVATAR_RIGHT - w, AVATAR_TOP - 44.0, w, 30.0)
	_plate(r, Color(0.02, 0.04, 0.07, 0.92), Color(ACCENT, 0.55), 15.0, 1.2, _status_layer)
	_status_layer.txt(r.position.x, r.position.y + r.size.y * 0.5, r.size.x, _flash, 14, HOLO_ICE, true, CENTER)
