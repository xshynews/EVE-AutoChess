extends "res://scripts/starchess/sc_surface.gd"

const SURFACE := preload("res://scripts/starchess/sc_surface.gd")
const ROSTER := preload("res://scripts/starchess/sc_commander_kits.gd")
const CONTEXT := preload("res://scripts/starchess/sc_context.gd")
const STAGE := preload("res://scripts/starchess/sc_commander_stage.gd")
const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")
const SYSTEMS := preload("res://scripts/starchess/sc_match_systems.gd")
const SUPPORT := preload("res://scripts/data/sc_support_table.gd")
const I18N := preload("res://scripts/data/sc_i18n_catalog.gd")
const META := preload("res://scripts/starchess/sc_card_meta_view.gd")
const HARDWARE := preload("res://scripts/starchess/sc_hardware_icons.gd")
const TELEMETRY := preload("res://scripts/starchess/sc_round_telemetry_ui.gd")
const NEBULA := preload("res://assets/backgrounds/caldari-c06-starfield.webp")
const STARS := preload("res://assets/backgrounds/stars_layer_1920x1080.png")
const GLASS_BG := Color("070c14")
const GLASS_ACTIVE := Color("0a121d")
const SILVER := Color(.78, .86, .93)
const GOLD := Color("e2be78")
const LOBBY := "res://scenes/starchess/sc_lobby.tscn"
const MENU := "res://scenes/main_menu.tscn"
const COUNT_DURATION := .52
const STATS_START := .12
const MILESTONES := [10, 40, 100]
const FLEET_RECT := Rect2(96., 318., 1120., 610.)
const RIGHT_X := 1284.
const RIGHT_W := 540.
const HULL_TOP := 309.
const MVP_INK := Color("95e1f7")
const BRONZE := Color("c39778")

var _hull_name: FontVariation
var _lang := "zh_CN"
var _standings: Array[Dictionary] = []
var _supports: Array[Dictionary] = []
var _report := {}
var _rank := 0
var _won := false
var _pilot := 0
var _fleet: Array[Dictionary] = []
var _mvp := -1
var _peak_damage := 0.
var _sum_damage := 0.
var _runner_up := 0.
var _hull_view: SubViewport
var _hull_rect: Rect2
var _show_protocols := false
var _protocol_y := 282.
var _music: EveAudio
var _exit_age := 0.
var _buttons: Tween
var _leaving := false
var _age := 0.
var _btn_heat := {}
var _btn_tweens := {}

@onready var _lineup: Control = $Fleet
@onready var _back: Button = $Back
@onready var _replay: Button = $Replay


# During scene replacement the outgoing battle is still present here but gone
# at _ready. Copy only the records needed for the debrief, never arena nodes.
func _init() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var battle := tree.current_scene if tree else null
	if not battle or battle.scene_file_path != CONTEXT.BATTLE:
		return
	var context: Script = CONTEXT
	if not context.has_meta(&"match_summary"):
		_report = capture_summary(battle)


static func capture_summary(battle: Node, won: bool = CONTEXT.won) -> Dictionary:
	var life: Variant = battle.get("_life")
	if not life is Array or life.is_empty():
		return {}
	# Older battles publish the life vector and meter without a seat model.
	var seat_data: Variant = battle.get("_seats")
	var seats: Array = seat_data if seat_data is Array else []
	var round_no := int(battle.get("_round"))
	var alive := 0
	var places: Array[Dictionary] = []
	for i in life.size():
		if i > 0 and life[i] > 0:
			alive += 1
		var seat: Dictionary = seats[i] if i < seats.size() else {}
		var row := {"seat": i, "hp": life[i], "round": seat.get("round", 0)}
		if seat.has("commander_index"):
			row.commander_index = seat.commander_index
		places.append(row)
	places.sort_custom(_seat_precedes)
	var player_rank := 0
	for i in places.size():
		places[i].rank = i + 1
		if places[i].seat == 0:
			player_rank = i + 1
	var own: Dictionary = seats.front() if not seats.is_empty() else {}
	var report := {"rank": player_rank, "won": won, "round": round_no, "standings": places,
			"eliminated": life.size() - 1 - alive, "reserve_peak": _reserve_peak(battle),
			"supports": own.get("supports", []).duplicate(true),
			"amarr_royalty": own.get("amarr_royalty"),
			"cores_this_round": own.get("cores_this_round"),
			"battles_won": own.get("wins")}
	if own.has("commander_index"):
		report.commander_index = own.commander_index
	# Older battles without a complete ledger report final-round damage only.
	var damage := {}
	var ledger: Dictionary = battle.get_meta("match_totals", {})
	report.match_totals = ledger.duplicate(true)
	if ledger.get("round") == round_no and ledger.has("damage"):
		damage = ledger.get("ships", {})
		report.total_damage = roundi(ledger.damage)
		report.battles_won = ledger.get("wins", report.battles_won)
	else:
		var meter: Variant = battle.get("damage")
		if meter is Dictionary:
			for row: Dictionary in meter.values():
				var hull := String(row.key)
				damage[hull] = float(damage.get(hull, 0.)) + float(row.total)
	var ships: Array[Dictionary] = []
	var deployed: Array = own.units if own.has("units") and not own.get("eliminated", false) else _deployed(battle)
	for unit: Dictionary in deployed:
		var id := _fleet_id(unit)
		ships.append({"id": id, "level": unit.get("level", 1), "t2": unit.get("t2", false),
				"equips": unit.get("equips", []).duplicate(true), "damage": damage.get(id, 0.)})
	report.fleet = ships
	return report


static func _fleet_id(unit: Dictionary) -> String:
	if unit.get("core_machine", false):
		return "core_machine"
	return "drone_nest" if SYSTEMS.is_motherhive(unit) else str(unit.id)


# Elimination salvages the board before changing scenes. Staged allies carry
# permanent level gains from battle start, while the last fitting snapshot
# excludes the temporary equipment that some protocols grant for one fight.
static func _deployed(battle: Node) -> Array:
	var units: Variant = battle.get("_units")
	if units is Array and not units.is_empty():
		return units
	var rail: Node = battle.get("_tactical_rail")
	var snapshot: Dictionary = rail.get("_snapshot") if rail else {}
	var deployed: Array = snapshot.get("deployed_units", [])
	var fittings := {}
	for unit: Dictionary in deployed:
		fittings[_fleet_id(unit)] = unit.get("equips", [])
	var field: Node = battle.get("_field")
	var allies: Array = field.get("allies") if field else []
	var final_cards: Array[Dictionary] = []
	for ally: EveShip in allies:
		var card: Dictionary = ally.get_meta(&"sc_card_ref", {})
		if not card.is_empty():
			var id := _fleet_id(card)
			final_cards.append({"id": id, "level": card.get("level", 1),
					"t2": card.get("t2", false),
					"equips": fittings.get(id, ally.get_meta(&"sc_equips", []))})
	return deployed if final_cards.is_empty() else final_cards


static func _reserve_peak(battle: Node) -> int:
	var reserve: Variant = battle.get("_hand")
	var hand: Array = reserve if reserve is Array else []
	var journal := battle.get_node_or_null("Surface/RoundTelemetry") as TELEMETRY
	var peak := journal.reserve_peak if journal else 0
	for card: Dictionary in hand:
		peak = maxi(peak, int(card.get("level", 0)))
	if hand.is_empty():
		var deck: Node = battle.get("_deck")
		if not deck:
			return peak
		for face: Control in deck.get("hand"):
			if face.visible:
				var held: Variant = face.get("ship")
				if held is Dictionary:
					peak = maxi(peak, int(held.get("level", 0)))
	return peak


func _context_value(key: StringName) -> Variant:
	var context: Script = CONTEXT
	if not context.has_meta(key):
		return context.get(key)
	var value: Variant = context.get_meta(key)
	context.remove_meta(key)
	return value


func _read_context() -> void:
	# Consume every one-shot alias, even if an earlier key supplied the report.
	var selected := false
	for key in [&"summary", &"final_summary", &"match_summary"]:
		var data: Variant = _context_value(key)
		if not selected and data is Dictionary and not data.is_empty():
			_report.merge(data, true)
			selected = true
	for key in [&"final_fleet", &"final_rank", &"final_round", &"total_damage",
			&"battles_won", &"peak_level", &"peak_ship_level", &"standings", &"supports",
			&"amarr_royalty", &"cores_this_round"]:
		var value: Variant = _context_value(key)
		if value != null and not _report.has(key):
			_report[key] = value
	var lang_hint: Variant = _context_value(&"lang")
	var fallback := str(lang_hint) if lang_hint != null else TranslationServer.get_locale()
	var code := str(_report.get("lang", _report.get("locale", fallback)))
	_lang = "en_US" if code.to_lower().begins_with("en") else "zh_CN"
	if _report.is_empty() and CONTEXT.player_picks.is_empty():
		_report = _preview()
	_pilot = CONTEXT.commander_index
	if not CONTEXT.player_picks.is_empty():
		_pilot = ROSTER.pick_index(CONTEXT.player_picks[0], _pilot)
	_pilot = ROSTER.pick_index(_report.get("commander_index"), _pilot)
	_rank = int(_report.get("final_rank", _report.get("rank", _report.get("placement", 0))))
	if _rank < 1 or _rank > CONTEXT.PLAYER_NAMES.size():
		_rank = 0
	_read_standings()
	_won = bool(_report.get("won", _rank == 1))
	_read_supports()
	var ships: Variant = _report.get("final_fleet", null)
	if not (ships is Array):
		ships = _report.get("fleet", [])
	if ships is Array:
		_read_fleet(ships)


func _term(key: String) -> String:
	return I18N.ui_term(key, _lang)


static func _seat_precedes(a: Dictionary, b: Dictionary) -> bool:
	var hp_a := int(a.get("hp", 0))
	var hp_b := int(b.get("hp", 0))
	if (hp_a > 0) != (hp_b > 0):
		return hp_a > 0
	if hp_a <= 0 and a.get("round", 0) != b.get("round", 0):
		return a.get("round", 0) > b.get("round", 0)
	if hp_a != hp_b:
		return hp_a > hp_b
	return a.seat < b.seat


func _read_standings() -> void:
	var rows_v: Variant = _report.get("standings", [])
	var rows: Array = rows_v if rows_v is Array else []
	var placed: Dictionary[int, Dictionary] = {}
	var unranked: Array[Dictionary] = []
	if _rank == 0 and rows.is_empty() and CONTEXT.won:
		_rank = 1
	if _rank > 0:
		placed[_rank] = {"seat": 0}
	for i in rows.size():
		var row: Dictionary = rows[i].duplicate() if rows[i] is Dictionary else {"seat": rows[i], "rank": i + 1}
		row.seat = int(row.get("seat", i))
		if row.seat < 0 or row.seat >= CONTEXT.PLAYER_NAMES.size():
			continue
		var rank := int(row.get("rank", 0))
		if row.seat == 0 and _rank > 0:
			placed[_rank] = row
		elif rank > 0 and rank <= CONTEXT.PLAYER_NAMES.size() and not placed.has(rank):
			placed[rank] = row
		else:
			unranked.append(row)
	# Fill gaps in legacy reports without displacing explicit placements.
	unranked.sort_custom(_seat_precedes)
	for i in CONTEXT.PLAYER_NAMES.size():
		var entry: Dictionary = placed.get(i + 1, {})
		if entry.is_empty() and not unranked.is_empty():
			entry = unranked.pop_front()
		# An old summary may contain only the player's rank. Leave missing
		# placements anonymous instead of inventing a finishing order.
		var seat := int(entry.get("seat", -1))
		if seat == 0:
			_rank = i + 1
		entry.rank = i + 1
		entry.seat = seat
		if seat >= 0:
			if str(entry.get("name", "")).is_empty():
				entry.name = CONTEXT.seat_name(seat)
			var pilot := _pilot if seat == 0 else seat
			if seat < CONTEXT.player_picks.size():
				pilot = ROSTER.pick_index(CONTEXT.player_picks[seat], pilot)
			entry.commander_index = ROSTER.pick_index(entry.get("commander_index"), pilot)
		_standings.append(entry)


func _read_supports() -> void:
	var picks_v: Variant = _report.get("supports", null)
	if not (picks_v is Array):
		picks_v = _report.get("protocols", [])
	var picks: Array = picks_v if picks_v is Array else []
	for pick in picks:
		var record: Dictionary = pick if pick is Dictionary else {"id": str(pick)}
		var id := str(record.get("id", ""))
		var quality := int(record.get("quality", SUPPORT.find(id).get("quality", 0)))
		var title := I18N.support_name(id, _lang)
		if title.is_empty() or title == id:
			title = str(record.get("name", id))
		if not title.is_empty():
			_supports.append({"id": id, "name": title, "quality": quality})


func _equipment(slots: Array) -> Array[Dictionary]:
	var fitted: Array[Dictionary] = []
	for slot in slots:
		if slot == null:
			continue
		var record: Dictionary = slot if slot is Dictionary else {"id": str(slot)}
		var id := str(record.get("id", ""))
		var title := str(record.get("name", "")).strip_edges()
		if title.is_empty() or title == id or title == I18N.equip_name(id, "zh"):
			title = META.SAGE_GUARD_COPY.name if META.is_sage_guard(record) else I18N.equip_name(id, _lang)
		if not title.is_empty():
			fitted.append({"id": id, "name": title})
	return fitted


func _read_fleet(ships: Array) -> void:
	var peak: int = _report.get("reserve_peak", 0)
	var damage := 0.
	var best := 0.
	for entry in ships:
		if not entry is Dictionary:
			continue
		var key := str(entry.get("ship_key", entry.get("key", entry.get("id", ""))))
		if SYSTEMS.is_motherhive(entry):
			key = "drone_nest"
		elif entry.get("core_machine", false) or entry.get("id") == "core_machine":
			key = "core_machine"
		var portrait_key := "tristan" if key == "core_machine" else key
		var ship := SYSTEMS.new_motherhive() if key == "drone_nest" else ADAPTER.find_card(portrait_key)
		if ship.is_empty():
			continue
		ship.id = key
		ship.portrait_key = portrait_key
		ship.level = maxi(1, int(entry.get("level", 1)))
		ship.t2 = bool(entry.get("t2", entry.get("is_t2", entry.get("elite", false))))
		ship.name = "核心机" if key == "core_machine" else I18N.ship_name(key, ship.t2, _lang)
		ship.base_name = "核心机" if key == "core_machine" else I18N.ship_name(key, false, _lang)
		ship.evolution = 0
		for milestone: int in MILESTONES:
			if ship.level >= milestone:
				ship.evolution = milestone
		var eq_v: Variant = entry.get("equips", null)
		if not (eq_v is Array):
			eq_v = entry.get("equipment", [])
		ship.equips = _equipment(eq_v if eq_v is Array else [])
		var dealt: Variant = entry.get("damage", entry.get("damage_dealt", entry.get("total", 0)))
		ship.damage = maxf(0., float(dealt))
		peak = maxi(peak, ship.level)
		damage += ship.damage
		if ship.damage > best:
			_runner_up = best
			_mvp = _fleet.size()
			best = ship.damage
		else:
			_runner_up = maxf(_runner_up, ship.damage)
		_fleet.append(ship)
	_peak_damage = best
	_sum_damage = damage
	_report.merge({"peak_level": _report.get("peak_ship_level", peak), "fleet_damage": roundi(damage)})


func _preview() -> Dictionary:
	return {"preview": true, "rank": 1 if CONTEXT.won else 4, "round": 18,
		"battles_won": 12, "total_damage": 84560, "amarr_royalty": 26, "cores_this_round": 5,
		"standings": [0, 3, 1, 4, 2, 5] if CONTEXT.won else [3, 1, 4, 0, 2, 5],
		"supports": ["sp_my2fn96641ta", "sp_auto_623007", "sp_auto_681010"],
		"fleet": [
			{"id": "drake", "level": 40, "t2": true, "damage": 13520,
					"equips": ["eq_mxy4l72z9t2q", "eq_mxy4mvwcidw5"]},
			{"id": "caracal", "level": 10, "damage": 16720, "equips": ["eq_mxy4c4jfxntg"]},
			{"id": "raven", "level": 100, "t2": true, "damage": 24850,
					"equips": ["eq_mxy4lzleyzrf", "eq_mxy4o0yald1d", "eq_mxy4p8nx3wt9"]},
			{"id": "abaddon", "level": 43, "damage": 15840},
			{"id": "osprey", "level": 4, "damage": 2360},
			{"id": "ferox", "level": 13, "damage": 11270, "equips": ["eq_mxy4pljejcqm"]}]}


static func _ease_out(t: float) -> float:
	var c := clampf(t, 0., 1.)
	var inv := 1. - c
	return 1. - inv * inv * inv * inv * inv


func _ready() -> void:
	SURFACE._ensure_fonts()
	_hull_name = _font_header.duplicate()
	_hull_name.fallbacks = [FONT.heavy()]
	_read_context()
	_back.text = _term("over_back")
	_replay.text = _term("over_replay")
	accessibility_name = _term("over_title")
	if _report.get("preview", false):
		accessibility_description = _term("over_preview")
	elif _rank > 0:
		accessibility_description = _term("over_victory" if _won else "over_eliminated")
	for row: Dictionary in _standings:
		if row.seat >= 0:
			accessibility_description += "\n%s %d · %02d · %s" % [
					_term("over_placement"), row.rank, row.seat + 1, row.name]
	_music = EveAudio.for_music(self, "salvage")
	_music.play_stinger("victory" if _won else "defeat")
	EveUiAudio.play("run.victory" if _won else "run.defeat")
	get_viewport().size_changed.connect(_resize)
	_resize()
	_layout_controls()
	_build_fleet()
	_build_showcase()
	_action(_back, MENU)
	_action(_replay, LOBBY)
	_buttons = create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	for b: Button in [_back, _replay]:
		var delay := .34 + (.032 if b == _replay else 0.)
		var home_y := b.position.y
		b.position.y = home_y + 10.
		b.modulate.a = 0.
		_buttons.tween_property(b, "position:y", home_y, .24).set_delay(delay)
		_buttons.tween_property(b, "modulate:a", 1., .22).set_delay(delay)
	modulate.a = 1.


func _exit_tree() -> void:
	if _buttons:
		_buttons.kill()
	for tw: Tween in _btn_tweens.values():
		if tw:
			tw.kill()
	_btn_tweens.clear()
	_btn_heat.clear()
	if is_instance_valid(_lineup):
		for child in _lineup.get_children():
			if child is CanvasItem:
				var rid := (child as CanvasItem).get_canvas_item()
				RenderingServer.canvas_item_set_clip(rid, false)
				RenderingServer.canvas_item_set_custom_rect(rid, false, Rect2())
			if child is SURFACE:
				var cell := child as SURFACE
				if cell._slide:
					cell._slide.kill()
				if cell._hover_motion:
					cell._hover_motion.kill()


func _layout_controls() -> void:
	_lineup.position = FLEET_RECT.position
	_lineup.size = FLEET_RECT.size
	_back.position = Vector2(RIGHT_X, 962.)
	_back.size = Vector2(226., 60.)
	_replay.position = Vector2(1530., 962.)
	_replay.size = Vector2(294., 60.)


func _resize() -> void:
	fit(get_viewport_rect().size)
	queue_redraw()


func _process(delta: float) -> void:
	if _leaving:
		_exit_age += delta
	else:
		_age += delta
		if _age > 1.:
			set_process(false)
	queue_redraw()


func _leave(path: String) -> void:
	if _leaving:
		return
	_leaving = true
	EveUiAudio.play("ui.cancel" if path == MENU else "menu.start")
	set_process(true)
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	get_viewport().gui_release_focus()
	_replay.disabled = true
	_back.disabled = true
	_music.fade_out_music(.48)
	if _buttons:
		_buttons.kill()
	for tw: Tween in _btn_tweens.values():
		if tw:
			tw.kill()
	_btn_tweens.clear()
	var pressed := _replay if path == LOBBY else _back
	pressed.pivot_offset = pressed.size * .5
	var click := pressed.create_tween().set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	click.tween_property(pressed, "scale", Vector2.ONE * .985, .05)
	click.tween_property(pressed, "scale", Vector2.ONE, .08)
	for b: Button in [_back, _replay]:
		var delay := .05 if b == pressed else 0.
		var out := b.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		out.tween_property(b, "position:y", b.position.y + 12., .18).set_delay(delay)
		out.tween_property(b, "modulate:a", 0., .16).set_delay(delay)
	for cell: SURFACE in _lineup.get_children():
		if cell._slide:
			cell._slide.kill()
		var rid := cell.get_canvas_item()
		RenderingServer.canvas_item_set_clip(rid, false)
		RenderingServer.canvas_item_set_custom_rect(rid, false, Rect2())
		var delay := .02 + .03 * cell.get_index() / float(maxi(1, _fleet.size() - 1))
		var flight := cell.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		flight.tween_property(cell, "position:y", cell.position.y + 12., .18).set_delay(delay)
		flight.tween_property(cell, "modulate:a", 0., .16).set_delay(delay)
	CONTEXT.reset()
	var departure := create_tween()
	departure.tween_interval(.24)
	departure.tween_callback(CONTEXT.transition.bind(self, path, .42))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave(MENU)


func _set_btn_heat(b: Button, on: bool) -> void:
	if _btn_tweens.has(b) and _btn_tweens[b]:
		(_btn_tweens[b] as Tween).kill()
	var tw := b.create_tween().set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void:
		_btn_heat[b] = v
		b.queue_redraw()
	, float(_btn_heat.get(b, 0.)), 1. if on else 0., .12)
	_btn_tweens[b] = tw


func _action(b: Button, path: String) -> void:
	_btn_heat[b] = 0.
	b.pressed.connect(_leave.bind(path))
	b.mouse_entered.connect(_set_btn_heat.bind(b, true))
	b.mouse_exited.connect(_set_btn_heat.bind(b, false))
	b.focus_entered.connect(_set_btn_heat.bind(b, true))
	b.focus_exited.connect(_set_btn_heat.bind(b, false))
	b.button_down.connect(b.queue_redraw)
	b.button_up.connect(b.queue_redraw)
	# Preserve localized Button.text for existing input and translation clients.
	b.accessibility_name = b.text
	b.add_theme_constant_override("outline_size", 0)
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, empty)
		b.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, Color.TRANSPARENT)
	b.draw.connect(_draw_action.bind(b))


func _draw_action(b: Button) -> void:
	var primary := b == _replay
	var hot := float(_btn_heat.get(b, 0.))
	var face := Rect2(Vector2.ZERO, b.size).grow(-2. if b.button_pressed else -1.)
	var ink := ACCENT if primary else SILVER
	if primary:
		b.draw_rect(face, GLASS_ACTIVE.lerp(ink, .16 + .10 * hot))
		b.draw_line(face.position, Vector2(face.end.x, face.position.y), Color(ink, .7 + .3 * hot), 2.)
		var p := Vector2(face.end.x - 28. + 3. * hot, face.get_center().y)
		b.draw_polyline(PackedVector2Array([p + Vector2(-7., -7.), p, p + Vector2(-7., 7.)]),
				ink.lerp(TEXT, hot), 1.6, true)
	else:
		b.draw_rect(face, Color(ink, .035 + .06 * hot))
		b.draw_line(face.position, Vector2(face.end.x, face.position.y), Color(ink, .29 + .36 * hot))
	_action_icon(b, face.get_center(), &"reroll" if primary else &"back_menu", ink.lerp(TEXT, hot), 36.)


func _count(value: Variant, start: float) -> String:
	if value == null:
		return _number(value)
	var u := _ease_out((_age - start) / COUNT_DURATION)
	return _number(float(value) * u)


func _number(value: Variant) -> String:
	if value == null:
		return "—"
	var digits := str(roundi(float(value)))
	for i in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, ",")
	return digits


# Keep each column independent at all font scales. Long translated fitting
# names wrap at a word boundary before the single-line size is adjusted.
static func _label(canvas: CanvasItem, x: float, cy: float, width: float, value: String,
		px: int, ink: Color, font: Font = REGULAR, align := LEFT) -> void:
	if value.is_empty() or ink.a < .005 or width <= 0.:
		return
	var fs := mini(px + 2, FONT.s(px))
	while fs > 8 and font.get_string_size(value, LEFT, -1, fs).x > width:
		fs -= 1
	var baseline := cy + (font.get_ascent(fs) - font.get_descent(fs)) * .5
	canvas.draw_string(font, Vector2(x, baseline).round(), value, align, width, fs, ink)


func _draw() -> void:
	if not is_node_ready():
		return
	_space()
	var enter := _ease_out(_age / .30)
	var a := enter * (1. - _ease_out(_exit_age / .22))
	if a <= .001:
		return
	draw_set_transform(Vector2(0., (1. - enter) * 10.))
	_heading(a)
	_positions(a)
	_fleet_frame(a)
	_protocol_panel(a)
	_legend(a)
	draw_set_transform(Vector2.ZERO)


func _space() -> void:
	var bounds := sky_bounds()
	draw_rect(bounds, GLASS_BG)
	var sky := BASE * maxf(bounds.size.x / BASE.x, bounds.size.y / BASE.y)
	var rect := Rect2(bounds.get_center() - sky * .5, sky)
	draw_texture_rect_region(NEBULA, rect, Rect2(1560, 542, 2048, 1152), Color("688899", .35))
	draw_rect(bounds, Color(GLASS_BG, .33))
	draw_texture_rect(STARS, rect, false, Color(SILVER, .32))
	var limb := Vector2(1750., 1320.)
	draw_circle(limb, 964., Color(GLASS_BG, .83))
	draw_arc(limb, 964., PI, PI * 1.68, 128, Color(SILVER, .17), 1., true)
	fade(bounds, .83, .06, true)
	fade(bounds, .06, .35)


func _heading(a: float) -> void:
	var rank_ink := GOLD if _won else ACCENT
	var result := &"victory" if _won else &"defeat"
	if _report.get("preview", false) or _rank == 0:
		result = &"standby"
	UI_ICONS.draw_t2(self, Rect2(96., 53., 80., 80.), result, Color(rank_ink, a))
	_label(self, 196., 94., 170., "%02d" % _rank if _rank > 0 else "—", 58, Color(rank_ink, a), _figures)
	var rounds: Variant = _report.get("final_round", _report.get("round", _report.get("round_reached")))
	var dmg: Variant = _report.get("total_damage", _report.get("fleet_damage"))
	var peak: Variant = _report.get("peak_level")
	var wins: Variant = _report.get("battles_won", _report.get("wins"))
	UI_ICONS.draw_t2(self, Rect2(664., 50., 32., 32.), &"round", Color(SILVER, a))
	UI_ICONS.draw_t2(self, Rect2(910., 50., 32., 32.), &"victory", Color(SILVER, a))
	UI_ICONS.draw_t3(self, Rect2(1130., 54., 24., 24.), &"level", Color(SILVER, a))
	_label(self, 664., 116., 210., _count(rounds, STATS_START), 30, Color(TEXT, a), _figures)
	_label(self, 910., 116., 178., _count(wins, STATS_START + .03), 30, Color(TEXT, a), _figures)
	_label(self, 1130., 116., 262., _count(peak, STATS_START + .06) if peak else "—", 30, Color(TEXT, a), _figures)
	if not _report.has("total_damage"):
		UI_ICONS.draw_t2(self, Rect2(1758., 46., 32., 32.), &"round", Color(SILVER, a))
	UI_ICONS.draw_t3(self, Rect2(1796., 48., 28., 28.), &"damage", Color(SILVER, a))
	_label(self, 1424., 114., 400., _count(dmg, STATS_START + .09), 43, Color(TEXT, a), _figures, RIGHT)
	draw_line(Vector2(96., 168.5), Vector2(1824., 168.5), Color(SILVER, .23 * a))
	draw_line(Vector2(96., 168.), Vector2(202., 168.), Color(rank_ink, a), 2.)


func _positions(a: float) -> void:
	var x := 96.
	for row in _standings:
		if row.seat < 0:
			continue
		var mine: bool = row.seat == 0
		var out: bool = row.has("hp") and row.hp <= 0
		var alpha := a * _ease_out((_age - .04 - .022 * row.rank) / .24)
		var ink := MVP_INK if mine else (DIM if out else SILVER)
		var cy := 211.
		var face := posmod(row.commander_index, FACES.size())
		var tex: Texture2D = commander_portraits[face] if face < commander_portraits.size() else null
		var src: Rect2 = CROPS[face]
		if tex:
			src = Rect2(Vector2.ZERO, tex.get_size())
		else:
			tex = FACES[face]
		var diameter := 48. if mine else 40.
		var rect := Rect2(x + 46., cy - diameter * .5, diameter, diameter)
		var shape := rounded_path(rect, diameter * .49)
		var uv := PackedVector2Array()
		for pt: Vector2 in shape:
			uv.append((src.position + (pt - rect.position) / diameter * src.size) / tex.get_size())
		var strength := .56 if out and not mine else .97
		draw_polygon(shape, PackedColorArray([Color(.92, .97, 1., strength * alpha)]), uv, tex)
		_label(self, x, cy, 38., "%02d" % row.rank, 18 if mine else 15,
				Color(GOLD if row.rank == 1 else ink, alpha), _figures)
		var label_x := rect.end.x + 13.
		var caption := "%02d" % (row.seat + 1)
		var has_hp: bool = not mine and row.get("hp", 0) > 0
		if mine:
			UI_ICONS.draw_t3(self, Rect2(label_x, cy - 10., 20., 20.), &"ally", Color(ink, alpha))
			label_x += 26.
		_label(self, label_x, cy, 38., caption, 17 if mine else 15, Color(ink, alpha), _figures)
		if has_hp:
			UI_ICONS.draw_t3(self, Rect2(label_x + 106., cy - 9., 18., 18.), &"alive", Color(ACCENT, alpha))
			_label(self, label_x + 126., cy, 33., str(row.hp), 12, Color(ACCENT, alpha), _figures, RIGHT)
		x += 328. if mine else 280.


func _fleet_frame(a: float) -> void:
	UI_ICONS.draw_t2(self, Rect2(96., 266., 36., 36.), &"fleet", Color(TEXT, a))
	_label(self, 140., 284., 52., "%02d" % _fleet.size(), 17, Color(ACCENT, a), _figures)
	UI_ICONS.draw_t3(self, Rect2(427., 272., 24., 24.), &"level", Color(SILVER, a))
	UI_ICONS.draw_t3(self, Rect2(586., 272., 24., 24.), &"equip_slot", Color(SILVER, a))
	UI_ICONS.draw_t3(self, Rect2(1168., 272., 24., 24.), &"damage", Color(SILVER, a))
	draw_line(FLEET_RECT.position, Vector2(FLEET_RECT.end.x, FLEET_RECT.position.y), Color(SILVER, .32 * a))
	draw_line(Vector2(96., 928.5), FLEET_RECT.end + Vector2.DOWN * .5, Color(SILVER, .19 * a))
	if _fleet.is_empty():
		UI_ICONS.draw_t3(self, Rect2(FLEET_RECT.get_center() - Vector2(16, 16), Vector2(32, 32)), &"empty_slot", Color(DIM, a))


func _legend(a: float) -> void:
	if _fleet.is_empty():
		return
	UI_ICONS.draw_t3(self, Rect2(427., 981., 22., 22.), &"level", Color(SILVER, a))
	for i in MILESTONES.size():
		var x := 482. + i * 92.
		var ink := GOLD if i == 2 else (ACCENT if i == 0 else TEXT)
		draw_rect(Rect2(x, 991., 10., 2.), Color(ink, a))
		_label(self, x + 17., 992., 70., str(MILESTONES[i]), 14, Color(ink, a), _figures)
	for i in 2:
		var x := 861. + i * 171.
		_mount(self, Vector2(x, 992.), i == 0, a)
		UI_ICONS.draw_t3(self, Rect2(x + 14., 981., 22., 22.), &"equip_slot" if i == 0 else &"empty_slot", Color(DIM, a))


static func _mount(canvas: CanvasItem, at: Vector2, fitted: bool, a := 1.) -> void:
	if fitted:
		canvas.draw_circle(at, 2.5, Color(SILVER, .72 * a), true, -1., true)
	else:
		canvas.draw_line(at + Vector2.LEFT * 3., at + Vector2.RIGHT * 3., Color(DIM, .46 * a), 1.)


func _build_showcase() -> void:
	# Reports from older battles lack the entire support section.
	_show_protocols = _fleet.is_empty() or _report.has("supports") or _report.has("protocols") \
			or _report.has("amarr_royalty") or _report.has("cores_this_round") \
			or _report.has("sovereignty") or _report.has("cores")
	if _fleet.is_empty():
		return
	_protocol_y = 825. - 34. * clampi(_supports.size(), 2, 5)
	var hull_bottom := _protocol_y - 137. if _show_protocols else FLEET_RECT.end.y - 100.
	_hull_rect = Rect2(RIGHT_X, HULL_TOP, RIGHT_W, hull_bottom - HULL_TOP)
	if DisplayServer.get_name() == "headless":
		return
	var ship := _fleet[maxi(0, _mvp)]
	if SYSTEMS.is_motherhive(ship):
		return  # The flagship portrait uses drone_nest.png instead of a 3D hull.
	var extent := (_hull_rect.size - Vector2(12., 6.)) / 100.
	# Ivory armor needs less direct light than the other factions' dark alloys.
	var light := Vector3(.64, .47, .94) if ship.empire == "amarr" else Vector3(.86, 1.12, 1.06)
	var hull := STAGE.framed_hull(ship.portrait_key, extent, Vector3(.19, -1.12, .08), light)
	if hull == null:
		return
	# A single supersampled exposure keeps the settled report idle.
	_hull_view = SubViewport.new()
	_hull_view.name = "Flagship"
	_hull_view.world_3d = World3D.new()
	_hull_view.gui_disable_input = true
	_hull_view.transparent_bg = true
	_hull_view.size = Vector2i(_hull_rect.size * 2.)
	_hull_view.msaa_3d = Viewport.MSAA_4X
	_hull_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_hull_view)
	_hull_view.add_child(hull)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = _hull_rect.size.y / 100.
	cam.position.z = 8.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("7892aa")
	env.ambient_light_energy = .35
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	cam.environment = env
	_hull_view.add_child(cam)
	_exposure_light(Vector3(-38., -31., 0.), Color("fff1dd"), 1.45)
	_exposure_light(Vector3(-14., 137., 0.), Color("a3ddff"), 3.6)
	_exposure_light(Vector3(19., 45., 0.), Color("8dbee3"), .67)


func _exposure_light(angles: Vector3, tint: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = energy
	_hull_view.add_child(light)


func _protocol_panel(a: float) -> void:
	if not _fleet.is_empty():
		_showcase(a)
	if not _show_protocols:
		return
	var count := _supports.size()
	var y := _protocol_y
	UI_ICONS.draw_t2(self, Rect2(RIGHT_X, y - 16., 32., 32.), &"support", Color(TEXT, a))
	_label(self, RIGHT_X + 465., y, 75., "%02d" % count, 16, Color(ACCENT, a), _figures, RIGHT)
	draw_line(Vector2(RIGHT_X, y + 24.), Vector2(RIGHT_X + RIGHT_W, y + 24.), Color(SILVER, .24 * a))
	if count == 0:
		UI_ICONS.draw_t3(self, Rect2(RIGHT_X, y + 55., 22., 22.), &"empty_slot", Color(DIM, a))
	var step := minf(44., (861. - y - 30.) / maxi(1, count))
	for i in count:
		var entry := _supports[i]
		var grade := int(entry.quality)
		var cy := y + 30. + (i + .5) * step
		var ink := GOLD if grade == 3 else (SILVER if grade == 2 else BRONZE)
		for j in clampi(grade, 0, 3):
			var p := Vector2(RIGHT_X + 3. + 9. * j, cy)
			solid_diamond(self, p, 3.5, Color(ink, a))
		_label(self, RIGHT_X + 44., cy, RIGHT_W - 44., entry.name, 16, Color(TEXT, a), _font_body)
	var royalty: Variant = _report.get("amarr_royalty", _report.get("sovereignty"))
	var cores: Variant = _report.get("cores_this_round", _report.get("cores"))
	draw_line(Vector2(RIGHT_X, 873.5), Vector2(RIGHT_X + RIGHT_W, 873.5), Color(SILVER, .17 * a))
	UI_ICONS.draw_t3(self, Rect2(RIGHT_X + 144., 895., 22., 22.), &"level", Color(GOLD, a))
	_label(self, RIGHT_X + 176., 906., 68., _count(royalty, .24), 21, Color(SILVER, a), _figures, RIGHT)
	UI_ICONS.draw_t2(self, Rect2(RIGHT_X + 432., 892., 28., 28.), &"energy", Color(SILVER, a))
	_label(self, RIGHT_X + 470., 906., 70., _count(cores, .26), 21, Color(SILVER, a), _figures, RIGHT)


func _showcase(a: float) -> void:
	var ship := _fleet[maxi(0, _mvp)]
	var lead := _mvp >= 0
	var x := RIGHT_X
	if lead:
		UI_ICONS.draw_t2(self, Rect2(x, 266., 32., 32.), &"victory", Color(MVP_INK, a))
		x += 44.
	_label(self, x, 281., 1676. - x, ship.name, 26, Color(TEXT, a), _hull_name)
	if ship.t2:
		UI_ICONS.draw_t3(self, Rect2(1690., 271., 22., 22.), &"t2_evo", Color(GOLD, a))
	UI_ICONS.draw_t3(self, Rect2(1730., 271., 22., 22.), &"level", Color(SILVER, a))
	_label(self, 1756., 282., 68., str(ship.level), 17, Color(SILVER, a), _figures, RIGHT)
	var u := _ease_out((_age - .08) / .40)
	var area := _hull_rect
	area.position.x += (1. - u) * 16.
	# Light from the orbital limb falls off before the typography.
	var iris := area.grow_individual(112., 56., 112., 56.)
	draw_texture_rect(_radial, iris, false, Color("01050b", .95 * a))
	iris.position += Vector2(26., -18.)
	draw_texture_rect(_radial, iris, false, Color("537692", .56 * a))
	if _hull_view:
		draw_texture_rect(_hull_view.get_texture(), area, false, Color(Color.WHITE, u * a))
	else:
		var art := EveShipArt.portrait(ship.portrait_key)
		if art:
			EveShipArt.draw_portrait(self, area, art, Color(Color.WHITE, u * a), EveShipArt.used_rect(ship.portrait_key))
	var cy := area.end.y + 36.
	if lead:
		_contribution(cy, a)
	var hardware := PackedStringArray()
	for item: Dictionary in ship.equips:
		hardware.append(item.name)
	var fitted_y := cy + 43. if lead else cy
	if hardware.is_empty():
		UI_ICONS.draw_t3(self, Rect2(RIGHT_X, fitted_y - 11., 22., 22.), &"empty_slot", Color(DIM, a))
	else:
		_label(self, RIGHT_X, fitted_y, RIGHT_W, "   ·   ".join(hardware), 15, Color(SILVER, a), _font_body)


func _contribution(cy: float, a: float) -> void:
	# Compare deployed ships only. Match totals may include ships sold earlier.
	var share := "%.1f%%" % (100. * _peak_damage / _sum_damage)
	UI_ICONS.draw_t3(self, Rect2(RIGHT_X + 80., cy - 12., 24., 24.), &"damage", Color(SILVER, a))
	_label(self, RIGHT_X + 124., cy, 134., share, 29, Color(MVP_INK, a), _figures, RIGHT)
	var gap := roundi(_peak_damage) - roundi(_runner_up)
	if roundi(_runner_up) > 0 and gap > 0:
		UI_ICONS.draw_t3(self, Rect2(RIGHT_X + 382., cy - 11., 22., 22.), &"arrow_up", Color(MVP_INK, a))
		_label(self, RIGHT_X + 414., cy, 126., "+" + _number(gap), 22, Color(TEXT, a), _figures, RIGHT)
	elif _fleet.size() > 1:
		UI_ICONS.draw_t2(self, Rect2(RIGHT_X + RIGHT_W - 32., cy - 16., 32., 32.),
				&"draw" if gap == 0 else &"victory", Color(SILVER, a))
	var cell := _lineup.get_child(_mvp) as SURFACE
	var attach := cell.position.y + FLEET_RECT.position.y + roundf(cell.size.y * .5)
	var joint := Vector2(FLEET_RECT.end.x, attach)
	var end := Vector2(RIGHT_X - 10., cy)
	var v := a * cell.reveal
	draw_polyline(PackedVector2Array([joint, joint + Vector2(29., 0.), end - Vector2(29., 0.), end]),
			Color(MVP_INK, .45 * v), 1., true)
	solid_diamond(self, joint, 4., Color(MVP_INK, v))
	draw_line(end - Vector2(10., 0.), end, Color(MVP_INK, v), 2.)


func _build_fleet() -> void:
	var count := _fleet.size()
	if count == 0:
		return
	# A lone survivor shouldn't expand into a full-height highlighted panel.
	var step := minf(116., _lineup.size.y / float(count))
	for i in count:
		var cell := SURFACE.new()
		cell.size = Vector2(_lineup.size.x, roundf((i + 1) * step) - roundf(i * step) - 1.)
		cell.position = Vector2(0., roundf(i * step))
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.mouse_entered.connect(cell.hover_lift.bind(true))
		cell.mouse_exited.connect(cell.hover_lift.bind(false))
		cell.draw.connect(_draw_ship.bind(cell, i))
		_lineup.add_child(cell)
		# Stagger the entire deployment in the same interval at any board capacity.
		var delay := .22 + .26 * float(i) / float(maxi(1, count - 1))
		cell.slide(true, Vector2(0., 9.), delay, .28)


func _draw_ship(cell: SURFACE, index: int) -> void:
	var ship := _fleet[index]
	var best := index == _mvp
	var row := Rect2(Vector2.ZERO, cell.size)
	var cy := roundf(row.size.y * .5)
	var hot := cell.lift
	if index > 0:
		cell.draw_line(Vector2(108., .5), Vector2(row.end.x - 24., .5), Color(SILVER, .12))
	if best or hot > .01:
		var ink := MVP_INK if best else ACCENT
		var strength := 1. if best else hot * .5
		var bright := Color(ink, strength * .16)
		var dim := Color(ink, strength * .018)
		cell.draw_polygon(PackedVector2Array([row.position, Vector2(row.end.x, 0.), row.end, Vector2(0., row.end.y)]),
				PackedColorArray([bright, dim, dim, bright]))
		cell.draw_rect(Rect2(0., 6., 3., row.size.y - 12.), Color(ink, strength))
		if best:
			cell.draw_rect(Rect2(row.end.x - 2., cy - 11., 2., 22.), MVP_INK)
	var h := minf(98., row.size.y - 12.)
	var portrait_rect := Rect2(12., cy - h * .5, 91., h).grow(hot * 2.)
	var art := EveShipArt.portrait(ship.portrait_key)
	if art:
		EveShipArt.draw_portrait(cell, portrait_rect, art, Color(1.26, 1.30, 1.34), EveShipArt.used_rect(ship.portrait_key))
	var name_y := cy - 11. if ship.t2 else cy
	_label(cell, 120., name_y, 192., ship.name, 18, MVP_INK if best else TEXT, _hull_name)
	if ship.t2:
		UI_ICONS.draw_t3(cell, Rect2(120., cy + 3., 20., 20.), &"t2_evo", SILVER)
		_label(cell, 155., cy + 13., 155., ship.base_name, 13, DIM, _font_body)
	var level_ink := GOLD if ship.evolution == 100 else (ACCENT if ship.evolution == 10 else TEXT)
	_label(cell, 331., cy - 5., 134., str(ship.level), 18, level_ink, _figures)
	for i in MILESTONES.size():
		var lit: bool = ship.evolution >= MILESTONES[i]
		var tone := GOLD if i == 2 else (ACCENT if i == 0 else TEXT)
		cell.draw_rect(Rect2(332. + 37. * i, cy + 13., 31., 2.), tone if lit else Color(SILVER, .20))
	for i in 3:
		var filled: bool = i < ship.equips.size()
		var x := 492. + 151. * i
		if filled and META.is_sage_guard(ship.equips[i]):
			var icon := HARDWARE.display_texture(HARDWARE.equip_texture(ship.equips[i]))
			cell.draw_texture_rect(icon, Rect2(x - 8., cy - 11., 22., 22.), false)
			_fitting_label(cell, x + 17., cy, ship.equips[i].name)
			continue
		_mount(cell, Vector2(x, cy), filled)
		if filled:
			_fitting_label(cell, x + 11., cy, ship.equips[i].name)
		elif i == 0:
			UI_ICONS.draw_t3(cell, Rect2(x + 11., cy - 10., 20., 20.), &"empty_slot", DIM)
	var end := row.end.x - 24.
	_label(cell, end - 146., cy - 5., 146., _number(ship.damage * cell.reveal),
			21 if best else 18, MVP_INK if best else TEXT, _figures, RIGHT)
	var ratio := float(ship.damage) / _peak_damage if _peak_damage > 0. else 0.
	cell.draw_rect(Rect2(end - 134., cy + 13., 134., 2.), Color(SILVER, .13))
	if ratio > 0.:
		cell.draw_rect(Rect2(end - 134., cy + 13., 134. * ratio * cell.reveal, 2.), MVP_INK if best else DIM)


func _fitting_label(cell: SURFACE, x: float, cy: float, title: String) -> void:
	var width := 132.
	if _font_body.get_string_size(title, LEFT, -1, FONT.s(15)).x > width and title.contains(" "):
		var split := title.find(" ")
		var middle := title.length() * .5
		for i in title.length():
			if title[i] == " " and absf(i - middle) < absf(split - middle):
				split = i
		_label(cell, x, cy - 10., width, title.left(split), 14, SILVER, _font_body)
		_label(cell, x, cy + 10., width, title.substr(split + 1), 14, SILVER, _font_body)
	else:
		_label(cell, x, cy, width, title, 14, Color(SILVER, .86), _font_body)
