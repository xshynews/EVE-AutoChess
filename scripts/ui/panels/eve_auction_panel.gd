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

const COIN_FRAME := Rect2(740, 900, 440, 136)
const TIMER_FRAME := Rect2(800, 44, 320, 76)
const RESUME_RECT := Rect2(1523, 960, 220, 46)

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

		# 卡片只负责悬浮预览详情；出价统一走每列底部唯一入口，卡片本身不再充当重复按钮。
		var card_hit := hint(Rect2(cx, CARD_Y, _col_w, _card_h))
		card_hit.mouse_filter = MOUSE_FILTER_IGNORE
		card_hit.mouse_entered.connect(_preview_lot.bind(i, true))
		card_hit.mouse_exited.connect(_preview_lot.bind(i, false))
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

	# 只保留落槌后的「收下并返回」确认；单机「跳过等待」按钮已移除（联机原本由服务器倒计时）。
	resume = _make_trigger("Continue", RESUME_RECT, "返回备战阶段", _close)
	resume.draw.connect(_draw_exit_trigger.bind(resume))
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
		resume.position.y = RESUME_RECT.position.y + (1.0 - receipt_on) * 8.0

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

	_sync_exit_buttons(done)
	if done and not _closing and not resume.disabled and _gavel >= 5.0 \
			and book.has_method("is_remote_mode") and bool(book.call("is_remote_mode")):
		_close()

	var was_running := book.remaining > 0.0
	if auto_tick and was_running:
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
		if not outbid and id != me:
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
					"name": str(prev_seat.get("name", "")),
					"commander": prev_seat.get("commander", lot.previous_leader),
					"price": lot.previous_price,
				})
			history.push_front({"id": leader, "name": holder, "commander": seat.get("commander", leader), "price": price})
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
	# 已领先一件时不再给其余列摆一排禁用大锁：隐藏它们的出价入口，只留领先列的状态标记。
	var hidden_while_held := book.receipts.is_empty() and book.holding(me) >= 0 and int(book.lots[i].leader) != me
	if _info[i].mouse_filter == MOUSE_FILTER_IGNORE or hidden_while_held:
		btn.mouse_filter = MOUSE_FILTER_IGNORE
	else:
		btn.mouse_filter = MOUSE_FILTER_STOP
	btn.disabled = book.remaining <= 0.0 or _info[i].mouse_filter == MOUSE_FILTER_IGNORE or _locked or not affordable
	btn.accessibility_name = status(i) if _locked else (
			"加价至 %d" % next_price if affordable else "能量不足")
	btn.queue_redraw()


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
	_draw_timer(done)
	draw_set_transform(Vector2.ZERO)

	_draw_lot_columns(done, held)

	var bot_shift := smoothstep(0.0, 0.32, _departure) if _closing else 0.0
	draw_set_transform(Vector2.DOWN * 18.0 * bot_shift)
	_draw_coin_frame(done, held)
	draw_set_transform(Vector2.ZERO)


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
			"name": str(assigned.get("name", "")),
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
		# 竞拍记录直接写玩家 ID（席位序号认不出是谁出的价）。
		var bidder := str(entry.get("name", "")).strip_edges()
		if bidder.is_empty():
			bidder = "%02d" % (int(entry.id) + 1)
		var name_col := Color(BRASS.lerp(ICE_WHITE, 0.35) if is_me else ICE_WHITE, row_a) if is_lead \
				else Color(BRASS.lerp(SILVER, 0.45) if is_me else SILVER, row_a)
		var name_w := maxf(24.0, sep_x - (col_x + 42.0) - 5.0)
		_etch(self, col_x + 42, cy, name_w, bidder, 13 if is_lead else 12, name_col)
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


## 顶部倒计时表：与底部星币框同款四边闭合框，显示剩余秒数与进度条。
func _draw_timer(done: bool) -> void:
	var enter_u := _ease_out(clampf((_age - 0.02) / 0.24, 0.0, 1.0))
	if enter_u <= 0.01:
		return
	var face := Rect2(TIMER_FRAME.position.x, TIMER_FRAME.position.y - 10.0 * (1.0 - enter_u),
			TIMER_FRAME.size.x, TIMER_FRAME.size.y)
	var alpha := enter_u
	var urgent := not done and book.remaining <= BOOK.GRACE and book.remaining > 0.0
	var extended := not done and _extended > 0.0
	var status_ink := BRASS if done else (CRIMSON if urgent else (BRASS if extended else ACCENT))
	draw_rect(face, Color("0b1620", 0.82 * alpha), true)
	var border := Color(HOLO_ICE, 0.42 * alpha)
	draw_rect(face, border, false, 1.0)
	draw_line(Vector2(face.position.x + 18.0, face.position.y + 0.5),
			Vector2(face.end.x - 18.0, face.position.y + 0.5), Color(status_ink, 0.44 * alpha), 1.5, true)
	draw_line(Vector2(face.end.x - 0.5, face.position.y + 0.5),
			Vector2(face.end.x - 0.5, face.end.y - 0.5), border, 1.2, true)

	var top := face.position.y
	var cy := top + 25.0
	SC_ICONS.draw_t3(self, Rect2(face.position.x + 18.0, cy - 12.0, 24.0, 24.0),
			&"check" if done else &"clock", Color(status_ink if done else (CRIMSON if urgent else ACCENT), alpha))
	var tag := "已结束" if done else ("加时" if extended else "倒计时")
	_etch(self, face.position.x + 48.0, cy, 76.0, tag, 15,
			Color(BRASS if extended or done else SILVER, 0.95 * alpha), LEFT)
	_etch(self, face.end.x - 92.0, cy, 72.0, "00" if done else "%02d" % ceili(book.remaining), 26,
			Color(CRIMSON if urgent else (BRASS if done else ICE_WHITE), alpha), RIGHT)
	var bar_rect := Rect2(face.position.x + 20.0, top + 54.0, face.size.x - 40.0, 8.0)
	var ratio := 1.0 if done else clampf(book.remaining / BOOK.DURATION, 0.0, 1.0)
	holo_gauge(bar_rect, ratio, Color(status_ink, alpha), 36)


## 底部星币框：沿用本作商店能量框的四边闭合框线，放大居中展示当前星币与下回合星币收入。
func _draw_coin_frame(done: bool, held: int) -> void:
	var enter_u := _ease_out(clampf((_age - 0.04) / 0.24, 0.0, 1.0))
	if enter_u <= 0.01:
		return
	var face := Rect2(COIN_FRAME.position.x, COIN_FRAME.position.y + 12.0 * (1.0 - enter_u), COIN_FRAME.size.x, COIN_FRAME.size.y)
	var alpha := enter_u
	# 当前可用星币：领先时扣除已冻结出价；落槌后按回执播分红动效。
	var wallet_val: int = int(book.seats[me].coin)
	if held >= 0:
		wallet_val -= int(book.lots[held].price)
	if done and book.receipts.has(me):
		var receipt: Dictionary = book.receipts[me]
		wallet_val = int(receipt.balance) - int(receipt.dividend) + roundi(_payout(int(receipt.dividend)))
	# 与战斗常驻商店框一致：深色玻璃底、四边闭合钢蓝边、顶部强调线。
	draw_rect(face, Color("0b1620", 0.82 * alpha), true)
	var border := Color(HOLO_ICE, 0.42 * alpha)
	draw_rect(face, border, false, 1.0)
	draw_line(Vector2(face.position.x + 18.0, face.position.y + 0.5),
			Vector2(face.end.x - 18.0, face.position.y + 0.5), Color(ACCENT, 0.44 * alpha), 1.5, true)
	# 单补右竖线封口，避免非整数缩放下边框丢线。
	draw_line(Vector2(face.end.x - 0.5, face.position.y + 0.5),
			Vector2(face.end.x - 0.5, face.end.y - 0.5), border, 1.2, true)

	var cx := face.get_center().x
	var top := face.position.y
	_etch(self, face.position.x, top + 26.0, face.size.x, "当前星币", 15,
			Color(SILVER, 0.92 * alpha), CENTER)
	# 主读数：居中放大显示当前可用星币。
	var num := str(wallet_val)
	var nw := ceilf(_figures.get_string_size(num, LEFT, -1, FONT.s(50)).x)
	var icon := 44.0
	var main_gap := 10.0
	var main_w := icon + main_gap + nw
	var main_cy := top + 66.0
	var main_x := cx - main_w * 0.5
	SC_ICONS.draw_t2(self, Rect2(main_x, main_cy - icon * 0.5, icon, icon), &"energy", Color(HOLO_ICE, alpha))
	_etch(self, main_x + icon + main_gap, main_cy, nw + 8.0, num, 50, Color(ICE_WHITE, alpha), LEFT)
	# 分隔线 + 下回合星币收入（进场已按规则预发；此处仅展示数值）。
	draw_line(Vector2(cx - 92.0, top + 94.0), Vector2(cx + 92.0, top + 94.0), Color(HOLO_ICE, 0.14 * alpha), 1.0, false)
	var inc_num := "+%d" % maxi(0, int(book.next_income))
	var inc_txt := "下回合可得"
	var lw := ceilf(_figures.get_string_size(inc_txt, LEFT, -1, FONT.s(16)).x)
	var iw := ceilf(_figures.get_string_size(inc_num, LEFT, -1, FONT.s(20)).x)
	var sub_icon := 18.0
	var sub_w := sub_icon + 6.0 + lw + 8.0 + iw
	var sub_x := cx - sub_w * 0.5
	var sub_cy := top + 112.0
	SC_ICONS.draw_t2(self, Rect2(sub_x, sub_cy - 9.0, sub_icon, sub_icon), &"energy", Color(BRASS, 0.92 * alpha))
	_etch(self, sub_x + sub_icon + 6.0, sub_cy, lw + 4.0, inc_txt, 16, Color(SILVER, 0.95 * alpha), LEFT)
	_etch(self, sub_x + sub_icon + 6.0 + lw + 8.0, sub_cy, iw + 4.0, inc_num, 20, Color(BRASS, alpha), LEFT)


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
	# 已领先某件时，其余列不画任何按钮/锁；被超价后 holding 归 -1，各列才恢复「+1」出价入口。
	if not done and held >= 0 and not mine:
		return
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


func _draw_exit_trigger(b: Instrument) -> void:
	var hot := smoothstep(0.0, 1.0, b.heat)
	var rect := Rect2(Vector2.ZERO, b.size).grow(-1.0)
	var base_col := Color(ACCENT, 0.82)
	if b.disabled:
		base_col = Color(0.78, 0.86, 0.93, 0.22)
	_draw_open_brackets(b, rect, base_col, 6.0, 1.0, 0.40 if not b.disabled else 0.24, 0.0 if b.disabled else hot)
	var p := rect.get_center()
	SC_ICONS.draw_t3(b, _icon_box(p.x, p.y, 30), &"check", ACCENT.lerp(ICE_WHITE, hot))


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
