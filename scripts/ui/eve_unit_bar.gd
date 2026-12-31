extends RefCounted

const Stats := preload("res://scripts/data/eve_skill_preview_stats.gd")
const Level := preload("res://scripts/ui/eve_level_badge.gd")
const WIDTH := 112
const HEIGHT := 11
const BADGE_HEIGHT := 14
const HP_HEIGHT := 6
const CAPS := [0, 4, 4]
const HULLS := [Color("d2ad74"), Color("c45462")]
const FRACTURE_STATIONS := [6, 13, 21, 29, 36, 44, 52, 59, 67, 75, 83, 91, 99]
const CRACK_SPINE_Y := [1.4, 4.6, 2.5, 4.8, 1.3, 3.6]
const ARMORS := [Color("24cb89"), Color("ed4854")]
const SHIELDS := [Color("45cdf6"), Color("ac71fa")]
const TROUGHS := [Color("183344"), Color("482435")]
const MINOR_TICK := Color("06101a", 0.29)
const MAJOR_TICK := Color("06101a", 0.52)
const ENERGY := Color("82bacd")
const MINT := Color("a1ffce")
const GOLD := Color("e4b975")
const CHAMPAGNE := Color("ffedbd")
const TEAMS := [Color("67bbed"), Color("e46a74")]
const INK := Color("080f18ed")
const TEXT := Color("c7d9d9")

var hull_trail := 0.0
var hull_hit_age := 10.0
var _last_hull := -1.0
var _intact := 0
var trail := 0.0
var hit_age := 10.0
var break_age := 10.0
var heal_age := 10.0
var full_age := 10.0
var cast_age := 10.0
var interrupt_age := 10.0
var _charged := false
var _anchor := Vector2.INF
var _last_hp := -1.0
var _last_shield := 0.0
var _fill := 0.0
var _shield_start := 0
var _break_start := 0
var _break_width := 0
var _tick_total := -1.0
var _width := WIDTH
var _marks := []


static func rail_width(ship: EveShip, compact: bool) -> int:
	if not ship.has_meta(Level.META): return WIDTH
	var base := 54 if compact else 72
	return base + (12 if ship.star >= 2 else 0)


static func dimensions(state: Dictionary) -> Vector2:
	return Vector2(state.width + 2 + CAPS[state.stars-1]*2, HEIGHT)


## Fill is contiguous. A point of repaired armor or shield takes exactly
## the same space. Temporary pools extend capacity only while they exist.
static func layout(ship: EveShip, now: float, width := WIDTH, level_override := -1) -> Dictionary:
	var armor := maxf(0, ship.hp.armor)
	var shield := maxf(0, ship.hp.shield)
	var bonus_a := 0.0
	var bonus_s := 0.0
	for pool in ship.skill_barriers:
		if pool.left <= 0 or pool.until <= now: continue
		if pool.layer == &"armor": bonus_a += pool.left
		if pool.layer == &"shield": bonus_s += pool.left
	var total := maxf(1, ship.max_hp.armor + ship.max_hp.shield + bonus_a + bonus_s)
	armor += bonus_a
	shield += bonus_s
	var min_a := 3 if armor > 0 else 0
	var min_s := 3 if shield > 0 else 0
	var end := clampi(roundi(width * (armor + shield) / total), min_a + min_s, width)
	var split := clampi(roundi(width * armor / total), min_a, end - min_s)
	var a_edge := clampi(roundi(width*bonus_a/total), 2, split) if bonus_a > 0 else 0
	var s_edge := clampi(roundi(width*bonus_s/total), 2, end - split) if bonus_s > 0 else 0
	var cap := ship.skill_cap
	var maximum := ship.skill_cap_max
	if maximum <= 0:
		var stats := Stats.get_stats(ship.ship_key)
		cap = stats.get("cap_init", 0)
		maximum = stats.get("cap_max", 0)
	# Campaign hulls only carry a star rank. Star Chess keeps the uncapped level.
	var level := maxi(1, level_override if level_override > 0 else int(ship.get_meta(Level.META, ship.star)))
	var state := {"armor":split, "shield":end - split, "armor_edge":a_edge, "shield_edge":s_edge,
			"width":width, "cell":24 + maxi(0, str(level).length()-2)*8, "level":level,
			"end":end, "total":total, "cap":clampf(cap / maxf(1,maximum), 0, 1),
			"team":TEAMS[ship.team], "stars":clampi(ship.star, 1, 3)}
	if ship.has_meta(&"sc_v21"):
		var max_hull := maxf(1.0, float(ship.max_hp.get(&"hull", 1.0)))
		var cur_hull := clampf(float(ship.hp.get(&"hull", max_hull)), 0.0, max_hull)
		var hull_ratio := cur_hull / max_hull
		var intact_end := width if cur_hull >= max_hull - 0.01 else clampi(roundi(width * hull_ratio), 2 if cur_hull > 0.0 else 0, width - 2)
		state.hull_ratio = hull_ratio
		state.intact_end = intact_end
		state.fracture_px = width - intact_end
	return state


## Base fleets have ~60–600 HP. Move to coarser real units as star
## multipliers grow, keeping tick spacing at least five logical pixels.
static func ticks(total: float, width := WIDTH) -> Array:
	var minor := 50
	var major := 250
	if total > 1000:
		minor = 100
		major = 500
	if total > 2000:
		minor = 500
		major = 5000
	while total > minor*clampi(floori(width/5.), 1, 20):
		minor *= 2
		major = minor * 5
	var out := []
	for hp in range(minor, ceili(total), minor):
		var x := roundi(width*hp/total)
		if x < width:
			out.append({"hp":hp, "x":x, "bold":hp % major == 0})
	return out


## Filter in HUD pixels before rounding and collision placement. Fast pans,
## deployment and cuts track immediately, with at most three pixels of lag.
func stabilize(target: Vector2, delta: float) -> Vector2:
	if not _anchor.is_finite() or _anchor.distance_squared_to(target) > 64.:
		_anchor = target
	else:
		var drift := target - _anchor
		if drift.length_squared() > 1.:
			_anchor = target - (drift * exp(-delta * 24.)).limit_length(3.)
	return _anchor.round()


func sample(ship: EveShip, now: float, width := WIDTH, level_override := -1) -> Dictionary:
	var state := layout(ship, now, width, level_override)
	if _width != width:
		_width = width
		_tick_total = -1.
		_break_width = 0
		trail = state.end
		hull_trail = state.get("intact_end", 0)
		_last_shield = 0.
	# Barrier hits also arrive via on_attack(). Sampling only base HP here
	# avoids treating a timed barrier expiration as a hit or shield break.
	if state.has("intact_end"):
		var cur_hull: float = state.hull_ratio * maxf(1., ship.max_hp.get(&"hull", 1.))
		if _last_hull >= 0. and cur_hull < _last_hull:
			hull_hit_age = 0.
		_last_hull = cur_hull
		_intact = state.intact_end
		hull_trail = maxf(hull_trail, _intact) if hull_hit_age <= 1. else float(_intact)
	var def_hp: float = ship.hp.armor + ship.hp.shield
	if _last_hp >= 0 and def_hp < _last_hp:
		hit_age = 0.0
	# Passive recharge has no event. Let each pulse finish before retriggering.
	if _last_hp >= 0 and def_hp > _last_hp and state.end > _fill and heal_age >= .65:
		heal_age = 0.
	if state.cap >= 1. and not _charged and ship.skill_cap_max > 0.:
		full_age = 0.
	_charged = state.cap >= 1.
	if _last_shield > 0 and ship.hp.shield <= 0:
		shatter()
	_last_hp = def_hp
	_last_shield = ship.hp.shield
	_shield_start = state.armor
	_fill = state.end
	trail = maxf(trail, _fill) if hit_age <= 1.0 else _fill
	return state


func discharge() -> void:
	# The simulator can reach full and spend the reserve between two samples.
	if not _charged:
		full_age = 0.
	_charged = false
	cast_age = 0.
	interrupt_age = 10.


func interrupt() -> void:
	full_age = 10.
	cast_age = 10.
	interrupt_age = 0.


func shatter() -> void:
	_break_start = _shield_start
	_break_width = roundi(_fill) - _shield_start
	break_age = 0.0


func advance(delta: float) -> void:
	hit_age += delta
	break_age += delta
	heal_age += delta
	full_age += delta
	cast_age += delta
	interrupt_age += delta
	hull_hit_age += delta
	trail = _decay(trail, _fill, hit_age, delta)
	hull_trail = _decay(hull_trail, _intact, hull_hit_age, delta)


static func _decay(value: float, target: float, age: float, delta: float) -> float:
	# Only decay the part of the frame beyond the hold, even on a long frame.
	var dt := clampf(age - 0.10, 0.0, delta)
	var decay := (value - target) * (1.0 - exp(-7.0 * dt))
	return move_toward(value, target, maxf(32.0 * dt, decay)) if value > target else target


func draw(canvas: CanvasItem, pos: Vector2, ship: EveShip, state: Dictionary,
		casting: bool, clock: float) -> void:
	if break_age < .16 and _break_width > 0:
		pos.x += roundf(2. * cos(break_age * 108.) * (1. - break_age / .16))
	var rect := Rect2(pos.round(), dimensions(state))
	var tier: int = state.stars - 1
	var body := rect.grow_individual(-CAPS[tier], 0, -CAPS[tier], 0)
	var rail := body.position + Vector2(1, 1)
	# A single dark separator between the two instruments, no enclosing box.
	canvas.draw_rect(Rect2(rail + Vector2(0, HP_HEIGHT), Vector2(_width, 1)), INK)
	_meters(canvas, rail, ship.team, state, casting, clock)
	# Do not bridge the missing spine with the star frame.
	if state.get("intact_end", _width) == _width:
		_frame(canvas, body, tier, clock)
	_badge(canvas, Vector2(body.get_center().x, body.position.y), state.level)
	if ship.is_flagship:
		canvas.draw_rect(Rect2(rail - Vector2(0, 1), Vector2(10, 1)), state.team)
	if ship.is_focused:
		for y in [0, HEIGHT - 1]:
			canvas.draw_rect(Rect2(body.position + Vector2(body.size.x-6,y), Vector2(6,1)), TEAMS[1])


func _meters(canvas: CanvasItem, p: Vector2, team_idx: int, state: Dictionary,
		casting: bool, clock: float) -> void:
	var armor: int = state.armor
	var end: int = state.end
	var shield: Color = SHIELDS[team_idx]
	var intact: int = state.get("intact_end", _width)
	if end < intact:
		var empty := p + Vector2(end, 0)
		if state.has("intact_end"):
			var trough_c := Color("142938", 0.95) if team_idx == 0 else Color("361a28", 0.95)
			var rim_c := Color("26475e", 0.60) if team_idx == 0 else Color("5e2f42", 0.60)
			canvas.draw_rect(Rect2(empty, Vector2(intact - end, HP_HEIGHT)), trough_c)
			canvas.draw_rect(Rect2(empty, Vector2(intact - end, 1)), rim_c)
			canvas.draw_rect(Rect2(empty + Vector2(0, HP_HEIGHT - 1), Vector2(intact - end, 1)), rim_c.darkened(0.20))
			if end == 0:
				canvas.draw_rect(Rect2(p, Vector2(1, HP_HEIGHT)), rim_c)
		else:
			canvas.draw_rect(Rect2(empty, Vector2(intact - end, HP_HEIGHT)), TROUGHS[team_idx])
			canvas.draw_rect(Rect2(empty, Vector2(intact - end, 1)), Color("030914", 0.58))
		_damage(canvas, p, end, shield, intact)
	var a := mini(armor, intact)
	var filled := mini(end, intact)
	var a_edge := maxi(0, state.armor_edge - (armor - a))
	var s_edge := maxi(0, state.shield_edge - (end - filled))
	_segment(canvas, p, a, ARMORS[team_idx], a_edge)
	_segment(canvas, p + Vector2(a, 0), filled - a, shield, s_edge)
	if a_edge or s_edge:
		var breath := .5 + .5 * sin(clock * 3.6)
		_barrier(canvas, p, a, a_edge, breath)
		_barrier(canvas, p, filled, s_edge, breath)
	if heal_age < .44 and filled > 0:
		var t := heal_age / .44
		var pulse := sin(PI * t)
		var edge := p + Vector2(0, roundf((HP_HEIGHT - 2) * (1. - t)))
		canvas.draw_rect(Rect2(p, Vector2(filled, HP_HEIGHT)), Color(MINT, .19 * pulse))
		canvas.draw_rect(Rect2(edge, Vector2(filled, 2)), Color(MINT, .48 * pulse))

	if _tick_total != state.total:
		_tick_total = state.total
		_marks = ticks(_tick_total, _width)
	# Non-through top-hanging ticks keep the lower edge completely smooth and unbroken.
	for mark in _marks:
		if mark.x >= intact: break
		var at := p + Vector2(mark.x, 0)
		var h := 4 if mark.bold else 3
		canvas.draw_rect(Rect2(at, Vector2(1, h)), MAJOR_TICK if mark.bold else MINOR_TICK)
	if armor > 0 and armor < filled:
		canvas.draw_rect(Rect2(p + Vector2(armor, 0), Vector2(1, HP_HEIGHT)), shield.lightened(0.82))
	_capacitor(canvas, p + Vector2(0, HP_HEIGHT + 1), state.cap, casting, clock, intact)
	# Paint the cliff last so it also cuts through capacitor flashes.
	if intact < _width:
		_fracture(canvas, p, team_idx, intact, end, armor)


func _fracture(canvas: CanvasItem, p: Vector2, team: int, intact: int, end: int, armor: int) -> void:
	# Dark empty bar + bright frosted ice-crystal fracture network (no bare-hull yellow bar, no vertical drop).
	var span_w := _width - intact
	if span_w > 0:
		var start := Vector2(p.x + float(intact), p.y)
		if end > intact:
			var split := clampi(armor, intact, mini(_width, end))
			var lip := mini(_width, end)
			_segment(canvas, start, split - intact, Color(ARMORS[team].darkened(0.20), 0.95))
			_segment(canvas, Vector2(p.x + float(split), p.y), lip - split,
					Color(SHIELDS[team].darkened(0.20), 0.95))
			canvas.draw_rect(Rect2(start, Vector2(lip - intact, 1)), Color("040a14", 0.24))
			if armor > intact and armor < lip:
				canvas.draw_rect(Rect2(p.x + float(armor), p.y, 1.0, float(HP_HEIGHT)), SHIELDS[team].lightened(0.82))
			if lip < _width:
				canvas.draw_rect(Rect2(p.x + float(lip), p.y, 1.0, float(HP_HEIGHT)), Color("dff4ff", 0.74))

		var e0 := maxi(intact, mini(_width, end))
		if e0 < _width:
			var ep := Vector2(p.x + float(e0), p.y)
			var ew := float(_width - e0)
			var base_dark := Color("142938", 0.86) if team == 0 else Color("361a28", 0.86)
			var frost_haze := Color("cde7fa", 0.30) if team == 0 else Color("f8cddb", 0.30)
			canvas.draw_rect(Rect2(ep, Vector2(ew, float(HP_HEIGHT))), base_dark)
			canvas.draw_rect(Rect2(ep, Vector2(ew, float(HP_HEIGHT))), frost_haze)
			var tip := mini(_width, roundi(hull_trail))
			if tip > e0:
				var pulse_c := Color("e4f6ff", 0.62) if team == 0 else Color("ffe8ef", 0.62)
				canvas.draw_rect(Rect2(ep, Vector2(float(tip - e0), float(HP_HEIGHT))), pulse_c)
				canvas.draw_rect(Rect2(p.x + float(tip - 1), p.y, 1.0, float(HP_HEIGHT)), Color("ffffff", 0.92))

		var white_core := Color("f8fdff", 0.96)
		var white_soft := Color("d4ecfc", 0.86) if team == 0 else Color("fad8e4", 0.86)
		var etch_dark := Color("040a12", 0.62)
		var bottom := p.y + float(HP_HEIGHT - 1)
		for rx_p in range(intact, _width, 6):
			var rw := mini(4, _width - rx_p)
			var in_shld := rx_p < end
			canvas.draw_rect(Rect2(p.x + float(rx_p), p.y, float(rw), 1.0),
					Color(white_soft, 0.56 if in_shld else 0.84))
			var bx := mini(_width, rx_p + 1)
			var bw_seg := mini(4, _width - bx)
			if bw_seg > 0:
				canvas.draw_rect(Rect2(p.x + float(bx), bottom, float(bw_seg), 1.0),
						Color(white_core, 0.72 if in_shld else 0.92))

		var rx := p.x + float(_width)
		var bw := minf(2.5, float(span_w))
		canvas.draw_rect(Rect2(rx - bw, p.y, bw, 1.0), white_core)
		canvas.draw_rect(Rect2(rx - 1.0, p.y, 1.0, float(HP_HEIGHT)), white_core)
		canvas.draw_rect(Rect2(rx - bw, bottom, bw, 1.0), white_core)

		var spine := PackedVector2Array()
		var spine_shadow := PackedVector2Array()
		var cx := _width
		var k := 0
		while cx > intact:
			var pt := Vector2(p.x + float(cx), p.y + float(CRACK_SPINE_Y[k % CRACK_SPINE_Y.size()]))
			spine.append(pt)
			spine_shadow.append(pt + Vector2(0.0, 0.7))
			cx -= 5
			k += 1
		var anchor := Vector2(p.x + float(intact), p.y + 3.0)
		spine.append(anchor)
		spine_shadow.append(anchor + Vector2(0.0, 0.7))
		if spine.size() >= 2:
			canvas.draw_polyline(spine_shadow, etch_dark, 1.0, true)
			canvas.draw_polyline(spine, white_soft, 1.05, true)

		var lo_x := p.x + float(intact) + 1.0
		var hi_x := p.x + float(_width) - 1.0
		for s_idx in FRACTURE_STATIONS.size():
			var gx: int = _width - FRACTURE_STATIONS[s_idx]
			if gx <= intact + 2 or gx >= _width - 2: continue
			var sl := 2.2 if s_idx % 2 == 0 else -2.2
			var fx0 := clampf(p.x + float(gx), lo_x, hi_x)
			var fx1 := clampf(p.x + float(gx) + sl * 0.45, lo_x, hi_x)
			var fx2 := clampf(p.x + float(gx) + sl, lo_x, hi_x)
			var crack := PackedVector2Array([
				Vector2(fx0, p.y),
				Vector2(fx1, p.y + 3.1),
				Vector2(fx2, p.y + float(HP_HEIGHT)),
			])
			var shadow := PackedVector2Array([
				Vector2(fx0 - 0.8, p.y),
				Vector2(fx1 - 0.8, p.y + 3.1),
				Vector2(fx2 - 0.8, p.y + float(HP_HEIGHT)),
			])
			canvas.draw_polyline(shadow, etch_dark, 1.0, true)
			canvas.draw_polyline(crack, white_core, 1.15, true)

	if intact == 0: return
	var fx := p.x + float(intact)
	canvas.draw_rect(Rect2(fx - 1.0, p.y, 1.0, float(HP_HEIGHT)), Color("040a12", 0.78))
	canvas.draw_rect(Rect2(fx, p.y - 1.0, 1.0, float(HP_HEIGHT + 4)), Color("ffffff", 0.98))
	canvas.draw_rect(Rect2(fx - 1.0, p.y + float(HP_HEIGHT + 3), 3.0, 1.0), Color("dff4ff", 0.92))
	var mid := Vector2(fx, p.y + 3.0)
	if hull_hit_age < 0.28:
		var t := hull_hit_age / 0.28
		_glint(canvas, mid, 8, Color("eefaff", 1. - t))
		for i in 3:
			var direction := Vector2.from_angle(-1.16 + i * 1.04)
			var spark := mid + direction * (2. + (9. + i) * (1. - pow(1. - t, 2)))
			canvas.draw_line(spark, spark + direction * 2., Color("eefaff", 1. - t), 1.)


static func _barrier(canvas: CanvasItem, p: Vector2, end: int, width: int, breath: float) -> void:
	if width <= 0: return
	var start := p + Vector2(end - width, 1)
	var band := mini(5, width)
	var at := start + Vector2(roundf((width - band) * breath), 0)
	canvas.draw_rect(Rect2(start, Vector2(width, HP_HEIGHT - 2)), Color(TEXT, .22 * breath))
	canvas.draw_rect(Rect2(at, Vector2(band, HP_HEIGHT - 2)), Color("e8faff", .16 + .2 * breath))


static func _segment(canvas: CanvasItem, p: Vector2, width: int, color: Color, bonus := 0, height := HP_HEIGHT) -> void:
	if width <= 0 or height <= 0: return
	# Interpolate the core vertically, keeping both polished edges exactly one pixel.
	var right := Vector2(width, 0)
	var foot := p + Vector2(0, height - 1)
	var high := color.lightened(0.15)
	var low := color.darkened(0.14)
	canvas.draw_polygon([p + Vector2.DOWN, p + Vector2.DOWN + right, foot + right, foot],
			[high, high, low, low])
	canvas.draw_rect(Rect2(p, Vector2(width, 1)), color.lightened(0.58))
	canvas.draw_rect(Rect2(foot, Vector2(width, 1)), color.darkened(0.39))
	if bonus > 0:
		var at := p + Vector2(width - bonus, 0)
		canvas.draw_rect(Rect2(at, Vector2(bonus, height)), Color(TEXT, 0.34))
		canvas.draw_rect(Rect2(at, Vector2(bonus, 1)), TEXT)


func _damage(canvas: CanvasItem, p: Vector2, end: int, shield: Color, intact: int) -> void:
	var tip := mini(intact, roundi(trail))
	if tip > end:
		var at := p + Vector2(end, 0)
		_segment(canvas, at, tip - end, Color("f2c94c", 0.90))
	# Non-lethal Shield Break: crisp zero-G electromagnetic lattice fracture + snapping boundary brackets.
	var start := maxi(end, _break_start)
	var width := mini(intact, _break_start + _break_width) - start
	if break_age < 0.38 and width > 0:
		var t := clampf(break_age / 0.38, 0.0, 1.0)
		var fade := 1.0 - smoothstep(0.08, 1.0, t)
		var impulse := (1.0 - exp(-t * 5.8)) / 5.8
		var at := p + Vector2(start, 0)
		var core_flash := exp(-t * 6.5)
		if core_flash > 0.03:
			_segment(canvas, at, width, Color(shield.lightened(0.45), 0.72 * core_flash))
		# Vertical cleavage flash & outward-snapping shield containment brackets
		canvas.draw_rect(Rect2(at - Vector2(0, 2), Vector2(1, HP_HEIGHT + 4)), Color("f3fcff", fade * 0.92))
		var brk_expand := impulse * 18.0
		var brk_col := Color(shield.lightened(0.55), fade * 0.85)
		var lx := at.x - brk_expand * 0.45
		var rx := at.x + float(width) + brk_expand
		canvas.draw_polyline(PackedVector2Array([Vector2(lx + 3., at.y - 2.), Vector2(lx, at.y - 2.), Vector2(lx, at.y + HP_HEIGHT + 2.), Vector2(lx + 3., at.y + HP_HEIGHT + 2.)]), brk_col, 1.0, false)
		canvas.draw_polyline(PackedVector2Array([Vector2(rx - 3., at.y - 2.), Vector2(rx, at.y - 2.), Vector2(rx, at.y + HP_HEIGHT + 2.), Vector2(rx - 3., at.y + HP_HEIGHT + 2.)]), brk_col, 1.0, false)
		# Crisp diamond/sliver crystalline shield splinters dispersing in zero-G (foreshortened 3D spin)
		var shard_n := clampi(ceili(float(width) / 5.5), 3, 7)
		for i in shard_n:
			var fi := float(i)
			var u_x := (fi + 0.5) / float(shard_n)
			var side := -1.0 if (i % 2 == 0) else 1.0
			var vx := (u_x - 0.35) * 62.0 + 14.0
			var vy := side * (18.0 + 14.0 * fposmod(fi * 1.618, 1.0))
			var pt := at + Vector2(float(width) * u_x + vx * impulse, float(HP_HEIGHT) * 0.5 + vy * impulse)
			var ang := -0.7 + fi * 0.85 + t * (4.2 * side)
			var foreshorten := maxf(0.24, absf(cos(t * 9.0 + fi * 1.3)))
			var len_a := (3.6 - 1.4 * t)
			var wid_a := 1.45 * foreshorten * (1.0 - 0.4 * t)
			var ax := Vector2.from_angle(ang) * len_a
			var orth := ax.orthogonal().normalized() * wid_a
			canvas.draw_colored_polygon(PackedVector2Array([pt + ax, pt + orth, pt - ax, pt - orth]),
					Color(shield.lightened(0.45 + 0.40 * (1.0 - foreshorten)), fade * 0.90))
			canvas.draw_line(pt - ax * 1.1, pt + ax * 1.1, Color("f0fcff", fade * 0.85), 1.0, true)
	if tip > end:
		canvas.draw_rect(Rect2(p + Vector2(tip - 1, 0), Vector2(1, HP_HEIGHT)), Color("fff7e7", 0.86))


func _capacitor(canvas: CanvasItem, p: Vector2, charge: float, casting: bool, clock: float, intact := -1) -> void:
	var left := _width if intact < 0 else mini(intact, _width)
	var width := roundi(charge * _width)
	var color := ENERGY
	var pulse := 0.5 + 0.5 * sin(clock * 5.0)
	if casting or charge >= 1.0:
		color = ENERGY.lerp(Color("e2ffff"), 0.4 + 0.56 * pulse)
	var cast_alpha := 0.38 + 0.28 * pulse if casting else 0.0
	if left > 0:
		_cap_span(canvas, p, 0, left, width, color, cast_alpha)
	if left >= _width: return
	_cap_span(canvas, p, left, _width, width, color, cast_alpha, true)
	for station in FRACTURE_STATIONS:
		var gx: int = _width - station
		if gx > left + 1 and gx < _width - 1:
			canvas.draw_rect(Rect2(p.x + float(gx), p.y, 1.0, 2.0), Color("dff2ff", 0.46))


# Keep all charge and flash coordinates relative to the original, full-width track.
func _cap_span(canvas: CanvasItem, p: Vector2, lo: int, hi: int, width: int, color: Color,
		cast_alpha: float, dropped := false) -> void:
	var span := Rect2(p.x + lo, p.y, hi - lo, 2)
	canvas.draw_rect(span, Color("0b1622", 0.62 if dropped else 1.0))
	canvas.draw_rect(Rect2(p.x + lo, p.y + 1, hi - lo, 1), Color("213948", 0.58 if dropped else 1.0))
	if cast_alpha > 0.0:
		canvas.draw_rect(span, Color(color, cast_alpha))
	var active := mini(width, hi) - lo
	if active > 0:
		var fill := Color(color, 0.62) if dropped else color
		canvas.draw_rect(Rect2(p.x + lo, p.y, active, 1), fill)
		canvas.draw_rect(Rect2(p.x + lo, p.y + 1, active, 1), fill.darkened(0.28))
		var glint := Rect2(p.x + width - 2, p.y, 2, 2).intersection(span)
		if glint.has_area():
			canvas.draw_rect(glint, Color("edffff", 0.55 if dropped else 0.95))
	if cast_age < .19:
		var flash := 1. - smoothstep(.035, .19, cast_age)
		canvas.draw_rect(span, Color("ebffff", flash))
	if full_age < .33:
		var t := full_age / .33
		var center := p + Vector2(lerpf(9., _width - 9., t), 1.)
		var shine := sin(PI * t)
		canvas.draw_rect(span, Color("72eaff", .38 * shine))
		if hi - lo == _width:
			_glint(canvas, center, 9, Color("ffffff", shine))
		else:
			# Clip both wings independently, preserving the original falloff at the cut.
			for side in [-1, 1]:
				var a := clampf(center.x, span.position.x, span.end.x)
				var b := clampf(center.x + side * 9., span.position.x, span.end.x)
				if a == b: continue
				var ca := Color(Color.WHITE, shine * (1. - absf(a - center.x) / 9.))
				var cb := Color(Color.WHITE, shine * (1. - absf(b - center.x) / 9.))
				canvas.draw_polyline_colors([Vector2(a, center.y), Vector2(b, center.y)], [ca, cb], 1.)
		var core := Rect2(center - Vector2(2, 1), Vector2(4, 2)).intersection(span)
		if core.has_area(): canvas.draw_rect(core, Color(Color.WHITE, shine))
	if interrupt_age < .28:
		var flicker := .62 + .38 * cos(interrupt_age * 46.)
		canvas.draw_rect(span, Color("df777c", flicker * (1. - smoothstep(.12, .28, interrupt_age))))


static func _frame(canvas: CanvasItem, body: Rect2, tier: int, clock: float) -> void:
	if tier == 0: return
	var top := body.position + Vector2(0, 0.5)
	var bottom := top + Vector2(0, HEIGHT - 1)
	var span := Vector2(body.size.x, 0)
	# Fade the metal toward the middle, leaving the ends as open chamfers.
	for edge: Vector2 in [top, bottom]:
		var light := CHAMPAGNE if edge == top else GOLD
		canvas.draw_polyline_colors([edge, edge + span * 0.5, edge + span],
				[light, Color(GOLD, 0.38), light], 1.0)
	# At 45 degrees integer endpoints put both diagonals through pixel centers.
	var reach: int = CAPS[tier] + 1
	for side: int in [-1, 1]:
		var x := body.position.x + 1 if side < 0 else body.end.x - 1
		var corner := Vector2(x, body.position.y)
		var heel := Vector2(x, body.end.y)
		canvas.draw_line(corner, corner + Vector2(side * reach, reach), CHAMPAGNE, 1.0)
		canvas.draw_line(heel, heel + Vector2(side * reach, -reach), GOLD, 1.0)
		if tier == 2:
			var tip := corner + Vector2(side * 2.5, HEIGHT * 0.5)
			canvas.draw_polyline([corner + Vector2(0, 3), tip, heel - Vector2(0, 3)], GOLD, 1.0)
	if tier == 2:
		var t := fposmod(clock * 0.37, 1.0)
		var center := top + Vector2(roundf(lerpf(12.0, span.x - 12.0, t)), 0)
		_glint(canvas, center, 12, Color("fffcec", 0.94 * sin(t * PI)))


static func _glint(canvas: CanvasItem, center: Vector2, radius: int, color: Color) -> void:
	var offset := Vector2(radius, 0)
	var clear := Color(color, 0.0)
	canvas.draw_polyline_colors([center - offset, center, center + offset], [clear, color, clear], 1.0)


static func _badge(canvas: CanvasItem, anchor: Vector2, level: int) -> void:
	var rank := Level.tier(level)
	var ink: Color = Color("fff2cb") if rank == 100 else Level.INK[rank]
	var num_f := Level.tabular_font()
	var digits := str(level)
	var fs := 12
	var dig_w := ceilf(num_f.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var width := maxf(float(digits.length() * 8 + 2), dig_w + 4.0)
	var at := Vector2(roundf(anchor.x - width * 0.5), roundf(anchor.y - 4.0))
	# Whisper-sheer smoked optical backing micro-pill + crisp 1px directional obsidian anti-halation etch
	var plate_w := dig_w + 6.0
	var plate := Rect2(roundf(anchor.x - plate_w * 0.5), roundf(anchor.y - 12.0), plate_w, 10.0)
	canvas.draw_rect(plate, Color(0.016, 0.033, 0.056, 0.38 if rank == 0 else 0.50))
	if rank > 0:
		var tick_col := Color(Level.INK[rank], 0.62)
		canvas.draw_line(Vector2(plate.position.x - 3.5, plate.get_center().y),
				Vector2(plate.position.x - 1.0, plate.get_center().y), tick_col, 1.0, false)
		canvas.draw_line(Vector2(plate.end.x + 1.0, plate.get_center().y),
				Vector2(plate.end.x + 3.5, plate.get_center().y), tick_col, 1.0, false)
		_glint(canvas, anchor - Vector2(0, 1.5), digits.length() * 3 + 2, Color(Level.INK[rank], 0.72))
	var etch := Color(0.012, 0.027, 0.047, 0.95)
	canvas.draw_string_outline(num_f, at + Vector2.DOWN, digits, HORIZONTAL_ALIGNMENT_CENTER,
			width, fs, 2, etch, 0, TextServer.DIRECTION_LTR, TextServer.ORIENTATION_HORIZONTAL, 2.0)
	canvas.draw_string(num_f, at + Vector2.DOWN, digits, HORIZONTAL_ALIGNMENT_CENTER,
			width, fs, etch, 0, TextServer.DIRECTION_LTR, TextServer.ORIENTATION_HORIZONTAL, 2.0)
	canvas.draw_string(num_f, at, digits, HORIZONTAL_ALIGNMENT_CENTER, width, fs,
			ink.lerp(Color.WHITE, 0.24), 0, TextServer.DIRECTION_LTR, TextServer.ORIENTATION_HORIZONTAL, 2.0)
