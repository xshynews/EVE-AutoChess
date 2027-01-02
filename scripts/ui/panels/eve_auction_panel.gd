extends "res://scripts/starchess/sc_surface.gd"

## Simultaneous ship auction. Only card effect prose is printed alongside the readouts.
## Bidding state, including affordability, comes from one book.
signal closed

const SURFACE := preload("res://scripts/starchess/sc_surface.gd")
const BOOK := preload("res://scripts/core/eve_auction_system.gd")
const CARD := preload("res://scripts/starchess/sc_shop_card.gd")
const INSPECTOR := preload("res://scripts/starchess/sc_inspector.gd")
const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")
const BANNER := preload("res://scripts/starchess/sc_phase_banner.gd")
const SC_ICONS := preload("res://scripts/starchess/sc_icons.gd")

# The left glyph identifies the module. The right glyph describes the actual award.
const MODULE_ICONS := {
	"磁场稳定器": &"crit", "反应装甲": &"armor", "弹道控制": &"atk_speed",
	"护盾扩展": &"shield", "散热槽": &"capacitor", "纳米纤维": &"move_speed",
}

const HEADER := Rect2(666, 44, 588, 92)
const LEFT_WING := Rect2(444, 44, 214, 92)
const WALLET_RECT := Rect2(1262, 44, 214, 92)
const FOOTER := Rect2(666, 956, 588, 80)
const PASS_RECT := Rect2(1523, 960, 220, 46)
const WALLET_POS := Vector2(1369, 90)
const POOL_POS := Vector2(960, 996)

const CARD_SCALE := 0.96
const COL_GAP := 54.0
const LOT_TOP_Y := 250.0
const CARD_Y := 278.0
const STACK_Y := 584.0
const ROW_H := 38.0
const ROW_GAP := 6.0
const MAX_ROWS := 3
const BID_BTN_Y := 732.0
const BID_BTN_H := 42.0

const LOT_START := 0.05
const LOT_DELAY := 0.028
const COL_BOOT_DUR := 0.26
const CALIB_TIME := 0.24
const BID_LOCK_TIME := 0.22
const OUTBID_ALERT_TIME := 0.26
const DIV_SEGMENTS := 40
const EXIT_TIME := 0.52
const GLEAM_END := 0.58

const GLASS_BG := Color("060b13")
const GLASS_DEEP := Color("04080e")
const HDR_GLASS := Color("0b1522")
const ICE_WHITE := Color("f2f7fb")
const HAIRLINE := Color(0.78, 0.86, 0.93, 0.18)
const HAIRLINE_SUB := Color(0.78, 0.86, 0.93, 0.12)
const BRASS := Color("e2be78")
const CRIMSON := Color("df5460")
const SILVER := Color("8fa5b6")

# Keep the shared portrait, animation, tier frame and effect layout local to each lot.
class LotCard extends CARD:
	func _label(box: Rect2, text: String, px: int, ink: Color, font: Font, align := LEFT) -> void:
		# 6阶效应牌拍品直接亮出卡名、标签与品阶印章，方便指挥官按效果出价；
		# 舰船拍品保持原有编号与数值的简洁呈现（罗马数字转阿拉伯数字）。
		if ship.get("is_effect_card", false):
			super._label(box, text, px, ink, font, align)
		elif text in ROMAN:
			super._label(box, str(ROMAN.find(text) + 1), px, ink, font, align)

	func _stat(column: int, cy: float, icon_id: StringName, value: String, alpha: float) -> void:
		var stride := (TITLE_RIGHT - COPY_X) / 3.0
		var x := COPY_X + column * stride
		SC_ICONS.draw_t3(_ink, Rect2(x, cy - 9, 18, 18), icon_id, Color(HOLO_ICE, alpha))
		super._label(Rect2(x + 20, cy - 9, stride - 22, 18), value, 13, Color(TEXT, alpha), _figures)

	func _title(layout: Dictionary, strip: bool, alpha: float, flash: float, frost: float) -> void:
		# 舰船拍品不显示护盾/装甲/结构数值行（按需求去掉卡面红框属性区），只保留效应牌卡名。
		if ship.get("is_effect_card", false):
			super._title(layout, strip, alpha, flash, frost)

	func _effect(layout: Dictionary, strip: bool, alpha: float, scan_hi: Color, flash: float, frost: float) -> void:
		if ship.get("is_effect_card", false):
			super._effect(layout, strip, alpha, scan_hi, flash, frost)
			return
		# 保留卡面下方的技能/效果描述，去掉闪电伤害与射程图标数值行。
		_draw_prose(layout, strip, alpha, scan_hi, flash, frost)


var _cards: Array[CARD] = []
var book: BOOK
var me: int
var auto_tick := true
var lot_rects: Array[Rect2] = []
var bids: Array[Button] = []
var pass_btn: Button
var resume: Button
var _score: EveAudio
var _inspector: INSPECTOR
var _estimate := 0
var _outbid := -1
var _recoil := 1.0
var _outbid_age := 10.0
var _div_surge := 0.0
var _div_surge_col := ACCENT
var _fund_age := 1.0
var _released := 0
var _rejected := -1
var _reject_age := 1.0
var _closing := false
var _departure := 0.0
var _locked := false
var _extended := 0.0
var _info: Array[Control] = []
var _bonuses: Array[Dictionary] = []
var _age := 0.0
var _gavel := -1.0
var _pool_display := 0.0
var _div_display := 0.0
var _div_last_seg := 0
var _div_glint := 0.0
var _return_display := 0.0
var _q_div := 0
var _q_ret := 0
var _q_accum := 0.0
var _count: Tween
var _bid_age: Array[float] = []
var _bid_elapsed: Array[float] = []
var _hover_lot := -1
var _history: Array = []
var _col_x: Array[float] = []
var _col_w := 216.0
var _card_h := 288.0
var _passing := false
var strips: Array[Dictionary] = []


static func _icon_box(x: float, y: float, side := 20.0) -> Rect2:
	return Rect2(Vector2(x - side * 0.5, y - side * 0.5).round(), Vector2.ONE * side)


static func _etch(canvas: CanvasItem, x: float, cy: float, width: float,
		s: String, px: int, ink: Color, align := SURFACE.LEFT) -> void:
	var font := _figures
	if ink.a <= 0.01 or s.is_empty():
		return
	var fs := SURFACE.FONT.s(px)
	var measured := font.get_string_size(s, SURFACE.LEFT, -1, fs).x
	if width > 4.0 and measured > width:
		fs = maxi(10, floori(float(fs) * width / measured))
	var baseline := cy + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	var at := Vector2(roundf(x), roundf(baseline))
	var etch_col := Color("020509", 0.86 * ink.a)
	canvas.draw_string_outline(font, at + Vector2(0.0, 1.0), s, align, width, fs, 1, etch_col)
	canvas.draw_string(font, at, s, align, width, fs, ink)


static func _draw_calipers(canvas: CanvasItem, rect: Rect2, col: Color, arm := 9.0) -> void:
	if col.a <= 0.01:
		return
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x
	var y1 := rect.end.y
	canvas.draw_polyline(PackedVector2Array([Vector2(x0, y0 + arm), Vector2(x0, y0), Vector2(x0 + arm, y0)]), col, 1.0, false)
	canvas.draw_polyline(PackedVector2Array([Vector2(x1 - arm, y0), Vector2(x1, y0), Vector2(x1, y0 + arm)]), col, 1.0, false)
	canvas.draw_polyline(PackedVector2Array([Vector2(x1, y1 - arm), Vector2(x1, y1), Vector2(x1 - arm, y1)]), col, 1.0, false)
	canvas.draw_polyline(PackedVector2Array([Vector2(x0 + arm, y1), Vector2(x0, y1), Vector2(x0, y1 - arm)]), col, 1.0, false)


func open(model: BOOK, player: int, music: EveAudio, inspector: INSPECTOR) -> void:
	book = model
	me = player
	_score = music
	_inspector = inspector
	name = "Exchange"
	mouse_filter = MOUSE_FILTER_STOP
	size = BASE
	book.bid_accepted.connect(_accepted)
	book.settled.connect(_settle)
	if book.has_signal("state_synced"):
		book.connect("state_synced", _sync)
	_score.play_music("draft")
	EveUiAudio.play("auction.open")
	modulate.a = 1.0
	phase_clock = false

	hint(HEADER)
	hint(WALLET_RECT)
	hint(FOOTER)

	var n := book.lots.size()
	var card_size := CARD.FACE * CARD_SCALE
	_col_w = roundf(card_size.x)
	_card_h = roundf(card_size.y)
	var gap := COL_GAP
	if n > 1 and n * _col_w + (n - 1) * gap > 1680.0:
		gap = floorf((1680.0 - n * _col_w) / float(n - 1))
	var total_w := n * _col_w + maxf(0.0, n - 1) * gap
	var start_x := roundf((BASE.x - total_w) * 0.5)

	for i in n:
		var cx := start_x + i * (_col_w + gap)
		_col_x.append(cx)
		var col_rect := Rect2(cx, LOT_TOP_Y, _col_w, BID_BTN_Y + BID_BTN_H + 22.0 - LOT_TOP_Y)
		lot_rects.append(col_rect)
		_bid_age.append(1.0)
		_bid_elapsed.append(10.0)
		strips.append({})
		_history.append([])

		var lot := book.lots[i]
		var face := LotCard.new()
		face.auction = true
		face.scale = Vector2.ONE * CARD_SCALE
		mount(face, Rect2(Vector2(cx, CARD_Y), CARD.FACE))
		# The inspector also uses this display name. Leave ship IDs and the book intact.
		var data: Dictionary
		if str(lot.get("kind", "ship")) == "effect":
			var edef: Dictionary = lot.get("effect", {})
			data = {
				"id": str(edef.get("id", "")),
				"effect_card_id": str(edef.get("id", "")),
				"is_effect_card": true,
				"card_kind": "tactic",
				"category": "effect",
				"subclass": "效应牌",
				"name": str(edef.get("name", "效应牌")),
				"effect_name": str(edef.get("name", "效应牌")),
				"type": str(edef.get("type", "通用")),
				"type_cn": str(edef.get("type", "通用")),
				"tier": 6,
				"buy_cost": 0,
				"cost": 0,
				"quality": 5,
				"desc": str(edef.get("text", "")),
				"target_mode": "none",
			}
		else:
			data = ADAPTER.find_card(str(lot.ship.ship_key))
			data.name = "%02d" % (i + 1)
		face.configure(data, 0, false)
		face.deal(LOT_START + i * LOT_DELAY)
		_cards.append(face)

		_bonuses.append(_lot_reading(lot, i))
		face.tooltip_text = ""

		var card_hit := hint(Rect2(cx, CARD_Y, _col_w, _card_h))
		card_hit.mouse_filter = MOUSE_FILTER_IGNORE
		card_hit.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		card_hit.mouse_entered.connect(_preview_lot.bind(i, true))
		card_hit.mouse_exited.connect(_preview_lot.bind(i, false))
		card_hit.gui_input.connect(_on_card_input.bind(i, card_hit))
		_info.append(card_hit)

		var btn_rect := Rect2(cx, BID_BTN_Y, _col_w, BID_BTN_H)
		var b := _make_trigger("Bid%d" % i, btn_rect, "加价 1 能量", _raise_bid.bind(i, 1))
		b.disabled = true
		b.mouse_filter = MOUSE_FILTER_IGNORE
		b.draw.connect(_draw_bid_trigger.bind(b, i))
		b.disabled_sound = ""
		b.gui_input.connect(_check_lock.bind(i, b))
		b.mouse_entered.connect(_on_trigger_hover.bind(i, true))
		b.mouse_exited.connect(_on_trigger_hover.bind(i, false))
		b.modulate.a = 0.0
		bids.append(b)

	pass_btn = _make_trigger("Pass", PASS_RECT, "跳过等待", _pass_round)
	pass_btn.draw.connect(_draw_exit_trigger.bind(pass_btn, false))
	pass_btn.modulate.a = 0.0
	# 联机抢头彩由服务器统一倒计时，没有「跳过等待」；按钮保留布局但不显示
	if book.has_method("is_remote_mode") and bool(book.call("is_remote_mode")):
		pass_btn.visible = false

	resume = _make_trigger("Continue", PASS_RECT, "返回备战阶段", _close)
	resume.draw.connect(_draw_exit_trigger.bind(resume, true))
	resume.modulate.a = 0.0
	resume.hide()

	closed.connect(inspector.clear_preview)
	_sync()
	_q_div = book.pool
	_q_ret = _estimate


func _exit_tree() -> void:
	if _count:
		_count.kill()


func _make_trigger(id: String, rect: Rect2, description: String, action: Callable) -> Instrument:
	var b := Instrument.new()
	b.name = id
	# Native focus and screen reader support, without a label or hover popup.
	b.accessibility_name = description
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, empty)
	b.pressed.connect(action)
	mount(b, rect)
	return b


func _is_settled() -> bool:
	return book != null and (not book.receipts.is_empty() or _gavel >= 0.0)


func _preview_lot(i: int, enter: bool) -> void:
	if i < 0 or i >= _cards.size() or _closing:
		return
	# Strictly keep hover inspector dossier dismissed during gavel settlement.
	if _is_settled():
		_hover_lot = -1
		_cards[i].hover_lift(false)
		if _inspector:
			_inspector.clear_preview()
		queue_redraw()
		return
	_hover_lot = i if enter else (-1 if _hover_lot == i else _hover_lot)
	var face := _cards[i]
	face.hover_lift(enter)
	if enter:
		EveUiAudio.play("ui.hover")
		_inspector.preview(face, _bonuses[i].preview)
	else:
		_inspector.clear_preview(face)
	queue_redraw()


func _on_trigger_hover(i: int, enter: bool) -> void:
	if i < 0 or i >= _cards.size() or _closing:
		return
	if _is_settled():
		_hover_lot = -1
		queue_redraw()
		return
	_hover_lot = i if enter else (-1 if _hover_lot == i else _hover_lot)
	queue_redraw()


func _on_card_input(event: InputEvent, i: int, area: Control) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if area.mouse_filter == MOUSE_FILTER_IGNORE or _is_settled() or _closing:
		return
	if not bids[i].disabled and book.holding(me) < 0:
		_raise_bid(i, 1)
	else:
		_check_lock(event, i, area)


func _pass_round() -> void:
	if _closing or not book.receipts.is_empty() or _passing or pass_btn.disabled:
		return
	_passing = true
	pass_btn.disabled = true
	EveUiAudio.play("auction.pass")


static func _ease_out(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	var inv := 1.0 - c
	return 1.0 - inv * inv * inv * inv * inv


func _process(delta: float) -> void:
	if not book or _closing:
		return
	_age += delta
	modulate.a = 1.0
	_fund_age = minf(1.0, _fund_age + delta / 0.72)
	_reject_age = minf(1.0, _reject_age + delta / 0.56)
	_extended = maxf(0.0, _extended - delta)
	_recoil = minf(1.0, _recoil + delta / 0.40)
	_outbid_age = minf(10.0, _outbid_age + delta)
	_div_glint = maxf(0.0, _div_glint - delta / 0.20)
	_div_surge = maxf(0.0, _div_surge - delta / 0.22)

	# Continuous exponential tabular counter readouts.
	_q_div = roundi(_div_display)
	_q_ret = roundi(_return_display)

	var pool_ratio := clampf(_div_display / 24.0, 0.06, 1.0) if _div_display > 0.0 else 0.04
	var cur_seg := clampi(int(floorf(pool_ratio * float(DIV_SEGMENTS) + 0.001)), 0, DIV_SEGMENTS)
	if cur_seg > _div_last_seg:
		_div_glint = 1.0
	_div_last_seg = cur_seg

	var done := not book.receipts.is_empty()
	if _gavel >= 0.0:
		if _inspector and (_inspector.hovered != null or _inspector.dossier.visible):
			_inspector.clear_preview()
		if _gavel < GLEAM_END:
			var won := book.holding(me)
			if won >= 0:
				_info[won].queue_redraw()
		if _gavel < .66 and _gavel + delta >= .66 and book.receipts.has(me) and book.receipts[me].dividend > 0:
			EveUiAudio.play("auction.dividend")
		_gavel += delta
		var receipt_on := _ease_out(clampf((_gavel - 0.03) / 0.22, 0.0, 1.0))
		resume.modulate.a = receipt_on
		resume.position.y = PASS_RECT.position.y + (1.0 - receipt_on) * 8.0

	var n := book.lots.size()
	for i in n:
		_bid_age[i] = minf(1.0, _bid_age[i] + delta / BID_LOCK_TIME)
		_bid_elapsed[i] = minf(10.0, _bid_elapsed[i] + delta)
		var col_t := _age - (LOT_START + float(i) * LOT_DELAY)
		var col_u := _ease_out(clampf(col_t / COL_BOOT_DUR, 0.0, 1.0))
		var col_a := _ease_out(clampf(col_t / 0.22, 0.0, 1.0))
		var float_y := (1.0 - col_u) * 16.0
		var offset_x := 0.0
		if i == _outbid and _gavel < 0.0 and _outbid_age < 0.22:
			var damp := 1.0 - _outbid_age / 0.22
			offset_x = sin(TAU * 2.5 * (_outbid_age / 0.22)) * 3.5 * damp * damp
		if i == _rejected and _reject_age < 0.18:
			var rd := 1.0 - _reject_age / 0.18
			offset_x += 3.2 * sin(TAU * 3.0 * (_reject_age / 0.18)) * rd
		var settle_mod := 1.0
		if done and book.lots[i].leader != me:
			var dim_t := _ease_out(clampf((_gavel - 0.03 - float(i) * 0.026) / 0.26, 0.0, 1.0))
			settle_mod = lerpf(1.0, 0.45, dim_t)
			_cards[i].set_shutdown(0.26 * dim_t)
			_cards[i].modulate = Color(0.88, 0.91, 0.95, settle_mod)
		elif done:
			_cards[i].set_shutdown(0.0)
			_cards[i].modulate = Color.WHITE
		var hover_y := -2.5 if (_hover_lot == i and not done) else 0.0
		_cards[i].position = Vector2(_col_x[i] + offset_x, CARD_Y + float_y + hover_y)
		_info[i].position = Vector2(_col_x[i], CARD_Y + float_y)
		bids[i].position = Vector2(_col_x[i], BID_BTN_Y + float_y)
		bids[i].modulate.a = col_a * settle_mod
		# The card materializes independently of the column's fade and slide.
		if not done and _info[i].mouse_filter == MOUSE_FILTER_IGNORE and col_t >= COL_BOOT_DUR and _cards[i].reveal_complete():
			_info[i].mouse_filter = MOUSE_FILTER_STOP
			bids[i].mouse_filter = MOUSE_FILTER_STOP
			_sync_bid(i)

	var pass_u := _ease_out(clampf((_age - 0.08) / 0.22, 0.0, 1.0))
	pass_btn.modulate.a = pass_u
	pass_btn.position.y = PASS_RECT.position.y + (1.0 - pass_u) * 8.0
	_sync_exit_buttons(done)
	if done and not _closing and not resume.disabled and _gavel >= 5.0 \
			and book.has_method("is_remote_mode") and bool(book.call("is_remote_mode")):
		_close()

	var was_running := book.remaining > 0.0
	if _passing and was_running:
		var steps := 0
		while book.remaining > 0.0 and steps < 28:
			book.tick(0.25)
			steps += 1
	elif auto_tick and was_running:
		var before := ceili(book.remaining)
		book.tick(delta)
		var after := ceili(book.remaining)
		if after > 0 and after <= 3 and after < before and _extended <= 0.:
			EveUiAudio.play("round.urgent")
	if was_running and book.remaining <= 0.0:
		for i in bids.size():
			_sync_bid(i)
	queue_redraw()


func _accepted(i: int, id: int, previous: int, extension: float) -> void:
	var lot := book.lots[i]
	var head: Dictionary = {} if _history[i].is_empty() else _history[i][0]
	# Confirmation of a bid already shown optimistically needs no second animation.
	if not head.is_empty() and head.id == id and head.price == lot.price:
		return
	# The optimistic holder may never have appeared in a server snapshot.
	var outbid: bool = id != me and (previous == me or head.get("id") == me)
	_bid_age[i] = 0.0
	_bid_elapsed[i] = 0.0
	_div_surge = 1.0
	_div_surge_col = BRASS if id == me else ACCENT
	if extension > 0.0:
		_extended = 1.6
		if not _passing and not outbid and id != me:
			EveUiAudio.play("auction.extend")
	if outbid:
		_released = head.price if head.get("id") == me else lot.previous_price
		_fund_age = 0.0
		_rejected = -1
		_outbid = i
		_recoil = 0.0
		_outbid_age = 0.0
		if i < _cards.size():
			_cards[i].pulse_trace(CRIMSON)
		if not _passing:
			EveUiAudio.play("auction.outbid")
	elif id == me:
		_fund_age = 0.0
		_rejected = -1
		_outbid = -1
		_outbid_age = 10.0
		if i < _cards.size():
			_cards[i].pulse_trace(BRASS)
		EveUiAudio.play("auction.bid")
	elif i < _cards.size():
		_cards[i].pulse_trace(ACCENT)
	_sync()


func _settle() -> void:
	if not book.receipts.has(me):
		return
	_passing = false
	_gavel = 0.0
	_rejected = -1
	_extended = 0.0
	_hover_lot = -1
	for c in _cards:
		c.hover_lift(false)
	if _inspector:
		_inspector.clear_preview()
	var parent := get_parent()
	if parent:
		for child in parent.get_children():
			if child is BANNER and child.phase == BANNER.Phase.AUCTION and child.visible:
				child.dismiss()
	var won := book.holding(me)
	if won >= 0:
		if not _info[won].draw.is_connected(_acquisition.bind(_info[won])):
			_info[won].draw.connect(_acquisition.bind(_info[won]))
		_info[won].queue_redraw()
	_score.play_music("staging")
	_score.play_stinger("resolved")
	var receipt: Dictionary = book.receipts[me]
	if won < 0:
		EveUiAudio.play("auction.empty")
	elif receipt.paid > 0:
		EveUiAudio.play("auction.won")
	else:
		EveUiAudio.play("auction.assigned")
	_sync()


func _close() -> void:
	if book.receipts.is_empty() or _closing or resume.disabled:
		return
	_closing = true
	if _inspector:
		_inspector.clear_preview()
	EveUiAudio.play("auction.claim")
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	resume.release_focus()
	var won := book.holding(me)
	var deck := get_node_or_null("../CommandDeck") as Control
	if won >= 0 and deck and deck.get("_prize"):
		var card := _cards[won]
		var art := card._face_transform() * Vector2(CARD.FACE.x * 0.5, CARD.ART_Y)
		deck.set("_purchase_origin", deck.get_global_transform().affine_inverse() * card.get_global_transform() * art)
	focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	var exit := create_tween().set_parallel()
	for i in _cards.size():
		var card := _cards[i]
		if card._deal:
			card._deal.kill()
		var travel := Vector2(0.0, 96.0) if i == won else Vector2(0.0, -48.0)
		exit.tween_property(card, "position", card.position + travel, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		exit.tween_property(card, "modulate:a", 0.0, 0.22)
		exit.tween_property(_info[i], "modulate:a", 0.0, 0.16)
		exit.tween_property(bids[i], "modulate:a", 0.0, 0.16)
	exit.tween_property(resume, "modulate:a", 0.0, 0.18)
	exit.tween_property(pass_btn, "modulate:a", 0.0, 0.16)
	exit.tween_property(self, "modulate:a", 0.0, 0.28).set_delay(EXIT_TIME - 0.28)
	exit.tween_method(_depart, 0.0, 1.0, EXIT_TIME)
	exit.chain().tween_callback(queue_free)
	closed.emit()


func _depart(t: float) -> void:
	_departure = t
	queue_redraw()


func _raise_bid(i: int, amount: int) -> void:
	if bids[i].disabled or _closing or _is_settled():
		return
	if not book.bid(me, i, amount):
		_reject(i)


func _check_lock(event: InputEvent, i: int, area: Control) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if not book.receipts.is_empty() or _closing:
		return
	if book.holding(me) >= 0 or (area is Button and area.disabled) or (area == _info[i] and bids[i].disabled):
		_reject(i)


func _reject(i: int) -> void:
	_rejected = i
	_reject_age = 0.0
	EveUiAudio.play("shop.insufficient" if book.seats.has(me) and book.holding(me) < 0 and book.bid_limit(me) <= book.lots[i].price else "ui.reject")


func _sync_exit_buttons(done: bool) -> void:
	pass_btn.disabled = _closing or done or _passing or pass_btn.modulate.a < 1.0
	resume.disabled = _closing or not done or resume.modulate.a < 1.0


func _sync() -> void:
	_estimate = int(book.dividends().get(me, 0))
	var done := not book.receipts.is_empty()
	if _count:
		_count.kill()
	_count = create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_count.tween_property(self, "_pool_display", float(book.pool), 0.24)
	_count.tween_property(self, "_div_display", float(book.pool), 0.24)
	_count.tween_property(self, "_return_display", float(_estimate), 0.24)

	var held := book.holding(me)
	var available := book.seats.has(me) and not done and held < 0
	_locked = not available
	var remote_book := book.has_method("is_remote_mode") and bool(book.call("is_remote_mode"))
	pass_btn.visible = (not done) and not remote_book
	resume.visible = done
	_sync_exit_buttons(done)

	for i in book.lots.size():
		var lot := book.lots[i]
		var price: int = lot.price
		var leader: int = lot.leader
		var seat: Dictionary = book.seats.get(leader, {})
		var holder: String = seat.get("name", "")

		var history: Array = _history[i]
		if leader < 0:
			history.clear()
		elif history.is_empty() or history[0].id != leader or history[0].price != price:
			# Drop rejected bids and same-price replacements. Keep older confirmed bids.
			while not history.is_empty() and history[0].price >= price:
				history.pop_front()
			if lot.previous_leader >= 0 and lot.previous_price < price:
				while not history.is_empty() and history[0].price >= lot.previous_price:
					history.pop_front()
				var prev_seat: Dictionary = book.seats.get(lot.previous_leader, {})
				history.push_front({
					"id": lot.previous_leader,
					"commander": prev_seat.get("commander", lot.previous_leader),
					"price": lot.previous_price,
				})
			history.push_front({"id": leader, "commander": seat.get("commander", leader), "price": price})
			if history.size() > 6:
				history.resize(6)

		strips[i] = {"id": leader, "name": holder, "commander": seat.get("commander", leader), "price": price}
		if lot.previous_leader >= 0 and book.seats.has(lot.previous_leader):
			var rival: Dictionary = book.seats[lot.previous_leader]
			strips[i].rival = {
				"id": rival.id,
				"commander": rival.get("commander", rival.id),
				"name": rival.get("name", ""),
				"price": lot.previous_price,
			}
		# Status is spoken only. The card hit area never opens a text tooltip.
		_info[i].accessibility_name = "%s  %s  %d" % [_cards[i].accessibility_name, status(i), price]
		_sync_bid(i)
	queue_redraw()


func _sync_bid(i: int) -> void:
	var btn := bids[i]
	var next_price: int = book.lots[i].price + 1
	var affordable := book.seats.has(me) and next_price <= book.bid_limit(me)
	btn.disabled = book.remaining <= 0.0 or _info[i].mouse_filter == MOUSE_FILTER_IGNORE or _locked or not affordable
	btn.accessibility_name = status(i) if _locked else (
			"加价至 %d" % next_price if affordable else "能量不足")
	btn.queue_redraw()


func _auction_banner_age() -> float:
	var parent := get_parent()
	if not parent:
		return -1.0
	for child in parent.get_children():
		if child is BANNER and child.visible and child.modulate.a > 0.15:
			if child.phase == BANNER.Phase.AUCTION:
				return child.age
	return -1.0


func _draw() -> void:
	if not book:
		return
	# Cover the full viewport, including the gutters outside the design canvas.
	var sky := sky_bounds().grow(1.0)
	draw_rect(sky, HDR_GLASS)
	fade(sky, 0.30, 0.84)
	var done := not book.receipts.is_empty()
	var held := book.holding(me)

	var top_shift := smoothstep(0.06, 0.36, _departure) if _closing else 0.0
	draw_set_transform(Vector2.UP * 18.0 * top_shift)
	_draw_header(done, held)
	draw_set_transform(Vector2.ZERO)

	_draw_lot_columns(done, held)

	var bot_shift := smoothstep(0.0, 0.32, _departure) if _closing else 0.0
	draw_set_transform(Vector2.DOWN * 18.0 * bot_shift)
	_draw_footer(done, held)
	draw_set_transform(Vector2.ZERO)


func _draw_header(done: bool, held: int) -> void:
	var cx := BASE.x * 0.5
	var h := HEADER
	var urgent := not done and book.remaining <= BOOK.GRACE and book.remaining > 0.0
	var status_ink := BRASS if done else (CRIMSON if urgent else ACCENT)

	var enter_u := _ease_out(clampf(_age / 0.24, 0.0, 1.0))
	if enter_u <= 0.01:
		return
	var hy := -10.0 * (1.0 - enter_u)
	var cur_rect := Rect2(h.position.x, h.position.y + hy, h.size.x, h.size.y)
	var l_rect := Rect2(LEFT_WING.position.x, LEFT_WING.position.y + hy, LEFT_WING.size.x, LEFT_WING.size.y)
	var r_rect := Rect2(WALLET_RECT.position.x, WALLET_RECT.position.y + hy, WALLET_RECT.size.x, WALLET_RECT.size.y)

	# Architectural 1px bridge expansion ticks uniting Left Wing, Center Chronometer, and Right Wallet Wing.
	var joint_c := Color(0.78, 0.86, 0.93, 0.18 * enter_u)
	for jy in [64.5 + hy, 115.5 + hy]:
		draw_line(Vector2(l_rect.end.x + 1.0, jy), Vector2(cur_rect.position.x - 1.0, jy), joint_c, 1.0, false)
		draw_line(Vector2(cur_rect.end.x + 1.0, jy), Vector2(r_rect.position.x - 1.0, jy), joint_c, 1.0, false)

	# 1. Left Wing: Seat & Exchange Status Telemetry Module.
	var lw_ink := BRASS if held >= 0 else (CRIMSON if _outbid >= 0 and not done else ACCENT)
	draw_rect(l_rect, Color(GLASS_BG, 0.56 * enter_u), true)
	draw_rect(Rect2(l_rect.position.x + 1.0, l_rect.position.y + 1.0, l_rect.size.x - 2.0, 28.0), Color(HDR_GLASS, 0.36 * enter_u), true)
	draw_line(Vector2(l_rect.position.x + 1.0, l_rect.position.y + 29.5), Vector2(l_rect.end.x - 1.0, l_rect.position.y + 29.5),
			Color(0.78, 0.86, 0.93, 0.13 * enter_u), 1.0, false)
	draw_rect(Rect2(l_rect.position.x, l_rect.position.y + 10.0, 2.2, l_rect.size.y - 20.0), Color(lw_ink, 0.88 * enter_u), true)
	draw_rect(l_rect, Color(0.78, 0.86, 0.93, 0.18 * enter_u), false, 1.0)
	_draw_calipers(self, l_rect.grow(lerpf(4.0, 0.0, enter_u)), Color(0.78, 0.86, 0.93, 0.26 * enter_u), 6.0)

	var seat_y := l_rect.position.y + 15.0
	SC_ICONS.draw_t3(self, _icon_box(l_rect.position.x + 24, seat_y), &"ally", Color(lw_ink, enter_u))
	_etch(self, l_rect.position.x + 40, seat_y, 48, "%02d" % (me + 1), 13, Color(ICE_WHITE, enter_u))
	SC_ICONS.draw_t2(self, _icon_box(l_rect.end.x - 56, seat_y), &"fleet", Color(DIM, enter_u))
	_etch(self, l_rect.end.x - 42, seat_y, 28, str(book.seats.size()), 13, Color(ICE_WHITE, enter_u), RIGHT)

	var state_y := l_rect.position.y + 60.0
	if not book.seats.has(me):
		return
	var seat: Dictionary = book.seats[me]
	_draw_mini_avatar(Rect2(l_rect.position.x + 14, state_y - 19, 38, 38),
			int(seat.get("commander", me)), lw_ink, enter_u)
	var state_box := _icon_box(l_rect.get_center().x + 2, state_y, 30)
	var state_ink := Color(lw_ink, enter_u)
	if held >= 0:
		SC_ICONS.draw_t2(self, state_box, &"victory" if done else &"lock", state_ink)
	elif done or _outbid >= 0:
		SC_ICONS.draw_t3(self, state_box, &"empty_slot" if done else &"warning", state_ink)
	else:
		SC_ICONS.draw_t2(self, state_box, &"ready", state_ink)
	var active_lot := held if held >= 0 or done else _outbid
	if active_lot >= 0:
		_etch(self, l_rect.end.x - 70, state_y, 56, "%02d" % (active_lot + 1), 21, state_ink, RIGHT)

	# 2. Center Module: Master Phase Header & Countdown Chronometer.
	draw_rect(cur_rect, Color(GLASS_BG, 0.60 * enter_u), true)
	draw_rect(Rect2(cur_rect.position.x + 1.0, cur_rect.position.y + 1.0, cur_rect.size.x - 2.0, 38.0), Color(HDR_GLASS, 0.36 * enter_u), true)
	draw_line(Vector2(cur_rect.position.x + 1.0, cur_rect.position.y + 39.5), Vector2(cur_rect.end.x - 1.0, cur_rect.position.y + 39.5),
			Color(0.78, 0.86, 0.93, 0.13 * enter_u), 1.0, false)
	eve_dot_matrix(self, cur_rect.grow(-4.0), 0.055 * enter_u, status_ink, 14.0)
	eve_selection_line(self, cur_rect, enter_u, status_ink, 0.0, false)
	if _age < 0.34:
		eve_probe_swipe(self, cur_rect, clampf(_age / 0.34, 0.0, 1.0), status_ink, true, false)
	elif _extended > 1.24:
		eve_probe_swipe(self, cur_rect, clampf((1.6 - _extended) / 0.36, 0.0, 1.0), BRASS, true, false)
	draw_rect(cur_rect, Color(0.78, 0.86, 0.93, 0.20 * enter_u), false, 1.0)
	_draw_calipers(self, cur_rect.grow(lerpf(6.0, 0.0, enter_u)), Color(status_ink.lerp(ICE_WHITE, 0.35), 0.44 * enter_u), 7.0)

	var top_cy := cur_rect.position.y + 20.0
	# Leave the center slot clear while the shared phase icon docks.
	if done or _auction_banner_age() < 0.0:
		SC_ICONS.draw_t2(self, _icon_box(cx, top_cy, 28), &"auction", Color(status_ink, enter_u))
	SC_ICONS.draw_t2(self, _icon_box(cx - 102, top_cy, 22), &"round", Color(status_ink, enter_u))
	_etch(self, cx - 84, top_cy, 48, "%02d" % book.round_no, 16, Color(ICE_WHITE, enter_u))
	SC_ICONS.draw_t2(self, _icon_box(cx + 70, top_cy, 22), &"hand", Color(status_ink, enter_u))
	_etch(self, cx + 88, top_cy, 44, str(book.lots.size()), 16, Color(ICE_WHITE, enter_u))

	if not done and _extended > 0.0:
		var et := 1.0 - _extended / 1.6
		var ext_a := (1.0 - et * et) * enter_u
		var ext_box := Rect2(cur_rect.position.x + 14.0, top_cy - 10.0, 94.0, 20.0)
		draw_rect(ext_box, Color("14110b", 0.76 * ext_a), true)
		draw_rect(ext_box, Color(BRASS, 0.54 * ext_a), false, 1.0)
		SC_ICONS.draw_t3(self, _icon_box(ext_box.position.x + 20, top_cy, 18), &"cooldown", Color(BRASS, ext_a))
		_etch(self, ext_box.position.x + 34, top_cy, 48, "%02d" % int(BOOK.GRACE), 13, Color(BRASS, ext_a), CENTER)

	var bar_rect := Rect2(cur_rect.position.x + 26.0, cur_rect.position.y + 60.0, 434.0, 9.0)
	var ratio := 1.0 if done else (book.remaining / BOOK.DURATION)
	holo_gauge(bar_rect, ratio, Color(status_ink, enter_u), 36)
	draw_line(Vector2(bar_rect.end.x + 14.5, cur_rect.position.y + 52.0), Vector2(bar_rect.end.x + 14.5, cur_rect.position.y + 78.0),
			Color(0.78, 0.86, 0.93, 0.16 * enter_u), 1.0, false)
	var clock_y := cur_rect.position.y + 64.5
	if done:
		SC_ICONS.draw_t3(self, _icon_box(bar_rect.end.x + 70, clock_y, 28), &"check", Color(BRASS, enter_u))
	else:
		SC_ICONS.draw_t3(self, _icon_box(bar_rect.end.x + 43, clock_y, 24), &"clock", Color(status_ink, enter_u))
		_etch(self, bar_rect.end.x + 59, clock_y, 44, "%02d" % ceili(book.remaining), 22,
				Color(CRIMSON if urgent else ICE_WHITE, enter_u), RIGHT)

	# Available energy, reserved bid and animated payout.
	var wallet_val: int = book.seats[me].coin
	if held >= 0:
		wallet_val -= int(book.lots[held].price)
	if done and book.receipts.has(me):
		var receipt: Dictionary = book.receipts[me]
		var credit := _payout(receipt.dividend)
		wallet_val = receipt.balance - receipt.dividend + roundi(credit)

	var e_ink := BRASS if (held >= 0 or done) else ACCENT
	draw_rect(r_rect, Color(GLASS_BG, 0.56 * enter_u), true)
	draw_rect(Rect2(r_rect.position.x + 1.0, r_rect.position.y + 1.0, r_rect.size.x - 2.0, 28.0), Color(HDR_GLASS, 0.36 * enter_u), true)
	draw_line(Vector2(r_rect.position.x + 1.0, r_rect.position.y + 29.5), Vector2(r_rect.end.x - 1.0, r_rect.position.y + 29.5),
			Color(0.78, 0.86, 0.93, 0.13 * enter_u), 1.0, false)
	draw_rect(Rect2(r_rect.end.x - 2.2, r_rect.position.y + 10.0, 2.2, r_rect.size.y - 20.0), Color(e_ink, 0.88 * enter_u), true)
	draw_rect(r_rect, Color(0.78, 0.86, 0.93, 0.18 * enter_u), false, 1.0)
	_draw_calipers(self, r_rect.grow(lerpf(4.0, 0.0, enter_u)), Color(e_ink.lerp(ICE_WHITE, 0.35), 0.30 * enter_u), 6.0)

	SC_ICONS.draw_t2(self, _icon_box(r_rect.position.x + 24, seat_y, 22), &"energy", Color(e_ink, enter_u))
	if not done and (held >= 0 or _fund_age < 1.0):
		_draw_funds_delta(held, r_rect.end.x - 96.0, r_rect.position.y + 15.0)
	elif done:
		SC_ICONS.draw_t3(self, _icon_box(r_rect.end.x - 24, seat_y), &"check", Color(BRASS, enter_u))

	_etch(self, r_rect.position.x + 14, r_rect.position.y + 49, 88, "%02d" % wallet_val, 22, Color(ICE_WHITE, enter_u))
	if not done:
		_etch(self, r_rect.end.x - 90, r_rect.position.y + 51, 76, "/ %02d" % int(book.seats[me].coin),
				14, Color(DIM, enter_u), RIGHT)

	var e_bar := Rect2(r_rect.position.x + 14.0, r_rect.position.y + 72.0, r_rect.size.x - 28.0, 7.0)
	var e_ratio := clampf(float(wallet_val) / maxf(18.0, float(book.seats[me].coin)), 0.0, 1.0)
	holo_gauge(e_bar, e_ratio, Color(e_ink, enter_u), 14)


func _draw_funds_delta(held: int, x: float, y: float) -> void:
	var frozen := held >= 0
	var ink := BRASS if frozen else ACCENT
	var amount: int = book.lots[held].price if frozen else _released
	var alpha := 0.94 if frozen else (1.0 - smoothstep(0.60, 1.0, _fund_age))
	SC_ICONS.draw_t2(self, _icon_box(x + 12, y, 18), &"lock" if frozen else &"energy", Color(ink, alpha))
	_etch(self, x + 24, y, 58, ("%02d" if frozen else "+%02d") % amount, 13, Color(ink, alpha), RIGHT)


# The live battle replaces the model's percentage with flat attack power.
# Use the same parsed icon and signed number as the hover inspector.
static func _lot_reading(lot: Dictionary, index: int) -> Dictionary:
	if str(lot.get("kind", "ship")) == "effect":
		var ename := str((lot.get("effect", {}) as Dictionary).get("name", "6阶效应牌"))
		return {"icon": &"equip_slot", "value": "6阶", "module_icon": &"equip_slot",
				"preview": "%02d  6阶效应牌 · %s" % [index + 1, ename]}
	var ship: Dictionary = lot.get("ship", {})
	var tier := int(ship.get("tier", ship.get("cost", 1)))
	return {"icon": &"equip_slot", "value": "%d阶" % tier, "module_icon": &"equip_slot",
			"preview": "%02d  %d阶舰船 · %s" % [index + 1, tier, str(ship.get("faction_cn", ""))]}


static func _module_reading(module: Dictionary, index: int) -> Dictionary:
	var effect := "攻击 +%d" % int(module.power) if module.has("power") else str(module.effect)
	var stats := INSPECTOR.Dossier.stat_effects(effect)
	var reading: Dictionary = stats[0] if not stats.is_empty() else {"icon": &"equip_slot", "value": ""}
	reading.preview = "%02d    %s" % [index + 1, effect]
	reading.module_icon = MODULE_ICONS.get(module.name, &"equip_slot")
	return reading


func _draw_lot_columns(done: bool, held: int) -> void:
	var n := book.lots.size()
	for i in n:
		var cx := _col_x[i]
		var col_start := LOT_START + float(i) * LOT_DELAY
		var col_t := _age - col_start
		if col_t <= 0.0:
			continue

		# Silky 28ms-staggered TRANS_QUINT 16px -> 0px vertical float-in + smooth opacity fade.
		var col_u := _ease_out(clampf(col_t / COL_BOOT_DUR, 0.0, 1.0))
		var col_a := _ease_out(clampf(col_t / 0.22, 0.0, 1.0))
		var float_y := (1.0 - col_u) * 16.0

		var lot := book.lots[i]
		var mine: bool = int(lot.leader) == me
		var outbid := not done and held < 0 and i == _outbid
		var hovered := _hover_lot == i and not done

		var settle_mod := 1.0
		if done and not mine:
			var dim_t := _ease_out(clampf((_gavel - 0.03 - float(i) * 0.026) / 0.26, 0.0, 1.0))
			settle_mod = lerpf(1.0, 0.45, dim_t)
		var eff_a := col_a * settle_mod

		var slot_rect := Rect2(cx, CARD_Y + float_y, _col_w, _card_h)
		var col_plate := Rect2(cx - 4.0, LOT_TOP_Y - 2.0 + float_y, _col_w + 8.0,
				BID_BTN_Y + BID_BTN_H + 26.0 - (LOT_TOP_Y - 2.0))

		var bt := _bid_elapsed[i]
		var bid_active := not done and bt < BID_LOCK_TIME
		var bid_u := _ease_out(clampf(bt / BID_LOCK_TIME, 0.0, 1.0)) if bid_active else 1.0
		var bid_pulse := (1.0 - bid_u) if bid_active else 0.0

		var glass_alpha := (0.38 + (0.05 if hovered else 0.0)) * eff_a
		draw_rect(col_plate, Color(GLASS_BG, glass_alpha), true)

		var bay_r := Rect2(cx - 1.0, slot_rect.position.y - 1.0, _col_w + 2.0, slot_rect.size.y + 2.0)
		draw_rect(bay_r, Color(GLASS_DEEP, 0.22 * eff_a), true)
		draw_rect(bay_r, Color(0.78, 0.86, 0.93, 0.10 * eff_a), false, 1.0)

		# Lot number, module glyph and actual stat change.
		var hdr_rect := Rect2(col_plate.position.x + 1.0, col_plate.position.y + 1.0, col_plate.size.x - 2.0, 26.0)
		var tag_col := BRASS if mine else (CRIMSON if outbid else ACCENT)
		var hdr_fill := Color(HDR_GLASS, 0.42 * eff_a).lerp(Color(BRASS, 0.22 * eff_a), bid_pulse)
		draw_rect(hdr_rect, hdr_fill, true)
		var idx_cell := Rect2(hdr_rect.position.x, hdr_rect.position.y, 28.0, hdr_rect.size.y)
		draw_rect(idx_cell, Color(GLASS_DEEP, 0.46 * eff_a), true)
		draw_line(Vector2(idx_cell.end.x + 0.5, hdr_rect.position.y + 4.0),
				Vector2(idx_cell.end.x + 0.5, hdr_rect.end.y - 4.0),
				Color(0.78, 0.86, 0.93, 0.18 * eff_a), 1.0, false)
		draw_rect(Rect2(hdr_rect.position.x, hdr_rect.position.y + 4.0, 2.0, hdr_rect.size.y - 8.0),
				Color(tag_col, 0.90 * eff_a), true)
		draw_line(Vector2(hdr_rect.position.x, hdr_rect.end.y + 0.5),
				Vector2(hdr_rect.end.x, hdr_rect.end.y + 0.5),
				Color(0.78, 0.86, 0.93, 0.15 * eff_a).lerp(Color(BRASS, 0.40 * eff_a), bid_pulse), 1.0, false)

		if bid_active or (not done and mine):
			var h_span := hdr_rect.size.x * (bid_u if bid_active else 1.0)
			var h_cx := hdr_rect.get_center().x
			draw_line(Vector2(h_cx - h_span * 0.5, col_plate.position.y + 0.5),
					Vector2(h_cx + h_span * 0.5, col_plate.position.y + 0.5),
					Color(BRASS, (0.54 + 0.32 * bid_pulse) * eff_a), 1.0, false)

		var hy := hdr_rect.get_center().y
		_etch(self, idx_cell.position.x + 2, hy, idx_cell.size.x - 2, "%02d" % (i + 1), 12, Color(tag_col, eff_a), CENTER)
		var bonus := _bonuses[i]
		if bonus.module_icon != bonus.icon:
			SC_ICONS.draw_t3(self, _icon_box(idx_cell.end.x + 24, hy, 22), bonus.module_icon, Color(HOLO_ICE, eff_a))
		SC_ICONS.draw_t3(self, _icon_box(hdr_rect.end.x - 88, hy), bonus.icon, Color(BRASS, eff_a))
		_etch(self, hdr_rect.end.x - 70, hy, 58, bonus.value, 14, Color(BRASS.lerp(ICE_WHITE, 0.20), eff_a), RIGHT)

		# 1px etched silver hairline (0.18 default, 0.40 hover, 0.44 champagne-brass on active/leading lot).
		var border_col := Color(0.78, 0.86, 0.93, 0.18 * eff_a)
		if not done and (mine or bid_active):
			border_col = Color(BRASS, (0.44 + 0.20 * bid_pulse) * eff_a)
		elif not done and outbid:
			border_col = Color(CRIMSON, 0.44 * eff_a)
		elif hovered:
			border_col = Color(0.78, 0.86, 0.93, 0.40 * eff_a)
		draw_rect(col_plate, border_col, false, 1.0)

		# Corner calipers + in-column ProbeSwipe laser scan (ZERO lot-to-dividend-pool conduit beam!).
		if col_t > 0.0 and col_t < 0.32:
			eve_probe_swipe(self, col_plate, clampf(col_t / 0.32, 0.0, 1.0), ACCENT, false, false)
		if bid_active:
			eve_selection_line(self, col_plate, bid_u, tag_col, 0.0, true)
			eve_probe_swipe(self, col_plate, bid_u, tag_col, false, true)
			_draw_calipers(self, col_plate.grow(lerpf(8.0, 0.0, bid_u)),
					Color(tag_col, (0.48 + 0.42 * bid_pulse) * eff_a), 9.0)
		elif col_u < 0.999:
			_draw_calipers(self, col_plate.grow(lerpf(6.0, 0.0, col_u)),
					Color(0.78, 0.86, 0.93, 0.36 * eff_a), 7.0)
		elif not done and (mine or hovered):
			eve_selection_line(self, col_plate, 1.0 if mine else 0.72, BRASS if mine else ACCENT, 0.0, mine)
			_draw_calipers(self, col_plate, Color(BRASS if mine else ACCENT, (0.56 if mine else 0.38) * eff_a), 7.0)

		# Smooth top-insert bid ledger directly beneath card bay.
		_draw_bidder_stack(i, cx, float_y, eff_a, done, held)

		# Quote the next payable price, or the reserved/final price.
		var sub_y := BID_BTN_Y + BID_BTN_H + 13.0 + float_y
		var mid := cx + _col_w * 0.5
		var quote := int(lot.price) + (0 if done or mine else 1)
		var quote_ink := BRASS if mine else (DIM if done or held >= 0 else ICE_WHITE)
		SC_ICONS.draw_t2(self, _icon_box(mid - 19, sub_y, 18), &"energy", Color(quote_ink, eff_a))
		_etch(self, mid - 4, sub_y, 44, "%02d" % quote, 13, Color(quote_ink, eff_a))

		# Crisp crimson smoked-slate outbid micro-banner with 1px vertical divider.
		if outbid:
			var oc_u := _ease_out(clampf(_outbid_age / 0.20, 0.0, 1.0))
			var alert_hdr := Rect2(col_plate.position.x, LOT_TOP_Y - 26.0 + float_y + (1.0 - oc_u) * 4.0,
					col_plate.size.x, 21.0)
			draw_rect(alert_hdr, Color("180a0e", 0.68 * oc_u), true)
			draw_rect(Rect2(alert_hdr.position.x, alert_hdr.position.y + 3.0, 2.2, alert_hdr.size.y - 6.0),
					Color(CRIMSON, 0.92 * oc_u), true)
			draw_rect(alert_hdr, Color(CRIMSON, 0.48 * oc_u), false, 1.0)
			_draw_calipers(self, col_plate.grow(lerpf(4.0, 0.0, oc_u)), Color(CRIMSON, 0.44 * oc_u), 7.0)
			var div_x := roundf(alert_hdr.position.x + 68.0) + 0.5
			draw_line(Vector2(div_x, alert_hdr.position.y + 5.0), Vector2(div_x, alert_hdr.end.y - 5.0),
					Color(CRIMSON.lerp(ICE_WHITE, 0.4), 0.36 * oc_u), 1.0, false)
			var alert_y := alert_hdr.get_center().y
			SC_ICONS.draw_t3(self, _icon_box(cx + 32, alert_y, 18), &"warning", Color(CRIMSON, oc_u))
			SC_ICONS.draw_t3(self, _icon_box(div_x + 42, alert_y, 18), &"arrow_up", Color(ICE_WHITE, oc_u))
			_etch(self, div_x + 60, alert_y, 64, "%02d" % int(lot.price), 13, Color(ICE_WHITE, oc_u))

		if i == _rejected and _reject_age < 1.0:
			var ra := 1.0 - smoothstep(0.46, 1.0, _reject_age)
			var ry := BID_BTN_Y - 11.0 + float_y - 2.0 * _reject_age
			SC_ICONS.draw_t3(self, _icon_box(mid - 12, ry, 16), &"warning", Color(CRIMSON, ra))
			SC_ICONS.draw_t2(self, _icon_box(mid + 12, ry, 18), &"lock" if held >= 0 else &"energy", Color(CRIMSON, ra))

		# Gavel Settlement: crisp 1px champagne-brass contract lock frame on winning column.
		if done and _gavel >= 0.0 and mine:
			_draw_settlement_lock(col_plate, slot_rect, BRASS)


func _draw_settlement_lock(col_plate: Rect2, _card_rect: Rect2, ink: Color) -> void:
	var lt := _ease_out(clampf(_gavel / 0.26, 0.0, 1.0))
	if lt <= 0.01:
		return
	draw_rect(col_plate, Color(ink, 0.64 * lt), false, 1.15)
	eve_selection_line(self, col_plate, lt, ink, 0.0, true)
	_draw_calipers(self, col_plate.grow(lerpf(8.0, 0.0, lt)), Color(ink, 0.86 * lt), 11.0)
	if _gavel < 0.36:
		eve_probe_swipe(self, col_plate, clampf(_gavel / 0.36, 0.0, 1.0), ink, false, false)


func _draw_bidder_stack(i: int, col_x: float, float_y: float, eff_a: float, done: bool, _held: int) -> void:
	var lot := book.lots[i]
	var base_y := STACK_Y + float_y
	if lot.price <= 0 and not done:
		var idle_r := Rect2(col_x, base_y, _col_w, ROW_H)
		draw_rect(idle_r, Color(GLASS_DEEP, 0.28 * eff_a), true)
		draw_rect(idle_r, Color(0.78, 0.86, 0.93, 0.11 * eff_a), false, 1.0)
		var sep_x := roundf(col_x + _col_w - 44.0) + 0.5
		draw_line(Vector2(sep_x, idle_r.position.y + 8.0), Vector2(sep_x, idle_r.end.y - 8.0),
				Color(0.78, 0.86, 0.93, 0.13 * eff_a), 1.0, false)
		var idle_y := idle_r.get_center().y
		SC_ICONS.draw_t3(self, _icon_box(col_x + 21, idle_y, 22), &"empty_slot", Color(DIM, eff_a))
		SC_ICONS.draw_t2(self, _icon_box(sep_x - 18, idle_y), &"energy", Color(SILVER, eff_a))
		_etch(self, sep_x + 4, idle_y, 32, "01", 13, Color(SILVER, eff_a), RIGHT)
		return

	var rows: Array = []
	if lot.price <= 0 and done and lot.leader >= 0:
		var assigned: Dictionary = book.seats.get(lot.leader, {})
		rows.append({
			"id": lot.leader,
			"commander": assigned.get("commander", lot.leader),
			"price": 0,
		})
	else:
		for h in _history[i]:
			if rows.size() >= MAX_ROWS:
				break
			rows.append(h)

	if rows.is_empty():
		return

	var lock_t := clampf(_bid_elapsed[i] / BID_LOCK_TIME, 0.0, 1.0)
	var slide_t := _ease_out(lock_t)
	var bid_pulse := (1.0 - slide_t) if not done else 0.0
	var slide_shift := (1.0 - slide_t) * ROW_GAP
	var top_glide := -6.0 * (1.0 - slide_t) if not done else 0.0

	for r in range(rows.size() - 1, -1, -1):
		var entry: Dictionary = rows[r]
		var is_lead := r == 0
		var is_me: bool = entry.id == me
		var y := roundf(base_y + r * (ROW_H + ROW_GAP) + (top_glide if is_lead else -slide_shift))
		var rect := Rect2(col_x, y, _col_w, ROW_H)
		var lead_ink := BRASS if is_me else ACCENT
		var row_a := eff_a * (lerpf(0.38, 1.0, slide_t) if is_lead else (0.78 if r == 1 else 0.56))

		if is_lead:
			var lead_bg := Color("0a1420", 0.54 * row_a).lerp(Color(BRASS, 0.18 * row_a), bid_pulse)
			draw_rect(rect, lead_bg, true)
			draw_rect(Rect2(rect.position.x, rect.position.y + 5.0, 2.2, rect.size.y - 10.0),
					Color(lead_ink, 0.92 * row_a), true)
			var lead_border := Color(BRASS, (0.42 + 0.22 * bid_pulse) * row_a) if is_me else Color(0.78, 0.86, 0.93, 0.22 * row_a)
			draw_rect(rect, lead_border, false, 1.0)
		else:
			draw_rect(rect, Color(GLASS_DEEP, 0.34 * row_a), true)
			draw_rect(rect, Color(0.78, 0.86, 0.93, 0.11 * row_a), false, 1.0)
			draw_rect(Rect2(rect.position.x, rect.position.y + 7.0, 1.5, rect.size.y - 14.0),
					Color(BRASS if is_me else SILVER, 0.36 * row_a), true)

		var av_sz := 26.0 if is_lead else 24.0
		var av_rect := Rect2(roundf(col_x + 8.0), roundf(y + (ROW_H - av_sz) * 0.5), av_sz, av_sz)
		var av_border := lead_ink if is_lead else (BRASS if is_me else Color(0.78, 0.86, 0.93))
		_draw_mini_avatar(av_rect, int(entry.commander), av_border, row_a)

		var sep_x := roundf(col_x + _col_w - 44.0) + 0.5
		draw_line(Vector2(sep_x, rect.position.y + 7.0), Vector2(sep_x, rect.end.y - 7.0),
				Color(0.78, 0.86, 0.93, (0.18 if is_lead else 0.11) * row_a), 1.0, false)

		var cy := rect.get_center().y
		var num_col := Color(BRASS.lerp(ICE_WHITE, 0.30) if is_me else ICE_WHITE, row_a) if is_lead else Color(DIM, row_a)
		_etch(self, col_x + 42, cy, 32, "%02d" % (int(entry.id) + 1), 13, num_col)
		_etch(self, col_x + 88, cy, 28, str(r + 1), 12, Color(av_border, row_a), CENTER)
		SC_ICONS.draw_t2(self, _icon_box(sep_x - 18, cy), &"energy", Color(av_border, row_a))
		_etch(self, sep_x + 4, cy, 32, "%02d" % int(entry.price), 15 if is_lead else 13, num_col, RIGHT)


func _draw_mini_avatar(rect: Rect2, commander_id: int, border_col: Color, alpha: float) -> void:
	var slot_idx := posmod(commander_id, FACES.size())
	var baked: Texture2D = commander_portraits[slot_idx] if slot_idx < commander_portraits.size() else null
	draw_rect(rect, Color(GLASS_DEEP, 0.48 * alpha), true)
	if baked != null:
		draw_texture_rect(baked, rect, false, Color(0.96, 0.98, 1.0, alpha))
	else:
		var face := slot_idx
		var tex: Texture2D = FACES[face]
		var source: Rect2 = CROPS[face]
		draw_texture_rect_region(tex, rect, source, Color(0.95, 0.97, 0.99, alpha))
	draw_rect(rect, Color(border_col.r, border_col.g, border_col.b, 0.40 * alpha), false, 1.0)


func _draw_open_brackets(canvas: CanvasItem, rect: Rect2, col: Color, arm := 6.0,
		_weight := 1.0, fill_alpha := 0.38, hot := 0.0) -> void:
	var bg := GLASS_BG.lerp(Color("0d1826"), 0.60 * hot)
	canvas.draw_rect(rect, Color(bg, fill_alpha + 0.08 * hot), true)
	var tick_a := clampf(col.a + 0.18 * hot, 0.22, 0.90)
	canvas.draw_rect(Rect2(rect.position.x, rect.position.y + 7.0, 2.0, rect.size.y - 14.0),
			Color(col.r, col.g, col.b, tick_a), true)
	var silver := Color(0.78, 0.86, 0.93, 0.18 + 0.26 * hot)
	var border_c := silver.lerp(Color(col.r, col.g, col.b, 0.48), 0.35 + 0.40 * hot)
	canvas.draw_rect(rect, border_c, false, 1.0)
	_draw_calipers(canvas, rect, Color(col.r, col.g, col.b, 0.24 + 0.26 * hot), arm)


func _draw_bid_trigger(b: Instrument, i: int) -> void:
	if not book:
		return
	var hot := smoothstep(0.0, 1.0, b.heat)
	var shake := sin(TAU * 2.0 * b.rejection) * 3.0 * b.rejection
	b.draw_set_transform(Vector2(shake, 0.0))
	var rect := Rect2(Vector2.ZERO, b.size).grow(-1.0)
	var done := not book.receipts.is_empty()
	var held := book.holding(me)
	var mine: bool = int(book.lots[i].leader) == me

	var col: Color
	var fill_a := 0.38
	if done and mine:
		col = Color(BRASS, 0.78)
		fill_a = 0.42
	elif not done and held == i:
		col = Color(BRASS, 0.78)
		fill_a = 0.42
	elif b.disabled:
		col = Color(0.78, 0.86, 0.93, 0.22).lerp(CRIMSON, 0.70 * b.rejection)
		fill_a = 0.24
	else:
		col = Color(ACCENT, 0.76)
	_draw_open_brackets(b, rect, col, 6.0, 1.0, fill_a, 0.0 if b.disabled else hot)
	var p := rect.get_center()
	var box := _icon_box(p.x, p.y, 28)
	if done:
		if mine or book.lots[i].price == 0:
			SC_ICONS.draw_t2(b, box, &"victory" if mine else &"hand", BRASS if mine else DIM)
		else:
			SC_ICONS.draw_t3(b, box, &"check", DIM)
	elif held >= 0:
		SC_ICONS.draw_t2(b, box, &"lock", BRASS if mine else DIM)
	elif b.disabled:
		SC_ICONS.draw_t3(b, _icon_box(p.x - 14, p.y, 22), &"warning", CRIMSON)
		SC_ICONS.draw_t2(b, _icon_box(p.x + 14, p.y, 24), &"energy", DIM)
	else:
		SC_ICONS.draw_t2(b, _icon_box(p.x - 22, p.y, 28), &"auction", ACCENT.lerp(ICE_WHITE, hot))
		_etch(b, p.x - 2, p.y, 40, "+1", 18, ICE_WHITE, CENTER)
	b.draw_set_transform(Vector2.ZERO)


func _draw_exit_trigger(b: Instrument, is_resume: bool) -> void:
	var hot := smoothstep(0.0, 1.0, b.heat)
	var rect := Rect2(Vector2.ZERO, b.size).grow(-1.0)
	var base_col := Color(ACCENT, 0.82) if is_resume else Color(SILVER, 0.56)
	if b.disabled:
		base_col = Color(0.78, 0.86, 0.93, 0.22)
	_draw_open_brackets(b, rect, base_col, 6.0, 1.0, 0.40 if not b.disabled else 0.24, 0.0 if b.disabled else hot)
	var p := rect.get_center()
	var tint := DIM if b.disabled else SILVER.lerp(ICE_WHITE, hot)
	if is_resume:
		SC_ICONS.draw_t3(b, _icon_box(p.x, p.y, 30), &"check", ACCENT.lerp(ICE_WHITE, hot))
	else:
		SC_ICONS.draw_t2(b, _icon_box(p.x, p.y, 30), &"skip", tint)


func _draw_footer(done: bool, held: int) -> void:
	var f := FOOTER
	var enter_u := _ease_out(clampf((_age - 0.04) / 0.24, 0.0, 1.0))
	if enter_u <= 0.01:
		return
	var fy := 12.0 * (1.0 - enter_u)
	var cur_rect := Rect2(f.position.x, f.position.y + fy, f.size.x, f.size.y)
	var ftr_ink := BRASS if done else ACCENT

	# Quiet, clinical smoked optical slate dividend ledger housing (ZERO lot-to-pool energy flow or inflow surge sweep!).
	draw_rect(cur_rect, Color(GLASS_BG, 0.58 * enter_u), true)
	draw_rect(Rect2(cur_rect.position.x + 1.0, cur_rect.position.y + 1.0, cur_rect.size.x - 2.0, 28.0),
			Color(HDR_GLASS, 0.36 * enter_u), true)
	draw_line(Vector2(cur_rect.position.x + 1.0, cur_rect.position.y + 29.5),
			Vector2(cur_rect.end.x - 1.0, cur_rect.position.y + 29.5),
			Color(0.78, 0.86, 0.93, 0.12 * enter_u), 1.0, false)
	eve_dot_matrix(self, cur_rect.grow(-4.0), 0.045 * enter_u, ftr_ink, 14.0)
	eve_selection_line(self, cur_rect, enter_u, ftr_ink, 0.0, true)
	if _age > 0.04 and _age < 0.38:
		eve_probe_swipe(self, cur_rect, clampf((_age - 0.04) / 0.34, 0.0, 1.0), ftr_ink, true, false)
	draw_rect(cur_rect, Color(0.78, 0.86, 0.93, 0.19 * enter_u).lerp(Color(BRASS, 0.38 * enter_u), 1.0 if done else 0.0), false, 1.0)
	_draw_calipers(self, cur_rect.grow(lerpf(4.0, 0.0, enter_u)), Color(ftr_ink.lerp(ICE_WHITE, 0.35), 0.32 * enter_u), 6.0)

	var top_y := cur_rect.position.y + 15.0
	SC_ICONS.draw_t2(self, _icon_box(cur_rect.position.x + 30, top_y, 22), &"coin", Color(ftr_ink, enter_u))
	SC_ICONS.draw_t2(self, _icon_box(cur_rect.position.x + 66, top_y), &"fleet", Color(DIM, enter_u))
	_etch(self, cur_rect.position.x + 84, top_y, 44, str(book.seats.size()), 13, Color(DIM, enter_u))
	SC_ICONS.draw_t2(self, _icon_box(cur_rect.end.x - 98, top_y), &"energy", Color(ftr_ink, enter_u))
	_etch(self, cur_rect.end.x - 80, top_y, 60, "%02d" % _q_div, 17, Color(ICE_WHITE, enter_u), RIGHT)

	var bar_rect := Rect2(cur_rect.position.x + 20.0, cur_rect.position.y + 38.0, cur_rect.size.x - 40.0, 7.0)
	var pool_ratio := clampf(float(_q_div) / 24.0, 0.05, 1.0) if _q_div > 0 else 0.0
	draw_rect(bar_rect, Color(GLASS_DEEP, 0.46 * enter_u), true)
	draw_rect(bar_rect, Color(0.78, 0.86, 0.93, 0.16 * enter_u), false, 1.0)
	var gap := 2.0
	var inner := bar_rect.grow(-1.0)
	var cell_w := (inner.size.x - gap * float(DIV_SEGMENTS - 1)) / float(DIV_SEGMENTS)
	var lit_segs := clampi(int(floorf(pool_ratio * float(DIV_SEGMENTS) + 0.001)), 0, DIV_SEGMENTS)
	var seg_col := BRASS if done else ACCENT
	for s in DIV_SEGMENTS:
		var sx := inner.position.x + float(s) * (cell_w + gap)
		var cell := Rect2(sx, inner.position.y, cell_w, inner.size.y)
		if s < lit_segs:
			draw_rect(cell, Color(seg_col, 0.82 * enter_u), true)
		else:
			draw_rect(cell, Color(0.65, 0.76, 0.85, 0.09 * enter_u), true)

	var bot_y := cur_rect.end.y - 16.0
	SC_ICONS.draw_t3(self, _icon_box(cur_rect.position.x + 30, bot_y), &"ally", Color(ftr_ink, enter_u))
	_etch(self, cur_rect.position.x + 48, bot_y, 48, "%02d" % (me + 1), 13, Color(ICE_WHITE, enter_u))
	SC_ICONS.draw_t3(self, _icon_box(cur_rect.end.x - 130, bot_y), &"check" if done else &"clock", Color(ftr_ink, enter_u))
	SC_ICONS.draw_t2(self, _icon_box(cur_rect.end.x - 98, bot_y), &"energy", Color(BRASS, enter_u))
	_etch(self, cur_rect.end.x - 80, bot_y, 60, "+%02d" % _q_ret, 16, Color(BRASS, enter_u), RIGHT)

	if done and book.receipts.has(me):
		var receipt: Dictionary = book.receipts[me]
		var rec_u := _ease_out(clampf(_gavel / 0.24, 0.0, 1.0)) * enter_u
		if rec_u > 0.01:
			var rec_box := Rect2(cur_rect.position.x, cur_rect.position.y - 36.0 + (1.0 - rec_u) * 6.0, cur_rect.size.x, 28.0)
			draw_rect(rec_box, Color("0b121b", 0.72 * rec_u), true)
			draw_rect(Rect2(rec_box.position.x, rec_box.position.y + 4.0, 2.2, rec_box.size.y - 8.0), Color(BRASS, 0.92 * rec_u), true)
			draw_rect(rec_box, Color(BRASS, 0.38 * rec_u), false, 1.0)
			var r_cy := rec_box.get_center().y
			var x0 := rec_box.position.x
			if held >= 0:
				SC_ICONS.draw_t2(self, _icon_box(x0 + 72, r_cy, 22), &"victory", Color(BRASS, rec_u))
				_etch(self, x0 + 94, r_cy, 60, "%02d" % (held + 1), 15, Color(BRASS, rec_u))
			else:
				SC_ICONS.draw_t3(self, _icon_box(x0 + 96, r_cy), &"empty_slot", Color(DIM, rec_u))
			for dx in [194.5, 326.5, 458.5]:
				draw_line(Vector2(x0 + dx, rec_box.position.y + 6.0), Vector2(x0 + dx, rec_box.end.y - 6.0),
						Color(0.78, 0.86, 0.93, 0.18 * rec_u), 1.0, false)
			SC_ICONS.draw_t2(self, _icon_box(x0 + 224, r_cy), &"auction", Color(ICE_WHITE, rec_u))
			var paid := "−%02d" % int(receipt.paid) if receipt.paid > 0 else "00"
			_etch(self, x0 + 242, r_cy, 72, paid, 14, Color(ICE_WHITE, rec_u))
			SC_ICONS.draw_t2(self, _icon_box(x0 + 356, r_cy), &"coin", Color(BRASS, rec_u))
			_etch(self, x0 + 374, r_cy, 72, "+%02d" % int(receipt.dividend), 14, Color(BRASS, rec_u))
			SC_ICONS.draw_t2(self, _icon_box(x0 + 488, r_cy), &"energy", Color(ICE_WHITE, rec_u))
			_etch(self, x0 + 506, r_cy, 72, "%02d" % int(receipt.balance), 14, Color(ICE_WHITE, rec_u))


func _payout(amount: int) -> float:
	if _gavel >= 0.72 or amount <= 0:
		return float(amount)
	var u := _ease_out(clampf((_gavel - 0.12) / 0.50, 0.0, 1.0))
	return float(roundi(float(amount) * u))


func status(i: int) -> String:
	var lot := book.lots[i]
	if not book.receipts.is_empty():
		if lot.leader == me:
			return "已中标"
		return "已成交" if lot.price > 0 else "已分配"
	if lot.leader == me:
		return "当前领先"
	if book.holding(me) >= 0:
		return "已锁定"
	if _outbid == i:
		return "被超价"
	return "竞价中" if lot.price > 0 else "待出价"


func _acquisition(target: Control) -> void:
	if _gavel < 0.02:
		return
	var lt := _ease_out(clampf((_gavel - 0.02) / 0.24, 0.0, 1.0))
	var card_box := Rect2(Vector2.ZERO, target.size)
	# Authoritative EVE Contract Acquisition Seal: double champagne-brass corner calipers + horizontal optical slit-reveal bar.
	target.draw_rect(card_box, Color(BRASS, 0.58 * lt), false, 1.0)
	_draw_calipers(target, card_box.grow(lerpf(6.0, 0.0, lt)), Color(BRASS, 0.88 * lt), 11.0)
	_draw_calipers(target, card_box.grow(-4.0), Color(BRASS.lerp(ICE_WHITE, 0.35), 0.42 * lt), 6.0)

	var slit_u := _ease_out(clampf((_gavel - 0.04) / 0.26, 0.0, 1.0))
	if slit_u <= 0.01:
		return
	var full_w := 60.0
	var cur_w := maxf(8.0, full_w * slit_u)
	# Fit the seal between the faction mark and tier, clear of both effect lines.
	var cy := 28.0
	var seal := Rect2(roundf(card_box.get_center().x - 10.0 - cur_w * 0.5), cy - 15.0, cur_w, 30.0)
	target.draw_rect(seal, Color("07090e", 0.90 * slit_u), true)
	target.draw_rect(seal, Color(BRASS, 0.11 * slit_u), true)
	target.draw_line(Vector2(seal.position.x, seal.position.y + 0.5), Vector2(seal.end.x, seal.position.y + 0.5),
			Color(BRASS.lerp(ICE_WHITE, 0.30), 0.72 * slit_u), 1.0, false)
	target.draw_line(Vector2(seal.position.x, seal.end.y - 0.5), Vector2(seal.end.x, seal.end.y - 0.5),
			Color(BRASS, 0.56 * slit_u), 1.0, false)
	target.draw_rect(Rect2(seal.position.x, seal.position.y + 4.0, 2.2, seal.size.y - 8.0),
			Color(BRASS.lerp(ICE_WHITE, 0.35), 0.94 * slit_u), true)
	target.draw_rect(Rect2(seal.end.x - 2.2, seal.position.y + 4.0, 2.2, seal.size.y - 8.0),
			Color(BRASS.lerp(ICE_WHITE, 0.35), 0.94 * slit_u), true)

	if slit_u < 0.96:
		var flare_a := sin(PI * slit_u) * 0.78
		target.draw_line(Vector2(seal.position.x - 4.0, cy), Vector2(seal.end.x + 4.0, cy),
				Color(BRASS.lerp(ICE_WHITE, 0.60), flare_a), 1.0, false)

	var icon_a := clampf((slit_u - 0.38) / 0.52, 0.0, 1.0)
	if icon_a > 0.02:
		SC_ICONS.draw_t3(target, _icon_box(seal.get_center().x, cy, 24), &"check", Color(BRASS, icon_a))
