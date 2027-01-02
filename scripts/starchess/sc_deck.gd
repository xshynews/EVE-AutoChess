extends "res://scripts/starchess/sc_surface.gd"

const CARD := preload("res://scripts/starchess/sc_shop_card.gd")
const MATCH_SYSTEMS := preload("res://scripts/starchess/sc_match_systems.gd")
const EFFECT_TABLE := preload("res://scripts/data/sc_effect_card_table.gd")
const LEVEL_FX := preload("res://scripts/starchess/sc_level_fx.gd")
const SURFACE := preload("res://scripts/starchess/sc_surface.gd")
const HUD := preload("res://scripts/starchess/sc_instruments.gd")
const SC_ICONS := preload("res://scripts/starchess/sc_icons.gd")
const RANK_CREST := preload("res://scripts/starchess/sc_rank_crest.gd")
const PAGE := 8
const DOCK := Rect2(320, 5, 1280, 302)
const SHOP_DOCK := Rect2(0, -754, 1920, 424)
const OFFER_TOP := 109.
const SHOP_RAIL_Y := 104.5
const COLUMN_DELAY := .016
const COLUMN_CLOSE := .156
const TUCK_GAP := 8.
const DRAFT_DROP := 118.
const DRAFT_SHADE := Color(.40, .47, .55, 1.)
const PEER_SHADE := Color(.66, .72, .80)
# The board uses DOCK.position.y as the deployment boundary. Move only the hand.
const HAND_SCALE := .65
const HAND_REVEAL := 144.
const COMBAT_SCALE := .60
const COMBAT_DROP := 12.
const COMBAT_REVEAL_Y := 960.
const COMBAT_PRINT_LIFT := 20.
const PITCH := 246.
const HAND_ICON := Vector2(1753, 43)
# 右下双区框左区（加速轨道/能量读数）就是出售按钮：拖牌悬停与拆解时原地变成出售态。
const SALE_FACE := Rect2(1636., 224., 148., 62.)
const SALE_DROP := Rect2(1626., 210., 158., 88.)
# 热区悬停时拖动中的卡牌吸附到按钮正上方，不挡住按钮上的报价。
const SALE_MAGNET := Vector2(1710., 130.)
# 拆解台：按钮正上方、玩家列表与阵容区之间的右侧空档；卡片飞到这里激光拆解。
const SALE_JAW := Vector2(1710., -52.)
const SHOP_CONTROL_WIDTH := 140.
const SHOP_CARD_GAP := 20.
const SHOP_WALLET_H := 62.
const SHOP_GROUP_GAP := 12.
const SHOP_UPGRADE_H := 132.
const SHOP_ROW_GAP := 8.
# 商店右侧操作钮：上锁定、下刷新（较 148×96 缩小 30% 为 104×67，紧贴卡列右侧）。
const SHOP_ACTION_W := 104.
const SHOP_ACTION_H := 67.
const SHOP_SPLIT_GAP := 10.
const SHOP_CARD_SIDE_GAP := 10.
const ENGAGE_RECT := Rect2(1666., 162., 216., 50.)
const FLEET_RECT := Rect2(1668., 228., 100., 40.)
const SHOP_BOX_RECT := Rect2(1636., 224., 246., 62.)
const DOCK_TRAVEL := Vector2(0, 224)
const SALE_SLIDE := Vector2(0, 12)

enum SaleTarget { NONE, BAY }
var _sale_target := SaleTarget.NONE
var _sale_origin := SaleTarget.NONE
var _sale_reason := ""
var transfer_card := {}
var _played := {}
var _gain_queue: Array[Dictionary] = []
var _gains: Array[Dictionary] = []
var _gain_age := 0.
var _card_fx: SURFACE

@onready var game = owner
@onready var shop_layer := SURFACE.new()
@onready var hand_layer := SURFACE.new()
var shop_open := true
var shop_box: Control
var prob_box: Control
var _prob_open := false
var box_shop_zone: Button
var box_fight_zone: Button
var _box_time := 0.
var _box_last_sec := -1
var _remind_shop := false
var _remind_fight := false

class ZoneButton extends Button:
	func _ready() -> void:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_filter = Control.MOUSE_FILTER_STOP
		var st := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, st)

	func _get_tooltip(_at_position: Vector2) -> String:
		return tooltip_text

	func _make_custom_tooltip(description: String) -> Object:
		return Readout.make_tip(description) if not description.is_empty() else null

class TipArea extends Control:
	var tip_text := ""
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	func _get_tooltip(_at_position: Vector2) -> String:
		return tip_text
	func _make_custom_tooltip(description: String) -> Object:
		return Readout.make_tip(description) if not description.is_empty() else null

var offers: Array[CARD] = []
var hand: Array[CARD] = []
var toggle: Button
var hand_button: Button
var reroll: Button
var lock_shop: Button
var sale_zone: SURFACE
var _sale_face := SURFACE.new()
var _magnet_motion: Tween
var _sale_hot := false
var _sale_armed := false
var _sale_card: Dictionary
var _quote := 0
var _sale_phase := 0.
var _sale_open_t := 0.
var _refund_age := 1.
var _balance := 0
var _has_balance := false
var _refresh_cost := 0
var _refresh_affordable := false
var _energy_from := 0.
var _energy_age := 1.
# Capture tools still set these when settling a frame.
var _energy_bar_val := -1.
var _power_age := 1.
var _cap_age := 1.
var _change := 0
var _scan_time := 0.
var _recoil := 1.
var _hand_count := 0
var _ink_frame := -1
var _purchase_origin := Vector2.INF
var _purchased_slot := -1
var _prize := false
var _lot_zoom := 1.
var upgrade: Button
var start: Button
var previous: Button
var next: Button
var page := 0
var wallet: Control
var fleet: Control
var _upgrade_age := 1.
var _shop_scan := 1.
var _shop_closing := false
var _shop_close_t := 0.
var _draft_tuck := 0.
var _combat_rest := 0.
var _combat_pointer := Vector2.INF
var _settling := false
var _reroll_bus := 1.
var _reroll_bus_tw: Tween
var _reroll_echoes: Array[CARD] = []
var _req_echoes: Array[CARD] = []
var _shop_wallet := SURFACE.new()
var _shop_fx := SURFACE.new()
var _xfer_fx := SURFACE.new()
var _xfer_traces: Array[Dictionary] = []
var _staged_salvage: Dictionary = {}
var _salvage_bay_hold := 0.
var _salvage_bay_age := 0.
var _salvage_last_amount := 0
var _salvage_rig: SURFACE
var _fg_sweeps: Array[Control] = []
var _received := 1.
var _arrived_card: Dictionary = {}
var _engage_surge := 1.
var _last_merge: CARD
var _merge_source: CARD
var _hand_motion: Tween
var _drawer: Tween
var _prep: DockGroup
var _stock: DockGroup
var _pages: DockGroup
var _hand_label: DockGroup
var _header := SURFACE.new()
var _empty := SURFACE.new()
var _empty_label: DockGroup
var _header_mat: ShaderMaterial
var _empty_mat: ShaderMaterial
var _header_converge := 0.
var _exits: Dictionary
var _auction_exit := false


# Keep the card's real hit target, hover lift and dossier in combat, but
# never start a press that could carry over into the next preparation.
class HandCard extends CARD:
	var read_only := false:
		set(value):
			if read_only != value:
				read_only = value
				_finish.set_shader_parameter("combat_back", value)
	signal sell_requested(index: int)
	var settle_delivery: Callable
	var delivery_alpha := 1.:
		set(value):
			delivery_alpha = value
			if _surface:
				_surface.self_modulate.a = value
			if _ink:
				_ink.self_modulate.a = value

	# Recalled levels and combat hand identities are also read by non-GUI
	# consumers. Never supply that metadata to the viewport's tooltip timer.
	func _get_tooltip(_at_position: Vector2) -> String:
		return ""

	var _last_sell_ms := -1000

	func _gui_input(event: InputEvent) -> void:
		if read_only:
			return
		if event is InputEventMouseButton and event.pressed:
			if settle_delivery.is_valid():
				settle_delivery.call(ship)
			if event.button_index == MOUSE_BUTTON_RIGHT and (ship.get("card_kind", "ship") == "ship" \
					or MATCH_SYSTEMS.can_sell_tactic(ship)):
				accept_event()
				var now_ms := Time.get_ticks_msec()
				if event.double_click or now_ms - _last_sell_ms < 220:
					return
				_last_sell_ms = now_ms
				sell_requested.emit(index)
				return
		super._gui_input(event)


class Delivery extends CARD:
	var center: Vector2
	var progress := 0.
	var arc := 0.
	var start_zoom := 1.
	var landing_zoom := 1.

	func _draw_ink() -> void:
		super._draw_ink()
		if ship.is_empty():
			return
		var u := clampf(progress, 0., 1.)
		var tick_col := GOLD if (elite or merge) else SILVER_TICK
		var card_rect := Rect2(Vector2.ZERO, FACE)
		var clamp_grow := lerpf(4., 0., smoothstep(.14, .90, u))
		_fading_brackets(card_rect.grow(clamp_grow), tick_col, .54 * sin(PI * u), 9., 1.0)


func _ready() -> void:
	# After child springs, deal/hover tweens and redraws, before this frame is submitted.
	RenderingServer.frame_pre_draw.connect(_sync_hand_occluders)
	shop_layer.name = "Shop"
	shop_layer.z_index = -1
	hand_layer.name = "Hand"
	mount(shop_layer, SHOP_DOCK)
	mount(hand_layer, DOCK)
	hand_layer.pivot_offset = Vector2(DOCK.size.x * .5, 0.)
	shop_layer.draw.connect(_draw_shop_backdrop)
	hand_layer.draw.connect(_draw_hand_slots)
	_empty_mat = make_sci_text_material(Vector2(DOCK.size.x * .5 - 220., DOCK.size.x * .5 + 220.), Vector2(170., 214.))
	_empty.material = _empty_mat
	hand_layer.add_child(_empty, false, INTERNAL_MODE_BACK)
	_empty_label = DockGroup.new([_empty], 126.)
	_empty.draw.connect(_draw_empty)
	shop_layer.hide()
	hand_layer.show()
	_shop_wallet.name = "ShopEnergy"
	# 旧左上能量面板不再显示：能量读数与商店开关已整合进右下角圆形能量球。
	mount(_shop_wallet, Rect2(0., 0., SHOP_CONTROL_WIDTH, SHOP_WALLET_H))
	_shop_wallet.draw.connect(_draw_shop_energy)
	_shop_wallet.mouse_filter = MOUSE_FILTER_IGNORE
	_shop_wallet.hide()
	_shop_fx.name = "ShopScannerFX"
	_shop_fx.z_index = 8
	_shop_fx.mouse_filter = MOUSE_FILTER_IGNORE
	shop_layer.mount(_shop_fx, Rect2(Vector2.ZERO, SHOP_DOCK.size))
	_shop_fx.draw.connect(_draw_shop_fx)
	for i in PAGE:
		var card := HandCard.new()
		card.in_hand = true
		card.mouse_entered.connect(_part_hand.bind(i))
		card.mouse_exited.connect(_part_hand.bind(-1))
		card.settle_delivery = settle_gain
		card.sell_requested.connect(_sell_hand)
		card.card_pressed.connect(_play)
		card.hand_dragged.connect(_drag_hand)
		card.draw.connect(_sync_hand_ink)
		hand_layer.add_child(card)
		hand.append(card)
	toggle = button("ShopToggle", Rect2(0, 0, 56, 56), "收起商店", toggle_shop, "", HOLO_ICE)
	toggle.hide()  # 关闭商店右上角按钮已取消；保留隐藏实例兼容旧脚本 pressed 触发
	lock_shop = button("ShopLock", Rect2(0., 0., SHOP_ACTION_W, SHOP_ACTION_H), "锁定商店", game.toggle_lock)
	lock_shop.toggle_mode = true
	if _deck_k() > 1.001:
		lock_shop.size = Vector2(150., 64.)
	hand_button = button("ViewHand", Rect2(1655, 12, 196, 62), "查看手牌   [ S ]", toggle_shop, "", ACCENT)
	previous = button("Previous", Rect2(1624, 14, 52, 48), "上一页", _turn.bind(-1))
	next = button("Next", Rect2(1836, 14, 52, 48), "下一页", _turn.bind(1))
	wallet = _shop_wallet.hint(Rect2(Vector2.ZERO, _shop_wallet.size))
	wallet.hide()
	fleet = hint(FLEET_RECT)
	fleet.focus_mode = FOCUS_ALL
	fleet.hide()  # 右下 0/5 上阵读数取消，避免含义不明
	# Match the shop card height (300 px) with clear primary/secondary/utility hierarchy.
	upgrade = button("Upgrade", Rect2(0., 0., SHOP_CONTROL_WIDTH, SHOP_UPGRADE_H), "升级商店", game._on_upgrade)
	reroll = button("Refresh", Rect2(0., 0., SHOP_ACTION_W, SHOP_ACTION_H), "刷新商店", game._on_reroll)
	if _deck_k() > 1.001:
		reroll.size = Vector2(145., 145.)
	for action: Button in [upgrade, reroll, lock_shop]:
		action.reparent(shop_layer, false)
	# 左上角紧凑概率小组：小标题牌 + 5 行吨位符号/百分比，直读 MATCH_SYSTEMS.ODDS。
	prob_box = TipArea.new()
	prob_box.name = "ShopProb"
	prob_box.mouse_default_cursor_shape = Control.CURSOR_HELP
	prob_box.draw.connect(_draw_prob_box.bind(prob_box))
	shop_layer.mount(prob_box, Rect2(352., OFFER_TOP, 120., 172.))
	prob_box.gui_input.connect(_on_prob_input)
	if _shop_k() > 1.001:
		prob_box.z_index = 20
		_apply_prob_layout()
	# 升级入口已迁到指挥官 HUD 上方（仅可升级时弹出）；保留隐藏按钮供旧验证/外部脚本触发 game._on_upgrade。
	upgrade.hide()
	start = button("Start", ENGAGE_RECT, "开始战斗", game._on_battle, "", ACCENT)
	for control: Control in [toggle, lock_shop, hand_button, previous, next, upgrade, reroll, start]:
		control.tooltip_text = ""
	# 战斗界面按钮悬浮名称（纯图标/紧凑按钮也能直接认出用途）
	toggle.set_meta(&"hover_label", "收起商店")
	lock_shop.set_meta(&"hover_label", "")
	hand_button.set_meta(&"hover_label", "查看手牌")
	previous.set_meta(&"hover_label", "上一页")
	next.set_meta(&"hover_label", "下一页")
	reroll.set_meta(&"hover_label", "")
	start.set_meta(&"hover_label", "开始战斗")
	start.button_down.connect(func(): _recoil = 0.)
	# 独立「开始战斗」按钮取消：统一收进下方双区框，左区开关商店、右区交叉剑直接开战。
	start.hide()
	shop_box = Control.new()
	shop_box.name = "ShopBox"
	shop_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shop_box.draw.connect(_draw_shop_box_frame.bind(shop_box))
	mount(shop_box, SHOP_BOX_RECT)
	box_shop_zone = ZoneButton.new()
	box_shop_zone.name = "BoxShopZone"
	box_shop_zone.position = Vector2.ZERO
	box_shop_zone.size = Vector2(148., 62.)
	box_shop_zone.pressed.connect(toggle_shop)
	box_shop_zone.draw.connect(_draw_shop_zone.bind(box_shop_zone))
	shop_box.add_child(box_shop_zone)
	box_fight_zone = ZoneButton.new()
	box_fight_zone.name = "BoxFightZone"
	box_fight_zone.position = Vector2(148., 0.)
	box_fight_zone.size = Vector2(98., 62.)
	box_fight_zone.pressed.connect(_on_box_fight)
	box_fight_zone.draw.connect(_draw_fight_zone.bind(box_fight_zone))
	shop_box.add_child(box_fight_zone)
	if _shop_k() > 1.001:
		# 手机横屏：右下改回本作的完整矩形框（能量/商店区）+ 上方「开战」胶囊，不用圆形能量球。
		shop_box.position = Vector2(1916., 74.)
		shop_box.size = Vector2(200., 172.)
		box_fight_zone.position = Vector2(0., 0.)
		box_fight_zone.size = Vector2(200., 60.)
		box_shop_zone.position = Vector2(0., 74.)
		box_shop_zone.size = Vector2(200., 96.)
	_prep = DockGroup.new([shop_box], 0.)
	_stock = DockGroup.new([reroll, lock_shop], 0.)
	_layout_offers(game.SHOP_SLOTS)
	hand_button.hide()
	_pages = DockGroup.new([previous, next], 128.)
	_header_mat = make_sci_text_material(Vector2(1676., 1872.), Vector2(22., 62.))
	_header.material = _header_mat
	add_child(_header, false, INTERNAL_MODE_BACK)
	_header.draw.connect(_draw_header)
	_hand_label = DockGroup.new([_header], 128.)
	visibility_changed.connect(_deck_visibility)
	# The field tests sale_zone.visible synchronously, including on Escape.
	# Its independent painted face anchors on the shop button of the bottom-right dock.
	sale_zone = SURFACE.new()
	mount(sale_zone, SALE_DROP)
	if _shop_k() > 1.001:
		sale_zone.position = Vector2(1912., 136.)
		sale_zone.size = Vector2(208., 120.)
	sale_zone.hide()
	# 出售态画在右下双区框左区（商店/能量区）之上，盖住原本的能量读数。
	mount(_sale_face, SALE_FACE)
	if _shop_k() > 1.001:
		_sale_face.position = Vector2(1928., 164.)
	_sale_face.pivot_offset = SALE_FACE.size * .5
	_sale_face.z_index = 8
	_sale_face.hide()
	_sale_face.draw.connect(_draw_sale)
	_xfer_fx.name = "RequisitionBusFX"
	_xfer_fx.z_index = 9
	_xfer_fx.mouse_filter = MOUSE_FILTER_IGNORE
	_xfer_fx.hide()
	add_child(_xfer_fx, false, INTERNAL_MODE_BACK)
	_xfer_fx.draw.connect(_draw_xfer_traces)
	_sync_enemy_bars.call_deferred()


func _exit_tree() -> void:
	if is_instance_valid(_card_fx):
		_card_fx.queue_free()
	_gain_queue.clear()
	_gains.clear()
	RenderingServer.frame_pre_draw.disconnect(_sync_hand_occluders)
	if _drawer and _drawer.is_valid():
		_drawer.kill()
	if _hand_motion and _hand_motion.is_valid():
		_hand_motion.kill()
	if _magnet_motion and _magnet_motion.is_valid():
		_magnet_motion.kill()
	if _reroll_bus_tw and _reroll_bus_tw.is_valid():
		_reroll_bus_tw.kill()
	_clear_reroll_echoes()
	_xfer_traces.clear()
	if is_instance_valid(_salvage_rig):
		_salvage_rig.queue_free()
		_salvage_rig = null
	for node in _fg_sweeps:
		if is_instance_valid(node):
			node.queue_free()
	_fg_sweeps.clear()


func _sync_enemy_bars() -> void:
	if game and game.get("arena") and is_instance_valid(game.arena) and is_instance_valid(game.arena.unit_hud):
		var hide_foes: bool = visible and not game.fighting and not _auction_exit and (shop_open or shop_layer.visible)
		if game.arena.unit_hud.has_method("set_enemy_bars_hidden"):
			game.arena.unit_hud.set_enemy_bars_hidden(hide_foes)


func _configure(card: CARD, data: Dictionary, quote: Dictionary = {}) -> void:
	var kind := str(data.get("card_kind", "ship"))
	# Card.configure compares its display budget to cost. Include approved credit.
	var budget: int = game._energy
	if not quote.is_empty() and game._match._affordable(quote, card.cost):
		budget = maxi(budget, card.cost)
	# A frozen quote keeps its price, but does not reserve a print.
	var in_stock: bool = card.in_hand or kind != "ship" or game._match.pool.get(data.id, 0) > 0
	card.configure(data, budget, kind == "ship" and game.deployed(data.id), in_stock)
	if kind == "ship":
		card.tooltip_text = ""
		if card.in_hand and (game.fighting or data.get("level", 1) > 1):
			card.tooltip_text = "%s  Lv.%d" % [data.name, data.get("level", 1)]


func _launch(b: Instrument, p: Vector2, _ink: Color) -> void:
	var kick := sin(PI * minf(1., _recoil * 2.))
	var face := Rect2(Vector2.ZERO, b.size).grow(-2. if b.button_pressed else 0.)
	var ready: bool = not b.disabled and not game._units.is_empty()
	var hot := 0. if b.disabled else smoothstep(0., 1., maxf(b.heat, b.pulse))
	var state_col := (ACCENT.lerp(HOLO_ICE, .28 * hot) if ready else STEEL.lerp(DIM, .35))
	var body_col := Color("070d15", .84) if b.disabled else Color("08111b", .92).lerp(Color("0e1d2c", .96), hot)
	b.draw_rect(face, body_col)
	var rail_col := Color(HOLO_ICE, .14) if b.disabled else Color(HOLO_ICE, .26 + .24 * hot)
	b.draw_line(Vector2(face.position.x, face.position.y + .5), Vector2(face.end.x, face.position.y + .5), rail_col, 1.0, false)
	b.draw_line(Vector2(face.position.x, face.end.y - .5), Vector2(face.end.x, face.end.y - .5), Color(HOLO_ICE, .18 + .16 * hot), 1.0, false)
	# Calibrated Vernier short ticks echoing the top phase timer.
	for frac: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var tx := roundf(lerpf(face.position.x + .5, face.end.x - .5, frac)) + .5
		var th := 5. if (frac == 0.0 or frac == 1.0) else 3.
		b.draw_line(Vector2(tx, face.position.y + 1.), Vector2(tx, face.position.y + 1. + th),
				Color(state_col if (ready and frac == 0.5) else HOLO_ICE, .34 + .24 * hot), 1.0, false)
		if frac == 0.0 or frac == 1.0:
			b.draw_line(Vector2(tx, face.end.y - 1. - th), Vector2(tx, face.end.y - 1.),
					Color(HOLO_ICE, .26 + .18 * hot), 1.0, false)
	var span_w := (52. + 32. * hot) if ready else 36.
	var cx := face.get_center().x
	b.draw_rect(Rect2(roundf(cx - span_w * .5), face.position.y, roundf(span_w), 2.),
			Color(state_col, .94 if ready else .42))
	b.draw_rect(Rect2(roundf(cx - 18.), face.end.y - 2., 36., 2.),
			Color(state_col, (.52 + .34 * hot) if ready else .22))
	var icon_ink := Color(DIM, .52) if b.disabled else (HOLO_ICE.lerp(Color.WHITE, hot) if ready else DIM)
	SC_ICONS.draw_t2(b, Rect2(p - Vector2(20., 20.), Vector2(40., 40.)), &"engage", icon_ink)
	if not b.disabled and kick > .02:
		eve_selection_line(b, face, kick, ACCENT, HUD.HUD_CUT, true)
		holo_brackets(b, face.grow(lerpf(4., 0., kick)), Color(HOLO_ICE, .62 * kick), 10., false, 1.1, false)


# Keep native input, focus and rejection behaviour.
func _draw_instrument(b: Instrument, p: Vector2, ink: Color) -> void:
	match b.name:
		&"Refresh":
			_draw_refresh(b)
		&"ShopLock":
			_draw_shop_lock(b)
		&"ShopToggle":
			var hot := maxf(b.heat, b.pulse)
			var tint := (Color("ffbd93") if shop_open else ACCENT).lerp(Color.WHITE, hot)
			var face := Rect2(Vector2.ZERO, b.size)
			HUD.draw_hud_plate(b, face, Color("291a1c") if shop_open else Color("102331"), tint)
			var center := p + Vector2(-4., 4.) if shop_open else p
			SC_ICONS.draw_t2(b, Rect2(center - Vector2(18., 18.), Vector2(36., 36.)),
					&"shop_close" if shop_open else &"shop_open", tint)
			# Both atlas states depict a storefront. Mark the close action explicitly.
			if shop_open:
				b.draw_circle(Vector2(43., 13.), 11., Color("391d18"))
				b.draw_line(Vector2(37., 7.), Vector2(49., 19.), tint, 3., true)
				b.draw_line(Vector2(49., 7.), Vector2(37., 19.), tint, 3., true)
			if hot > .01:
				holo_brackets(b, face.grow(2.), Color(tint, hot), 9., false, 1.5, false)
		_:
			super._draw_instrument(b, p, ink)


static func _cost_tooltip(fee: int) -> String:
	return "已满级" if fee < 0 else ("免费" if fee == 0 else "%d 能量" % fee)


func _shop_heat(b: Instrument) -> float:
	var hot := 0. if b.disabled else maxf(b.heat, maxf(b.pulse, b._weight))
	return maxf(hot, b.rejection)


func _draw_shop_plate(b: Instrument, tint: Color, hot: float) -> void:
	if hot <= .02:
		return
	var face := Rect2(Vector2.ZERO, b.size)
	var border := chamfer_path(face.grow(-.5), 5.)
	b.draw_colored_polygon(border, Color(tint, .045 * hot))
	border.append(border[0])
	b.draw_polyline(border, Color(tint, .48 * hot), 1., true)
	b.draw_texture_rect(_radial, face, false, Color(tint, .08 * hot))
	holo_brackets(b, face.grow(-.5), Color(tint, .95 * hot), 7., false, 1.2, false)
	var tick := minf(36., roundf(b.size.x * .4))
	b.draw_rect(Rect2((b.size.x - tick) * .5, b.size.y - 1., tick, 1.), Color(tint, .88 * hot))


func _draw_shop_cost(b: Instrument, at: Vector2, fee: int, ink: Color, centered: bool) -> void:
	var label := str(fee)
	var font_size := 16 if centered else 17
	var icon_size := 15. if centered else 16.
	var num_w := ceilf(_figures.get_string_size(label, LEFT, -1, FONT.s(font_size)).x)
	var total := icon_size + 4. + num_w
	var x := roundf(at.x - (total * .5 if centered else total))
	SC_ICONS.draw_t2(b, Rect2(x, roundf(at.y - icon_size * .5), icon_size, icon_size), &"energy", ink)
	HUD._etched_str(b, _figures, x + icon_size + 4., at.y, num_w, label, font_size, ink, RIGHT)


func _draw_big_plate(b: Instrument, edge: Color, fill: Color, hot: float, reject: float) -> void:
	var k := b.size.x / 148.0
	var face := Rect2(Vector2.ZERO, b.size).grow(-.5)
	var poly := chamfer_path(face, maxf(4., roundf(7. * k)))
	var border_c := edge.lerp(Color.WHITE, .22 * hot).lerp(RED, reject)
	b.draw_colored_polygon(poly, fill)
	var loop := poly.duplicate()
	loop.append(loop[0])
	b.draw_polyline(loop, Color(border_c, .66 + .30 * hot), 1., true)
	if hot > .02:
		b.draw_texture_rect(_radial, face, false, Color(border_c, .10 * hot))
	holo_brackets(b, face, Color(border_c, .88), maxf(5., roundf(8. * k)), false, 1.25, false)


func _draw_refresh_disc(b: Instrument, edge: Color, fill: Color, hot: float, reject: float) -> void:
	var c := b.size * .5
	var r := minf(b.size.x, b.size.y) * .5 - 2.
	var col := edge.lerp(Color.WHITE, .22 * hot).lerp(RED, reject)
	b.draw_circle(c, r, fill)
	b.draw_arc(c, r, 0., TAU, 64, Color(col, .72 + .28 * hot), 2.2, true)
	b.draw_arc(c, r - 6., 0., TAU, 48, Color(col, .18 + .22 * hot), 1.0, true)
	if hot > .02:
		b.draw_texture_rect(_radial, Rect2(Vector2.ZERO, b.size), false, Color(col, .10 * hot))
	holo_brackets(b, Rect2(Vector2.ZERO, b.size).grow(-1.), Color(col, .82), 8., false, 1.2, false)


func _draw_refresh(b: Instrument) -> void:
	var press := roundf(b._weight)
	var hot := _shop_heat(b)
	var k := b.size.x / 148.0
	var cy := b.size.y * .5 + press
	var free_track: bool = bool(game._seats[0].get("free_track_active", false))
	var free := int(game._free_rerolls) > 0 or free_track
	var reject := b.rejection
	var disc := _shop_k() > 1.001
	if free:
		var green := Color("78c696")
		if disc:
			_draw_refresh_disc(b, green, Color("163a2c", .92), hot, reject)
		else:
			_draw_big_plate(b, green, Color("163a2c", .88), hot, reject)
		var ink := Color("b2f4cc").lerp(Color.WHITE, .25 * hot).lerp(RED, reject)
		var label := "免费刷新"
		var px_t := maxi(14, roundi(21. * k))
		var tw := ceilf(BOLD.get_string_size(label, LEFT, -1, FONT.s(px_t)).x)
		var iw := maxf(12., roundf(24. * k))
		var gap := maxf(4., roundf(7. * k))
		var total := iw + gap + tw
		var sx := roundf((b.size.x - total) * .5)
		SC_ICONS.draw_t2(b, Rect2(sx, roundf(b.size.y * .34 + press - iw * .5), iw, iw), &"reroll", ink)
		HUD._etched_str(b, BOLD, sx + iw + gap, b.size.y * .34 + press, tw + 2., label, px_t, ink, LEFT)
		var sub_txt := "本回合免费" if free_track else "剩余 %d 次" % int(game._free_rerolls)
		HUD._etched_str(b, BOLD, 0., b.size.y * .73 + press, b.size.x, sub_txt,
				maxi(12, roundi(16. * k)), Color("80d0a2").lerp(RED, reject), CENTER)
	else:
		var tint := (Color("82bee6") if _refresh_affordable else DIM).lerp(Color.WHITE, .18 * hot).lerp(RED, reject)
		if disc:
			_draw_refresh_disc(b, tint, Color("091824", .94), hot, reject)
		else:
			_draw_big_plate(b, tint, Color("091824", .90), hot, reject)
		# 刷新图标 + 能量图标 + 数字 1（表示花 1 星币/能量刷新），整体随按钮尺寸等比缩放居中
		var iw1 := maxf(14., roundf(30. * k))
		var iw2 := maxf(10., roundf(20. * k))
		var px_n := maxi(20, roundi(32. * k))
		var label_n := str(int(game.REROLL_COST))
		var nw := ceilf(_figures.get_string_size(label_n, LEFT, -1, FONT.s(px_n)).x)
		var g1 := maxf(5., roundf(12. * k))
		var g2 := maxf(3., roundf(5. * k))
		var total := iw1 + g1 + iw2 + g2 + nw
		var sx := roundf((b.size.x - total) * .5)
		SC_ICONS.draw_t2(b, Rect2(sx, cy - iw1 * .5, iw1, iw1), &"reroll", tint)
		SC_ICONS.draw_t2(b, Rect2(sx + iw1 + g1, cy - iw2 * .5, iw2, iw2), &"energy", tint)
		HUD._etched_str(b, _figures, sx + iw1 + g1 + iw2 + g2, cy, nw + 4., label_n, px_n, HOLO_ICE.lerp(RED, reject), LEFT)


func _draw_shop_lock(b: Instrument) -> void:
	var press := roundf(b._weight)
	var hot := _shop_heat(b)
	var k := b.size.x / 148.0
	var cy := b.size.y * .5 + press
	var locked: bool = b.button_pressed or bool(game.shop_locked)
	if locked:
		var amber := Color("e6be72").lerp(RED, b.rejection)
		_draw_big_plate(b, amber, Color("2a200e", .90), hot, b.rejection)
	else:
		_draw_big_plate(b, Color("6e9ebe"), Color("091420", .90), hot, b.rejection)
	var col := (Color("e6be72") if locked else Color("a5c8e1").lerp(Color.WHITE, .18 * hot)).lerp(RED, b.rejection)
	var label := "已锁定" if locked else "锁定"
	var px_t := maxi(13, roundi(20. * k))
	var tw := ceilf(BOLD.get_string_size(label, LEFT, -1, FONT.s(px_t)).x)
	var iw := maxf(12., roundf(26. * k))
	var gap := maxf(4., roundf(8. * k))
	var total := iw + gap + tw
	var sx := roundf((b.size.x - total) * .5)
	SC_ICONS.draw_t2(b, Rect2(sx, cy - iw * .5, iw, iw), &"lock", col)
	HUD._etched_str(b, BOLD, sx + iw + gap, cy, tw + 2., label, px_t, col, LEFT)


func _on_prob_input(event: InputEvent) -> void:
	if _shop_k() <= 1.001:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_prob_open = not _prob_open
		_apply_prob_layout()
		accept_event()


func _apply_prob_layout() -> void:
	if not is_instance_valid(prob_box) or _shop_k() <= 1.001:
		return
	if _prob_open:
		prob_box.size = Vector2(120., 172.)
		prob_box.scale = Vector2(_deck_k(), _deck_k())
		# 展开时向左下展开，落在空出来的战场空档，盖住刷新/锁定。
		prob_box.position = Vector2(roundf(1928. - 120. * _deck_k() - 16.), 600.)
	else:
		prob_box.scale = Vector2.ONE
		prob_box.size = Vector2(122., 52.)
		prob_box.position = Vector2(1928., 600.)
	prob_box.queue_redraw()


func _draw_prob_box(b: Control) -> void:
	if not is_instance_valid(b):
		return
	if _shop_k() > 1.001 and not _prob_open:
		# 手机横屏：收起态是小号「概率」胶囊，点按展开。
		var pill := chamfer_path(Rect2(1., 1., b.size.x - 2., b.size.y - 2.), 9.)
		b.draw_colored_polygon(pill, Color("0c1c28", .90))
		pill.append(pill[0])
		b.draw_polyline(pill, Color("73aac3", .78), 1.2, true)
		HUD._etched_str(b, BOLD, 0., b.size.y * .5, b.size.x, "概率", 24, Color("d6edf8"), CENTER)
		if b.get("tip_text") != null:
			b.set("tip_text", "")
		return
	var level := clampi(int(game._level), 1, 6)
	var odds: Array = MATCH_SYSTEMS.ODDS[level - 1]
	# 小标题牌（切角细框，不占大面板）
	var pill := chamfer_path(Rect2(0., 0., 112., 28.), 5.)
	b.draw_colored_polygon(pill, Color("0e1e2a", .82))
	pill.append(pill[0])
	b.draw_polyline(pill, Color("73aac3", .62), 1., true)
	HUD._etched_str(b, BOLD, 0., 14., 112., "当前概率", 14, Color("cde8f5"), CENTER)
	var names := ["护卫舰", "驱逐舰", "巡洋舰", "战列巡洋舰", "战列舰"]
	var parts: PackedStringArray = []
	for i in 5:
		var p := int(odds[i])
		var active := p > 0
		var cy := 45. + i * 27.
		var ic := Color("96d6f2") if active else Color(DIM, .42)
		var w := 18.0
		TIER.draw(b, Vector2(4., roundf(cy - w * TIER.aspect(i + 1) * .5)), w, i + 1, ic)
		HUD._etched_str(b, _figures, 34., cy, 64., "%d%%" % p, 16 if active else 15,
				Color("e1f2fc") if active else Color(DIM, .45), LEFT)
		parts.append("%s %d%%" % [names[i], p])
	if b.get("tip_text") != null:
		var fx_pct := roundi(EFFECT_TABLE.shop_rate(level) * 100.0)
		b.set("tip_text", "当前出货概率（Lv.%d）\n舰船品阶：%s。效应牌出现率 %d%%（每格独立判定，摇中后按吨位概率出品阶）；支援牌仅在指挥官升级时三选一获得。" % [level, " · ".join(parts), fx_pct])


func _shop_k() -> float:
	return MOBILE_SHOP_K if mobile_ui_k() > 1.001 else 1.0


func _deck_k() -> float:
	return mobile_ui_k()


func _offer_face() -> Vector2:
	return CARD.SHOP_FACE * _shop_k()


func _hand_scale() -> float:
	return HAND_SCALE * _deck_k()


func _combat_scale() -> float:
	return COMBAT_SCALE * _deck_k()


func _hand_reveal() -> float:
	return HAND_REVEAL * _deck_k()


func _offer_rect(card: Control) -> Rect2:
	return Rect2(card.position, card.size * card.scale)


func _slot(i: int, count: int, zoom := 1., tight := 0.) -> Rect2:
	# 手机横屏：商店卡牌整体放大 1.8×，四张牌按 410 间距重排（在 1920 基准内居中）。
	if tight <= 0.0 and _shop_k() > 1.001:
		var face := CARD.FACE * _shop_k()
		var pitch := 410.0
		var center := (DOCK.size - face) * .5
		center.x += (i - (count - 1) * .5) * pitch
		return Rect2(center.round(), face)
	# Keep the same screen width as the hand shrinks, so all eight cards fit.
	var room := (DOCK.size.x - 32.) / zoom - CARD.FACE.x
	var pitch := minf(lerpf(PITCH, CARD.FACE.x + TUCK_GAP / zoom, tight), room / maxi(1, count-1))
	var center := (DOCK.size-CARD.FACE)*.5
	center.x += (i-(count-1)*.5)*pitch
	return Rect2(center.round() if is_zero_approx(tight) else center, CARD.FACE)


# A refresh can supply a different number of offers. Keep existing card
# instances, including their hover and lock state, in their original order.
func _layout_offers(count: int) -> void:
	# 右侧上下两个大按钮（上锁定、下刷新）与左上概率小组始终先同步位置。
	var slot_n := maxi(1, count)
	var first_r := _slot(0, slot_n)
	var last_r := _slot(maxi(0, count - 1), slot_n)
	var left := DOCK.position.x + first_r.position.x
	var right := DOCK.position.x + last_r.position.x + last_r.size.x
	var dk := _deck_k()
	var group_h := lock_shop.size.y + reroll.size.y + SHOP_SPLIT_GAP * dk
	var top_y := roundf(OFFER_TOP + (_offer_face().y - group_h) * .5)
	var side_gap := SHOP_CARD_SIDE_GAP if _shop_k() <= 1.001 else 4.0
	var btn_x := roundf(right + side_gap)
	if _shop_k() > 1.001:
		# 手机横屏 1.8× 商店几乎占满 1920 画布，锁定/刷新放到右下屏幕余量区
		# （2340×1080 下画布右侧还有 210 逻辑像素），避开右侧六人榜与阵容按钮。
		# 锁定与刷新放到右侧竖列上半段（原榜单位置），与大能量球/开战胶囊留出间隔。
		btn_x = 1928.0
		top_y = 300.0
	else:
		prob_box.position = Vector2(roundf(left - 126.5), OFFER_TOP)
	_stock.set_home(lock_shop, Vector2(btn_x, top_y))
	_stock.set_home(reroll, Vector2(btn_x + 2.5, top_y + lock_shop.size.y + SHOP_SPLIT_GAP * dk))
	if offers.size() == count:
		return
	while offers.size() > count:
		var old: CARD = offers.pop_back()
		game._inspector.clear_preview(old)
		old.hide()
		old.queue_free()
	while offers.size() < count:
		var card := CARD.new()
		card.cost = game.SHIP_COST
		card.index = offers.size()
		card.card_pressed.connect(game._on_buy)
		shop_layer.mount(card, Rect2(Vector2.ZERO, CARD.SHOP_FACE))
		var sk := _shop_k()
		if sk > 1.001:
			card.scale = Vector2(sk, sk)
		offers.append(card)
	for i in count:
		offers[i].position = Vector2(DOCK.position.x + _slot(i, count).position.x, OFFER_TOP)
	shop_layer.queue_redraw()


func _layout_hand(zoom: float, poses: Array[Vector4] = []) -> void:
	var cards: Array = game.hand_cards()
	var count := clampi(cards.size() - page * PAGE, 0, PAGE)
	zoom = clampf(zoom, _combat_scale(), _hand_scale()) if game.fighting else _hand_scale()
	hand_layer.scale = Vector2.ONE * zoom
	for i in count:
		var card := hand[i] as HandCard
		var at := _slot(i, count, zoom, 1.).position
		var pose := poses[i] if not poses.is_empty() else card.fan_state()
		if poses.is_empty():
			pose.x = at.x + card._offset
		card.place_in_fan(at, 0., false, pose)


func _sync_hand_ink() -> void:
	# A pre-draw uniform upload is in time for the GPU, but too late to
	# re-shape this frame's glyphs. Resolve once before the ink children draw.
	var frame := Engine.get_process_frames()
	if _ink_frame != frame:
		_ink_frame = frame
		_sync_hand_occluders()


func _sync_hand_occluders() -> void:
	if not hand_layer.is_visible_in_tree():
		return
	var faces: Array[Transform2D] = []
	var bounds: Array[Rect2] = []
	var weights: Array[float] = []
	for card in hand:
		var pose := card.get_global_transform_with_canvas() * card._face_transform()
		faces.append(pose)
		bounds.append(pose * Rect2(Vector2.ZERO, CARD.FACE))
		var drawn := card.visible and card.modulate.a > .001 and not card.ship.is_empty()
		weights.append(card.occluder_weight() * (card as HandCard).delivery_alpha if drawn else 0.)
	for i in hand.size():
		var back := hand[i]
		if not back.visible:
			continue
		# Preserve the raised face and the nearest overlapping sibling, even
		# while a dragged card crosses the fan in the opposite direction.
		var first := -1
		var second := -1
		var exposed_right := CARD.TITLE_RIGHT
		var header_right := CARD.TITLE_RIGHT
		var covered_left := 0.
		var area := bounds[i].grow(18. * faces[i].x.length())
		for j in hand.size():
			if weights[j] <= .001 or not area.intersects(bounds[j]):
				continue
			if hand[j].z_index < back.z_index or (hand[j].z_index == back.z_index and j <= i):
				continue
			if back.z_index == 0 and weights[j] > .1:
				# B's x=0 rail expressed in A's coordinates. Intersect at the
				# title baseline, and also at the header for opposing tilts.
				var to_front := faces[j].affine_inverse() * faces[i]
				var cut := -(to_front.origin.x + to_front.y.x * 224.) / to_front.x.x
				if cut > 75.:
					exposed_right = minf(exposed_right, clampf(cut - 9., 102., CARD.TITLE_RIGHT))
					var top := -(to_front.origin.x + to_front.y.x * 12.) / to_front.x.x
					header_right = minf(header_right, top - 9.)
				elif hand[j].z_index > 0:
					# For a few frames the rising card can still cover the next
					# card from the left. Reveal each label only as it clears.
					var edge := CARD.FACE.x - to_front.origin.x - minf(to_front.y.x * 187., to_front.y.x * 290.)
					covered_left = maxf(covered_left, edge / to_front.x.x)
			if first < 0 or hand[j].z_index > hand[first].z_index:
				second = first
				first = j
			elif second < 0 or hand[j].z_index > hand[second].z_index:
				second = j
		back.set_exposure(exposed_right, minf(header_right, exposed_right), covered_left)
		if first >= 0:
			back.sync_ink_pose(faces[i])
		for slot in 2:
			var j := first if slot == 0 else second
			if j < 0:
				back.set_occluder(slot)
			else:
				back.set_occluder(slot, faces[j].affine_inverse() * faces[i], weights[j])


func _part_hand(focus: int) -> void:
	var count := mini(PAGE, int(game.hand_cards().size()) - page * PAGE)
	if focus < 0 or focus >= count or count < 2 or hand[1].position.x - hand[0].position.x >= CARD.FACE.x:
		for card in hand:
			card.part(0.)
		return
	var overlap := maxf(0., CARD.FACE.x - hand[1].position.x + hand[0].position.x)
	var last := count - 1
	# Share the space for the lifted face across the other gaps. Reserve
	# the outer corners of tilted cards, including the spring's overshoot.
	var room_left := maxf(0., hand[0].position.x - 13.)
	var room_right := maxf(0., DOCK.size.x - hand[last].position.x - CARD.FACE.x - 13.)
	var spread := maxf(17., overlap + 14.)
	var focus_shift := 0.
	var neighbor_shift := 0.
	if focus < last:
		focus_shift = -spread * focus / maxi(1, last - 1)
		neighbor_shift = spread + focus_shift
		if focus == last - 1:
			neighbor_shift = minf(room_right, spread * .5)
			focus_shift = neighbor_shift - spread
	for i in hand.size():
		var shift := 0.
		if i < focus:
			# Limit how much each earlier gap compresses in an eight-card fan.
			var near := maxf(focus_shift - 17., -room_left - 18. * (focus - 1))
			shift = lerpf(maxf(-room_left, near), near, float(i) / maxi(1, focus - 1))
		elif i == focus:
			shift = focus_shift
		elif i < count:
			shift = lerpf(minf(room_right, neighbor_shift), neighbor_shift, float(last - i) / maxi(1, last - focus - 1))
		hand[i].part(shift, hand[focus] if i == focus + 1 else null)


func close_shop_on_blank_press() -> void:
	if not shop_open or game.fighting or game._desk or _auction_exit or not is_visible_in_tree() or sale_zone.visible:
		return
	# The field already owns this press. Don't interrupt another pointer's drag.
	for row in [offers, hand]:
		for card: CARD in row:
			if card._dragging or card._press.is_finite():
				return
	_set_shop_open(false)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or (game.fighting and event is InputEventMouse)):
		return
	if HUD.modal_blocks_input(game, self):
		return
	if game.fighting and event is InputEventMouse:
		# Keep dispatched positions for emulated pointers and viewport replays.
		_combat_pointer = event.position
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_S \
			and not event.is_command_or_control_pressed() and not event.alt_pressed \
			and is_visible_in_tree() and not game.fighting and not game._desk:
		toggle_shop()
		(toggle as Instrument).flash()
		get_viewport().set_input_as_handled()


func toggle_shop() -> void:
	if not game.can_open_shop():
		return
	if game and game._inspector:
		game._inspector.clear_preview()
	game._field.cancel_drag()
	_set_shop_open(not shop_open)


func _set_shop_open(open: bool) -> void:
	shop_open = open
	_header_converge = 1.
	_sync_controls()
	_swap_layers(false, false)
	EveUiAudio.play("deck.shop" if shop_open else "deck.hand")
	_sync_enemy_bars()


func _sell_hand(index: int) -> void:
	if game._prep_blocked():
		return
	var slot := index - page * PAGE
	if slot >= 0 and slot < hand.size():
		stage_hand_salvage(index, hand[slot].get_global_rect().get_center())
	game.salvage(index, true)


func _play(index: int) -> void:
	if not game._prep_blocked():
		if _at_capacity(index):
			_cap_age = 0.
		game.play_hand_card(index)


func _at_capacity(index: int) -> bool:
	# A matching ship or tactic/equip card never triggers the population cap warning.
	var cards: Array = game.hand_cards()
	if game._desk or index < 0 or index >= cards.size():
		return false
	var c: Dictionary = cards[index]
	if str(c.get("card_kind", "ship")) != "ship":
		return false
	return game._units.size() >= game._cap() and not game.deployed(c.id)


func _drag_hand(index: int, point: Vector2, released: bool, origin: Vector2) -> void:
	if game.fighting or game._desk:
		return
	if not released:
		game.cancel_card_target()
	elif _sale_target_at(get_global_transform().affine_inverse() * point) != SaleTarget.NONE:
		# The field's non-ship branch would otherwise cast the core on release.
		var cards: Array = game.hand_cards()
		if index >= 0 and index < cards.size() and MATCH_SYSTEMS.can_sell_tactic(cards[index]):
			show_sale(cards[index], point, origin)
			game._field._finish_sale_drop(index, true, point)
			return
	# Mirror the field's deployment boundary. Returning to hand or selling is silent.
	if released and _at_capacity(index) and _sale_target_at(get_global_transform().affine_inverse() * point) == SaleTarget.NONE:
		var cursor: Vector2 = game._field.get_global_transform().affine_inverse() * point
		if cursor.y < position.y + DOCK.position.y and game.arena.board.is_mine_zone(game.arena.screen_to_cell(point).x):
			_cap_age = 0.
	game._field.drag_from_hand(index, point, released, origin)


func _sync_controls() -> void:
	var cards: Array = game.hand_cards()
	_prep.present(self, not game.fighting or game.can_open_shop())
	_stock.present(self, shop_open and (not game.fighting or game.can_trade_shop()))
	_pages.present(self, cards.size() > PAGE)
	_hand_label.present(self, cards.size() > PAGE)
	toggle.hide()
	_sync_box_state()
	sync_lock()
	_header.queue_redraw()
	shop_layer.queue_redraw()
	queue_redraw()
	_sync_enemy_bars()


func sync_lock() -> void:
	for card in offers:
		var order := card.index if game.shop_locked else offers.size()-1-card.index
		card.set_locked(game.shop_locked, .046 * order)
	lock_shop.set_pressed_no_signal(game.shop_locked)
	lock_shop.accessibility_name = "解锁商店" if game.shop_locked else "锁定商店"
	lock_shop.set_meta(&"hover_label", "")
	lock_shop.accessibility_description = "保留当前商品至下一回合，届时自动解锁；锁定期间仍可手动刷新"
	reroll.disabled = false  # 锁定只锁回合末自动刷新，手动刷新始终可点
	lock_shop.queue_redraw()
	shop_layer.queue_redraw()
	queue_redraw()


func _clear_reroll_echoes() -> void:
	for e in _reroll_echoes:
		if is_instance_valid(e):
			e.queue_free()
	_reroll_echoes.clear()
	for e in _req_echoes:
		if is_instance_valid(e):
			e.queue_free()
	_req_echoes.clear()


func _swap_layers(deal := false, clear_preview := true) -> void:
	if clear_preview and game and game._inspector:
		game._inspector.clear_preview()
	_clear_reroll_echoes()
	if _reroll_bus_tw and _reroll_bus_tw.is_valid():
		_reroll_bus_tw.kill()
	_reroll_bus = 1.
	_shop_fx.queue_redraw()
	if not hand_layer.visible:
		hand_layer.position.x = DOCK.position.x
		hand_layer.reveal = 1.
		hand_layer.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED
		hand_layer.show()
	if _drawer:
		_drawer.kill()
	_drawer = create_tween().set_parallel() if shop_open or shop_layer.visible else null
	shop_layer.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED if shop_open else MOUSE_BEHAVIOR_DISABLED
	if shop_open:
		var reversing := _shop_closing
		_shop_closing = false
		if reversing:
			_drawer.tween_method(_drawer_pose, _shop_close_t, 0., _shop_close_t)
		else:
			shop_layer.position = SHOP_DOCK.position + Vector2(0., -12.)
			shop_layer.modulate.a = 0.
			shop_layer.show()
			_shop_scan = 0.
			_drawer.tween_method(func(v: float):
				_shop_scan = v
				shop_layer.queue_redraw(), 0., 1., .28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			_deal(offers, .016)
		# A quick double toggle can interrupt the original entrance mid-fade.
		_drawer.tween_property(shop_layer, "position", SHOP_DOCK.position, .28).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_drawer.tween_property(shop_layer, "modulate:a", 1., .24).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	elif shop_layer.visible:
		_shop_closing = true
		var duration := _close_duration()
		# Feed real seconds into each stage. A global easing curve distorts
		# the interval between neighbouring columns at either end.
		_drawer.tween_method(_drawer_pose, _shop_close_t, duration, maxf(0., duration - _shop_close_t))
		_drawer.tween_callback(_finish_shop_close).set_delay(maxf(0., duration - _shop_close_t))
	if deal and not shop_open:
		_deal(hand, .02)
	hand_layer.size = DOCK.size
	_sync_hand_pose()
	_sync_enemy_bars()


func _sync_hand_pose(relayout := false) -> void:
	var rest := smoothstep(0., 1., _combat_rest) if game.fighting else 0.
	var draft := smoothstep(0., 1., _draft_tuck) if not game.fighting else 0.
	# Keep the portrait and name visible. The keyword row starts below the viewport.
	var drop := DRAFT_DROP * draft + COMBAT_DROP * rest
	hand_layer.position.y = size.y - _hand_reveal() + drop
	var shade := Color.WHITE.lerp(DRAFT_SHADE, draft)
	hand_layer.modulate = Color.WHITE if game.fighting else shade
	for card in hand:
		card.reserve_tuck = 0.
		card.slate_back = draft
		card.dock_lift = COMBAT_PRINT_LIFT * rest
	if relayout and not game.fighting:
		_layout_hand(_hand_scale())


func _update_hand_dock(delta: float, hovered: CARD) -> void:
	if _settling:
		return
	var drafting: bool = not game.fighting and game._tactical_rail != null and game._tactical_rail._expanded()
	var draft := move_toward(_draft_tuck, float(drafting), delta / .20)
	var target := 0.
	if game.fighting:
		# Use the canvas datum for entry. A raised card stays inspectable above it.
		var pointer := _combat_pointer if _combat_pointer.is_finite() else get_viewport().get_mouse_position()
		var local := get_global_transform_with_canvas().affine_inverse() * pointer
		if position.y + local.y <= COMBAT_REVEAL_Y and not (hovered is HandCard or previous.is_hovered() or next.is_hovered()):
			target = 1.
	var rest := move_toward(_combat_rest, target, delta / .18)
	if rest != _combat_rest or draft != _draft_tuck:
		_draft_tuck = draft
		_combat_rest = rest
		_sync_hand_pose(true)


func _update_card_focus(delta: float) -> void:
	var hovered := get_viewport().gui_get_hovered_control() as CARD
	_update_hand_dock(delta, hovered)
	if game.fighting:
		return
	for card in hand:
		card.selected_in_hand = card.visible and card.index == game._armed_hand_index
	var blend := 1. - exp(-25. * delta)
	for row in [offers, hand]:
		for card: CARD in row:
			if not card.visible:
				continue
			var target := Color.WHITE
			if hovered:
				target = Color.WHITE if card == hovered else PEER_SHADE
			# The ink stays at full contrast. Only the optics respond to focus.
			var current := card._surface.modulate
			if current == target:
				continue
			var tint := current.lerp(target, blend)
			if tint.is_equal_approx(target):
				tint = target
			card._surface.modulate = tint


func _close_duration() -> float:
	# Five columns finish in 156 + 4 × 16 ms.
	return COLUMN_CLOSE + maxi(0, offers.size() - 1) * COLUMN_DELAY


func _drawer_pose(elapsed: float) -> void:
	_shop_close_t = elapsed
	_shop_scan = 1. - smoothstep(.035, _close_duration(), elapsed)
	for card in offers:
		var local := clampf((elapsed - card.index * COLUMN_DELAY) / COLUMN_CLOSE, 0., 1.)
		var ink := 1. - smoothstep(0., .12, local)
		var t := clampf((local - .12) / .64, 0., 1.)
		# The travelling lip masks the unscaled portrait. Only the bare rail
		# collapses vertically into the header at the end of each stagger.
		var fold := t + (1. - t) * lerpf(t, pow(t, 4.), .85)
		var latch := clampf((local - .68) / .32, 0., 1.)
		var height := (1. - latch) * (1. - .6 * latch)
		card.pivot_offset = Vector2.ZERO
		card._finish.set_shader_parameter("drawer_shutter", fold)
		card.scale = Vector2(1., maxf(.0001, height))
		card.position.y = lerpf(OFFER_TOP, SHOP_RAIL_Y, smoothstep(.12, .68, local))
		# Avoid a singular Control transform on the last frame of a reversible fold.
		var visible_alpha := smoothstep(0., .035, height)
		card._ink.self_modulate.a = ink * visible_alpha
		card._surface.self_modulate.a = visible_alpha
		card.sync_offer_input()
	shop_layer.queue_redraw()


func _finish_shop_close() -> void:
	_shop_closing = false
	shop_layer.hide()
	shop_layer.position = SHOP_DOCK.position
	shop_layer.modulate.a = 1.
	_drawer_pose(0.)
	_sync_enemy_bars()


func _deal(cards: Array[CARD], base_delay := 0.) -> void:
	# Staggered 32ms shop / 24ms hand blueprint-to-curtain materialization.
	for i in cards.size():
		if cards[i].visible and not _pending_gain(cards[i].ship):
			cards[i].deal(base_delay + i * (.024 if cards[i].in_hand else .032))


func _turn(step: int) -> void:
	var destination := page + step
	if game._desk or destination < 0 or destination*PAGE >= game.hand_cards().size():
		return
	game._field.cancel_drag()
	game._inspector.clear_preview()
	_header_converge = 1.
	EveUiAudio.play("deck.page")
	refresh(false, destination)


func _sweep(layer: SURFACE, cards: Array[CARD], travel: Vector2, detach := false) -> void:
	if not layer.is_visible_in_tree():
		return
	# A second swap retires the earlier sweep faster without cutting off its
	# visible tail. Single-card hand deploys mount on a foreground layer (z=6)
	# above remaining hand cards so the laser dematerialization is never buried.
	var is_single_hand := layer == hand_layer and cards.size() == 1 and absf(travel.y) > absf(travel.x)
	var is_hand_deploy := is_single_hand and travel.y < 0.
	var row := SURFACE.new()
	row.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	if detach or is_single_hand:
		add_child(row)
		row.position = layer.get_transform().origin
		row.scale = layer.scale
		row.modulate = Color.WHITE if is_hand_deploy else layer.modulate
		if is_single_hand:
			row.z_index = 6
		_fg_sweeps.append(row)
		row.tree_exited.connect(func(): _fg_sweeps.erase(row), CONNECT_ONE_SHOT)
	else:
		layer.add_child(row)
		layer.move_child(row, 0)
	var echoes: Array[CARD] = []
	for card in cards:
		if not is_same(card.ship, _played) and not _pending_gain(card.ship) and card.visible and not card.ship.is_empty() and card.modulate.a > 0.:
			var echo := HandCard.new() if card is HandCard else CARD.new()
			echo.snapshot(card, is_hand_deploy)
			row.mount(echo, card.get_rect())
			if echo is HandCard and not is_hand_deploy:
				echo.read_only = card.read_only
				echo.dock_lift = card.dock_lift
				echo._surface.modulate = card._surface.modulate
			echoes.append(echo)
	if not row.get_child_count():
		row.queue_free()
		return
	var prior: Tween = _exits.get(layer)
	if prior and prior.is_valid():
		prior.set_speed_scale(2.5)
	var motion := row.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_exits[layer] = motion
	var single_hand := layer == hand_layer and echoes.size() == 1 and absf(travel.y) > absf(travel.x)
	if single_hand and travel.y < 0.:
		# V10 Hand-Origin Deploy: dematerialize cleanly at resting home hand slot (z=6), leaving 3D board 100% clear.
		echoes[0].set_dissolve_mode(0)
		var slot_top := (echoes[0].get_transform() * echoes[0]._snapshot_pose) * Vector2(CARD.FACE.x * .5, 0.)
		_spawn_hand_uplink_tick(row.position + slot_top * layer.scale.x,
				CARD.GOLD if (echoes[0].elite or echoes[0].merge) else ACCENT)
		motion.tween_property(row, "position", row.position + Vector2(0., -20.), .32)
		motion.tween_method(echoes[0].set_dissolve, 0., 1., .32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	elif single_hand and travel.y > 0.:
		# Fallback programmatic salvage (drag salvages use _spawn_salvage_dismantle at z=10).
		echoes[0].set_dissolve_mode(1)
		motion.tween_property(row, "position", row.position + Vector2(0., 22.), .36)
		motion.tween_method(echoes[0].set_dissolve, 0., 1., .36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	else:
		# Page turn or compact-hand sweep: clean louver fold + lateral glide.
		motion.tween_property(row, "position", row.position + travel * .85, .30)
		for echo in echoes:
			motion.tween_method(echo.set_shutdown, 0., 1., .28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.finished.connect(row.queue_free)


func _redistribute(count: int, direction: int) -> void:
	# A slot can be reused by a different copy of the same hull. Match the
	# dictionaries by identity before configuring ANY of the new occupants.
	var poses: Array[Vector4] = []
	var animate := hand_layer.is_visible_in_tree()
	var focus := -1
	var all_cards: Array = game.hand_cards()
	for i in count:
		var card := hand[i]
		var data: Dictionary = all_cards[i + page*PAGE]
		var pose := Vector4.INF
		if animate and not direction:
			for old in hand:
				if old.visible and is_same(old.ship, data):
					pose = old.fan_state()
					break
			if get_viewport().gui_get_hovered_control() == card:
				focus = i
		poses.append(pose)
		if _pending_gain(data):
			card.reset_deal()
		elif direction:
			card.page_in(direction, i if direction > 0 else count-1-i)
		elif not card.visible or not is_same(card.ship, data):
			card.reset_deal()
			if animate and not game.fighting and not pose.is_finite() and _purchased_slot < 0:
				card.deal(.045)
	_layout_hand(hand_layer.scale.x, poses)
	_part_hand(focus)


func refresh(reveal_last := false, requested_page := page) -> void:
	hand_layer.queue_redraw()
	var cards_all: Array = game.hand_cards()
	var last := maxi(0, ceili(float(cards_all.size()) / PAGE) - 1)
	var destination := last if reveal_last else clampi(requested_page, 0, last)
	if (reveal_last or _prize) and not transfer_card.is_empty():
		var transfer_idx := cards_all.find_custom(func(c): return is_same(c, transfer_card))
		if transfer_idx >= 0:
			destination = floori(float(transfer_idx) / PAGE)
	var direction := signi(destination - page) if hand_layer.is_visible_in_tree() else 0
	if direction:
		_sweep(hand_layer, hand, Vector2(-176 * direction, 0))
	elif cards_all.size() < _hand_count:
		# Preserve just the removed card while its neighbours reclaim the slot.
		# Merges and staged Salvage Bay dismantles already own foreground FX copies.
		var has_staged := _staged_salvage.has("ref")
		for old in hand:
			if old.visible and old != _merge_source \
					and not (has_staged and is_same(old.ship, _staged_salvage["ref"])) \
					and not cards_all.any(func(c): return is_same(c, old.ship)):
				var travel := Vector2.DOWN if game._energy > _balance else Vector2.UP
				_sweep(hand_layer, [old], travel * 132.)
	_played = {}
	_merge_source = null
	page = destination
	if not game.fighting:
		_layout_offers(game._offers.size())
	previous.disabled = page == 0
	next.disabled = page == last
	_sync_controls()
	_sync_empty()
	var count := mini(PAGE, cards_all.size() - page * PAGE)
	_redistribute(count, direction)
	for i in PAGE:
		var idx := i + page * PAGE
		var card := hand[i] as HandCard
		card.read_only = game.fighting
		card.mouse_default_cursor_shape = CURSOR_ARROW if game.fighting else CURSOR_POINTING_HAND
		card.index = idx
		card.visible = i < count
		if card.visible:
			card.size = CARD.FACE
			var data: Dictionary = cards_all[idx]
			_configure(card, data)
			card.delivery_alpha = .12 if _pending_gain(data) else 1.
		else:
			card.delivery_alpha = 1.
			card.cancel_press()
			card._reset_drag()
			game._inspector.clear_preview(card)
	# 战斗期间仍刷新能量读数与货架（可点开商店买牌/刷新），手牌保持只读。
	_sync_energy()
	# Take one wallet snapshot for all shop quotes.
	var quote: Dictionary = game._seats[0].duplicate()
	quote.coins = game._energy
	if game._units.size() < game._cap():
		_cap_age = 1.
	for i in offers.size():
		var data: Dictionary = game._offers[i]
		offers[i].visible = not data.is_empty()
		if data.is_empty():
			game._inspector.clear_preview(offers[i])
			continue
		offers[i].cost = game.shop_cost(i)
		if data.get("is_effect_card", false):
			data = data.duplicate(true)
			data["cost"] = offers[i].cost
		_configure(offers[i], data, quote)
	if not transfer_card.is_empty():
		if game._desk:
			_prize = true
			var won: int = game._desk.book.holding(0)
			if won >= 0:
				_lot_zoom = game._desk._cards[won].scale.x
		elif not _prize:
			_receive_card()
	_hand_count = cards_all.size()
	_refresh_cost = 0 if (game._free_rerolls > 0 or game._seats[0].get("free_track_active", false)) else game.REROLL_COST
	_refresh_affordable = game._match._affordable(quote, _refresh_cost)
	reroll.accessibility_name = "免费刷新剩余 %d 次" % game._free_rerolls if _refresh_cost == 0 else "刷新商店    " + _cost_tooltip(_refresh_cost)
	# 按钮本身已带文字/费用读数，不再弹 hover_label 小标签避免压到左侧卡牌。
	reroll.queue_redraw()
	lock_shop.queue_redraw()
	if is_instance_valid(prob_box):
		prob_box.queue_redraw()
	wallet.accessibility_name = "当前能量    %d\n下回合收入 +%d" % [game._energy, _income()]
	fleet.accessibility_name = "上阵    %d / %d    战力 %d\n右键直接出售，拖动调整阵位" % [
			game._units.size(), game._cap(), game.power()]
	queue_redraw()


func _income() -> int:
	# 不设存储上限；显示下一回合按阶段发放的能量。
	return game.energy_income(game._round + 1)


func _rolling_energy() -> float:
	return lerpf(_energy_from, _balance, smoothstep(0., .45, _energy_age))


func _sync_energy() -> void:
	# Credit allows negative balances, including -1.
	if _has_balance and _balance == game._energy:
		return
	if _has_balance:
		_energy_from = _rolling_energy()
		_change = game._energy - _balance
		_energy_age = 0.
	else:
		_has_balance = true
	_balance = game._energy
	_shop_wallet.queue_redraw()
	_sync_box_state()


func _sync_box_state() -> void:
	if shop_box == null or box_shop_zone == null or box_fight_zone == null or not is_instance_valid(game):
		return
	var in_combat: bool = bool(game.fighting)
	# 战斗期间只留左侧能量/商店区常驻；交叉剑开战区隐藏，备战恢复。
	if box_fight_zone.visible == in_combat:
		box_fight_zone.visible = not in_combat
	box_shop_zone.accessibility_name = "加速轨道开关 · 当前能量 %d" % game._energy
	box_shop_zone.tooltip_text = "加速轨道（商店）\n当前能量 %d，左侧暗色 +%d 为下回合收入\n点击数字区%s加速轨道%s" % [
			game._energy, _income(), "关闭" if shop_open else "打开", "" if in_combat else "  [S]"]
	box_fight_zone.disabled = game._online_active
	box_fight_zone.accessibility_name = "自动开战" if game._online_active else "开始战斗"
	box_fight_zone.tooltip_text = "开始战斗\n点击交叉剑立即开战（准备时间归零也会自动开战）\n剩余准备时间：%d 秒" % maxi(0, ceili(float(game.time_left)))
	if game._online_active:
		box_fight_zone.tooltip_text = "联机对局由服务器自动开战"
	shop_box.queue_redraw()
	box_shop_zone.queue_redraw()
	box_fight_zone.queue_redraw()


func _on_box_fight() -> void:
	if not is_instance_valid(game) or game.fighting:
		return
	if game._online_active or game._prep_blocked():
		return
	game._on_battle()


# 提醒规则：对手已就绪或准备时间 ≤10 秒时，右侧交叉剑呼吸提醒开战；若商店还有未选购卡牌，左侧数字同步呼吸提醒去选牌。
func _update_box_breathing(delta: float) -> void:
	if shop_box == null or not is_visible_in_tree() or not is_instance_valid(game):
		return
	_box_time += delta
	var active: bool = not bool(game.fighting) and not bool(game._prep_blocked())
	var urgent: bool = active and (float(game.time_left) <= 10.0 or _opponent_ready_hint())
	var unselected := false
	for c in offers:
		if is_instance_valid(c) and c.visible and not c.ship.is_empty():
			unselected = true
			break
	var want_shop := urgent and unselected
	var want_fight := urgent
	if want_shop != _remind_shop or want_fight != _remind_fight:
		_remind_shop = want_shop
		_remind_fight = want_fight
		shop_box.queue_redraw()
	var sec := maxi(0, ceili(float(game.time_left)))
	if sec != _box_last_sec:
		_box_last_sec = sec
		_sync_box_state()
	if shop_box.is_visible_in_tree():
		box_shop_zone.queue_redraw()
		box_fight_zone.queue_redraw()


func _opponent_ready_hint() -> bool:
	if ("enemy_ready" in game) and bool(game.get("enemy_ready")):
		return true
	if "_seats" in game and "opponent" in game:
		var seats: Array = game.get("_seats")
		var idx := int(game.get("opponent"))
		if idx >= 0 and idx < seats.size() and seats[idx] is Dictionary:
			return bool(seats[idx].get("ready", false))
	return false


func show_result() -> void:
	# Lift the compact row clear of the bottom-centre combat result.
	_settling = true
	if is_instance_valid(_hand_motion):
		_hand_motion.kill()
	_hand_motion = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_hand_motion.tween_method(_layout_hand, hand_layer.scale.x, _combat_scale(), .26)
	_hand_motion.tween_property(hand_layer, "position:y", DOCK.position.y, .26)


func _deck_visibility() -> void:
	# The battle controller hides CommandDeck directly on auction entry.
	# Finish that exit below the exchange, outside the visibility notification.
	if not visible and game._desk and not _auction_exit:
		_auction_exit = true
		_depart_for_auction.call_deferred()
	_sync_enemy_bars()


func _depart_for_auction() -> void:
	if _auction_exit and is_inside_tree():
		slide(false, DOCK_TRAVEL, 0., .29)
		show()
		_sync_enemy_bars()


func collapse(combat: bool, show_hand := false, deal := true) -> void:
	if _hand_motion:
		_hand_motion.kill()
	_draft_tuck = 0.
	_combat_rest = 0.
	_combat_pointer = Vector2.INF
	_settling = false
	_sync_hand_pose()
	for face in hand:
		face.selected_in_hand = false
		if combat:
			# A purchase can still have a pending alpha tween when combat starts.
			face.reset_deal()
			face._surface.modulate = Color.WHITE
		face.modulate = Color.WHITE
	if combat:
		# Collapse only the shop. An open hand stays on its current page.
		_engage_surge = 0.
		_effect(.42, _draw_engage_surge)
		var from_shop := shop_open
		shop_open = false
		refresh()
		if from_shop:
			_swap_layers()
		_hand_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_hand_motion.tween_method(_layout_hand, hand_layer.scale.x, _combat_scale(), .28)
		_sync_enemy_bars()
		return
	_auction_exit = false
	# The exchange passes the lot in the hidden deck's local coordinates.
	if _prize and _purchase_origin.is_finite():
		_purchase_origin = get_transform() * _purchase_origin
	if hand_layer.is_visible_in_tree() and hand_layer.scale.x < _hand_scale() and not show_hand:
		# Preserve the combat hand while restoring prep scale.
		_sweep(hand_layer, hand, Vector2(0, 162), true)
		hand_layer.hide()
	slide(true, DOCK_TRAVEL, 0., .38)
	hand_layer.pivot_offset = Vector2(DOCK.size.x * .5, 0.)
	hand_layer.size = DOCK.size
	_layout_hand(_hand_scale())
	# A winning receipt lands directly on the page holding the new ship.
	# 进游戏与每次整备（含抢头彩归来）默认展开加速轨道；玩家仍可点击右下双区框手动切换。
	shop_open = true
	_sync_controls()
	_swap_layers(deal)
	_sync_enemy_bars()


# Wait for the final combined hand before consuming the transfer target.
func deliver_auction_prize() -> void:
	if _prize:
		_prize = false
		_receive_card(true)


func _draw_engage_surge(fx: SURFACE) -> void:
	# Delicate 1px cold ice-steel hairline expansion & 4px -> 0px corner caliper settle (zero block flash).
	var t := clampf(fx.reveal, 0., 1.)
	var btn_r := ENGAGE_RECT
	var exp_k := 1. - pow(1. - minf(1., t / .58), 4.)
	var span := (btn_r.size.x - 16.) * exp_k
	var cx := btn_r.get_center().x
	fx.draw_line(Vector2(cx - span * .5, btn_r.position.y + 1.), Vector2(cx + span * .5, btn_r.position.y + 1.),
			Color(ACCENT, (1. - t) * .64), 1.0, false)
	holo_brackets(fx, btn_r.grow(lerpf(4., 0., exp_k)), Color(ACCENT, (1. - t) * .68), 9., false, 1.0, false)


func rerolled() -> void:
	# V8 Two-Beat Shop Bay Purge & Foreground Laser Scanner Materialization:
	# Beat 1 (0.00..0.20s): Outgoing echoes eject upward (-32px) with 5-band architectural louver shear & de-index wipe.
	# Foreground Scanner Bus (z=8, ABOVE cards): full-height vertical avionics caliper sweeps left-to-right across all 4 slots.
	# Beat 2 (0.014..0.396s): Incoming offers rise (+32 -> 0) & print top-to-bottom from cold-cyan hull blueprint wireframe.
	_clear_reroll_echoes()
	if _reroll_bus_tw and _reroll_bus_tw.is_valid():
		_reroll_bus_tw.kill()
	_shop_closing = false
	_shop_close_t = 0.
	_shop_scan = 1.
	_reroll_bus = 0.
	shop_layer.size = SHOP_DOCK.size
	shop_layer.clip_contents = false
	if shop_layer.is_visible_in_tree():
		for i in offers.size():
			var card := offers[i]
			if card.visible and not card.ship.is_empty() and card.modulate.a > .05:
				var echo := CARD.new()
				echo.snapshot(card)
				shop_layer.mount(echo, card.get_rect())
				shop_layer.move_child(echo, 0)
				_reroll_echoes.append(echo)
				var delay_out := i * .022
				var out_tw := echo.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
				out_tw.tween_property(echo, "position:y", card.position.y - 32., .14).set_delay(delay_out)
				out_tw.tween_method(echo.set_shutdown, 0., 1., .14).set_delay(delay_out)
				out_tw.chain().tween_callback(func():
					_reroll_echoes.erase(echo)
					echo.queue_free())
	_shop_fx.queue_redraw()
	_reroll_bus_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_reroll_bus_tw.tween_method(func(v: float):
		_reroll_bus = v
		_shop_fx.queue_redraw()
		shop_layer.queue_redraw(), 0., 1., .34)
	# Incoming stock can refill a previously hidden, purchased slot.
	for i in mini(offers.size(), game._offers.size()):
		if not game._offers[i].is_empty():
			offers[i].deal(.014 + i * .034)


func _draw_shop_fx() -> void:
	if _reroll_bus >= .998 or offers.is_empty():
		return
	var u := clampf(_reroll_bus, 0., 1.)
	var env := sin(PI * clampf(u * 1.04, 0., 1.))
	if env <= .01:
		return
	var x0 := offers[0].position.x - 16.
	var x1 := _offer_rect(offers[-1]).end.x + 16.
	var scan_x := lerpf(x0, x1, u)
	var top_y := SHOP_RAIL_Y
	var bot_y := OFFER_TOP + _offer_face().y + 6.
	# Asymmetric stepped optical trailing veil behind the racing vertical scanner caliper (zero soft radial blob).
	var veil_w := 52.
	var steps := 6
	for si in steps:
		var f0 := float(si) / float(steps)
		var f1 := float(si + 1) / float(steps)
		var sx0 := maxf(x0, scan_x - veil_w * f1)
		var sx1 := maxf(x0, scan_x - veil_w * f0)
		if sx1 > sx0:
			var strip_a := (1. - f0) * (1. - f0) * .14 * env
			_shop_fx.draw_rect(Rect2(sx0, top_y + 2., sx1 - sx0, bot_y - top_y - 4.), Color(ACCENT, strip_a), true)
	# Upper & lower horizontal datum sweeps tracking the scanner carriage.
	var trail_x0 := maxf(x0, scan_x - 140.)
	_shop_fx.draw_line(Vector2(trail_x0, top_y), Vector2(scan_x, top_y), Color(ACCENT.lerp(HOLO_ICE, .45), .78 * env), 1.35, false)
	_shop_fx.draw_line(Vector2(trail_x0, bot_y), Vector2(scan_x, bot_y), Color(ACCENT, .52 * env), 1.05, false)
	# Full-height vertical avionics laser beam + machined top/bottom T-caliper carriages.
	_shop_fx.draw_line(Vector2(scan_x, top_y - 4.), Vector2(scan_x, bot_y + 4.), Color(ACCENT, .46 * env), 3.0, false)
	_shop_fx.draw_line(Vector2(scan_x, top_y - 3.), Vector2(scan_x, bot_y + 3.), Color(HOLO_ICE, .94 * env), 1.35, false)
	for cy_bar: float in [top_y, bot_y]:
		var dir_y := 1. if cy_bar == top_y else -1.
		_shop_fx.draw_polyline(PackedVector2Array([
			Vector2(scan_x - 8., cy_bar + dir_y * 4.5), Vector2(scan_x - 8., cy_bar),
			Vector2(scan_x + 8., cy_bar), Vector2(scan_x + 8., cy_bar + dir_y * 4.5),
		]), Color(HOLO_ICE, .88 * env), 1.15, false)
	# Light each bay's brackets as the scanner crosses the offer.
	for i in offers.size():
		var card := offers[i]
		if not card.visible:
			continue
		var sr := _offer_rect(card)
		if scan_x >= sr.position.x - 4.:
			var local_u := clampf((scan_x - sr.position.x) / maxf(1., sr.size.x * 1.32), 0., 1.)
			var flash_a := (1. - local_u) * env
			if flash_a > .02:
				var settle_k := 1. - pow(1. - local_u, 3.)
				var br_col := Color(ACCENT.lerp(HOLO_ICE, .45), .86 * flash_a)
				holo_brackets(_shop_fx, sr.grow(lerpf(6., 0., settle_k)), br_col, 12., false, 1.15, false)
				_shop_fx.draw_line(Vector2(sr.position.x + 18., sr.position.y - 4.5),
						Vector2(sr.end.x - 18., sr.position.y - 4.5), Color(HOLO_ICE, .66 * flash_a), 1.1, false)


func upgraded() -> void:
	_upgrade_age = 0.
	if shop_open and shop_layer.visible:
		for card in offers:
			if card.visible and not card.ship.is_empty():
				card.pulse_trace(CARD.GOLD)
		shop_layer.queue_redraw()
	queue_redraw()


func _sale_target_at(pointer: Vector2) -> SaleTarget:
	if game.fighting or game._desk or not is_visible_in_tree():
		return SaleTarget.NONE
	# 唯一出售落点：右下双区框左区（商店/能量按钮）。商店牌列、锁定按钮、手牌区都不再触发出售。
	if _mobile_sale_drop().has_point(pointer):
		return SaleTarget.BAY
	return SaleTarget.NONE


func _mobile_sale_drop() -> Rect2:
	if _shop_k() > 1.001:
		return Rect2(1916., 148., 200., 96.)
	return SALE_DROP


func sale_ready() -> bool:
	return _sale_hot and _sale_allowed()


func _sale_allowed() -> bool:
	return _quote > 0 or MATCH_SYSTEMS.can_sell_tactic(_sale_card)


func discard_staged_salvage() -> void:
	_staged_salvage = {}
	if not sale_zone.visible and _salvage_bay_hold <= 0.:
		_sale_face.slide(false, SALE_SLIDE, 0., .24)


func _draw_sale_quote(canvas: SURFACE, left: float, cy: float, amount: int, ink: Color) -> void:
	# 紧凑横排报价：出售图标 + 「+N」 + 能量图标，落在按钮内 74px 宽的报价位（x = left .. left+74）。
	if amount <= 0 and not MATCH_SYSTEMS.can_sell_tactic(_sale_card):
		SC_ICONS.draw_t2(canvas, Rect2(left + 8., cy - 13., 26., 26.), &"lock", ink)
		SC_ICONS.draw_t3(canvas, Rect2(left + 36., cy - 11., 22., 22.), &"unsellable", ink)
		return
	SC_ICONS.draw_t2(canvas, Rect2(left, cy - 10., 20., 20.), &"sell", ink)
	canvas.txt(left + 21., cy, 33., "+%d" % amount, 21, ink, true, CENTER)
	SC_ICONS.draw_t2(canvas, Rect2(left + 56., cy - 9., 18., 18.), &"energy", ink)


func stage_hand_salvage(index: int, release_global: Vector2) -> void:
	var cards_all: Array = game.hand_cards()
	if game._prep_blocked() or index < 0 or index >= cards_all.size():
		return
	var data: Dictionary = cards_all[index]
	var quote: int = game.salvage_value(data)
	if quote <= 0 and not MATCH_SYSTEMS.can_sell_tactic(data):
		return
	var center_deck := get_global_transform().affine_inverse() * release_global
	var start_scale := .62
	var slot_idx := index - page * PAGE
	if slot_idx >= 0 and slot_idx < hand.size() and hand[slot_idx].visible:
		var src_card := hand[slot_idx]
		var pose := _hand_face(src_card)
		if _sale_target == SaleTarget.BAY:
			center_deck = pose * (CARD.FACE * .5)
		start_scale = clampf(pose.get_scale().x, .52, .92)
	_staged_salvage = {
		"target": _sale_target, "data": data.duplicate(),
		"ref": data,
		"from_hand": true,
		"center": center_deck,
		"scale": start_scale,
		"quote": quote,
	}


func stage_board_salvage(unit_idx: int, release_global: Vector2) -> void:
	if game._prep_blocked() or unit_idx < 0 or unit_idx >= game._units.size():
		return
	var unit: Dictionary = game._units[unit_idx]
	var quote: int = game.salvage_value(unit)
	if quote <= 0:
		return
	var center_deck := get_global_transform().affine_inverse() * release_global
	_staged_salvage = {
		"target": _sale_target, "data": unit.duplicate(),
		"ref": unit,
		"from_hand": false,
		"center": center_deck,
		"scale": .64,
		"quote": quote,
	}


func show_sale(card: Dictionary, point: Vector2, origin: Vector2) -> bool:
	var local := get_global_transform().affine_inverse()
	var pointer := local * point
	if str(card.get("card_kind", "ship")) != "ship" and not MATCH_SYSTEMS.can_sell_tactic(card):
		game._inspector.clear_preview()
		if sale_zone.visible:
			sale_zone.hide()
			_sale_target = SaleTarget.NONE
		_set_magnet(false)
		for face in hand:
			if face._dragging:
				var to_face := face.get_global_transform().affine_inverse()
				face.drag_to(to_face * point, 1. - smoothstep(-84., 48., pointer.y), Vector2.INF)
				break
		return false
	if not sale_zone.visible:
		game._inspector.clear_preview()
		EveUiAudio.play("fleet.grab")
		_staged_salvage = {}
		_salvage_bay_hold = 0.
		_salvage_bay_age = 0.
		_sale_card = card
		_sale_open_t = 0.
		_sale_phase = 0.
		# A press on the bottom of a hand card may already overlap the target.
		# Require the pointer to enter the sell button before accepting a sale.
		_sale_origin = _sale_target_at(local * origin)
		_sale_armed = _sale_origin == SaleTarget.NONE
		sale_zone.show()
		# 按钮左区原位滑入出售态（盖住能量读数）。
		_sale_face.slide(true, SALE_SLIDE, 0., .20, true)
	_sale_target = _sale_target_at(pointer)
	_sale_armed = _sale_armed or _sale_target != _sale_origin
	_quote = game.salvage_value(card)
	_sale_reason = "" if _sale_allowed() else game.salvage_block_reason(card)
	_set_magnet(_sale_target != SaleTarget.NONE and _sale_armed and _sale_allowed())
	for face in hand:
		if face._dragging:
			var to_face := face.get_global_transform().affine_inverse()
			var magnet := to_face * (get_global_transform() * SALE_MAGNET)
			face.drag_to(to_face * point, 1. - smoothstep(-84., 48., pointer.y),
					magnet if _sale_hot and _sale_target == SaleTarget.BAY else Vector2.INF)
			break
	_sale_face.queue_redraw()
	return _sale_target != SaleTarget.NONE


func _set_magnet(hot: bool) -> void:
	if _sale_hot == hot:
		return
	_sale_hot = hot
	if hot:
		EveUiAudio.play("deck.magnet")
	if _magnet_motion:
		_magnet_motion.kill()
	_magnet_motion = create_tween().set_trans(Tween.TRANS_CUBIC)
	_magnet_motion.set_ease(Tween.EASE_OUT)
	_magnet_motion.tween_method(_magnet_pose, _sale_face.lift, float(hot), .25)


func _magnet_pose(t: float) -> void:
	_sale_face.lift = t
	_sale_face.scale = Vector2.ONE


func cancel_sale() -> void:
	_sale_target = SaleTarget.NONE
	_sale_origin = SaleTarget.NONE
	_sale_armed = false
	if sale_zone.visible:
		sale_zone.hide()
		if _staged_salvage.is_empty() and _salvage_bay_hold <= 0.:
			_sale_face.slide(false, SALE_SLIDE, 0., .22)
		_set_magnet(false)
	for card in hand:
		card.cancel_press()
		card.modulate = Color.WHITE
	_sale_face.queue_redraw()


func _draw_sale() -> void:
	# 右下双区框左区（加速轨道/能量区）出售态：原位盖住能量读数，改画 立绘 + 报价。
	var zone := _sale_face
	var dismantling := _salvage_bay_hold > 0. and not sale_zone.visible
	var cut_u := clampf(_salvage_bay_age / .42, 0., 1.) if dismantling else 0.
	var tungsten := Color("f09e38")
	var tungsten_hot := Color("ffd992")
	var heat := 1. if dismantling else clampf(zone.lift, 0., 1.)
	var allowed := dismantling or _sale_allowed()
	var ink := tungsten.lerp(tungsten_hot, .35 * (1. - cut_u)) if dismantling else RED.lerp(AMBER, .28 * heat)
	if not allowed:
		ink = RED.lerp(STEEL, .40 * heat)
	var pulse := .5 + .5 * sin(_sale_phase * TAU)
	var face := Rect2(30., 0., 118., 62.)
	# 盖住双区框左区（连外框线一起由本层重画），左外侧 +收入 字样在出售态不显示。
	zone.draw_rect(face.grow(1.), Color("050b12", .96), true)
	zone.draw_rect(face.grow(-.5), Color("1a1109", .58).lerp(Color("2c1a0b", .72), heat), true)
	zone.draw_rect(face.grow(-.5), Color(ink, .92 if dismantling else (.46 + .46 * heat)), false,
			1.2 + (.45 + .35 * pulse) * heat)
	zone.draw_line(Vector2(face.position.x + 10., face.position.y + 1.),
			Vector2(face.end.x - 10., face.position.y + 1.),
			Color(ink.lerp(HOLO_ICE, .35), .48 + .42 * heat), 1.4)
	# 底边滚动危险刻度（沿用回收槽的工业细节）。
	var tick_step := 11.
	var tick_count := 8
	var phase_shift := (_sale_phase * tick_step) if (heat > .03 or dismantling) else 0.
	var haz_col := Color(STEEL.lerp(ink, .35 + .65 * heat), .26 + .42 * heat)
	for ti in tick_count:
		var tx := face.position.x + 10. + fposmod(float(ti) * tick_step + phase_shift, float(tick_count) * tick_step)
		zone.draw_line(Vector2(tx + 3., face.end.y - 4.5), Vector2(tx, face.end.y - 1.5), haz_col, 1.0, true)
	holo_brackets(zone, face.grow(1.5), Color(ink, .52 + .46 * heat), 9., heat > .2, 1.25, false)
	# 立绘小窗。
	var port_r := Rect2(35., 9., 32., 44.)
	panel(zone, port_r.grow(1.), Color("050910", .62),
			Color(ink if dismantling else Color(0.76, 0.86, 0.94), .30 + .30 * heat), 0, 1)
	holo_brackets(zone, port_r.grow(1.), Color(STEEL.lerp(ink, heat), .42 + .38 * heat), 4.5, false, 1.0, false)
	if MATCH_SYSTEMS.can_sell_tactic(_sale_card):
		SC_ICONS.draw_t3(zone, port_r.grow(-4.), &"capacitor", HOLO_ICE)
	elif _sale_card.has("id"):
		zone.portrait(CARD.hull_key(_sale_card), port_r)
	# 细竖分隔线。
	zone.draw_line(Vector2(69.5, face.position.y + 12.), Vector2(69.5, face.end.y - 12.),
			Color(0.76, 0.86, 0.94, .22 + .18 * heat), 1.0, false)
	# 拆解中：底边钨金切割进度条。
	if dismantling:
		var prog_track := Rect2(face.position.x + 8., face.end.y - 6., face.size.x - 16., 2.5)
		zone.draw_rect(prog_track, Color("09101a", .75), true)
		zone.draw_rect(Rect2(prog_track.position, Vector2(prog_track.size.x * cut_u, prog_track.size.y)),
				Color(tungsten_hot, .92), true)
	var disp_quote := _salvage_last_amount if dismantling else _quote
	var quote_ink := tungsten_hot if dismantling else (AMBER.lerp(HOLO_ICE, .34 * heat) if allowed else RED)
	_draw_sale_quote(zone, 70., 30., disp_quote, quote_ink)


func refunded(amount: int) -> void:
	_refund_age = 0.
	_salvage_last_amount = amount
	var payload := _staged_salvage
	_staged_salvage = {}
	_sale_card = payload.get("data", {})
	_quote = amount
	_salvage_bay_hold = .48
	_salvage_bay_age = 0.
	if _sale_face._slide and _sale_face._slide.is_valid():
		_sale_face._slide.kill()
	_sale_face.reveal = 1.
	_sale_face.position = Vector2(1928., 164.) if _shop_k() > 1.001 else SALE_FACE.position
	_sale_face.modulate.a = 1.
	_sale_face.show()
	_sale_face.queue_redraw()
	if not payload.is_empty():
		_spawn_salvage_dismantle(payload, amount)
	_effect(.54, _draw_salvage.bind(amount), 9)


func _spawn_salvage_dismantle(payload: Dictionary, amount: int) -> void:
	if is_instance_valid(_salvage_rig):
		_salvage_rig.queue_free()
		_salvage_rig = null
	var rig := SURFACE.new()
	rig.name = "SalvageDismantleRig"
	rig.z_index = 10
	rig.size = size
	rig.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	add_child(rig)
	_salvage_rig = rig

	var start_c: Vector2 = payload["center"]
	var arrival := .30
	start_c.x = clampf(start_c.x, 120., 1800.)
	start_c.y = clampf(start_c.y, 30., 290.)
	var start_s := float(payload["scale"])
	var jaw_c := SALE_JAW
	var jaw_s := .78

	var shroud := SURFACE.new()
	shroud.size = size
	shroud.mouse_filter = MOUSE_FILTER_IGNORE
	rig.add_child(shroud)
	shroud.draw.connect(_draw_salvage_shroud.bind(shroud, rig, jaw_c, jaw_s, arrival))

	var echo := CARD.new()
	echo._snapshot = true
	echo.in_hand = true
	echo.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	echo.size = CARD.FACE
	echo.pivot_offset = CARD.FACE * .5
	var c_data: Dictionary = payload["data"]
	echo.configure(c_data, game._energy, false)
	echo.tooltip_text = ""
	echo.set_dissolve_mode(1)
	echo.position = start_c - CARD.FACE * .5
	echo.scale = Vector2.ONE * start_s
	rig.add_child(echo)

	var gantry := SURFACE.new()
	gantry.size = size
	gantry.mouse_filter = MOUSE_FILTER_IGNORE
	rig.add_child(gantry)
	gantry.draw.connect(_draw_salvage_gantry.bind(gantry, rig, jaw_c, jaw_s, amount, arrival))

	var tw := rig.create_tween()
	tw.tween_method(func(t: float):
		rig.reveal = t
		var clamp_u := clampf(t / arrival, 0., 1.)
		var clamp_ease := 1. - pow(1. - clamp_u, 4.)
		var cur_c := start_c.lerp(jaw_c, clamp_ease)
		var cur_s := lerpf(start_s, jaw_s, clamp_ease)
		echo.position = cur_c - CARD.FACE * .5
		echo.scale = Vector2.ONE * cur_s
		var cut_u := clampf((t - arrival * .75) / (1. - arrival * .75), 0., 1.)
		var cut_prog := cut_u * cut_u * (3. - 2. * cut_u)
		echo.set_dissolve(cut_prog)
		shroud.queue_redraw()
		gantry.queue_redraw(), 0., 1., .42)
	tw.finished.connect(func():
		if _salvage_rig == rig:
			_salvage_rig = null
		rig.queue_free())


func _draw_salvage_shroud(s: SURFACE, rig: SURFACE, jaw_c: Vector2, jaw_s: float, arrival: float) -> void:
	var t := clampf(rig.reveal, 0., 1.)
	var gate := maxf(.16, arrival * .86)
	var pinch_u := 1. - pow(1. - clampf(t / gate, 0., 1.), 4.)
	var fade_out := 1. - smoothstep(.82, 1., t)
	var a := pinch_u * fade_out
	if a <= .01:
		return
	var card_sz := CARD.FACE * jaw_s
	var card_r := Rect2(jaw_c - card_sz * .5, card_sz)
	var bay_r := Rect2(card_r.position.x - 10., card_r.position.y - 6., card_sz.x + 20., card_sz.y + 12.)
	s.draw_rect(bay_r, Color("04080f", .84 * a), true)
	s.draw_rect(bay_r, Color(0.52, 0.66, 0.80, .14 * a), false, 1.0)
	var mid_x := roundf(bay_r.get_center().x) + .5
	s.draw_line(Vector2(mid_x, bay_r.position.y + 8.), Vector2(mid_x, bay_r.end.y - 8.),
			Color(0.95, 0.56, 0.14, .12 * a), 1.0, false)
	for ry: float in [0.25, 0.50, 0.75]:
		var ly := roundf(lerpf(bay_r.position.y, bay_r.end.y, ry)) + .5
		s.draw_line(Vector2(bay_r.position.x + 6., ly), Vector2(bay_r.end.x - 6., ly),
				Color(0.52, 0.66, 0.80, .10 * a), 1.0, false)


func _draw_salvage_gantry(g: SURFACE, rig: SURFACE, jaw_c: Vector2, jaw_s: float, amount: int, arrival: float) -> void:
	_ensure_fonts()
	var t := clampf(rig.reveal, 0., 1.)
	var card_sz := CARD.FACE * jaw_s
	var card_r := Rect2(jaw_c - card_sz * .5, card_sz)
	var tungsten := Color(0.95, 0.56, 0.14)
	var core_hot := Color(1.0, 0.91, 0.66)
	var fade_out := 1. - smoothstep(.86, 1., t)

	# Stage 1 (0.00..0.07s): Bilateral hydraulic jaw brackets snap inward onto left & right card edges!
	var pin_gate := maxf(.16, arrival * .86)
	var pinch_u := 1. - pow(1. - clampf(t / pin_gate, 0., 1.), 4.)
	var jaw_pad := lerpf(18., -1.5, pinch_u)
	var rail_l := card_r.position.x - 10.
	var rail_r := card_r.end.x + 10.
	var rail_a := (.34 + .32 * pinch_u) * fade_out
	g.draw_line(Vector2(rail_l, card_r.position.y - 4.), Vector2(rail_l, card_r.end.y + 4.), Color(tungsten, rail_a), 1.0, false)
	g.draw_line(Vector2(rail_r, card_r.position.y - 4.), Vector2(rail_r, card_r.end.y + 4.), Color(tungsten, rail_a), 1.0, false)
	for vi in 9:
		var vy := lerpf(card_r.position.y + 6., card_r.end.y - 6., float(vi) / 8.)
		var tk_w := 4.5 if (vi % 2 == 0) else 2.5
		g.draw_line(Vector2(rail_l - tk_w, vy), Vector2(rail_l, vy), Color(tungsten, rail_a * .8), 1.0, false)
		g.draw_line(Vector2(rail_r, vy), Vector2(rail_r + tk_w, vy), Color(tungsten, rail_a * .8), 1.0, false)

	for side: float in [-1., 1.]:
		var jx := jaw_c.x + side * (card_sz.x * .5 + jaw_pad)
		var jy0 := card_r.get_center().y - 28.
		var jy1 := card_r.get_center().y + 28.
		g.draw_polyline(PackedVector2Array([
			Vector2(jx + side * 7., jy0), Vector2(jx, jy0),
			Vector2(jx, jy1), Vector2(jx + side * 7., jy1),
		]), Color(core_hot.lerp(tungsten, .4), .88 * pinch_u * fade_out), 1.35, false)

	# Stage 2 (0.05..0.42s): External Dual-Emitter Tungsten Cutting Gantry sweeping top-to-bottom!
	var cut_start := maxf(.12, arrival * .82)
	var cut_u := clampf((t - cut_start) / (1. - cut_start), 0., 1.)
	if cut_u <= .002:
		return
	var cut_prog := cut_u * cut_u * (3. - 2. * cut_u)
	var cut_norm := lerpf(-.04, 1.08, smoothstep(0., .92, cut_prog))
	var beam_y := card_r.position.y + cut_norm * card_sz.y
	var beam_env := sin(PI * clampf(cut_u * 1.03, 0., 1.))
	if beam_env <= .02 or beam_y < card_r.position.y - 8. or beam_y > card_r.end.y + 10.:
		return

	var ext_l := card_r.position.x - 18.
	var ext_r := card_r.end.x + 18.
	# Left & right machined obsidian-and-tungsten emitter carriages riding along the guide rails.
	for ex: float in [ext_l - 8., ext_r - 4.]:
		var carriage := Rect2(ex, beam_y - 4.5, 12., 9.)
		g.draw_rect(carriage, Color("060a10", .92 * beam_env), true)
		g.draw_rect(carriage, Color(tungsten, .94 * beam_env), false, 1.1)
		g.draw_rect(Rect2(carriage.position.x + 2., beam_y - 1., carriage.size.x - 4., 2.), Color(core_hot, .95 * beam_env), true)

	# Razor-sharp dual-emitter horizontal tungsten thermal cutting beam (ZERO soft cartoon halo).
	g.draw_line(Vector2(ext_l, beam_y), Vector2(ext_r, beam_y), Color(tungsten, .84 * beam_env), 3.0, false)
	g.draw_line(Vector2(ext_l + 2., beam_y), Vector2(ext_r - 2., beam_y), Color(core_hot, .98 * beam_env), 1.35, false)

	# Crisp rectilinear horizontal shear ticks ejecting laterally at the card kerf intersections.
	for si in 3:
		var phase := fposmod(cut_u * 4.5 + float(si) * .33, 1.)
		var sx_off := 4. + phase * 18.
		var sy_off := -2. - float(si) * 2.5
		var sa := (1. - phase) * .78 * beam_env
		g.draw_line(Vector2(card_r.position.x - sx_off, beam_y + sy_off),
				Vector2(card_r.position.x - sx_off - 6., beam_y + sy_off), Color(core_hot, sa), 1.0, false)
		g.draw_line(Vector2(card_r.end.x + sx_off, beam_y + sy_off),
				Vector2(card_r.end.x + sx_off + 6., beam_y + sy_off), Color(core_hot, sa), 1.0, false)

	# Live tabular cut telemetry beside the right emitter carriage.
	g.txt(ext_r + 12., beam_y, 76., "%d%%  +%d" % [clampi(roundi(cut_u * 100.), 0, 100), amount],
			9, Color(core_hot, .90 * beam_env), false, LEFT)


func _draw_bus_segment(fx: SURFACE, pts: PackedVector2Array, u0: float, u1: float,
		c0: Color, c1: Color, width: float) -> void:
	if u1 <= u0 or pts.size() < 2:
		return
	var lens: Array[float] = []
	var total := 0.
	for i in pts.size() - 1:
		var seg_l := pts[i].distance_to(pts[i + 1])
		lens.append(seg_l)
		total += seg_l
	if total <= .001:
		return
	var d0 := u0 * total
	var d1 := u1 * total
	var acc := 0.
	for i in lens.size():
		var seg_l := lens[i]
		var s_start := acc
		var s_end := acc + seg_l
		acc = s_end
		if d1 <= s_start or d0 >= s_end or seg_l <= .001:
			continue
		var a_t := clampf((maxf(d0, s_start) - s_start) / seg_l, 0., 1.)
		var b_t := clampf((minf(d1, s_end) - s_start) / seg_l, 0., 1.)
		var pa := pts[i].lerp(pts[i + 1], a_t)
		var pb := pts[i].lerp(pts[i + 1], b_t)
		var mid_u := ((s_start + seg_l * (a_t + b_t) * .5) / total)
		fx.draw_line(pa, pb, c0.lerp(c1, mid_u), width, true)


func _draw_salvage(fx: SURFACE, amount: int) -> void:
	# 拆解台 → 右下商店按钮：能量沿垂直导管回流进按钮，按钮亮起并浮出 +N。
	var t := clampf(fx.reveal, 0., 1.)
	var e_bar := SALE_FACE
	var ease_k := 1. - pow(1. - minf(1., t / .45), 3.)
	var tungsten := Color(0.96, 0.60, 0.16)
	var core_hot := Color(1.0, 0.90, 0.62)
	var cyan_ice := ACCENT.lerp(HOLO_ICE, .45)
	holo_brackets(fx, e_bar.grow(lerpf(7., 1., ease_k)), Color(tungsten, (1. - t) * .86), 11., false, 1.15, false)

	var p0 := Vector2(e_bar.get_center().x, SALE_JAW.y + 117.)
	var p2 := Vector2(e_bar.get_center().x, e_bar.position.y)
	var bus := PackedVector2Array([p0, p2])
	var bus_fade := 1. - smoothstep(.58, 1., t)
	if bus_fade > .02:
		fx.draw_polyline(bus, Color(tungsten.lerp(ACCENT, .35), .32 * bus_fade), 1.15, true)
		for node_pt: Vector2 in [p0, p2]:
			var np := Rect2(node_pt - Vector2(2., 2.), Vector2(4., 4.))
			fx.draw_rect(np, Color("050912", .90 * bus_fade), true)
			fx.draw_rect(np, Color(core_hot.lerp(cyan_ice, .5), .84 * bus_fade), false, 1.0)

	# 高速能量包沿导管流入按钮
	var pkt_head := clampf((t - .04) / .42, 0., 1.)
	var pkt_tail := clampf((t - .18) / .44, 0., 1.)
	if pkt_head > pkt_tail:
		_draw_bus_segment(fx, bus, pkt_tail, pkt_head,
				Color(tungsten, .88), Color(cyan_ice, .94), 2.6)
		_draw_bus_segment(fx, bus, lerpf(pkt_tail, pkt_head, .35), pkt_head,
				Color(core_hot, .98), Color(HOLO_ICE, .98), 1.3)

	# 按钮能量读数区扫描浪涌 + 上方浮出 +N
	if t > .18:
		var surge_u := clampf((t - .18) / .82, 0., 1.)
		var surge_env := sin(PI * minf(1., surge_u * 1.12)) * (1. - smoothstep(.66, 1., surge_u))
		var surge_col := tungsten.lerp(cyan_ice, smoothstep(.15, .75, surge_u))
		var lock_k := 1. - pow(1. - minf(1., surge_u * 2.4), 3.)
		holo_brackets(fx, e_bar.grow(lerpf(6., 1., lock_k)),
				Color(surge_col.lerp(HOLO_ICE, .35), .92 * (1. - surge_u * .85)), 6., false, 1.15, false)
		eve_probe_swipe(fx, e_bar.grow(2.), clampf(surge_u * 1.35, 0., 1.), surge_col, true, false)
		if amount > 0 and surge_env > .02:
			var lift_y := lerpf(4., 24., lock_k)
			fx.txt(e_bar.position.x, e_bar.position.y - lift_y, e_bar.size.x, "+%d" % amount, 20,
					Color(core_hot.lerp(HOLO_ICE, .28 * surge_u), clampf(surge_env * 1.35, 0., 1.)), true, CENTER)


func _spawn_hand_uplink_tick(top_deck_pos: Vector2, ink: Color) -> void:
	_effect(.16, func(fx: SURFACE):
		var u := clampf(fx.reveal, 0., 1.)
		var rise := 36. * (1. - pow(1. - u, 3.))
		var tail := 36. * smoothstep(.22, 1., u)
		if rise > tail + .5:
			var p0 := top_deck_pos - Vector2(0., tail)
			var p1 := top_deck_pos - Vector2(0., rise)
			var a := (1. - u) * .88
			fx.draw_line(p0, p1, Color(ink.lerp(HOLO_ICE, .45), a), 1.15, false)
			fx.draw_rect(Rect2(p1 - Vector2(1.5, 1.5), Vector2(3., 3.)), Color(HOLO_ICE, a * .92), true), 7)


func merged(idx: int, unit: Dictionary, previous_level: int) -> void:
	if idx < page*PAGE or idx >= (page+1)*PAGE:
		return
	# V10 Hand-Origin Merge Dematerialization: dissolve cleanly at original bottom hand slot (z=6),
	# keeping the 3D battlefield and its 3D ship promotion VFX 100% unobstructed!
	var slot_i := idx % PAGE
	var source := hand[slot_i]
	_merge_source = source
	var row := SURFACE.new()
	row.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	row.position = hand_layer.get_transform().origin
	row.scale = hand_layer.scale
	row.z_index = 6
	add_child(row)
	_fg_sweeps.append(row)
	row.tree_exited.connect(func(): _fg_sweeps.erase(row), CONNECT_ONE_SHOT)

	var echo := CARD.new()
	_last_merge = echo
	echo.tree_exited.connect(_sync_empty, CONNECT_ONE_SHOT | CONNECT_DEFERRED)
	var slot_rect := source.get_rect() if (is_instance_valid(source) and source.visible) \
			else _slot(slot_i, maxi(1, mini(PAGE, int(game.hand_cards().size()) + 1)), hand_layer.scale.x)
	if is_instance_valid(source) and source.visible and not source.ship.is_empty():
		echo.snapshot_home(source)
	else:
		echo._snapshot = true
		echo.in_hand = true
		echo.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
		echo.set_process(false)
	echo.configure(unit.duplicate(), game._energy, true)
	echo.tooltip_text = ""
	echo._req_lock = 1.
	echo.set_dissolve_mode(0)
	row.mount(echo, slot_rect)

	var milestone := CARD.LEVEL.breakthrough(previous_level, int(unit.get("level", 1)))
	var hold := .045 if milestone else .03
	var slot_top := (echo.get_transform() * echo._snapshot_pose) * Vector2(CARD.FACE.x * .5, 0.)
	_spawn_hand_uplink_tick(row.position + slot_top * hand_layer.scale.x, CARD.GOLD)

	var motion := row.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	motion.tween_property(row, "position:y", row.position.y - 20., hold + .32)
	motion.tween_method(echo.set_dissolve, 0., 1., .32).set_delay(hold).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.chain().tween_callback(row.queue_free)


func purchase(idx: int, data: Dictionary) -> void:
	transfer_card = data
	var card := offers[idx]
	_purchased_slot = idx
	var center := card.home_pose() * (card.size * .5)
	_purchase_origin = get_transform() * shop_layer.get_transform() * (card.position + center)
	_spawn_shop_extraction(idx)
	card.requisition_extract()


## 购买效应牌：走原地提取消散动画并直接隐藏槽位，不进入舰船手牌 transfer_card 流程。
func purchase_effect(idx: int) -> void:
	transfer_card = {}
	_purchased_slot = -1
	if idx < 0 or idx >= offers.size() or not is_instance_valid(offers[idx]):
		return
	var card := offers[idx]
	card.visible = false
	card._reset_drag()


func _spawn_shop_extraction(idx: int) -> void:
	if not shop_layer.is_visible_in_tree() or idx < 0 or idx >= offers.size():
		return
	var card := offers[idx]
	if card.ship.is_empty():
		return
	var echo := CARD.new()
	echo.snapshot_home(card)
	echo.z_index = 9
	echo.set_dissolve_mode(2)
	echo._req_lock = 0.
	shop_layer.mount(echo, card.get_rect())
	_req_echoes.append(echo)
	var tw := echo.create_tween().set_parallel()
	# Beat 1a (0.00..0.05s): Frame-First Caliper Lock + 1px perimeter lock flash.
	tw.tween_property(echo, "_req_lock", 1., .05).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# Beat 1b (0.04..0.22s): Downward Cold-Cyan Optical Extraction Wipe toward hand dock.
	tw.tween_property(echo, "position:y", card.position.y + 12., .18).set_delay(.04).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(echo.set_dissolve, 0., 1., .18).set_delay(.04).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_IN_OUT)
	tw.chain().tween_callback(func():
		_req_echoes.erase(echo)
		echo.queue_free())


func _receive_card(prize := false) -> void:
	var data := transfer_card
	transfer_card = {}
	var target := _hand_slot(data)
	var origin := _purchase_origin
	var bought_slot := _purchased_slot
	_purchase_origin = Vector2.INF
	_purchased_slot = -1
	if not target:
		return
	if not prize and bought_slot >= 0:
		# V10 3-Zone Fleet Requisition Handoff: Dual-Rail Optical Bus Carrier + 3-Beat Mechanical Hand Dock Lock!
		var is_gold: bool = bool(data.get("elite", false)) or target.merge
		var src_pt := Vector2(360., -336.)
		if bought_slot < offers.size():
			var o_card := offers[bought_slot]
			src_pt = shop_layer.position + o_card.position + Vector2(o_card.size.x * .5, o_card.size.y)
		var dst_xform := hand_layer.get_transform() * target.get_transform() * target.home_pose()
		var dst_top := dst_xform * Vector2(CARD.FACE.x * .5, 0.)
		_push_xfer_trace(src_pt, dst_top, CARD.GOLD if is_gold else ACCENT)
		_received = 0.
		_header_converge = 1.
		_arrived_card = data
		target.arrive_requisition()
		_header.queue_redraw()
		queue_redraw()
		return
	var zoom := 1.
	if prize:
		# Auction supplies the portrait centre, not the centre of the frame.
		zoom = _lot_zoom
		origin.y += (CARD.FACE.y * .5 - CARD.ART_Y) * zoom
	if not origin.is_finite():
		origin = Vector2(960, 524)
		if data.has("cell"):
			var cell: Vector2i = data.cell
			var world: Vector3 = game.arena.board.to_global(game.arena.board.cell_center(cell.x, cell.y)) * game.arena.world_unit_in_meters
			origin = get_parent().get_global_transform().affine_inverse() * game.arena.world_to_screen(world)
			zoom = .46
	# Fly in canvas space for auction receipts & 3D board recalls.
	target.reset_deal()
	target.modulate.a = 0.
	var is_gold: bool = bool(data.get("elite", false)) or target.merge
	_effect(.58, _draw_purchase_uplink.bind(origin, data, is_gold, false))
	var echo := Delivery.new()
	echo.center = origin
	echo.start_zoom = zoom
	echo.arc = clampf((origin - position).distance_to(
			DOCK.position + target.position + CARD.FACE * .5) * .22, 64., 128.)
	echo.in_hand = true
	echo.configure(data.duplicate(), game._energy, target.merge)
	echo.tooltip_text = ""
	echo.size = CARD.FACE
	echo.pivot_offset = CARD.FACE * .5
	echo.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	echo.z_index = 6
	get_parent().add_child(echo)
	_fg_sweeps.append(echo)
	echo.tree_exited.connect(func(): _fg_sweeps.erase(echo), CONNECT_ONE_SHOT)
	echo.mouse_filter = MOUSE_FILTER_IGNORE
	var pose := _fly.bind(echo, data)
	pose.call(0.)
	var motion := echo.create_tween()
	motion.tween_method(pose, 0., 1., .45)
	motion.tween_callback(_arrived.bind(data))
	motion.tween_callback(echo.queue_free)


func _push_xfer_trace(src: Vector2, dst: Vector2, ink: Color) -> void:
	var dx := dst.x - src.x
	var abs_dx := absf(dx)
	var span_y := maxf(24., dst.y - src.y)
	var miter := minf(abs_dx * .5, minf(56., span_y * .30))
	var mid_y := lerpf(src.y, dst.y, .52)
	var pts := PackedVector2Array()
	pts.append(src)
	if abs_dx < 4.:
		pts.append(dst)
	else:
		var sx := signf(dx)
		pts.append(Vector2(src.x, mid_y - miter))
		pts.append(Vector2(src.x + sx * miter, mid_y))
		if abs_dx > miter * 2. + 2.:
			pts.append(Vector2(dst.x - sx * miter, mid_y))
		pts.append(Vector2(dst.x, mid_y + miter))
		pts.append(dst)
	_xfer_traces.append({
		"pts": pts,
		"ink": ink,
		"age": 0.,
		"dur": .26,
	})
	_xfer_fx.show()
	_xfer_fx.queue_redraw()


func _offset_bus(pts: PackedVector2Array, lateral: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var dir := Vector2.ZERO
		if i == 0 and n > 1:
			dir = (pts[1] - pts[0]).normalized()
		elif i == n - 1 and n > 1:
			dir = (pts[n - 1] - pts[n - 2]).normalized()
		elif n > 2:
			var d0 := (pts[i] - pts[i - 1]).normalized()
			var d1 := (pts[i + 1] - pts[i]).normalized()
			dir = (d0 + d1).normalized()
			if dir.length_squared() < .01:
				dir = d1
		var normal := Vector2(-dir.y, dir.x)
		out.append(pts[i] + normal * lateral)
	return out


func _sample_bus_point(pts: PackedVector2Array, u: float) -> Array:
	var total := 0.
	var lens: Array[float] = []
	for i in pts.size() - 1:
		var l := pts[i].distance_to(pts[i + 1])
		lens.append(l)
		total += l
	if total <= .001:
		return [pts[0], Vector2.DOWN]
	var target_d := clampf(u, 0., 1.) * total
	var acc := 0.
	for i in lens.size():
		var l := lens[i]
		if target_d <= acc + l or i == lens.size() - 1:
			var lt := clampf((target_d - acc) / maxf(.001, l), 0., 1.)
			var dir := (pts[i + 1] - pts[i]).normalized()
			return [pts[i].lerp(pts[i + 1], lt), dir]
		acc += l
	return [pts[-1], Vector2.DOWN]


func _draw_xfer_traces() -> void:
	for tr in _xfer_traces:
		var pts: PackedVector2Array = tr["pts"]
		if pts.size() < 2:
			continue
		var ink: Color = tr["ink"]
		var age := float(tr["age"])
		var dur := float(tr["dur"])
		var t := clampf(age / maxf(.001, dur), 0., 1.)
		var rail_fade := 1. - smoothstep(.52, 1., t)
		var rail_l := _offset_bus(pts, -2.5)
		var rail_r := _offset_bus(pts, 2.5)
		var cyan_hi := ink.lerp(HOLO_ICE, .48)
		if rail_fade > .02:
			_xfer_fx.draw_polyline(rail_l, Color(ink, .32 * rail_fade), 1.0, true)
			_xfer_fx.draw_polyline(rail_r, Color(ink, .32 * rail_fade), 1.0, true)
			for ep: Vector2 in [pts[0], pts[-1]]:
				var port := Rect2(ep - Vector2(4.5, 2.5), Vector2(9., 5.))
				_xfer_fx.draw_rect(port, Color("040912", .90 * rail_fade), true)
				_xfer_fx.draw_rect(port, Color(cyan_hi, .84 * rail_fade), false, 1.0)
		# High-speed chamfered optical data-packet + leading cyan laser head (0.02s .. 0.18s = 0.16s transit!).
		var head_u := clampf((age - .02) / .16, 0., 1.)
		var tail_u := clampf((age - .07) / .16, 0., 1.)
		var head_e := 1. - pow(1. - head_u, 2.4)
		var tail_e := 1. - pow(1. - tail_u, 2.4)
		if head_e > tail_e + .004:
			_draw_bus_segment(_xfer_fx, rail_l, tail_e, head_e, Color(ink, .25), Color(cyan_hi, .92), 1.45)
			_draw_bus_segment(_xfer_fx, rail_r, tail_e, head_e, Color(ink, .25), Color(cyan_hi, .92), 1.45)
			_draw_bus_segment(_xfer_fx, pts, lerpf(tail_e, head_e, .28), head_e,
					Color(ink, .65), Color(HOLO_ICE, .98), 2.2)
			if head_u < .995:
				var sample := _sample_bus_point(pts, head_e)
				var hp: Vector2 = sample[0]
				var hd: Vector2 = sample[1]
				var hn := Vector2(-hd.y, hd.x)
				var pkt := PackedVector2Array([
					hp + hd * 7.,
					hp + hn * 4.2 - hd * 2.,
					hp - hd * 6.,
					hp - hn * 4.2 - hd * 2.,
				])
				_xfer_fx.draw_colored_polygon(pkt, Color(HOLO_ICE, .96))
				var pkt_loop := pkt.duplicate()
				pkt_loop.append(pkt[0])
				_xfer_fx.draw_polyline(pkt_loop, Color(cyan_hi, .94), 1.1, true)


# A single short-lived paint surface per transaction, independent of slot reuse.
func _effect(duration: float, paint: Callable, z := 5) -> Tween:
	var fx := SURFACE.new()
	fx.z_index = z
	fx.reveal = 0.
	add_child(fx)
	_fg_sweeps.append(fx)
	fx.tree_exited.connect(func(): _fg_sweeps.erase(fx), CONNECT_ONE_SHOT)
	fx.draw.connect(paint.bind(fx))
	var motion := fx.create_tween()
	motion.tween_method(func(t: float):
		fx.reveal = t
		fx.queue_redraw(), 0., 1., duration)
	motion.parallel().tween_property(fx, "modulate:a", 0., .07).set_delay(duration - .07)
	motion.finished.connect(fx.queue_free)
	return motion


# Presentation copies are siblings of the moving deck and never own input.
func _ghost(data: Dictionary) -> CARD:
	if not is_instance_valid(_card_fx):
		_card_fx = SURFACE.new()
		_card_fx.name = "CardPresentationFX"
		_card_fx.z_index = 11
		_card_fx.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
		get_parent().mount(_card_fx, Rect2(Vector2.ZERO, BASE))
	var ghost := CARD.new()
	ghost._snapshot = true
	ghost.in_hand = true
	ghost.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	ghost.size = CARD.FACE
	ghost.pivot_offset = CARD.FACE * .5
	ghost.configure(data, game._energy, false)
	ghost.tooltip_text = ""
	_card_fx.add_child(ghost)
	ghost.set_process(false)
	return ghost


func play_effect(item: Dictionary, data: Dictionary, screen: Vector2, consumed := true) -> Vector2:
	if not item.is_empty():
		settle_gain(item)
		if consumed:
			_played = item
	var ghost := _ghost(data)
	var xf := _card_fx.get_global_transform_with_canvas()
	var center := Vector2(960, 910)
	var zoom := 1.
	var tilt := 0.
	var slot := _hand_slot(item)
	if screen.is_finite():
		center = xf.affine_inverse() * screen - Vector2(0, 36)
		zoom = .80
	elif slot:
		var pose := xf.affine_inverse() * slot.get_global_transform_with_canvas() * slot._face_transform()
		center = pose * ghost.pivot_offset
		zoom = pose.get_scale().x
		tilt = pose.get_rotation()
	var half := ghost.pivot_offset * zoom
	center = center.clamp(half, BASE - half)
	ghost.set_dissolve_mode(2)
	ghost.rotation = tilt
	ghost.position = center - ghost.pivot_offset
	ghost.scale = Vector2.ONE * zoom
	var locks := SURFACE.new()
	ghost.add_child(locks)
	locks.draw.connect(_draw_play_lock.bind(locks, consumed))
	var duration := .34 if consumed else .18
	var motion := ghost.create_tween()
	motion.tween_method(func(age: float):
		var pulse := sin(PI * age / duration)
		var scan := clampf((age - .075) / .20, 0., 1.)
		var factor := 1. + .045 * pulse
		if consumed:
			factor = 1. + .07 * smoothstep(0., .075, age) - .21 * smoothstep(.075, .275, age)
			ghost.position = center - ghost.pivot_offset - Vector2(0, 12. * smoothstep(0., .075, age) + 18. * smoothstep(.075, .34, age))
			ghost.set_dissolve(scan)
		else:
			ghost.modulate.a = pulse
		ghost.scale = Vector2.ONE * zoom * factor
		locks.set_meta("age", age)
		locks.queue_redraw()
	, 0., duration, duration)
	motion.tween_callback(ghost.queue_free)
	return xf * center


func _draw_play_lock(locks: SURFACE, consumed: bool) -> void:
	var age := float(locks.get_meta("age", 0.))
	var rect := Rect2(Vector2.ZERO, CARD.FACE).grow(11. - 9. * smoothstep(0., .065, age))
	holo_brackets(locks, rect, Color(HOLO_ICE, 1. - smoothstep(.075, .21, age)), 11., false, 1.4, false)
	if not consumed or age < .235:
		return
	var opacity := 1. - smoothstep(.275, .34, age)
	var line := Vector2(104. * opacity, 0)
	var p := Vector2(CARD.FACE.x * .5, CARD.FACE.y - 2.)
	locks.draw_line(p-line, p+line, Color("65cbe3", opacity * .44), 3.)
	locks.draw_line(p-line, p+line, Color(HOLO_ICE, opacity), 1.)
	for end in [p-line, p+line]:
		locks.draw_line(end-Vector2(0,4), end+Vector2(0,4), Color(HOLO_ICE, opacity), 1.)


func _pending_gain(item: Dictionary) -> bool:
	for batch: Array in [_gain_queue, _gains]:
		for gain in batch:
			if is_same(gain.item, item):
				return true
	return false


func settle_gain(item: Dictionary) -> void:
	for batch: Array in [_gain_queue, _gains]:
		for i in range(batch.size()-1, -1, -1):
			var gain: Dictionary = batch[i]
			if is_same(gain.item, item):
				if gain.has("ghost"):
					gain.ghost.queue_free()
				batch.remove_at(i)
	var slot := _hand_slot(item) as HandCard
	if slot:
		slot.delivery_alpha = 1.


func settle_card_fx() -> void:
	_gains.clear()
	_gain_queue.clear()
	_played = {}
	if is_instance_valid(_card_fx):
		for child in _card_fx.get_children():
			child.queue_free()
	for slot: HandCard in hand:
		slot.delivery_alpha = 1.


func sync_gains(current: Array, added: Array) -> void:
	for gain: Dictionary in _gains + _gain_queue:
		if not current.any(func(c): return is_same(c, gain.item)):
			settle_gain(gain.item)
	for card: Dictionary in added:
		_gain_queue.append({"item":card, "data":card.duplicate(true)})


func _advance_gains(delta: float) -> void:
	if game.fighting or game._desk:
		return
	if _gains.is_empty():
		if _gain_queue.is_empty() or game._banner.age < 1.12 or game._tactical_rail._mode != 0 or game._tactical_rail._expanded() or game._commander_hud.is_selector_open():
			return
		_gain_age = 0.
		var count := mini(4, _gain_queue.size())
		var pitch := CARD.FACE.x + 16.
		for i in count:
			var gain: Dictionary = _gain_queue.pop_front()
			gain.ghost = _ghost(gain.data)
			gain.center = Vector2(960. + (i - (count-1)*.5) * pitch, 510.)
			gain.entry = Vector2(_card_fx.sky_bounds().position.x - 180. - (count-1-i)*pitch, 420.)
			_gains.append(gain)
	_gain_age = minf(.90, _gain_age + delta)
	var enter := 1. - pow(1. - minf(1., _gain_age / .22), 3.)
	var u := clampf((_gain_age - .64) / .26, 0., 1.)
	var land := 4. * u * u * u if u < .5 else 1. - pow(-2. * u + 2., 3.) * .5
	var fade_in := smoothstep(.855, .90, _gain_age)
	var inv := _card_fx.get_global_transform_with_canvas().affine_inverse()
	for gain in _gains:
		var ghost: CARD = gain.ghost
		var center: Vector2 = gain.entry.lerp(gain.center, enter)
		var dest := inv * get_global_transform_with_canvas() * HAND_ICON
		var zoom := .28
		var tilt := 0.
		var slot := _hand_slot(gain.item) as HandCard
		if slot:
			var pose := inv * slot.get_global_transform_with_canvas() * slot._face_transform()
			dest = pose * ghost.pivot_offset
			zoom = pose.get_scale().x
			tilt = pose.get_rotation()
			slot.delivery_alpha = lerpf(.12, 1., fade_in)
		ghost.position = center.lerp(dest, land) - ghost.pivot_offset
		ghost.rotation = lerp_angle(lerpf(-.055, 0., enter), tilt, land)
		ghost.scale = Vector2.ONE * lerpf(lerpf(.82, 1., enter), zoom, land)
		ghost.modulate.a = 1. - fade_in
		if _gain_age >= .90:
			ghost.queue_free()
			_arrived(gain.item)
	if _gain_age >= .90:
		_gains.clear()


func _hand_slot(data: Dictionary) -> CARD:
	for card in hand:
		if card.visible and is_same(card.ship, data):
			return card
	return null


func _hand_face(card: CARD) -> Transform2D:
	return hand_layer.get_transform() * card.get_transform() * card._face_transform()


func _fly(age: float, echo: Delivery, data: Dictionary) -> void:
	var t := smoothstep(0., 1., age)
	var target := _hand_slot(data)
	var end := get_transform() * HAND_ICON
	var angle := 0.
	var landing := .22
	if target:
		var face := get_transform() * _hand_face(target)
		end = face * (CARD.FACE * .5)
		angle = face.get_rotation()
		landing = face.get_scale().x
	# Advance from the last painted centre. Opening the hand mid-flight
	# changes the remaining path without teleporting from the icon to a slot.
	var step := (t - echo.progress) / maxf(.000001, 1. - echo.progress)
	echo.progress = t
	echo.center = echo.center.lerp(end, step)
	echo.landing_zoom = lerpf(echo.landing_zoom, landing, step)
	echo.position = echo.center - echo.pivot_offset - Vector2(0, echo.arc * sin(PI*t))
	echo.rotation = angle * t - .12 * sin(TAU*t)
	var zoom := lerpf(echo.start_zoom, 1., smoothstep(0., .42, age))
	echo.scale = Vector2.ONE * lerpf(zoom, echo.landing_zoom, smoothstep(.55, 1., age))
	var blend := smoothstep(.76, 1., age)
	echo.modulate.a = 1. - blend
	if target:
		target.modulate.a = 1. if target._dragging else blend


func _draw_purchase_uplink(fx: SURFACE, origin_surf: Vector2, data: Dictionary, is_gold: bool,
		show_shop_extract: bool) -> void:
	# EVE ISIS Extraction Caliper + Vector Trajectory Conduit + Target-Lock Hand Slot Snap.
	var inv_deck := get_transform().affine_inverse()
	var src := inv_deck * origin_surf
	var slot_card := _hand_slot(data)
	var slot_xform := _hand_face(slot_card) if slot_card else Transform2D.IDENTITY
	var dst := slot_xform * (CARD.FACE * .5) if slot_card else HAND_ICON
	var ink := CARD.GOLD if is_gold else ACCENT
	var t := clampf(fx.reveal, 0., 1.)
	holo_conduit_beam(fx, src, dst, clampf(t * 1.18, 0., 1.), ink, 1.5)
	if show_shop_extract and t < .40:
		var ex_u := t / .40
		var slot_r := Rect2(src - CARD.FACE * .5, CARD.FACE)
		eve_selection_line(fx, slot_r, 1. - ex_u, ink, 10., true)
		holo_brackets(fx, slot_r.grow(lerpf(0., 8., ex_u)), Color(ink, (1. - ex_u) * .78), 13., false, 1.25, false)
	if t > .58 and slot_card:
		var land_u := clampf((t - .58) / .42, 0., 1.)
		var ease_land := 1. - pow(1. - land_u, 3.)
		fx.draw_set_transform_matrix(slot_xform)
		var land_r := Rect2(Vector2.ZERO, CARD.FACE)
		eve_selection_line(fx, land_r, sin(PI * land_u), ink, 10., true)
		holo_brackets(fx, land_r.grow(lerpf(10., 0., ease_land)), Color(ink, sin(PI * land_u) * .88),
				13., false, 1.3, false)
		fx.draw_set_transform(Vector2.ZERO)


func _arrived(data: Dictionary) -> void:
	_received = 0.
	_header_converge = 1.
	_arrived_card = data
	var target := _hand_slot(data)
	if target:
		target.acquire()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_update_box_breathing(delta)
	_advance_gains(delta)
	_update_card_focus(delta)
	if self_modulate.a != _prep.alpha:
		self_modulate.a = _prep.alpha
		queue_redraw()
	if _sale_face.visible:
		_sale_open_t = minf(1., _sale_open_t + delta / .34)
		var fast_ticks := _sale_hot or (_salvage_bay_hold > 0. and not sale_zone.visible)
		_sale_phase = fposmod(_sale_phase + delta / (.34 if fast_ticks else .95), 1.)
		_sale_face.queue_redraw()
		if sale_zone.visible and not game.fighting:
			for face in hand:
				var peer_target := .18 if (_sale_hot and not face._dragging) else 1.
				if absf(face.modulate.a - peer_target) > .005:
					face.modulate.a = move_toward(face.modulate.a, peer_target, delta / .12)
			queue_redraw()
	if _salvage_bay_hold > 0.:
		_salvage_bay_age += delta
		_salvage_bay_hold = maxf(0., _salvage_bay_hold - delta)
		_sale_face.queue_redraw()
		if _salvage_bay_hold == 0. and not sale_zone.visible:
			_sale_face.slide(false, SALE_SLIDE, 0., .24)
	if start.visible and _recoil < 1.:
		start.queue_redraw()
	if not _xfer_traces.is_empty():
		var keep_idx := 0
		while keep_idx < _xfer_traces.size():
			var tr: Dictionary = _xfer_traces[keep_idx]
			tr["age"] = float(tr["age"]) + delta
			if float(tr["age"]) >= float(tr["dur"]):
				_xfer_traces.remove_at(keep_idx)
			else:
				keep_idx += 1
		if _xfer_traces.is_empty():
			_xfer_fx.hide()
		else:
			_xfer_fx.queue_redraw()
	if _energy_age < 1. or _refund_age < 1.:
		_shop_wallet.queue_redraw()
	if shop_layer.visible:
		for o_card in offers:
			if o_card._extract_blank > .01:
				shop_layer.queue_redraw()
				break
	if _upgrade_age < 1.:
		if shop_layer.visible:
			shop_layer.queue_redraw()
	if _cap_age < 1.:
		_cap_age = minf(1., _cap_age + delta/.58)
		queue_redraw()
	if _header_converge > 0.:
		_header_converge = maxf(0., _header_converge - delta / .12)
		if _header_mat:
			_header_mat.set_shader_parameter("converge", _header_converge)
	if _upgrade_age < 1. or _received < 1. or _refund_age < 1. or _energy_age < 1. or _recoil < 1. or _engage_surge < 1.:
		_recoil = minf(1., _recoil + delta / .42)
		_engage_surge = minf(1., _engage_surge + delta / .46)
		_energy_age = minf(1., _energy_age + delta / .76)
		_refund_age = minf(1., _refund_age + delta / .88)
		_upgrade_age = minf(1., _upgrade_age + delta / .68)
		# >= 1.25s decay so _received remains < 1.0 at t=0.75s in verify_starchess.gd.
		_received = minf(1., _received + delta / 1.30)
		_header.queue_redraw()
		queue_redraw()


func _draw_shop_energy() -> void:
	var panel := _shop_wallet
	var w := panel.size.x
	var h := panel.size.y
	var pulse := 1. - smoothstep(.05, .72, _energy_age)
	var ice := ACCENT.lerp(HOLO_ICE, pulse)
	var face := Rect2(Vector2.ZERO, panel.size)
	var tick := Rect2(roundf((w - 52.) * .5), 0., 52., 1.)
	panel.draw_texture_rect(_radial, tick.grow(4.), false, Color(ice, .06))
	panel.draw_texture_rect(_ruler, tick, false, Color(ice, .65))
	if pulse > .02:
		panel.draw_texture_rect(_radial, Rect2(2., 10., 44., 44.), false, Color(ice, .08 * pulse))
	var cy := roundf(h * .5) + 1.
	SC_ICONS.draw_t2(panel, Rect2(13., cy - 11., 22., 22.), &"energy", ice)
	# 王者式能量层级：大号当前能量 + 右上较暗的“下回合收入”+N。
	_drum(panel, _rolling_energy(), Vector2(41., cy + 2.),
		51., 30, HOLO_ICE.lerp(ACCENT, .35 * pulse), LEFT)
	panel.draw_rect(Rect2(96., cy - 16., 1., 32.), Color(HOLO_ICE, .16))
	var income_x := 100.
	var income_w := w - income_x - 4.
	panel.txt(income_x, cy - 10., income_w, "+%d" % _income(), 14,
		Color(STEEL, .92), true, CENTER)
	if _energy_age < 1. and _change != 0:
		panel.txt(income_x, cy + 11., income_w, "%+d" % _change, 12,
			Color(ice, 1. - smoothstep(.42, 1., _energy_age)), true, CENTER)
	else:
		panel.txt(income_x, cy + 11., income_w, "下回合", 11, Color(DIM, .88), false, CENTER)
	if _refund_age < .64:
		var t := _refund_age / .64
		holo_brackets(panel, face.grow(4. * (1. - t)),
				Color(AMBER, .72 * (1. - t)), 6., false, 1., false)


# 双区框外框与竖向分隔线（画在父控件底层，不随左右内容的呼吸缩放而变形）。
func _draw_shop_box_frame(b: Control) -> void:
	if not is_instance_valid(b) or box_shop_zone == null:
		return
	if _shop_k() > 1.001:
		return
	if game.fighting:
		# 战斗常驻态：只保留左侧能量/商店区，单区完整矩形外框（右竖边补齐，不画中缝与开战区）。
		var hot_combat := 1. if box_shop_zone.is_hovered() else 0.
		var face_combat := Rect2(30., 0., 133., 62.)
		var border_combat := Color(HOLO_ICE, .38 + .14 * hot_combat).lerp(ACCENT, .78 * float(shop_open))
		b.draw_rect(face_combat, Color("0b1620", .62).lerp(Color("0e2133", .78), .45 * float(shop_open)))
		b.draw_rect(face_combat, border_combat, false, 1.)
		# draw_rect 的右竖边在非整数缩放下可能过细消失，单独补画一条右竖线封口。
		b.draw_line(Vector2(face_combat.end.x - .5, face_combat.position.y + .5),
				Vector2(face_combat.end.x - .5, face_combat.end.y - .5), border_combat, 1.2, true)
		b.draw_line(Vector2(face_combat.position.x + 12., face_combat.position.y),
				Vector2(face_combat.end.x - 12., face_combat.position.y),
				Color(ACCENT, .22 + .35 * float(shop_open) + .2 * hot_combat), 1.5)
		b.draw_line(Vector2(30., 60.5), Vector2(face_combat.end.x, 60.5),
				Color(ACCENT, .18 + .55 * hot_combat + .3 * float(shop_open)), 1.5)
		return
	var hot_l := 1. if box_shop_zone.is_hovered() else 0.
	var hot_r := 1. if box_fight_zone.is_hovered() else 0.
	var face := Rect2(30., 0., 216., 62.)
	var border := Color(HOLO_ICE, .32 + .12 * maxf(hot_l, hot_r)).lerp(ACCENT, .78 * float(shop_open))
	b.draw_rect(face, Color("0b1620", .62).lerp(Color("0e2133", .78), .45 * float(shop_open)))
	b.draw_rect(face, border, false, 1.)
	b.draw_line(Vector2(face.position.x + 12., face.position.y), Vector2(face.end.x - 12., face.position.y),
			Color(ACCENT, .22 + .35 * float(shop_open) + .2 * hot_l), 1.5)
	b.draw_line(Vector2(30., 60.5), Vector2(148., 60.5), Color(ACCENT, .18 + .55 * hot_l + .3 * float(shop_open)), 1.5)
	b.draw_line(Vector2(148., 60.5), Vector2(246., 60.5), Color(ACCENT, .16 + .55 * hot_r), 1.5)
	# 中缝竖线：左=能量数字/商店，右=交叉剑/开战
	b.draw_line(Vector2(148., 14.), Vector2(148., 48.), Color(HOLO_ICE, .22), 1.)


# 左区（商店）：左侧暗色 +N 下回合收入；图标+当前数字在提醒时做「缩小变暗 ↔ 放大变亮」呼吸。
func _draw_shop_zone(b: Control) -> void:
	if not is_instance_valid(b):
		return
	# 出售态（拖牌悬停/拆解）由 _sale_face 覆盖绘制，这里让位不画能量读数。
	if (sale_zone != null and sale_zone.visible) or _salvage_bay_hold > 0.:
		return
	if _shop_k() > 1.001:
		_draw_shop_zone_panel(b)
		return
	var dim_col := Color(STEEL, .66).lerp(HOLO_ICE, .2 * float(shop_open))
	HUD._etched_str(b, _figures, 0., 31., 26., "+%d" % _income(), 17, dim_col, CENTER)
	var scale_k := 1.0
	var bright := 1.0
	if _remind_shop:
		var wave := .5 - .5 * cos(_box_time * 3.8)
		scale_k = lerpf(.86, 1.10, wave)
		bright = lerpf(.50, 1., wave)
	elif b.is_hovered():
		scale_k = 1.04
	var num_col := Color("eef7ff")
	b.draw_set_transform(Vector2(88., 31.), 0., Vector2(scale_k, scale_k))
	SC_ICONS.draw_t2(b, Rect2(-38., -12., 24., 24.), &"energy", Color(HOLO_ICE, bright))
	HUD._etched_str(b, _figures, -8., 0., 56., str(roundi(_rolling_energy())), 30, Color(num_col, bright), LEFT)
	b.draw_set_transform(Vector2.ZERO)


# 右区（开战）：交叉剑标志；进入提醒时做「缩小变暗 ↔ 放大变亮」呼吸。
func _draw_fight_zone(b: Control) -> void:
	if not is_instance_valid(b):
		return
	if _shop_k() > 1.001:
		_draw_fight_capsule(b)
		return
	var scale_k := 1.0
	var bright := 1.0
	var wave := .5
	if _remind_fight:
		wave = .5 - .5 * cos(_box_time * 3.8)
		scale_k = lerpf(.86, 1.12, wave)
		bright = lerpf(.50, 1., wave)
	elif b.is_hovered():
		scale_k = 1.06
	var col := Color("5b94ad").lerp(HOLO_ICE, wave * .6 if _remind_fight else (.3 if b.is_hovered() else 0.))
	b.draw_set_transform(Vector2(49., 31.), 0., Vector2(scale_k, scale_k))
	if _remind_fight:
		b.draw_circle(Vector2.ZERO, 25., Color(ACCENT, .14 * wave * bright))
	SC_ICONS.draw_t2(b, Rect2(-21., -21., 42., 42.), &"engage", Color(col, bright))
	b.draw_set_transform(Vector2.ZERO)


## 手机横屏：能量/商店常驻入口改用本作的完整切角矩形框（不再用圆形能量球，避免形似竞品）。
func _draw_shop_zone_panel(b: Control) -> void:
	var hot := 1. if b.is_hovered() else 0.
	var wave := (.5 - .5 * cos(_box_time * 3.8)) if _remind_shop else 0.
	var face := Rect2(2., 2., b.size.x - 4., b.size.y - 4.)
	var poly := chamfer_path(face, 12.)
	var border := Color(HOLO_ICE, .42 + .16 * hot + .18 * wave).lerp(ACCENT, .78 * float(shop_open))
	b.draw_colored_polygon(poly, Color("0b1620", .78).lerp(Color("0e2133", .90), .45 * float(shop_open)))
	var loop := poly.duplicate()
	loop.append(poly[0])
	b.draw_polyline(loop, border, 1.8, true)
	# 顶部/底部强调线 + 四边闭合框线，保持与桌面单区框同一套视觉语言。
	b.draw_line(Vector2(face.position.x + 16., face.position.y + .8),
			Vector2(face.end.x - 16., face.position.y + .8),
			Color(ACCENT, .30 + .35 * float(shop_open) + .2 * hot), 1.6, true)
	b.draw_line(Vector2(face.position.x + 16., face.end.y - .8),
			Vector2(face.end.x - 24., face.end.y - .8),
			Color(ACCENT, .22 + .42 * hot + .3 * float(shop_open) + .18 * wave), 1.6, true)
	# 顶部小行：下回合收入。
	HUD._etched_str(b, _figures, 14., 18., 110., "+%d" % _income(), 17,
			Color(STEEL, .95).lerp(HOLO_ICE, .25 * hot + .2 * wave), LEFT)
	HUD._etched_str(b, _figures, 46., 18., 70., "下回合", 12, Color(DIM, .92), LEFT)
	# 主行：能量图标 + 当前能量。
	var icon := 34.
	var num := str(roundi(_rolling_energy()))
	var nw := maxf(28., ceilf(_figures.get_string_size(num, LEFT, -1, FONT.s(44)).x))
	var total := icon + 8. + nw
	var scale_k := 1. + .05 * wave + .035 * hot
	var center := Vector2(b.size.x * .5, b.size.y * .56)
	b.draw_set_transform(center, 0., Vector2(scale_k, scale_k))
	SC_ICONS.draw_t2(b, Rect2(-total * .5, -icon * .5, icon, icon), &"energy", HOLO_ICE.lerp(Color.WHITE, .2 * wave))
	HUD._etched_str(b, _figures, -total * .5 + icon + 8., 0., nw + 8., num, 44, Color("eef7ff"), LEFT)
	b.draw_set_transform(Vector2.ZERO)
	if _energy_age < 1. and _change != 0:
		HUD._etched_str(b, _figures, b.size.x - 78., 18., 64., "%+d" % _change, 15,
				Color("9fe4ff", 1. - smoothstep(.42, 1., _energy_age)), RIGHT)


func _draw_fight_capsule(b: Control) -> void:
	var hot := 1. if b.is_hovered() else 0.
	var wave := (.5 - .5 * cos(_box_time * 3.8)) if _remind_fight else 0.
	var col := Color("8fc7e6").lerp(HOLO_ICE, .30 * hot + .45 * wave)
	var face := Rect2(Vector2.ZERO, b.size).grow(-1.)
	var poly := chamfer_path(face, 14.)
	b.draw_colored_polygon(poly, Color("0a1722", .92 if not _remind_fight else .94))
	var loop := poly.duplicate()
	loop.append(poly[0])
	b.draw_polyline(loop, Color(col, .58 + .28 * hot + .30 * wave), 1.6, true)
	if hot > .05 or wave > .05:
		holo_brackets(b, face.grow(lerpf(2., 0., maxf(hot, wave))), Color(col, .72 * maxf(hot, wave)), 10., false, 1.2, false)
	var scale_k := 1. + .05 * wave + .03 * hot
	b.draw_set_transform(b.size * .5, 0., Vector2(scale_k, scale_k))
	SC_ICONS.draw_t2(b, Rect2(-50., -16., 32., 32.), &"engage", col)
	HUD._etched_str(b, BOLD, -10., 0., 64., "开战", 30, HOLO_ICE.lerp(col, .35), LEFT)
	b.draw_set_transform(Vector2.ZERO)


func _draw_shop_backdrop() -> void:
	# EVE Photon Shop Rail + ProbeSwipeAnimator horizontal laser curtain on open / reroll / tier upgrade.
	var first_x := offers[0].position.x if not offers.is_empty() else 360.
	var last_x := _offer_rect(offers[-1]).end.x if not offers.is_empty() else 1560.
	var x0 := first_x - 8.
	var x1 := last_x + 8.
	var span := x1 - x0
	var cx := (x0 + x1) * .5
	var scan_k := clampf(_shop_scan, 0., 1.)
	if scan_k > .001:
		var half_span := span * .5 + 128.
		HUD.draw_veil(shop_layer, Rect2(cx - half_span, 64., half_span, _offer_face().y + 114.), .42 * scan_k, true, 66.)
		HUD.draw_veil(shop_layer, Rect2(cx, 64., half_span, _offer_face().y + 114.), .42 * scan_k, false, 66.)
	# V10 Architectural Recessed Vacated Hangar Berths behind empty or actively requisitioned shop bays.
	if scan_k > .05:
		for i in offers.size():
			var o_card := offers[i]
			var is_empty := not o_card.visible or o_card.ship.is_empty()
			var vac_a := 1. if is_empty else clampf(o_card._extract_blank, 0., 1.)
			if vac_a <= .02:
				continue
			var ba := vac_a * scan_k
			var br := _offer_rect(o_card).grow(-1.5)
			var berth_poly := chamfer_path(br, 6.)
			shop_layer.draw_colored_polygon(berth_poly, Color("03070e", .28 * ba))
			var berth_loop := berth_poly.duplicate()
			berth_loop.append(berth_poly[0])
			shop_layer.draw_polyline(berth_loop, Color(0.54, 0.70, 0.84, .22 * ba), 1.0, true)
			holo_brackets(shop_layer, br.grow(-5.), Color(0.56, 0.74, 0.88, .28 * ba), 8., false, 1.0, false)
			SC_ICONS.draw_t3(shop_layer, Rect2(br.get_center().round() - Vector2(11., 11.), Vector2(22., 22.)),
					&"empty_slot", Color(STEEL, .84 * ba))
	# Keep the entire rail connected until the last column docks, including on reversal.
	var folding := _shop_close_t > 0.
	var rail_alpha := 1. - smoothstep(_close_duration() - .065, _close_duration(), _shop_close_t)
	if (folding and rail_alpha > .01) or (not folding and scan_k > .01):
		var w := span if folding else span * scan_k
		var rx0 := cx - w * .5
		var rx1 := cx + w * .5
		var promo_t := 1. - smoothstep(0., .52, _upgrade_age) if _upgrade_age < .52 else 0.
		var reroll_t := 1. - smoothstep(0., 1., _reroll_bus) if _reroll_bus < 1. else 0.
		var base_rail := Color(0.38, 0.64, 0.84, .52) if game.shop_locked else Color(0.76, 0.87, 0.95, .24)
		var rule_col := base_rail.lerp(Color(ACCENT, .78), reroll_t).lerp(Color(AMBER, .82), promo_t)
		rule_col.a *= rail_alpha
		shop_layer.draw_line(Vector2(rx0, SHOP_RAIL_Y), Vector2(rx1, SHOP_RAIL_Y), rule_col, 1.15, false)
		var cap := minf(12., w * .12)
		if cap > 2.:
			var cap_c := Color(HOLO_ICE, .65 * scan_k)
			shop_layer.draw_line(Vector2(rx0, SHOP_RAIL_Y), Vector2(rx0 + cap, SHOP_RAIL_Y), cap_c, 1.5, false)
			shop_layer.draw_line(Vector2(rx1 - cap, SHOP_RAIL_Y), Vector2(rx1, SHOP_RAIL_Y), cap_c, 1.5, false)
		if scan_k > .45:
			var tick_a := smoothstep(.45, 1., scan_k) * (.44 if game.shop_locked else .32)
			for card in offers:
				var tx := card.position.x + card.size.x * card.scale.x * .5
				if tx < rx0 or tx > rx1:
					continue
				shop_layer.draw_line(Vector2(tx, 101.), Vector2(tx, 109.), Color(ACCENT.lerp(HOLO_ICE, .4), tick_a), 1.0, false)
		if game.shop_locked and scan_k > .65:
			var lock_a := smoothstep(.65, 1., scan_k)
			SC_ICONS.draw_t2(shop_layer, Rect2(first_x, 77., 24., 24.), &"lock", Color(HOLO_ICE, .92 * lock_a))
	if scan_k > .02 and scan_k < .98 and not folding and _reroll_bus >= .995:
		var open_rect := Rect2(x0, OFFER_TOP - 4., span, _offer_face().y + 8.)
		eve_probe_swipe(shop_layer, open_rect, scan_k, ACCENT, true, false)
	if _upgrade_age < .56 and not folding:
		var u_up := clampf(_upgrade_age / .56, 0., 1.)
		var ease_up := 1. - pow(1. - minf(1., u_up * 2.2), 3.)
		var bay_up := Rect2(x0, OFFER_TOP - 4., span, _offer_face().y + 8.)
		eve_probe_swipe(shop_layer, bay_up, u_up, AMBER, true, false)
		for card in offers:
			if card.visible:
				holo_brackets(shop_layer, _offer_rect(card).grow(lerpf(8., 0., ease_up)),
						Color(AMBER, (1. - u_up) * .82), 12., false, 1.25, false)


func _draw_hand_slots() -> void:
	for card in hand:
		if card.visible and card._carry > 0.:
			card.draw_slot(hand_layer)


func _sync_empty() -> void:
	var empty: bool = not game.fighting and game.hand_cards().is_empty() and not is_instance_valid(_last_merge)
	_empty_label.present(self, empty)


func _draw_empty() -> void:
	var center := DOCK.size.x * .5
	_empty.draw_line(Vector2(center - 220., 228.5), Vector2(center + 220., 228.5), Color(0.76, 0.86, 0.94, .18), 1.0, false)
	SC_ICONS.draw_t2(_empty, Rect2(center - 16., 182., 32., 32.), &"hand", DIM)
	_empty.draw_rect(Rect2(center - 22., 227.5, 44., 2.), Color(ACCENT, .58), true)


func _draw_header() -> void:
	# Only a multi-page hand needs navigation feedback.
	var h := _header
	var total_hand: int = game.hand_cards().size()
	if total_hand > PAGE:
		var total_pages := ceili(float(total_hand) / PAGE)
		SC_ICONS.draw_t2(h, Rect2(1690., 29., 28., 28.), &"hand", HOLO_ICE)
		h.txt(1726., 43., 100., "%02d/%02d" % [page + 1, total_pages], 20, ACCENT, true, CENTER)


func _draw_fleet_status(deployed: int, cap: int) -> void:
	var ink := Color("9eb4c5")
	if deployed > cap:
		ink = Color("ff8966")
	elif deployed == cap and cap > 0:
		ink = CARD.CHAMPAGNE
	var warning := sin(PI * _cap_age) * (1. - smoothstep(.24, 1., _cap_age))
	ink = ink.lerp(RED, warning)
	var center := FLEET_RECT.get_center()
	SC_ICONS.draw_t2(self, Rect2(FLEET_RECT.position.x, center.y - 12., 24., 24.), &"fleet", ink)
	HUD._etched_str(self, _figures, FLEET_RECT.position.x + 28., center.y, 68., "%d/%d" % [deployed, cap], 18, ink, CENTER)


func _draw() -> void:
	if not _prep or _prep.alpha == 0.:
		return
	var sky := sky_bounds()
	draw_set_transform(_prep.offset)
	fade(Rect2(sky.position.x, 60., sky.size.x, sky.end.y - 60.), 0., .24)
	# Follow the live face if the drawer opens or closes during delivery.
	var arrived := _hand_slot(_arrived_card) if _received < 1. else null
	if arrived:
		draw_set_transform_matrix(_hand_face(arrived))
		var slot_r := Rect2(Vector2.ZERO, CARD.FACE)
		var clamp_k := 1. - pow(1. - clampf(_received / .22, 0., 1.), 3.)
		var fade_k := 1. - smoothstep(.35, 1., _received)
		holo_brackets(self, slot_r.grow(lerpf(4., 0., clamp_k)),
				Color(ACCENT, .68 * fade_k), 9., false, 1.0, false)
	draw_set_transform(Vector2.ZERO)
	if sale_zone.visible and _sale_hot and _sale_target == SaleTarget.BAY:
		for face in hand:
			if face._dragging:
				var drag_pt := _hand_face(face) * (CARD.FACE * .5)
				draw_line(drag_pt, SALE_FACE.get_center(), Color(RED, .28), 1.0, true)
				break


func _drum(canvas: SURFACE, value: float, at: Vector2, width: float, px: int, ink: Color, align: int) -> void:
	var digit := roundi(value) if absf(value - roundf(value)) < .03 else floori(value)
	var part := clampf(value - float(digit), 0., 1.)
	if part <= .03 or part >= .97:
		var final_d := roundi(value)
		canvas.txt(at.x, at.y, width, str(final_d), px, ink, true, align)
		return
	# Crisp avionics vertical split-shutter digit roll: clean vertical translation + sharp alpha cross-latch, zero glyph squash.
	var latch := smoothstep(.08, .92, part)
	var travel := roundf(float(px) * .42)
	for i in 2:
		var alpha := (1. - latch) if i == 0 else latch
		if alpha <= .02:
			continue
		var dy := roundf((-latch if i == 0 else (1. - latch)) * travel)
		canvas.txt(at.x, at.y + dy, width, str(digit + i), px, Color(ink, ink.a * alpha), true, align)
	canvas.draw_line(at + Vector2(0., .5), at + Vector2(width, .5), Color(ACCENT.lerp(HOLO_ICE, .35), .22 * sin(PI * latch)), 1.0, false)
