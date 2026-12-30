extends "res://scripts/starchess/sc_surface.gd"

## A passive match journal. Store IDs and numbers so changing language can also
## translate past rounds. The drawer never consumes the match's event queue.
const SC_ICONS := preload("res://scripts/starchess/sc_icons.gd")
const Surface := preload("res://scripts/starchess/sc_surface.gd")
const Hardware := preload("res://scripts/starchess/sc_hardware_icons.gd")
const HUD := preload("res://scripts/starchess/sc_instruments.gd")
const Catalog := preload("res://scripts/data/sc_i18n_catalog.gd")
const Equipment := preload("res://scripts/data/sc_equip_table.gd")
const Supports := preload("res://scripts/data/sc_support_table.gd")
const Locale := preload("res://scripts/core/eve_text.gd")
const PILL := Rect2(1420, 22, 190, 36)
const DRAWER := Rect2(1052, 460, 448, 270)
const ROWS := 5
const LIMIT := 80
const GLASS := Color("070c14")
const FASCIA := Color("0a121d")
const SILVER := Color("c5d6e3")

var entries: Array[Dictionary] = []
var expanded := false
var language := "zh_CN"
var reserve_peak: int = 0
var _offset := 0
var _compact := false
var _pill: Button
var _body := Surface.new()
var _row_tips: Array[Control] = []
var _older: Button
var _newer: Button
var _battle: Node
var _rail: Control
var _hud: Node
var _prior_occluders := Callable()
var _snapshot: Dictionary = {}
var _supports: Dictionary = {}
var _upgraded: Dictionary = {}
var _sim: EveBattleSimulator
var _round_no := 1
var _settled := 0
var _seen_fx: Dictionary = {}


func _init() -> void:
	super()
	name = "RoundTelemetry"
	size = BASE
	setup_tips()
	_pill = _hit(self, "Toggle", PILL, toggle)
	_pill.set_meta(&"hover_label", "回合日志")
	_body.name = "Feed"
	_body.mouse_filter = MOUSE_FILTER_STOP
	_body.mouse_force_pass_scroll_events = false
	_body.gui_input.connect(_scroll)
	_body.draw.connect(_draw_feed)
	mount(_body, DRAWER)
	_newer = _hit(_body, "Newer", Rect2(302, 5, 68, 34), _turn.bind(-1))
	_older = _hit(_body, "Older", Rect2(372, 5, 68, 34), _turn.bind(1))
	_newer.set_meta(&"hover_label", "更新事件")
	_older.set_meta(&"hover_label", "更早事件")
	for i in ROWS:
		var tip := _body.hint(Rect2(8, 44 + i * 44, DRAWER.size.x - 16, 44))
		tip.mouse_filter = MOUSE_FILTER_PASS
		_row_tips.append(tip)
	set_language(Locale.current())


## Optional adapter for the existing battle scene. Binding after its ready signal
## lets the battle validate each action before this observer sees its receipt.
func attach_to_battle(battle: Node) -> void:
	var surface := battle.get_node("Surface")
	if get_parent() == null:
		surface.add_child(self)
	elif get_parent() != surface:
		push_error("RoundTelemetry must be a child of the battle Surface.")
		return
	var inspector := battle.get("_inspector") as Control
	if is_instance_valid(inspector) and inspector.get_parent() == surface:
		surface.move_child(self, inspector.get_index())


func _ready() -> void:
	set_process(false)
	var host := get_parent().get_parent()
	if host and host.has_method("_collect_ui_occluders") and host.has_method("_sync_rail"):
		if host.is_node_ready():
			_bind(host)
		else:
			host.ready.connect(_bind.bind(host), CONNECT_ONE_SHOT)


func _bind(host: Node) -> void:
	_rail = host.get("_tactical_rail") as Control
	if not is_instance_valid(_rail):
		return
	_battle = host
	if "_telemetry_ui" in host:
		host.set("_telemetry_ui", self)
	_rail.connect("support_picked", _after_support)
	_rail.connect("equip_forged", _after_forge)
	var arena := host.get_node("Arena")
	_hud = arena.get("unit_hud") as Node
	_prior_occluders = _hud.get("ui_occluders")
	_hud.set("ui_occluders", _with_occluders)
	_round_no = int(host.get("_round"))
	set_process(true)
	_process(0.)


func _exit_tree() -> void:
	if is_instance_valid(_hud) and _hud.get("ui_occluders") == _with_occluders:
		_hud.set("ui_occluders", _prior_occluders)
	if is_instance_valid(_rail):
		_rail.disconnect("support_picked", _after_support)
		_rail.disconnect("equip_forged", _after_forge)
	_sim = null


func _with_occluders() -> Array[Rect2]:
	if _prior_occluders.is_valid() and _prior_occluders.get_object() == _battle \
			and _prior_occluders.get_argument_count() == 1:
		return _prior_occluders.call(self)
	var areas := get_occluder_rects()
	if _prior_occluders.is_valid():
		areas.append_array(_prior_occluders.call())
	return areas


func _after_support(_index: int) -> void:
	_sync_round()
	sync_state(_rail.get("_snapshot"))


static func _uses(cards: Array, id: String) -> int:
	var count := 0
	for card: Dictionary in cards:
		if card.id == id:
			count += int(card.get("uses", 1))
	return count


func _after_tactic(index: int, _target: int) -> void:
	_sync_round()
	var before: Array = _snapshot.get("tactics", [])
	var current: Dictionary = _rail.get("_snapshot")
	var after: Array = current.get("tactics", [])
	if index >= 0 and index < before.size() and not is_same(current, _snapshot):
		var id := str(before[index].id)
		if _uses(after, id) < _uses(before, id):
			record_tactic(id, _round_no)
	sync_state(current)


func _after_forge(index: int, target_id: String) -> void:
	_sync_round()
	var before: Array = _snapshot.get("armory", [])
	var current: Dictionary = _rail.get("_snapshot")
	var rack: Array = current.get("armory", [])
	if index >= 0 and index < mini(rack.size(), before.size()) and rack[index].id == target_id \
			and target_id in Equipment.FORGE_GRAPH.get(before[index].id, []):
		record_forge(target_id, _round_no)
	sync_state(current)


## Mirror only the total awarded by sc_support_effects.gd. Running the effect
## itself again would dispatch support events and change the live match.
static func _royalty_total(seat: Dictionary, systems: Object) -> int:
	var pool := int(seat.get("amarr_royalty", 0))
	if pool <= 0 or seat.get("no_royalty_distribution", false):
		return 0
	var recipients := 0
	var factions: Dictionary = {}
	for unit: Dictionary in seat.get("units", []):
		var faction := str(systems.call("_faction", unit))
		var mounted: Array = systems.call("_mounted", unit)
		if mounted.any(func(params: Dictionary) -> bool: return bool(params.get("no_royalty_share", false))):
			continue
		if not unit.get("star_origin", false) and faction != "艾玛":
			if not mounted.any(func(params: Dictionary) -> bool: return params.has("royalty")):
				continue
		recipients += 1
		factions[faction] = true
	if recipients == 0:
		return 0
	# Priority goes to the most equipped eligible ship. Its identity does not
	# affect the fleet total, only the existence of a qualifying recipient.
	var left := pool
	for support: Dictionary in seat.get("supports", []):
		var effect: Dictionary = support.get("effect", {})
		if effect.get("kind") == "royalty" and factions.has(effect.faction):
			left -= mini(int(effect.limit), left)
	# Equal shares with remainder assigned in board order, capped per ship.
	return pool - left + mini(left, recipients * (left >> 1))


func _settle_combat() -> void:
	if _sim and _sim.finished and _settled != _round_no:
		var alive := 0
		for ship: EveShip in _sim.ships:
			if ship.alive and ship.team == _sim.winner_team:
				alive += 1
		record_result(_sim.winner_team, int(_battle.get("_loss")), alive, _round_no)
		_settled = _round_no


func _sync_round() -> void:
	var current_round := int(_battle.get("_round"))
	if current_round != _round_no:
		# Skip clears the simulator immediately. Settle the retained simulation
		# before ingesting any events from the incoming preparation.
		_settle_combat()
		_sim = null
		_round_no = current_round


# Called at both battle boundaries so a same-frame skip is still journalled.
func observe_combat() -> void:
	if not is_instance_valid(_battle):
		return
	_sync_round()
	var current := _battle.get("_sim") as EveBattleSimulator
	if current and current != _sim:
		_sim = current
		# Elimination clears the hand before the next scene is constructed.
		# Keep only the high-water mark, including cards on non-visible pages.
		var hand: Array = _battle.get("_hand")
		for card: Dictionary in hand:
			reserve_peak = maxi(reserve_peak, int(card.get("level", 0)))
		# The rail snapshot omits star_origin and no_royalty_distribution.
		var seats: Array = _battle.get("_seats")
		if not seats.is_empty():
			record_royalty(_royalty_total(seats[0], _battle.get("_match")), _round_no)
	_observe_resonance()
	_settle_combat()
	if not current:
		_sim = null


func _observe_resonance() -> void:
	# The battle drains the keyword queue synchronously. Its short-lived ally
	# cues carry a stable per-emission ID even across repeated redraws.
	var bus := _battle.get("_trigger_fx") as Control
	var cues: Array = bus.get("_events")
	if cues.is_empty():
		_seen_fx.clear()
		return
	var active: Dictionary = {}
	for cue: Dictionary in cues:
		if not cue.harmonic or not is_instance_valid(cue.hull) or not is_instance_valid(cue.root):
			continue
		var source: EveShip = cue.hull.ship
		if not source or source.team != 0:
			continue
		var serial: int = cue.root.get_instance_id()
		active[serial] = true
		if not _seen_fx.has(serial):
			var tag := str(cue.title).trim_prefix("【").trim_suffix("】").trim_prefix("共振·")
			var detail := str(cue.detail)
			var delta := detail.to_int() if detail.ends_with(" Lv") else 0
			_add({"kind":"resonance", "tag":tag, "id":str(source.ship_key),
					"delta":delta}, _round_no)
	_seen_fx = active


func _process(_delta: float) -> void:
	if not is_instance_valid(_battle) or not is_instance_valid(_rail):
		set_process(false)
		return
	visible = _battle.get("_desk") == null
	observe_combat()
	var current: Dictionary = _rail.get("_snapshot")
	if not is_same(current, _snapshot):
		sync_state(current)
	var offer := _rail.get_node_or_null("Offer0") as Control
	var compact := is_instance_valid(offer) and offer.is_visible_in_tree()
	if compact != _compact:
		_compact = compact
		_offset = 0
		_refresh()


func _hit(parent: Control, id: String, rect: Rect2, action: Callable) -> Button:
	var hit := Button.new()
	hit.name = id
	hit.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for state: String in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
		hit.add_theme_stylebox_override(state, empty)
	hit.pressed.connect(action)
	hit.mouse_entered.connect(parent.queue_redraw)
	hit.mouse_exited.connect(parent.queue_redraw)
	hit.focus_entered.connect(parent.queue_redraw)
	hit.focus_exited.connect(parent.queue_redraw)
	hit.position = rect.position
	hit.size = rect.size
	parent.add_child(hit)
	return hit


func _term(key: String) -> String:
	return Catalog.ui_term("log_" + key, language)


func set_language(lang: String) -> void:
	language = "en_US" if lang.begins_with("en") else "zh_CN"
	_pill.accessibility_name = _term("title")
	_newer.accessibility_name = _term("newer")
	_older.accessibility_name = _term("older")
	_refresh()


func toggle() -> void:
	set_expanded(not expanded)


func set_expanded(open: bool) -> void:
	expanded = open
	_offset = 0
	_refresh()


func clear_log() -> void:
	entries.clear()
	_offset = 0
	_refresh()


func _page_size() -> int:
	return 3 if _compact else ROWS


func _turn(direction: int) -> void:
	_offset = clampi(_offset + direction * _page_size(), 0, maxi(0, entries.size() - 1))
	_refresh()


func _scroll(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and not _newer.disabled:
			_turn(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and not _older.disabled:
			_turn(1)


func _refresh() -> void:
	_body.visible = expanded
	_newer.disabled = _offset == 0
	_older.disabled = _offset + _page_size() >= entries.size()
	# Keep the shop, support offers and command deck accessible at all times.
	var count := clampi(entries.size() - _offset, 1, _page_size())
	_body.size.y = 50. + count * 44.
	_body.position.y = DRAWER.end.y - _body.size.y
	# Localized event details are available to assistive technology.
	for i in _row_tips.size():
		var tip := _row_tips[i]
		tip.visible = i < _page_size() and _offset + i < entries.size()
		if tip.visible:
			tip.accessibility_name = entry_text(entries[_offset + i])
	_body.queue_redraw()
	queue_redraw()


func get_occluder_rects() -> Array[Rect2]:
	var areas: Array[Rect2] = []
	if is_visible_in_tree():
		areas.append(get_global_transform_with_canvas() * PILL)
		if expanded:
			areas.append(_body.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _body.size))
	return areas


func _add(item: Dictionary, round_no: int) -> void:
	item.round = round_no
	entries.push_front(item)
	if entries.size() > LIMIT:
		entries.pop_back()
	if _offset > 0:
		_offset = mini(_offset + 1, entries.size() - 1)
	_refresh()


func record_forge(target_id: String, round_no: int) -> void:
	_add({"kind":"forge", "id":target_id}, round_no)


func record_tactic(id: String, round_no: int) -> void:
	_add({"kind":"tactic_cast", "id":Catalog.tactic_id(id)}, round_no)


func record_royalty(levels: int, round_no: int) -> void:
	if levels > 0:
		_add({"kind":"royalty", "levels":levels}, round_no)


func record_result(winner: int, damage: int, survivors: int, round_no: int) -> void:
	var result := "draw"
	if winner == 0:
		result = "close_win" if survivors == 1 else "win"
	elif winner == 1:
		result = "loss"
	var dealt := 0 if winner < 0 else (damage if winner == 0 else -damage)
	_add({"kind":"battle_result", "result":result, "damage":dealt}, round_no)


## Accept keyword engine batches or standalone forge / support / result receipts.
## Royalty events grant levels per recipient. Display their actual combined grant.
func ingest_events(events: Array, units: Array = [], round_no: int = 1) -> void:
	var grant := 0
	for event: Dictionary in events:
		if int(event.get("seat", 0)) != 0 or not event.get("ok", true):
			continue
		var kind := str(event.get("kind", ""))
		if kind == "royalty":
			if event.get("temp", not event.has("pool")):
				grant += int(event.get("delta_level", 0))
			continue
		if grant > 0:
			record_royalty(grant, round_no)
			grant = 0
		var id := str(event.get("id", ""))
		match kind:
			"t2_upgrade", "resonance":
				var index := int(event.get("unit_index", -1))
				if index >= 0 and index < units.size():
					id = str(units[index].get("id", ""))
				id = str(event.get("ship_id", id))
				var tag := str(event.get("tag", ""))
				_add({"kind":kind, "id":id, "tag":tag, "delta":int(event.get("delta_level", 0)),
						"name":str(event.get("t2_name", ""))}, round_no)
			"forge":
				record_forge(str(event.get("target_id", id)), round_no)
			"support":
				_add({"kind":kind, "id":id}, round_no)
			"tactic_cast":
				record_tactic(str(event.get("tactic_id", id)), round_no)
			"battle_result":
				record_result(int(event.winner), int(event.damage), int(event.survivors), round_no)
	record_royalty(grant, round_no)


## Independent snapshot input for previews or consumers without a battle scene.
func sync_state(snapshot: Dictionary) -> void:
	if snapshot.has("language"):
		set_language(str(snapshot.language))
	_round_no = int(snapshot.get("round", _round_no))
	for support: Dictionary in snapshot.get("supports", []):
		var id := str(support.id)
		if not _supports.has(id):
			_supports[id] = true
			var effect: Dictionary = support.get("effect", {})
			_add({"kind":"support", "id":id}, int(effect.get("acquired_round", _round_no)))
	for unit: Dictionary in snapshot.get("deployed_units", []):
		var id := str(unit.id)
		if unit.get("t2", false) and not _upgraded.has(id):
			_upgraded[id] = true
			ingest_events([{"kind":"t2_upgrade", "ship_id":id}], [], _round_no)
	_snapshot = snapshot


func entry_text(entry: Dictionary) -> String:
	var sep := ": " if language == "en_US" else "："
	var id := str(entry.get("id", ""))
	match entry.kind:
		"t2_upgrade":
			if entry.tag == "REFIT":
				return _term("refit") + sep + Catalog.ship_name(id, false, language) + " +40 Lv"
			var ship := Catalog.ship_name(id, true, language) if not id.is_empty() else str(entry.name)
			return _term("t2") + sep + ship
		"royalty":
			var label := _term("royalty")
			if language == "zh_CN":
				return "【%s】" % label + (_term("distribute") % entry.levels)
			return label + " " + (_term("distribute") % entry.levels)
		"forge":
			var item := Equipment.find(id)
			var grade := " II" if item.get("quality") == 2 else ""
			return _term("forge") + sep + Catalog.equip_name(id, language) + grade
		"support":
			return _term("support") + sep + Catalog.support_name(id, language)
		"tactic_cast":
			return _term("tactic") + sep + Catalog.tactic_name(id, language)
		"battle_result":
			var points := " %+d" % entry.damage if entry.damage else ""
			return _term("battle") + sep + _term(entry.result) + points
		"resonance":
			var delta := " %+d Lv" % entry.delta if entry.delta else ""
			var source := Catalog.ship_name(id, false, language) + sep if not id.is_empty() else ""
			return source + Catalog.keyword_label(entry.tag, language) + delta
	return ""


func _draw() -> void:
	var hot := expanded or _pill.is_hovered() or _pill.has_focus()
	var x := PILL.position.x
	var y := PILL.get_center().y
	var w := PILL.size.x
	var bot := PILL.end.y - 3.5
	if hot:
		draw_rect(Rect2(x + 8., PILL.position.y + 3., w - 16., PILL.size.y - 7.), Color(FASCIA, .46))
	var rule_col := Color(SILVER, .44 if hot else .20)
	draw_line(Vector2(x + 12., bot), Vector2(x + w - 12., bot), rule_col, 1.0, false)
	draw_line(Vector2(x + 12.5, bot - 4.), Vector2(x + 12.5, bot), rule_col, 1.0, false)
	draw_line(Vector2(x + w - 12.5, bot - 4.), Vector2(x + w - 12.5, bot), rule_col, 1.0, false)
	draw_line(Vector2(x + 12., bot), Vector2(x + (48. if hot else 32.), bot), Color(ACCENT, .92 if hot else .68), 2.0, false)
	SC_ICONS.draw_t2(self, Rect2(x + 30., y - 14., 26., 26.), &"protocol")
	txt(x + 62., y - 1., 62., "%02d" % entries.size(), 16, ACCENT if hot else SILVER, true, CENTER)
	SC_ICONS.draw_t3(self, Rect2(x + 140., y - 10., 18., 18.), &"arrow_up" if expanded else &"arrow_down", SILVER)


func _draw_event(row: Dictionary, y: float) -> void:
	var art: Texture2D
	var id := str(row.get("id", ""))
	var stat: StringName = &""
	var value := ""
	var ink := TEXT
	var badge := Rect2(108, y - 14., 28, 28)
	var small := badge.grow(-4.)
	var subject := Rect2(170, y - 18., 36, 36)
	match row.kind:
		"t2_upgrade", "resonance":
			var upgrade: bool = row.kind == "t2_upgrade"
			SC_ICONS.draw_t3(_body, small, &"t2_evo" if upgrade else &"skill", ACCENT)
			if not id.is_empty() and EveShipArt.portrait(StringName(id)):
				_body.portrait(StringName(id), subject)
			else:
				SC_ICONS.draw_t2(_body, subject.grow(-4.), &"fleet")
			var levels := 40 if upgrade and row.tag == "REFIT" else int(row.delta)
			if levels != 0:
				stat = &"level"
				value = "%+d" % levels
		"royalty":
			SC_ICONS.draw_t2(_body, badge, &"protocol")
			SC_ICONS.draw_t2(_body, subject.grow(-4.), &"fleet")
			stat = &"temp_level"
			value = "+%d" % row.levels
			ink = AMBER
		"forge":
			SC_ICONS.draw_t3(_body, small, &"merge", ACCENT)
			var item := Equipment.find(id)
			art = Hardware.equip_texture(item)
			stat = &"equip_slot"
			if item.has("quality"):
				value = str(item.quality)
		"support":
			SC_ICONS.draw_t2(_body, badge, &"support")
			var card := Supports.find(id)
			art = Hardware.support_texture(card)
			if card.has("quality"):
				stat = &"level"
				value = str(card.quality)
				ink = AMBER if card.quality == 3 else TEXT
		"tactic_cast":
			SC_ICONS.draw_t2(_body, badge, &"hand")
			art = Hardware.tactic_texture({"id":id, "name":id})
			stat = &"used"
		"battle_result":
			var outcome := &"victory"
			if row.result == "draw":
				outcome = &"draw"
			elif row.result == "loss":
				outcome = &"defeat"
			SC_ICONS.draw_t2(_body, badge, &"engage")
			SC_ICONS.draw_t2(_body, subject.grow(-2.), outcome)
			if row.result == "close_win":
				SC_ICONS.draw_t3(_body, Rect2(234, y - 9., 18, 18), &"alive", ACCENT)
				_body.txt(258, y, 24, "1", 14, TEXT, true)
			stat = &"damage"
			value = "%+d" % row.damage if row.damage else "0"
			ink = RED if row.damage < 0 else (ACCENT if row.damage > 0 else DIM)
	if art:
		_body.draw_texture_rect(Hardware.display_texture(art), subject, false)
	if not stat.is_empty():
		SC_ICONS.draw_t3(_body, Rect2(334, y - 10., 20, 20), stat, ink)
	if not value.is_empty():
		_body.txt(362, y, 66, value, 16, ink, true, RIGHT)


func _draw_feed() -> void:
	var area := Rect2(Vector2.ZERO, _body.size)
	HUD.draw_hud_plate(_body, area, Color(GLASS, .92), Color(SILVER, .32))
	var header := chamfer_path(Rect2(1, 1, area.size.x - 2, 42), HUD.HUD_CUT)
	_body.draw_colored_polygon(header, Color(FASCIA, .9))
	_body.line(1, 43, area.size.x - 2, Color(SILVER, .22))
	_body.line(HUD.HUD_CUT, 0, 36, ACCENT)
	SC_ICONS.draw_t2(_body, Rect2(16, 8, 28, 28), &"protocol")
	var last := mini(_offset + _page_size(), entries.size())
	if entries.is_empty():
		SC_ICONS.draw_t3(_body, Rect2(214, 56, 20, 20), &"empty_slot", DIM)
	else:
		_body.txt(204, 22, 88, "%02d–%02d / %02d" % [_offset+1, last, entries.size()], 12, DIM, false, RIGHT)
	for hit: Button in [_newer, _older]:
		var hot := not hit.disabled and (hit.is_hovered() or hit.has_focus())
		if hot:
			HUD.draw_hud_plate(_body, hit.get_rect(), Color(ACCENT, .08), Color(SILVER, .28))
		var arrow := &"arrow_up" if hit == _newer else &"arrow_down"
		var ink := Color(DIM, .4) if hit.disabled else (TEXT if hot else ACCENT)
		SC_ICONS.draw_t3(_body, Rect2(hit.get_rect().get_center() - Vector2(10, 10), Vector2(20, 20)), arrow, ink)
	for index in range(_offset, last):
		var row := entries[index]
		var y := 66. + (index - _offset) * 44.
		if index != _offset:
			_body.line(94, y - 22., area.size.x - 110., Color(SILVER, .16))
		var marker := ACCENT if index == 0 else DIM
		SC_ICONS.draw_t2(_body, Rect2(16, y - 12., 24, 24), &"round", marker)
		_body.txt(44, y, 38, "%02d" % row.round, 14, marker, true, CENTER)
		_draw_event(row, y)
