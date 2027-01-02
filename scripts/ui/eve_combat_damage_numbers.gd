extends Node2D

## One draw list in UnitOverlay. Inherit the HUD's pixel scale and reuse its
## projected silhouettes, including when Star Chess owns the orbit camera.
const UnitHud := preload("res://scripts/ui/eve_combat_unit_hud.gd")
const BASE_FONT := preload("res://assets/fonts/NotoSansSC-Bold.ttf")
const SHIELD := Color("74D8FF")
const ARMOR := Color("F2C864")
const ENEMY_SHIELD := Color("C98CE8")
const ENEMY_ARMOR := Color("E06C75")
const REPAIR := Color("58DCA8")
const INK := Color("030913")
const MERGE_WINDOW := .30
const IMPACT_DELAY := .130
const SMALL_HIT_LIFE := .28
const DIAMOND_WIDTH := 10.
const CLASS_BAR_LEAD := 5.
static var FONT: FontVariation = _make_telemetry_font()


static func _make_telemetry_font() -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = BASE_FONT
	fv.opentype_features = {"tnum": 1, "kern": 0}
	fv.spacing_glyph = 0
	Floater._font = fv
	return fv


class Floater:
	static var _font: FontVariation
	var target_id: int
	var world: Vector3
	var source: Vector3
	var normal := Vector2.UP
	var text: String
	var color: Color
	var size: int
	var crit: bool
	var big_skill: bool
	var skill := false
	var amount: int
	var born: float
	var age: float
	var life: float
	var nudge: Vector2
	var box: Rect2
	var pixels: int
	var extent: Vector2

	func font_size() -> int:
		# Fixed type metrics keep a growing sum in the same lane.
		return size

	func measure() -> void:
		var fs := font_size()
		if pixels == fs: return
		pixels = fs
		var width := ceilf(_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var lead := DIAMOND_WIDTH if crit else (CLASS_BAR_LEAD if size > 10 else 0.)
		extent = Vector2(width + lead + 8., fs + 6.)

	func opacity() -> float:
		if age < 0.: return 0.
		var peak := .52 if size <= 10 else (.72 if crit or big_skill else .64)
		var fade_start := life * (.28 if size <= 10 else .48)
		return peak * (1. - smoothstep(fade_start, life, age))

	func offset(pixel_scale := 1.) -> Vector2:
		var t := clampf(age / maxf(life, .001), 0., 1.)
		var snap := 1. - exp(-maxf(0., age) * 16.)
		var separation := (48. if crit or big_skill else 42.) / pixel_scale
		return normal * (separation + 7. * snap + 5. * t) + Vector2.UP * (5. * snap + 7. * t)


## Logistics and passive recharge have no signal. HP + cumulative damage
## recovers even a repair immediately hit in the same tick. Include temporary
## pools while they absorb damage and retire their unused balance on expiry.
class Recovery:
	var ship: EveShip
	var expected: float
	var pools: Array[Dictionary] = []

	func _init(unit: EveShip) -> void:
		ship = unit
		expected = balance()
		for pool in ship.skill_barriers:
			pools.append(pool)
			expected += pool.left

	func balance() -> float:
		# A max HP upgrade also raises HP and isn't a repair.
		return ship.total_hp() - ship.total_max_hp() + ship.damage_taken

	func sample() -> float:
		var total := balance()
		for i in range(pools.size() - 1, -1, -1):
			var pool := pools[i]
			if pool in ship.skill_barriers:
				total += pool.left
			else:
				expected -= pool.left
				pools.remove_at(i)
		var gain := total - expected
		expected = total
		return gain if gain > .000001 else 0.


@onready var _hud: UnitHud = get_parent()
var active: Array[Floater] = []
var _free: Array[Floater] = []
var _candidates: Array[Floater] = []
var _recovery: Dictionary[int, Recovery] = {}
var _ticks: Dictionary[Vector2i, Dictionary] = {}
var _hits: Dictionary[int, Dictionary] = {}
var _occupied: Array[Rect2] = []
var _sim: EveBattleSimulator
var _last_tick := 0
var local_team := 0


func bind_combat(sim: EveBattleSimulator, p_local_team := 0) -> void:
	clear()
	local_team = p_local_team
	_sim = sim
	sim.attack_resolved.connect(on_attack)
	sim.skill_event.connect(on_skill)
	sim.battle_reset.connect(reset)
	sync_combat(sim)


func reset() -> void:
	_free.append_array(active)
	active.clear()
	_last_tick = 0
	_candidates.clear()
	_recovery.clear()
	_ticks.clear()
	_hits.clear()
	queue_redraw()


func clear() -> void:
	if _sim:
		_sim.attack_resolved.disconnect(on_attack)
		_sim.skill_event.disconnect(on_skill)
		_sim.battle_reset.disconnect(reset)
		_sim = null
	reset()


func sync_combat(sim: EveBattleSimulator) -> void:
	if sim != _sim: return
	# run_seconds() can resolve an entire battle without a presentation frame.
	# Only in that case catch up to the simulation before laying out the HUD.
	if sim.tick - _last_tick > EveBattleSimulator.MAX_TICKS_PER_STEP:
		for p in active:
			p.age = maxf(p.age, sim.elapsed - p.born - (0. if p.color == REPAIR else IMPACT_DELAY))
		advance(0.)
	_last_tick = sim.tick
	for ship in sim.ships:
		if not _recovery.has(ship.id):
			_recovery[ship.id] = Recovery.new(ship)
		var gain := _recovery[ship.id].sample()
		if gain > 0.:
			_record(ship.id, ship.body.position, gain, REPAIR)
	for key: Vector2i in _ticks.keys():
		var state := _recovery.get(key.x) as Recovery
		if sim.finished or not state or not state.ship.alive or sim.elapsed >= _ticks[key].until:
			_flush(key)


func _damage_tint(target_id: int, layer: StringName) -> Color:
	var state := _recovery.get(target_id) as Recovery
	var incoming := state != null and state.ship.team == local_team
	if incoming:
		return ENEMY_SHIELD if layer == &"shield" else ENEMY_ARMOR
	return SHIELD if layer == &"shield" else ARMOR


func on_attack(e: Dictionary) -> void:
	if not e.hit or e.damage <= 0.: return
	var id: int = e.target_id
	var crit: bool = e.quality == EveCombatCore.HitQuality.WRECKING
	var skill: bool = e.get("skill_serial", 0) != 0
	var tint := _damage_tint(id, e.layer)
	# Damage owns one fixed window per target, independent of layer,
	# weapon or magnitude. Never restart the first contact's reveal clock.
	var hit: Dictionary = _hits.get(id, {})
	if hit.is_empty() or _sim.elapsed > hit.until + .000001:
		hit = {"amount": 0., "until": _sim.elapsed + MERGE_WINDOW, "label": null, "skill": false, "crit": false}
		_hits[id] = hit
	hit.amount += e.damage
	hit.skill = hit.skill or skill
	hit.crit = hit.crit or crit
	if hit.amount < 1. - .000001: return
	var p: Floater = hit.label
	if not p:
		p = _spawn(id, e.to, tint)
		p.source = e.get("from", e.to) / EveShipVisual.METERS_PER_UNIT
		hit.label = p
	p.color = tint
	p.crit = hit.crit
	p.skill = hit.skill
	var state := _recovery.get(id) as Recovery
	p.big_skill = p.skill and state != null and hit.amount >= maxf(20., state.ship.total_max_hp() * .20)
	_format(p, roundi(hit.amount))


func on_skill(e: Dictionary) -> void:
	if e.kind not in ["repair", "barrier"] or e.amount <= 0.: return
	var state := _recovery.get(e.target_id) as Recovery
	if state:
		state.expected += e.amount
		if e.kind == "barrier" and not state.ship.skill_barriers.is_empty():
			state.pools.append(state.ship.skill_barriers.back())
	_record(e.target_id, e.to, e.amount, REPAIR)


## Repairs keep their own recharge bucket and never cancel damage.
func _record(id: int, meters: Vector3, amount: float, tint: Color) -> void:
	var key := Vector2i(id, int(tint == REPAIR))
	if _ticks.has(key) and _sim.elapsed >= _ticks[key].until:
		_flush(key)
	if not _ticks.has(key):
		_ticks[key] = {"until":_sim.elapsed + MERGE_WINDOW, "amount":0., "tint":tint}
	_ticks[key].amount += amount
	_ticks[key].meters = meters


func _flush(key: Vector2i) -> void:
	var tick := _ticks[key]
	_ticks.erase(key)
	# Don't replay stale windows after a fast-forward, or round dust up to 1.
	if tick.amount >= 1. - .000001 and _sim.elapsed - tick.until < SMALL_HIT_LIFE:
		_format(_spawn(key.x, tick.meters, tick.tint), roundi(tick.amount))


func _spawn(id: int, meters: Vector3, tint: Color) -> Floater:
	var p: Floater = Floater.new() if _free.is_empty() else _free.pop_back()
	p.target_id = id
	p.world = meters / EveShipVisual.METERS_PER_UNIT
	p.source = p.world
	p.normal = Vector2.UP
	p.color = tint
	p.crit = false
	p.big_skill = false
	p.skill = false
	p.born = _sim.elapsed
	p.age = 0. if tint == REPAIR else -IMPACT_DELAY
	p.nudge = Vector2.ZERO
	p.box = Rect2()
	active.append(p)
	return p


func _format(p: Floater, amount: int) -> void:
	p.amount = amount
	p.text = ("+" if p.color == REPAIR else "") + str(amount)
	p.pixels = 0 # The sum can gain digits without changing font size.
	if amount < 10:
		p.size = 9
		p.life = SMALL_HIT_LIFE
	elif p.crit or p.big_skill:
		p.size = 13 if p.crit else 12
		p.life = .54 if p.crit else .48
	else:
		p.size = 11
		p.life = .40


## Both consumers pass an already scaled, pausable delta here. They continue
## to advance feedback after the last simulation tick, including lethal hits.
func advance(delta: float) -> void:
	for i in range(active.size() - 1, -1, -1):
		var p := active[i]
		p.age += delta
		if p.age >= p.life:
			if _hits.has(p.target_id) and _hits[p.target_id].label == p:
				_hits.erase(p.target_id)
			_free.append(p)
			active.remove_at(i)
			if active.is_empty(): queue_redraw()


func _process(_delta: float) -> void:
	# Camera motion can continue during pause. Only reproject, never age here.
	if not active.is_empty(): queue_redraw()


func _clear_of_fire(box: Rect2, start: Vector2, end: Vector2) -> bool:
	var margin := box.grow(16. / _hud.scale.x)
	return not UnitHud.crosses(margin, start, end) and not _hud.crosses_beam(margin)


func _damage_slot(p: Floater, ideal: Rect2, bounds: Rect2, start: Vector2, end: Vector2) -> Rect2:
	# Keep a clear lane, but always search from the hull if it gets blocked.
	# Accumulating nudges during a camera orbit can detach text from its ship.
	if p.nudge != Vector2.ZERO:
		var previous := Rect2(ideal.position + p.nudge, ideal.size)
		if bounds.encloses(previous) and _clear_of_fire(previous, start, end) and not _occupied.any(previous.intersects):
			return previous
	var best := UnitHud.place(ideal, _occupied, bounds)
	if bounds.encloses(best) and best.position.distance_to(ideal.position) <= 55. \
			and _clear_of_fire(best, start, end) and not _occupied.any(best.intersects):
		return best
	# Interval packing can push a label back over its shot. Search nearby
	# outward lanes first, then the opposite bank near a viewport edge.
	var tangent := p.normal.orthogonal()
	for side: float in [1., -1.]:
		for step in 5:
			var base := ideal.get_center() + p.normal * (step * 15.)
			if side < 0.:
				base -= p.normal * (2. * (base - end).dot(p.normal))
			for along: float in [0., -24., 24., -48., 48.]:
				var box := Rect2((base + tangent * along - p.extent * .5).round(), p.extent)
				if bounds.encloses(box) and _clear_of_fire(box, start, end) and not _occupied.any(box.intersects):
					return box
	return Rect2()


static func _more_significant(a: Floater, b: Floater) -> bool:
	# Resolve equal totals deterministically across pause and replay.
	if (a.color == REPAIR) != (b.color == REPAIR): return b.color == REPAIR
	if a.amount != b.amount: return a.amount > b.amount
	if a.crit != b.crit: return a.crit
	if a.born != b.born: return a.born > b.born
	return a.target_id < b.target_id


func project() -> void:
	var view := get_viewport_rect().size / _hud.scale
	var top := _hud.top_margin / _hud.scale.y
	var bounds := Rect2(Vector2(4, top), view - Vector2(8, top + 4))
	_occupied.assign(_hud.number_exclusions)
	_candidates.clear()
	var limit := _hud.damage_number_limit()
	for p in active:
		p.box = Rect2()
		if p.opacity() <= .025: continue
		if limit == 2 and p.amount < 10 and not p.crit: continue
		_candidates.append(p)
	_candidates.sort_custom(_more_significant)
	var shown := {}
	for p in _candidates:
		if shown.size() >= limit: break
		if shown.has(p.target_id): continue
		var center: Vector2
		if _hud.rows.has(p.target_id):
			center = _hud.rows[p.target_id].center
		else:
			# The killing blow can outlive the visual. Keep its world anchor.
			if _hud.camera.is_position_behind(p.world): continue
			center = _hud.camera.unproject_position(p.world) / _hud.scale
			if not bounds.has_point(center): continue
		var shot := Vector2.ZERO
		if p.color != REPAIR and not _hud.camera.is_position_behind(p.source) and not _hud.camera.is_position_behind(p.world):
			shot = (_hud.camera.unproject_position(p.world) - _hud.camera.unproject_position(p.source)) / _hud.scale
			if shot.length_squared() > .01:
				p.normal = shot.orthogonal().normalized()
				if p.normal.y > 0.: p.normal = -p.normal
		p.measure()
		var lift := 0.
		if _hud.rows.has(p.target_id):
			var hull: Rect2 = _hud.rows[p.target_id].hull
			lift = p.normal.abs().dot(hull.size) * .5
		var origin := (center + p.normal * lift + p.offset(_hud.scale.x) - p.extent * .5).round()
		var ideal := Rect2(origin, p.extent)
		p.box = _damage_slot(p, ideal, bounds, center - shot, center)
		if not p.box.has_area(): continue
		shown[p.target_id] = true
		# Preserve the adjustment when a neighbor expires. Each number keeps
		# rising along its arc instead of snapping back into the vacated gap.
		p.nudge = p.box.position - origin
		_occupied.append(p.box.grow(6.))


func _text(pos: Vector2, text: String, size: int, tint: Color, etch: Color, outline: Color) -> void:
	draw_string_outline(FONT, pos + Vector2.DOWN, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 1, outline)
	draw_string(FONT, pos + Vector2.DOWN, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, etch)
	draw_string(FONT, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, tint)


func _draw() -> void:
	if active.is_empty() or not is_instance_valid(_hud) or not is_instance_valid(_hud.camera): return
	project()
	for p in active:
		if not p.box.has_area(): continue
		var alpha := p.opacity()
		if alpha <= .005: continue
		var fs := p.pixels
		var cy := roundf(p.box.get_center().y)
		var at := Vector2(p.box.position.x + 4., cy)
		var etch := Color(INK, clampf(alpha * .92, 0., .95))
		var outline := Color(INK, clampf(alpha * .80, 0., .86))
		var tint := p.color.lerp(Color("acb9c4"), .22)
		if p.crit:
			var center := at + Vector2(3., 0.)
			draw_polyline(PackedVector2Array([center + Vector2.UP * 3., center + Vector2.RIGHT * 3.,
					center + Vector2.DOWN * 3., center + Vector2.LEFT * 3., center + Vector2.UP * 3.]),
					Color(tint, alpha), 1.)
			at.x += DIAMOND_WIDTH
		elif p.size > 10:
			draw_rect(Rect2(at.x, cy - 3., 1., 6.), Color(tint, alpha * .74))
			at.x += CLASS_BAR_LEAD
		_text((at + Vector2(0., roundf(fs * .37))).round(), p.text, fs, Color(tint, alpha), etch, outline)
