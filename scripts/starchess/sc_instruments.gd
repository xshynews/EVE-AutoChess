extends "res://scripts/starchess/sc_surface.gd"

const SC_ICONS := preload("res://scripts/starchess/sc_icons.gd")
const RANK_CREST := preload("res://scripts/starchess/sc_rank_crest.gd")
const Surface := preload("res://scripts/starchess/sc_surface.gd")
const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const SEAT_PROFILE_PANEL := preload("res://scripts/starchess/sc_seat_profile_panel.gd")
const BOOK := preload("res://scripts/core/eve_auction_system.gd")
const HEADER := Rect2(40, 12, 1840, 96)
const CLOCK := Vector2(960, 46)
# At the top of the -64 px entrance slide the meter still clears the gear (y=40).
const METER_BOUNDS := Rect2(1720, 134, 168, 834)
const METER_STEP := 32.
const SLATE := Color("8fa5b6")
const CRITICAL := Color("df5460")
const GLASS_BG := Color("060b12")
const HAIRLINE_ICE := Color(0.78, 0.86, 0.93, 1.0)
const HUD_CUT := 4.
const TOAST_IN := .24
const TOAST_HOLD := 1.05
const TOAST_OUT := .26
const TOAST_DURATION := TOAST_IN + TOAST_HOLD + TOAST_OUT
const ROW_TOP := 204.
const ROW_STEP := 65.
const OUT_STEP := 40.
const SORT_FX_DUR := 1.30
const OBSIDIAN_ETCH := Color(0.012, 0.024, 0.043, 0.88)

static var _font_title: FontVariation
static var _font_num: FontVariation
static var _obsidian: GradientTexture1D


# Some previews and older battle hosts don't implement the shared modal query.
static func modal_blocks_input(battle: Node, receiver: Control) -> bool:
	if is_instance_valid(battle):
		var has_modal_query := battle.has_method("is_modal_blocking_input")
		if has_modal_query and battle.is_modal_blocking_input():
			return true
		if battle.get("_fleet_panel_open"):
			return true
		# The local card popup must still receive its own Escape and follow action.
		var fleet_hud: Variant = battle.get("_fleet_hud")
		if is_instance_valid(fleet_hud) and receiver != fleet_hud and fleet_hud.get("_detail_open"):
			return true
		if not has_modal_query:
			var settings: Variant = battle.get("_settings")
			if (is_instance_valid(settings) and settings.visible) or battle.get("_picker") or battle.get("_online_exiting"):
				return true
	if SEAT_PROFILE_PANEL.is_open():
		return true
	var viewport := receiver.get_viewport()
	var fo := viewport.gui_get_focus_owner() if viewport else null
	return fo is LineEdit or fo is TextEdit


static func _ensure_hud_fonts() -> void:
	if _font_title != null:
		return
	_font_title = FontVariation.new()
	_font_title.base_font = BOLD
	_font_title.variation_transform = Transform2D(Vector2(0.94, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
	_font_title.spacing_glyph = 1
	_font_title.opentype_features = {"tnum": 1}

	_font_num = FontVariation.new()
	_font_num.base_font = BOLD
	_font_num.spacing_glyph = 1
	_font_num.opentype_features = {"tnum": 1, "kern": 0}


static func _etched_str(canvas: CanvasItem, font: Font, x: float, cy: float, width: float,
		s: String, px: int, ink: Color, align := LEFT) -> void:
	if ink.a <= .004 or s.is_empty():
		return
	var fs := FONT.s(px)
	var measured := font.get_string_size(s, LEFT, -1, fs).x
	if width > 0. and measured > width:
		fs = maxi(9, floori(float(fs) * width / measured))
	var baseline := cy + (font.get_ascent(fs) - font.get_descent(fs)) * .5
	var at := Vector2(roundf(x), roundf(baseline))
	canvas.draw_string_outline(font, at + Vector2.DOWN, s, align, width, fs, 1,
			Color(OBSIDIAN_ETCH, OBSIDIAN_ETCH.a * ink.a))
	canvas.draw_string(font, at, s, align, width, fs, ink)


# Keyed by the combat instance ID. Multiple copies of a hull may trade places.
class MeterRow:
	var y: float
	var velocity := 0.
	var ratio := 0.

	func _init(top: float) -> void:
		y = top

	func advance(delta: float, target: float, share: float) -> void:
		# Critically damped, preserving velocity if two salvos reverse a pass.
		var offset := y - target
		var decay := exp(-26. * delta)
		var step := (velocity + 26. * offset) * delta
		y = target + (offset + step) * decay
		velocity = (velocity - 26. * step) * decay
		ratio = lerpf(ratio, share, 1. - exp(-14. * delta))


# Motion belongs to a seat, never to the rank it currently occupies.
class RowMotion:
	const RATE := 18.

	var y: float
	var velocity := 0.
	var hp: int
	var digits_from: float
	var trail_from: float
	var hit := 1.
	var promotion := 1.

	func _init(top: float, life: int) -> void:
		y = top
		hp = life
		digits_from = life
		trail_from = life

	func digits() -> float:
		return lerpf(digits_from, hp, smoothstep(0., .51, hit))

	func trail() -> float:
		return lerpf(trail_from, hp, smoothstep(.21, .88, hit))

	func collapse() -> float:
		return smoothstep(.19, .79, hit) if hp <= 0 else 0.

	func update_hp(life: int) -> void:
		if life == hp:
			return
		digits_from = digits()
		trail_from = trail()
		hit = 0. if life < hp else 1.
		hp = life

	func advance(delta: float, target: float) -> void:
		hit = minf(1., hit + delta)
		promotion = minf(1., promotion + delta / .62)
		# Critically damped step (zero overshoot/bounce) preserving momentum mid-swap.
		var offset := y - target
		if absf(offset) < .05 and absf(velocity) < .5:
			y = target
			velocity = 0.
			return
		var decay := exp(-RATE * delta)
		var step := (velocity + RATE * offset) * delta
		y = target + (offset + step) * decay
		velocity = (velocity - RATE * step) * decay


@onready var game = owner
var ranking: Button
var telemetry: Button
var meter := false
# sc_battle reads this rect for occlusion. Reserve only the visible damage rows.
var RIGHT_RAIL: Rect2:
	get:
		if meter:
			return Rect2(METER_BOUNDS.position, Vector2(METER_BOUNDS.size.x, _meter_step * _damage_order.size()))
		return Rect2(1616, ROW_TOP - 8., 288, 5. * ROW_STEP + ROW_STEP + 20.)
var _order: Array = []
var _seats: Array[Control] = []
var _pilots: Array[Control] = []
var _rows: Array[RowMotion] = []
var _round := 0
var _previous_round := 0
var _round_t := 1.
var _timer: Control
var _round_label: Control
var _ships: Dictionary[int, MeterRow] = {}
var _ship_hints: Array[Control] = []
var _damage_order: Array[int] = []
var _meter_step := METER_STEP
var _opponent := -1
var _match_t := 1.
var _beat := 0.
var _clock := 0.
var _rail: Surface
var _roster: Surface
var _stats: Surface
var _prep_clock: Surface
var _combat_clock: Surface
var _engagement := 0.
var _rail_hover := 0.
var _roster_x := 0.
var _list_elapsed := 1.
var _last_fighting := false
var _struck := -1
var _impact_age := 1.
var _damage_taken := 0
var _toasts := {}
# 头像左侧 +X/-X 飘字并延迟重排：seat -> {age: float, delta: int}；动画全部播完后才统一重排名次。
var _pending_sort: Dictionary = {}
var _last_life: Array = []


func _ready() -> void:
	_ensure_hud_fonts()
	_prep_clock = _make_clock(false)
	_combat_clock = _make_clock(true)
	_rail = Surface.new()
	add_child(_rail)
	_roster = Surface.new()
	_rail.add_child(_roster)
	_roster.draw.connect(_ranking)
	_stats = Surface.new()
	_rail.add_child(_stats)
	_stats.draw.connect(_damage)
	# Legacy capture tools read both handles. Neither is an interactive tab.
	ranking = Button.new()
	telemetry = Button.new()
	for handle: Button in [ranking, telemetry]:
		handle.disabled = true
		handle.hide()
		_rail.add_child(handle)
	_timer = hint(Rect2(812, 12, 296, 88))
	_round_label = hint(Rect2(924, 2, 72, 26))
	_seats.append(hint(Rect2(522, 14, 286, 76)))
	_seats.append(hint(Rect2(1112, 14, 286, 76)))
	_seats[0].hide()
	_seats[1].hide()
	for i in game._life.size():
		var top: float = ROW_TOP + i*ROW_STEP
		_rows.append(RowMotion.new(top, game._life[i]))
		_pilots.append(_roster.hint(Rect2(1636, top, 250, 60)))
		_pilots[i].mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_pilots[i].gui_input.connect(_on_pilot_row_input.bind(i))
		_last_life.append(int(game._life[i]))
	_sort_roster()
	var ui_k := mobile_ui_k()
	if ui_k > 1.001:
		# 手机横屏：时钟/右侧榜单与伤害计量整体放大 1.3×；榜单锚到画布右侧余量区避开 1.8× 商店卡。
		for clk: Surface in [_prep_clock, _combat_clock]:
			clk.size = BASE
			clk.scale = Vector2(ui_k, ui_k)
			clk.position.x = 960.0 * (1.0 - ui_k)
		for layer: Surface in [_rail, _roster, _stats]:
			layer.size = BASE
		_rail.scale = Vector2(ui_k, ui_k)
		_rail.position.x = 1782.0 - 1636.0 * ui_k
		# 手机横屏：六人榜移到左侧空档（1.2× 紧凑列），把右侧竖列让给 概率/锁定/刷新/开战/能量球。
		var roster_k := 1.2
		_roster.scale = Vector2(roster_k / ui_k, roster_k / ui_k)
		_roster_x = (-205.0 - _rail.position.x - 1616.0 * roster_k) / ui_k
		_roster.position.x = _roster_x
		_rail.z_index = 40
		_prep_clock.z_index = 40
		_combat_clock.z_index = 40
	select(false)


func _make_clock(battle: bool) -> Surface:
	var face := Surface.new()
	face.phase_clock = true
	face.draw.connect(_draw_clock.bind(face, battle))
	add_child(face)
	return face


func _draw_clock(face: Surface, battle: bool) -> void:
	if battle and game.fighting and _engagement > .5 and game.result.is_empty():
		var ink := TEXT
		var ratio := 0.0
		var value := ""
		if game.in_overtime:
			var remain := maxf(0.0, game.overtime_left)
			var elapsed := maxf(0.0, EveBattleSimulator.OVERTIME_SECONDS - remain)
			value = "+%02d   ×%.1f" % [floori(elapsed), game._sim.damage_multiplier()]
			ink = CRITICAL
			ratio = clampf(remain / EveBattleSimulator.OVERTIME_SECONDS, 0., 1.)
		else:
			var seconds := maxi(0, ceili(game.time_left))
			value = "%02d:%02d" % [floori(seconds / 60.), seconds % 60]
			ratio = clampf(game.time_left / game._battle_time_limit(), 0., 1.)
			if game.time_left <= 5.:
				ink = CRITICAL.lerp(TEXT, .30 * pow(1. - fposmod(-game.time_left, 1.), 3.))
		SC_ICONS.draw_t3(face, Rect2(876, 15, 18, 18), &"clock", ink)
		_etched_str(face, _font_num, 898., 24., 124., value, 21, ink, CENTER)
		face.draw_rect(Rect2(876., 40., 168., 1.), Color(SLATE, .34))
		face.draw_rect(Rect2(876., 40., roundf(168. * ratio), 1.), ink)
		return
	var alarm := AMBER.lerp(CRITICAL, _urgency()) if battle else ACCENT
	face.countdown(CLOCK, game.time_left, game._battle_time_limit() if battle else game._prep_time_limit(), 344, alarm)


func arrive() -> void:
	_struck = -1
	_list_elapsed = 0.
	_last_fighting = game.fighting
	if not visible:
		_engagement = float(game.fighting)
	if not game.fighting:
		_restore_contrast()
	if game.fighting:
		_ships.clear()
		_damage_order.clear()
		_beat = 0.
	# Keep a live header on screen when combat follows prep.
	slide(true, Vector2(0, -64), 0., .28)
	# Fade in place. The parent already provides the vertical entrance.
	_rail.slide(true, Vector2.ZERO, .03, .28)
	select(game.fighting)


func depart() -> void:
	_rail.slide(false, Vector2.ZERO, 0., .24)
	slide(false, Vector2(0, -64), .02, .26)


func _restore_contrast() -> void:
	_rail_hover = 0.
	self_modulate = Color.WHITE
	_combat_clock.modulate = Color(Color.WHITE, smoothstep(0., 1., _engagement))
	_rail.modulate = Color(Color.WHITE, smoothstep(0., .84, _rail.reveal))


func _combat_contrast(phase: float, delta: float) -> void:
	if not game.fighting or _engagement == 0.:
		# Leave the prep slide and clock crossfade in charge of their own alpha.
		if self_modulate != Color.WHITE or _rail.modulate.r != 1.:
			_restore_contrast()
		_combat_clock.modulate = Color(Color.WHITE, phase)
		return
	var rest := phase * smoothstep(5., 6., game.time_left) * (1. - smoothstep(.12, .20, _urgency()))
	rest *= smoothstep(.45, .62, _impact_age)
	# Seat the incoming phase title beside the timer before its glide ends.
	# The banner owns its broadcast, dismissal and round-result transitions.
	if _engagement > .5 and game.result.is_empty() and game._banner.phase == game.BANNER.Phase.BATTLE:
		var banner = game._banner
		banner._dock = Vector2(1072., 24.)
		if banner.age >= banner.DURATION:
			banner.modulate.a = lerpf(1., .32, rest)
	# Only the header draws on this surface. The clocks and rail are children.
	self_modulate = Color(Color.WHITE, lerpf(1., .44, rest))
	var clock_tint := Color.WHITE.lerp(Color(.74, .83, .91, .38), rest)
	clock_tint.a *= phase
	_combat_clock.modulate = clock_tint
	var hover := RIGHT_RAIL.has_point(_rail.get_local_mouse_position())
	_rail_hover = move_toward(_rail_hover, float(hover), delta / .14)
	var rail_tint := Color.WHITE.lerp(Color(.64, .68, .74, .50), rest * (1. - smoothstep(0., 1., _rail_hover)))
	if mobile_ui_k() > 1.001 and _roster.visible:
		# 战斗时血量排行要一眼看清，不跟着准备界面的待机淡出一起变暗。
		rail_tint = Color.WHITE
	rail_tint.a *= smoothstep(0., .84, _rail.reveal)
	_rail.modulate = rail_tint


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	if _last_fighting != game.fighting:
		_last_fighting = game.fighting
		_list_elapsed = 0.
	_list_elapsed = minf(1.5, _list_elapsed + delta)
	_engagement = move_toward(_engagement, float(game.fighting), delta / .58)
	# Retain the outgoing clock's last draw list while the new clock ticks.
	var phase := smoothstep(0., 1., _engagement)
	_prep_clock.position.y = -46. * phase
	_prep_clock.modulate.a = 1. - phase
	_combat_clock.position.y = 46. * (1. - phase)
	_combat_contrast(phase, delta)
	if game.fighting:
		_combat_clock.queue_redraw()
	else:
		_prep_clock.queue_redraw()
	_round_label.position = Vector2(796, 10) if game.fighting and _engagement > .5 and game.result.is_empty() else Vector2(924, 2)
	_pose_view(_stats if meter else _roster)
	_round_t = minf(1., _round_t + delta / .46)
	_match_t = minf(1., _match_t + delta / .43)
	_beat = fposmod(_beat + delta * (.82 + _urgency() * .94), 1.)
	_impact_age = minf(1., _impact_age+delta/.79)
	var roster_t := _list_elapsed if not meter else 1.
	# 血量变化先在头像左侧播 +X/-X 淡入淡出；期间同座位再次变化会合并净增减并重新计时。
	_detect_life_changes()
	var settled := false
	for seat in _pending_sort.keys():
		_pending_sort[seat].age = float(_pending_sort[seat].age) + delta
		if float(_pending_sort[seat].age) >= SORT_FX_DUR:
			_pending_sort.erase(seat)
			settled = true
	if settled and _pending_sort.is_empty():
		# 所有 +/- 飘字动画完成后，才按新血量从高到低重排名次。
		_sort_roster()
	var top := ROW_TOP
	for rank in _order.size():
		var i: int = _order[rank]
		var row := _rows[i]
		row.advance(delta, top)
		# 阵亡席位沉底但保持正常行高，不再压扁。
		var height := ROW_STEP
		_pilots[i].position = Vector2(1638. - _row_travel(roster_t, rank), row.y)
		_pilots[i].size.y = height - 3.
		top += height
	for seat in _toasts.keys():
		var pending: Array = _toasts[seat]
		pending[0].age += delta
		while pending[0].age >= TOAST_DURATION:
			var overflow: float = pending[0].age - TOAST_DURATION
			pending.pop_front()
			if pending.is_empty():
				_toasts.erase(seat)
				break
			pending[0].age = overflow
	if meter:
		_update_damage(delta)
	queue_redraw()


## 血量从高到低实时排名；阵亡（血量<=0）天然沉底，同血按座位号固定次序避免来回抖动。
func _sort_roster() -> void:
	_order = range(game._life.size())
	_order.sort_custom(func(a: int, b: int) -> bool:
		var la := int(game._life[a])
		var lb := int(game._life[b])
		return a < b if la == lb else la > lb)


func _detect_life_changes() -> void:
	for i in mini(_last_life.size(), game._life.size()):
		var cur_life := int(game._life[i])
		if cur_life != int(_last_life[i]):
			var diff := cur_life - int(_last_life[i])
			var total: int = (int(_pending_sort[i].delta) + diff) if _pending_sort.has(i) else diff
			if total != 0:
				_pending_sort[i] = {"age": 0.0, "delta": total}
			else:
				_pending_sort.erase(i)
			_last_life[i] = cur_life
			_rows[i].update_hp(cur_life)


# +X/-X 透明度包络：0~0.18s 淡入、保持到 0.55s、0.55~1.22s 淡出（在 1.30s 排序前归零）。
static func _sort_fx_alpha(age: float) -> float:
	return smoothstep(0.0, 0.18, age) * (1.0 - smoothstep(0.55, 1.22, age))


func _update_damage(delta: float) -> void:
	_damage_order.assign(game.damage.keys())
	_damage_order.sort_custom(func(a: int, b: int) -> bool:
		var left: float = game.damage[a].total
		var right: float = game.damage[b].total
		return a < b if left == right else left > right)
	var count := _damage_order.size()
	_meter_step = minf(METER_STEP, floorf(METER_BOUNDS.size.y / maxi(1, count)))
	var peak: float = game.damage[_damage_order[0]].total if count > 0 else 0.
	while _ship_hints.size() < count:
		var hint_area := _stats.hint(Rect2())
		# Higher-ranked rows are drawn on top and should also receive hover first.
		_stats.move_child(hint_area, 0)
		_ship_hints.append(hint_area)
	for rank in _ship_hints.size():
		var area := _ship_hints[rank]
		area.visible = rank < count
		if not area.visible:
			continue
		var id := _damage_order[rank]
		var row: Dictionary = game.damage[id]
		var target := METER_BOUNDS.position.y + _meter_step * rank
		if not _ships.has(id):
			_ships[id] = MeterRow.new(target)
		var motion := _ships[id]
		motion.advance(delta, target, float(row.total) / peak if peak > 0. else 0.)
		# Use the same animated rectangle for painting and hover during rank swaps.
		area.position = Vector2(METER_BOUNDS.position.x, roundf(motion.y))
		area.size = Vector2(METER_BOUNDS.size.x, _meter_step - 2.)
		area.accessibility_name = "%s\n伤害 %d    承伤 %d    修复 %d" % [
				row.name, roundi(row.total), roundi(row.taken), roundi(row.healed)]


func select(show_damage: bool) -> void:
	if meter != show_damage:
		_list_elapsed = 0.
	meter = show_damage
	if mobile_ui_k() > 1.001:
		# 手机横屏：备战阶段隐藏六人血量排行，进入战斗才显示，右侧/左侧都不常驻占位。
		_roster.visible = show_damage
		_stats.visible = false
	else:
		_roster.visible = not meter
		_stats.visible = meter
	_timer.accessibility_name = "战斗倒计时" if game.fighting else "备战倒计时"
	queue_redraw()


func _pose_view(view: Surface) -> void:
	var u := clampf(_list_elapsed / .24, 0., 1.)
	view.modulate.a = 1. - pow(1. - clampf(_list_elapsed / .20, 0., 1.), 3.)
	view.position.x = (_roster_x if view == _roster else 0.) - roundf(6. * pow(1. - u, 5.))
	view.queue_redraw()


func _row_travel(elapsed: float, rank: int) -> float:
	var delay := minf(.18, rank * .026)
	var u := clampf((elapsed - delay) / .26, 0., 1.)
	var quint := 1. - pow(1. - u, 5.)
	return 14. * (1. - quint)


func refresh() -> void:
	if _opponent != game.opponent:
		_match_t = 1. if _opponent < 0 else 0.
		_opponent = game.opponent
	if _round != game._round:
		_previous_round = _round
		_round = game._round
		_round_t = 0. if _previous_round else 1.
	_detect_life_changes()
	if _pending_sort.is_empty():
		_sort_roster()
	_round_label.accessibility_name = "第 %d 回合\n抢头彩环节    第 3 / 7 / 11 回合结束后" % game._round
	for i in game._life.size():
		var role := "我方" if i == 0 else ("本轮对手" if i == game.opponent else "")
		var cmd_name := String(game.commanders[i].get("name", "")) if i < game.commanders.size() else ""
		var cmd_emp := String(game.commanders[i].get("empire_cn", "")) if i < game.commanders.size() else ""
		var info := "%s    %s    %d本\n%s  ·  %s    生命 %d / 60\n点击修改该席位 ID 与头像（仅本地）" % [_seat_name(i), role,
				game.shop_tier(i), cmd_name, cmd_emp, game._life[i]]
		if i == 0 or i == game.opponent:
			_seats[0 if i == 0 else 1].accessibility_name = info
		_rows[i].update_hp(game._life[i])
		_pilots[i].accessibility_name = info
	queue_redraw()


func _seat_name(i: int) -> String:
	return game.seat_display_name(i) if game.has_method("seat_display_name") else CONTEXT.seat_name(i)


func _on_pilot_row_input(event: InputEvent, seat: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		get_viewport().set_input_as_handled()
		_open_seat_profile(seat)


func _open_seat_profile(seat := 0) -> void:
	if is_instance_valid(game.get("_inspector")):
		game._inspector.dismiss()
	var panel = SEAT_PROFILE_PANEL.open_for(get_tree(), seat, game)
	if is_instance_valid(panel) and panel.has_signal("changed") and not panel.changed.is_connected(_on_seat_profile_changed):
		panel.changed.connect(_on_seat_profile_changed)


func _on_seat_profile_changed() -> void:
	refresh()
	if is_instance_valid(_roster):
		_roster.queue_redraw()


static func draw_hud_plate(canvas: CanvasItem, rect: Rect2, fill: Color, rim: Color,
		bottom := Color.TRANSPARENT) -> void:
	var path := chamfer_path(rect.grow(-.5), HUD_CUT)
	if bottom.a > 0.:
		var colors := PackedColorArray()
		for point in path:
			colors.append(fill.lerp(bottom, inverse_lerp(path[0].y, path[4].y, point.y)))
		canvas.draw_polygon(path, colors)
	else:
		canvas.draw_colored_polygon(path, fill)
	path.append(path[0])
	canvas.draw_polyline(path, rim, 1., true)


static func _matte_module(canvas: CanvasItem, rect: Rect2, accent := ACCENT, glass_alpha := .28,
		hairline_alpha := .13, left_bar := 0., right_bar := 0., vis := 1.) -> void:
	if vis <= .005:
		return
	var rim := HAIRLINE_ICE.lerp(Color(accent.r, accent.g, accent.b, 1.0), .20)
	draw_hud_plate(canvas, rect, Color(GLASS_BG, glass_alpha * vis), Color(rim, hairline_alpha * vis))
	var tick_inset := minf(4., rect.size.y * .22)
	var tick_h := maxf(2., rect.size.y - tick_inset * 2.)
	if left_bar > 0.:
		canvas.draw_rect(Rect2(rect.position.x, rect.position.y + tick_inset, left_bar, tick_h),
				Color(accent, .80 * vis), true)
	if right_bar > 0.:
		canvas.draw_rect(Rect2(rect.end.x - right_bar, rect.position.y + tick_inset, right_bar, tick_h),
				Color(accent, .80 * vis), true)


func _draw() -> void:
	if not game or game.commanders.is_empty():
		return
	_header()


# Directional backing shared by the roster and deck. Texture coordinates
# follow the anchored edge. Vertex alpha feathers the top and bottom.
static func draw_veil(canvas: CanvasItem, area: Rect2, opacity: float, from_right: bool, feather: float,
		outer_falloff := 0.) -> void:
	if not _obsidian:
		_obsidian = GradientTexture1D.new()
		_obsidian.gradient = Gradient.new()
		_obsidian.gradient.offsets = PackedFloat32Array([0., .56, .78, .90, 1.])
		_obsidian.gradient.colors = PackedColorArray([GLASS_BG, Color(GLASS_BG, .96),
				Color(GLASS_BG, .78), Color(GLASS_BG, .38), Color(GLASS_BG, 0.)])
	var x0 := area.position.x
	var x1 := area.end.x
	var a := Vector2.RIGHT if from_right else Vector2.ZERO
	var b := Vector2.ZERO if from_right else Vector2.RIGHT
	var uv := PackedVector2Array([a, b, b, a])
	var ys := [area.position.y, area.position.y + feather, area.end.y - feather, area.end.y]
	for i in 3:
		var top := Color(Color.WHITE, opacity if i > 0 else 0.)
		var bottom := Color(Color.WHITE, opacity if i < 2 else 0.)
		canvas.draw_polygon(PackedVector2Array([Vector2(x0, ys[i]), Vector2(x1, ys[i]),
				Vector2(x1, ys[i+1]), Vector2(x0, ys[i+1])]), PackedColorArray([top, top, bottom, bottom]), uv, _obsidian)
	# A wider viewport exposes the other side of the design-space anchor.
	if outer_falloff > 0.:
		var outside := Rect2(x1 if from_right else x0 - outer_falloff, area.position.y, outer_falloff, area.size.y)
		draw_veil(canvas, outside, opacity, not from_right, feather)


func portrait_point(seat: int) -> Vector2:
	if game and is_instance_valid(game.get("_field")) and game._field.has_method("probe_screen_point"):
		return game._field.probe_screen_point(seat)
	var slot := 0 if seat == 0 else 1
	var s := _seats[slot]
	return Vector2(s.position.x + s.size.x - 32. if slot else s.position.x + 32., 50.)


func impact(seat: int, loss: int) -> void:
	_struck = seat
	_impact_age = 0.
	_damage_taken = loss
	queue_redraw()


func _urgency() -> float:
	if not game.fighting or not game.result.is_empty() or not game._sim:
		return 0.
	var multiplier: float = game._sim.damage_multiplier()
	var peak := EveBattleSimulator.SUDDEN_DEATH_MAX_MULT
	return .72 * inverse_lerp(1., peak, minf(peak, multiplier)) + .28 * smoothstep(
			peak, EveBattleSimulator.SUDDEN_DEATH_HARD_CAP, multiplier)


func _combat_header() -> void:
	# Commander HP bars now live directly over the 3D Command Recon Probes on the field.
	SC_ICONS.draw_t2(self, Rect2(800, 12, 24, 24), &"round")
	_etched_str(self, _font_num, 828., 24., 38., "%02d" % _round, 16, TEXT, CENTER)


func _header() -> void:
	_ensure_hud_fonts()
	if game.fighting and _engagement > .5 and game.result.is_empty():
		_combat_header()
		return
	var phase := ACCENT.lerp(AMBER, smoothstep(0., 1., _engagement))
	# Crisp etched round telemetry readout & minimal optical datum ticks flanking the central phase clock.
	var tie_col := Color(HAIRLINE_ICE, .18)
	draw_line(Vector2(812., 36.), Vector2(842., 36.), tie_col, 1.0, false)
	draw_line(Vector2(1078., 36.), Vector2(1108., 36.), tie_col, 1.0, false)
	draw_line(Vector2(826.5, 33.), Vector2(826.5, 39.), Color(HAIRLINE_ICE, .26), 1.0, false)
	draw_line(Vector2(1093.5, 33.), Vector2(1093.5, 39.), Color(HAIRLINE_ICE, .26), 1.0, false)
	var roll := smoothstep(0., 1., _round_t)
	SC_ICONS.draw_t2(self, Rect2(928, 2, 24, 24), &"round")
	var round_str := "%02d" % _round
	draw_line(Vector2(876., 16.5), Vector2(900., 16.5), Color(HAIRLINE_ICE, .18), 1.0, false)
	draw_line(Vector2(1020., 16.5), Vector2(1044., 16.5), Color(HAIRLINE_ICE, .18), 1.0, false)
	if roll < 1.:
		var prev_str := "%02d" % _previous_round
		_etched_str(self, _font_title, 956., 14. - 6. * roll, 36., prev_str, 15, Color(DIM, 1. - roll), CENTER)
	_etched_str(self, _font_title, 956., 14. + 6. * (1. - roll), 36., round_str, 15,
			Color(TEXT.lerp(phase, .22), roll), CENTER)
	var urgency := _urgency()
	if urgency > 0. and game.time_left <= 0. and game._sim:
		_etched_str(self, _font_num, 744., 52., 104., "×%.1f" % game._sim.damage_multiplier(), 16, CRITICAL, RIGHT)
		SC_ICONS.draw_t3(self, Rect2(1072, 43, 18, 18), &"clock", CRITICAL)
		_etched_str(self, _font_num, 1094., 52., 100., "加时%02d" % maxi(0, ceili(game.overtime_left)), 15, CRITICAL, LEFT)
	if game.time_left > 0. and game.time_left <= 5. and (not game.fighting or game.result.is_empty()):
		var pulse := pow(1. - fposmod(-game.time_left, 1.), 3.)
		for side: float in [-1., 1.]:
			var p_urg := CLOCK + Vector2(side * (88. + roundf(pulse * 4.)), 0.)
			solid(self, p_urg, [0,-6, -side*5,0, 0,6, side*2.5,6, -side*2.5,0, side*2.5,-6],
					Color(CRITICAL, .58 + .38 * pulse))


func _hp_color(i: int) -> Color:
	if game._life[i] <= 0:
		return SLATE.darkened(.42)
	if game._life[i] <= 15:
		return CRITICAL
	return ACCENT if i == 0 else SLATE


func _health(canvas: Surface, rect: Rect2, row: RowMotion, ink: Color, segments := 10, rtl := false) -> void:
	canvas.holo_gauge(rect, row.hp / 60., ink, segments, rtl)
	var ratio := clampf(row.hp / 60., 0., 1.)
	var trail_ratio := clampf(row.trail() / 60., 0., 1.)
	if trail_ratio > ratio + .005:
		var start := roundf(rect.size.x * ratio)
		var width := roundf(rect.size.x * trail_ratio) - start
		if width > 0.:
			var x := rect.end.x - start - width if rtl else rect.position.x + start
			var discharge := clampf(1. - row.hit / .36, 0., 1.)
			var trail_col := Color(AMBER.lerp(CRITICAL, discharge), .86)
			var inner_y := rect.position.y + 1.
			var inner_h := maxf(1., rect.size.y - 2.)
			canvas.draw_rect(Rect2(Vector2(x, inner_y), Vector2(width, inner_h)), trail_col, true)
			var fx := x if rtl else (x + width - 1.)
			canvas.draw_rect(Rect2(Vector2(fx, inner_y), Vector2(1., inner_h)), Color(TEXT, .84), true)


func _row_hydrate_alpha(elapsed: float, rank: int) -> float:
	if elapsed >= .52:
		return 1.
	var delay := minf(.18, rank * .026)
	var u := clampf((elapsed - delay) / .22, 0., 1.)
	return 1. - pow(1. - u, 3.)


func _ranking() -> void:
	if not game or game.commanders.is_empty():
		return
	_ensure_hud_fonts()
	var foot := ROW_TOP
	for motion in _rows:
		foot = maxf(foot, motion.y + ROW_STEP)
	draw_veil(_roster, Rect2(1616., ROW_TOP - 8., 280., foot + 12. - (ROW_TOP - 8.)), .78, true, 30., 8.)

	var roster_t := _list_elapsed if not meter else 1.
	for rank in _order.size():
		var i: int = _order[rank]
		var row_a := _row_hydrate_alpha(roster_t, rank)
		if row_a <= .01:
			continue
		var row := _rows[i]
		var height := ROW_STEP
		var center := roundf(row.y + height * .5)
		var hit := 1. - smoothstep(0., .42, row.hit)
		var shake := 2. * sin(row.hit * 60.) * hit * hit
		_roster.draw_set_transform(Vector2(roundf(shake - _row_travel(roster_t, rank)), 0))
		var life := int(game._life[i])
		var dead := life <= 0
		var is_me := i == 0
		var is_opp := i == int(game.opponent) and life > 0
		var ink := AMBER if is_opp and life > 15 else _hp_color(i)
		var accent := (ACCENT if is_me else AMBER).lerp(CRITICAL, hit)
		_roster.line(1640., roundf(row.y + height) - 1., 244., Color(HAIRLINE_ICE, row_a * .15))
		if (is_me or is_opp) and not dead:
			var h := roundf(height - 20.)
			_roster.line(1640., center - floorf(h * .5), 2., Color(accent, row_a * .92), h)

		# 排名数字、头像、玩家名、血量按固定列排布；头像左侧在血量变动时显示 +X/-X（交叉淡入淡出替代排名号）。
		var rank_ink := accent if (is_me or is_opp) and not dead else DIM
		var fx_a := 0.0
		if _pending_sort.has(i):
			var fx: Dictionary = _pending_sort[i]
			fx_a = _sort_fx_alpha(float(fx.age))
			var fdelta := int(fx.delta)
			if fdelta != 0 and fx_a > .004:
				var txt := ("+%d" % fdelta) if fdelta > 0 else ("-%d" % absi(fdelta))
				var fcol := Color("6fe0b5") if fdelta > 0 else CRITICAL
				_etched_str(_roster, _font_num, 1632., center, 60., txt, 19, Color(fcol, fx_a * row_a), CENTER)
		_etched_str(_roster, _font_num, 1648., center, 26., "%02d" % (rank + 1), 14,
				Color(rank_ink, row_a * (1.0 - fx_a) * (.5 if dead else 1.0)), CENTER)
		var face := Vector2(1706., center)
		var width := 42.0
		_roster.avatar(face, game.commander_portrait(i), width, SLATE if dead else ink.lerp(CRITICAL, hit),
			(.48 if dead else 1.0) * row_a, CONTEXT.seat_avatar_texture(i))
		if not dead:
			_crest(_roster, face + Vector2(19., 15.), i, row_a)
		if _toasts.has(i):
			_toast(_roster, i, Vector2(1636., center))

		var name_ink := TEXT if not is_me else ACCENT.lerp(TEXT, .35)
		if dead:
			name_ink = SLATE
		var pname := _seat_name(i)
		var pfs := 14
		var pmeasure := _font_title.get_string_size(pname, LEFT, -1, FONT.s(pfs)).x
		if pmeasure > 86.:
			pfs = maxi(10, floori(float(pfs) * 86. / pmeasure))
		var pcol := Color(name_ink.lerp(CRITICAL, hit * .4), row_a)
		var pfn := FONT.s(pfs)
		var ppos := Vector2(1738., roundf(center + (_font_title.get_ascent(pfn) - _font_title.get_descent(pfn)) * .5))
		_roster.draw_string_outline(_font_title, ppos + Vector2.DOWN, pname, LEFT, -1, pfn, 1,
				Color(OBSIDIAN_ETCH, OBSIDIAN_ETCH.a * pcol.a))
		_roster.draw_string(_font_title, ppos, pname, LEFT, -1, pfn, pcol)
		var digits := TEXT.lerp(ink, .38) if life > 15 else ink
		digits = DIM.darkened(.16) if dead else digits.lerp(CRITICAL, hit)
		_etched_str(_roster, _font_num, 1834., center, 46., str(maxi(0, roundi(row.digits()))),
				18, Color(digits, row_a), RIGHT)
	_roster.draw_set_transform(Vector2.ZERO)


func _crest(canvas: Surface, p: Vector2, seat: int, alpha: float) -> void:
	if alpha < .06:
		return
	var t := _rows[seat].promotion
	var lock_u := sin(minf(1., t / .32) * PI) * pow(1. - minf(1., t / .44), 2.) if t < .44 else 0.
	var pop := 1. + .10 * lock_u
	var size_px := 24. * (0.7 + 0.3 * clampf(alpha, 0., 1.))
	var tier_i := int(game.shop_tier(seat))
	canvas.draw_circle(p, size_px * 0.48 * pop, Color("050b12", 0.78 * alpha))
	RANK_CREST.draw_centered(canvas, p, size_px * pop, clampi(tier_i, 1, 6), 6, true, false, alpha)


static func draw_engage(b: Instrument, p: Vector2, ink: Color, _label: String,
		pipe_t := -1., wave_t := -1.) -> void:
	var face := Rect2(Vector2.ZERO, b.size).grow(-2. if b.button_pressed else 0.)
	var icon := Rect2(p.round() - Vector2(18, 18), Vector2(36, 36))
	if b.disabled:
		draw_hud_plate(b, face, Color("080d14", .62), Color(HAIRLINE_ICE, .18))
		SC_ICONS.draw_t2(b, icon, &"engage", Color(DIM, .55))
		return

	var hot := smoothstep(0., 1., b.heat)
	var top := Color("1b3d56", .95).lerp(Color("245170", .96), hot)
	draw_hud_plate(b, face, top, Color("8fd0ee", .40 + .24 * hot), Color("0e2233", .94))
	b.draw_line(face.position + Vector2(HUD_CUT, 1.), Vector2(face.end.x - HUD_CUT, face.position.y + 1.),
			Color("8fd0ee", .72), 1.5, false)
	var ignite := clampf(pipe_t if pipe_t >= 0. else hot, 0., 1.)
	var margin := roundf(lerpf(12., 7., ignite))
	var pipe := Rect2(face.position + Vector2(9., margin), Vector2(3.5, face.size.y - margin * 2.))
	b.draw_rect(pipe, ink.lerp(HOLO_ICE, .38 + .50 * ignite))
	if wave_t > 0. and ignite > 0.:
		var travel := (pipe.size.y - 8.) * (1. - wave_t)
		b.draw_rect(Rect2(pipe.position + Vector2(0., travel), Vector2(pipe.size.x, 8.)),
				Color(Color.WHITE, sin(PI * wave_t) * ignite))
	SC_ICONS.draw_t2(b, icon, &"engage")


func promoted(seat: int, tier: int) -> void:
	_rows[seat].promotion = 0.
	_toasts.get_or_add(seat, []).append({"tier":tier, "age":0.})


func merged(seat: int, ship_id: StringName) -> void:
	_toasts.get_or_add(seat, []).append({"ship":ship_id, "age":0.})


static func sheen(_canvas: CanvasItem, _face: Rect2, _t: float, _ink: Color) -> void:
	return


func _toast(canvas: Surface, seat: int, anchor: Vector2) -> void:
	var event: Dictionary = _toasts[seat][0]
	var t := minf(1., event.age / TOAST_IN)
	var out := smoothstep(TOAST_IN + TOAST_HOLD, TOAST_DURATION, event.age)
	var a := smoothstep(0., .10, event.age) * (1. - out)
	anchor -= Vector2(22, 4) * out
	# 手机横屏：六人榜整体移到画布左侧，原先画在榜单行左侧的合成/升级提示会被挤到屏幕外或压住左上「舰队构成」入口。
	# 这段横向改画在榜单行右侧（棋盘空档），PC 端仍按原锚点在排行榜左侧弹出。
	var mobile_toast := mobile_ui_k() > 1.001
	if event.has("ship"):
		var ease_t := 1. - pow(1. - t, 5.)
		var center := anchor - Vector2(30. + 10. * (1. - ease_t), 0.)
		if mobile_toast:
			center = Vector2(1948.0 - 10.0 * (1.0 - ease_t), anchor.y)
		var half := Vector2(25, 22) * (.90 + .10 * ease_t - .05 * out)
		var frame := Rect2((center - half).round(), (half * 2.).round())
		_matte_module(canvas, frame, AMBER, .42, .22, 2., 0., a)
		var art := EveShipArt.portrait(event.ship)
		if art:
			EveShipArt.draw_portrait(canvas, frame.grow(-3), art, Color(0.95, 0.97, 0.99, a), EveShipArt.used_rect(event.ship))
		SC_ICONS.draw_t3(canvas, Rect2(frame.position - Vector2(22, -12), Vector2(20, 20)), &"merge", Color(AMBER, a))
		var pad := lerpf(4., 1., ease_t)
		holo_brackets(canvas, frame.grow(pad), Color(AMBER, .44 * a), 6., false, 1.0, false)
		return
	var ease_p := 1. - pow(1. - t, 5.)
	var pill := Rect2(roundf(anchor.x - 66. - 12. * (1. - ease_p)), roundf(anchor.y - 14.), 60., 28.)
	if mobile_toast:
		pill = Rect2(roundf(1912.0 - 12. * (1. - ease_p)), roundf(anchor.y - 14.), 60., 28.)
	_matte_module(canvas, pill, ACCENT, .42, .22, 2., 0., a)
	SC_ICONS.draw_t2(canvas, Rect2(pill.position + Vector2(4, 2), Vector2(24, 24)), &"upgrade", Color(Color.WHITE, a))
	_etched_str(canvas, _font_num, pill.position.x + 30., anchor.y, 26., str(event.tier), 15, Color(TEXT, a), CENTER)


func _damage() -> void:
	if not game or game.commanders.is_empty() or _damage_order.is_empty():
		return
	_ensure_hud_fonts()
	var face_size := minf(26., _meter_step - 6.)
	var value_px := clampi(floori(_meter_step * .48), 10, 15)
	for rank in range(_damage_order.size() - 1, -1, -1):
		var id := _damage_order[rank]
		var row: Dictionary = game.damage[id]
		var box := _ship_hints[rank].get_rect()
		var alpha := _row_hydrate_alpha(_list_elapsed, rank)
		# Fade the lower-ranked ship as two rows pass through one another.
		for higher in rank:
			var gap := absf(box.position.y - _ship_hints[higher].position.y)
			alpha *= smoothstep(0., box.size.y, gap)
		if alpha <= .01:
			continue
		var cy := roundf(box.get_center().y)
		draw_hud_plate(_stats, box, Color(GLASS_BG, .62 * alpha), Color(HAIRLINE_ICE, .12 * alpha))
		var face := Rect2(box.position.x + 4., cy - face_size * .5, face_size, face_size)
		var key: StringName = row.get("portrait_key", row.key)
		var art := EveShipArt.portrait(key)
		if art:
			EveShipArt.draw_portrait(_stats, face, art, Color(Color.WHITE, alpha), EveShipArt.used_rect(key))
		else:
			SC_ICONS.draw_t3(_stats, face.grow(-3.), &"hull", Color(TEXT, alpha))

		var bar := Rect2(box.position.x + 36., cy - 2., 68., 4.)
		var value_x := bar.end.x + 6.
		_stats.draw_rect(bar, Color(HAIRLINE_ICE, .18 * alpha))
		bar.size.x = roundf(bar.size.x * _ships[id].ratio)
		if bar.size.x > 0.:
			_stats.draw_rect(bar, Color(ACCENT, alpha))
		_etched_str(_stats, _font_num, value_x, cy, box.end.x - 6. - value_x,
				str(roundi(row.total)), value_px, Color(TEXT, alpha), RIGHT)
