extends RefCounted

const Icons := preload("res://scripts/ui/eve_keyword_icons.gd")
const FONT := preload("res://scripts/ui/eve_font.gd")
const Rules := preload("res://scripts/data/eve_skill_rules.gd")
const LIMIT := 4
const TILE := 14
const CELL := 20
const STEP := CELL + 2
const PULSE := 0.72 # Instant repairs / transfers have no simulator deadline.
const ATLAS := preload("res://assets/ui/combat_icons/status.png")
const CRITICAL := ["stun", "jam", "untargetable", "suppression", "recovery_down", "layer_recovery_down"]

## SVG source, 14px design grid. The strip follows queue priority.
const GLYPHS := {
	"stun": "M2 1.5H12 M2 12.5H12 M4.5 4V10 M9.5 4V10",
	"jam": "M1.5 3V11 M12.5 3V11 M4 4L10 10M4 10L10 4",
	"suppression": "M1.5 2L7 6L12.5 2 M1.5 7L7 11L12.5 7",
	"dry": "M2.5 1H11.5V13H2.5Z M1 13L13 1",
	"drain": "M2 2H12 M7 4V12 M2 7L7 12L12 7",
	"shred": "M5 2L1.5 3V8L4 11 M10 2L12.5 3V8L9 11 M8 1L5.5 7H8.5L6 13",
	"recovery_down": "M1 1L13 13 M1 7.5H5 M9 7.5H13 M6.5 1V5 M6.5 9V13",
	"layer_recovery_down": "M1 3L7 6L13 3 M1 8L7 11L13 8 M3 13L11 1",
	"shield_down": "M7 1L12.5 3V8L7 13L1.5 8V3Z M4 6.5H10",
	"crit_down": "M1.5 6V1.5H6 M8 1.5H12.5V6 M7 4V12 M3 8L7 12L11 8",
	"untargetable": "M1 7L5 3H9L13 7L9 11H5Z M1 13L13 1",
	"immune": "M7 1L12.5 3V8L7 13L1.5 8V3Z M4 6L6.5 8.5L10 5",
	"ew_immune": "M7 1L12.5 3V8L7 13L1.5 8V3Z M3 7H5L6.5 5L8 8L9 7H11",
	"barrier": "M1.5 6V3L7 1L12.5 3V6 M1.5 8L7 13L12.5 8 M4 5L7 4L10 5V7L7 10L4 7Z",
	"guard": "M7 1L12.5 3V8L7 13L1.5 8V3Z M7 1V13",
	"repair": "M5 1H9V5H13V9H9V13H5V9H1V5H5Z",
	"charge": "M8 1L2.5 8H6L5.5 13L11.5 6H8Z",
	"link": "M8 4L5 1L1 5L4 8 M6 10L9 13L13 9L10 6 M4 4L10 10",
	"armor_boost": "M1 6L7 1L13 6 M1 9L7 13L13 9 M7 1V9",
	"power": "M1 7L7 1L13 7 M1 12L7 6L13 12",
	"speed": "M1 3L5 7L1 11 M6 1L12 7L6 13",
	"drone": "M1.5 2L5 5V9L1.5 12Z M12.5 2L9 5V9L12.5 12Z M7 3V11",
	"field": "M1 7L7 3L13 7L7 11Z M7 1V7 M3 11L7 13L11 11",
	"evolution": "M1.5 12V8 M5.5 12V5 M9.5 12V2 M1 5L5 1",
	"extra": "M1 5H9 M1 9H9 M8 2L13 7L8 12",
}
static var ORDER := GLYPHS.keys()
static var _regions := Icons.regions(GLYPHS, TILE)
static var _stack_fv: FontVariation
static var _stack_base: Font


static func _stack_font() -> FontVariation:
	var base := FONT.heavy()
	if _stack_fv == null or _stack_base != base:
		var fv := FontVariation.new()
		fv.base_font = base
		fv.opentype_features = {"tnum": 1, "kern": 0}
		fv.spacing_glyph = 1
		_stack_base = base
		_stack_fv = fv
	return _stack_fv

var casts := {} # source id -> {serial: cast}; independent overlapping casts stay separate
var _pulses := {}
var _durations := {}
var _suppressed := {}
var _jams := {}


func electronic(snapshot: Dictionary) -> void:
	_suppressed.clear()
	_jams.clear()
	for r in snapshot.get("relations", []):
		if r.strength > 0.0:
			_suppressed[r.target_id] = true
	for jam in snapshot.get("jams", []):
		_jams[jam.target_id] = jam.remaining


func _cast_for(id: int, serial: int) -> Dictionary:
	return casts.get(id, {}).get(serial, {})


func _latest_cast(id: int) -> Dictionary:
	var best: Dictionary = {}
	for c: Dictionary in casts.get(id, {}).values():
		if best.is_empty() or float(c.start) > float(best.start): best = c
	return best


func on_skill(e: Dictionary) -> void:
	var id: int = e.source_id
	match e.kind:
		"start":
			if bool(e.get("extend", false)):
				# 阿尔格斯级延长无人机：把既有无人机组的剩余时长加上 5 秒。
				var existing: Dictionary = casts.get(id, {}).get(int(e.get("extend_of", -1)), {})
				if not existing.is_empty():
					existing.duration = float(existing.duration) + float(e.get("extend_ms", 5000.0)) * .001
				return
			var bucket: Dictionary = casts.get_or_add(id, {})
			bucket[e.serial] = {"serial":e.serial, "source_id":id, "start":e.time,
					"duration":e.duration, "drones":0, "links":{}}
		"end", "cancel":
			var bucket: Dictionary = casts.get(id, {})
			bucket.erase(e.serial)
			if bucket.is_empty(): casts.erase(id)
		"status":
			_durations.get_or_add(e.target_id, {})[e.effect] = e.duration
		"barrier":
			# Pools can overlap and expire independently, even on the same layer.
			_durations.get_or_add(e.target_id, {}).get_or_add("barrier", {})[e.serial] = e.duration
		"repair", "charge":
			if e.amount > 0:
				_pulses.get_or_add(e.target_id, {})[e.kind] = e.time + PULSE
			elif e.kind == "charge" and e.amount < 0:
				_pulses.get_or_add(e.target_id, {})["drain"] = e.time + PULSE
		"drone":
			var cast: Dictionary = _cast_for(id, e.serial)
			if not cast.is_empty():
				cast.drones = e.count
				if e.ship == "tristan":
					_durations.get_or_add(id, {})["guard"] = cast.duration
		"link":
			var cast: Dictionary = _cast_for(id, e.serial)
			if not cast.is_empty():
				cast.links[e.target_id] = true


static func _stack_count(value: Variant) -> int:
	if value is Array:
		return maxi(1, (value as Array).size())
	if value is int or value is float or value is bool:
		return maxi(1, int(value))
	return 1


static func entry(remaining := INF, duration := INF, stacks: Variant = 1) -> Dictionary:
	var fraction := 1.0
	if is_finite(duration) and duration > 0.0:
		fraction = clampf(remaining / duration, 0.0, 1.0)
	return {"fraction":fraction, "stacks":_stack_count(stacks)}


## Effect membership comes from the live receiver, including cleanse, depleted
## barriers and interrupted fields. Events supply original sweep durations.
func active(ship: EveShip, now: float) -> Dictionary:
	var id := ship.id
	var result := {}
	var durations: Dictionary = _durations.get_or_add(id, {})
	for key in ship.skill_effects:
		var effect: Dictionary = ship.skill_effects[key]
		var left: float = effect.until - now
		if left > 0:
			result[key] = entry(left, durations.get_or_add(key, left), effect.get("stacks", 1))
	var expiry := 0.0
	var count := 0
	var serial := -1
	for pool in ship.skill_barriers:
		if pool.left > 0 and pool.until > now:
			if pool.until > expiry:
				expiry = pool.until
				serial = pool.get("serial", -1)
			count += 1
	if count > 0:
		var pools: Dictionary = durations.get_or_add("barrier", {})
		result.barrier = entry(expiry - now, pools.get_or_add(serial, expiry - now), count)
	else:
		durations.erase("barrier")
	if not (result.has("immune") or result.has("ew_immune")):
		if _suppressed.has(id):
			result.suppression = entry()
		# The EW renderer also gets a synthetic jam for a stun. Only the
		# dedicated ship timer can distinguish a simultaneous real jam.
		var jam: float = ship.jam_disabled if result.has("stun") else _jams.get(id, 0.0)
		if jam > 0:
			result.jam = entry(jam, EveShip.JAM_DURATION)
	if ship.cap_dry:
		result.dry = entry()
	var pulses: Dictionary = _pulses.get(id, {})
	for key in pulses:
		if pulses[key] > now:
			result[key] = entry(pulses[key] - now, PULSE)
	var memory := ship.skill_memory
	var guards: Array = memory.get("guards", [])
	if not guards.is_empty():
		result.guard = entry(guards.back() - now, durations.get("guard", INF), guards.size())
	if memory.has("drone"):
		result.drone = entry(INF, INF, _latest_cast(id).get("drones", 1))
		if memory.drone.boost > now:
			result.speed = entry(memory.drone.boost - now, Rules.BOOK.inquisitor.duration)
	if memory.has("ashes"):
		result.field = entry(INF, INF, memory.ashes.size())
	if memory.get("growth", 0.0) > 0.0:
		result.power = entry(INF, INF, roundi(memory.growth / Rules.BOOK.raven.growth))
	if memory.get("stacks", 0) > 0:
		result.evolution = entry(INF, INF, memory.stacks)
	if memory.get("extra", false):
		result.extra = entry()
	for source in casts:
		var total_drones := 0
		var drone_left := 0.0
		var drone_duration := INF
		var link_left := 0.0
		var link_duration := INF
		var linked := false
		for c: Dictionary in casts[source].values():
			var left: float = float(c.start) + float(c.duration) - now
			if left <= 0: continue
			if int(c.drones) > 0:
				total_drones += int(c.drones)
				if left > drone_left:
					drone_left = left
					drone_duration = float(c.duration)
			if c.links.has(id) or (source == id and not c.links.is_empty()):
				linked = true
				if left > link_left:
					link_left = left
					link_duration = float(c.duration)
		if source == id and total_drones > 0 and not memory.has("drone") and guards.is_empty():
			result.drone = entry(drone_left, drone_duration, total_drones)
		if linked:
			result.link = entry(link_left, link_duration)
	return result


## The inspector retains the complete list, stacks and remaining time.
static func queue(active_effects: Dictionary) -> Array:
	var row := []
	for key in ORDER:
		if active_effects.has(key):
			row.append(key)
	if row.size() > LIMIT:
		var extra := row.size() - (LIMIT - 1)
		row.resize(LIMIT - 1)
		row.append("+%d" % extra)
	return row


static func overhead(active_effects: Dictionary) -> Array:
	var row := []
	for key in CRITICAL:
		if active_effects.has(key):
			row.append(key)
			if row.size() == 2: break
	return row


## Keep the caliper lock and countdown inside the existing badge row. Suppression
## follows a live EW relation and has no fixed deadline.
static func draw_overhead(canvas: CanvasItem, badge: Vector2, cell: int, row: Array,
		effects: Dictionary, clock: float) -> void:
	const OVER_CELL := 16
	for i in row.size():
		var key: String = row[i]
		var effect: Dictionary = effects[key]
		var appeared := float(effect.get("appeared", clock))
		var t := clampf((clock - appeared) / .22, 0., 1.)
		var settle := 1. - exp(-t * 15.)
		var dx := (cell + OVER_CELL) * .5 * (1 if i == 0 else -1)
		var center := (badge + Vector2(dx, -1.)).round()
		var p := (center - Vector2.ONE * (OVER_CELL * .5)).round()
		var color := tint(key).lightened(.28)

		# Sheer smoked-slate micro-cell + crisp 1px deep-obsidian etched rim (zero bouncy spring scale!)
		canvas.draw_rect(Rect2(p, Vector2(OVER_CELL, OVER_CELL)), Color(0.024, 0.045, 0.075, 0.62 * settle))
		canvas.draw_rect(Rect2(p + Vector2(0.5, 0.5), Vector2(OVER_CELL - 1, OVER_CELL - 1)),
				Color(0.012, 0.024, 0.043, 0.88 * settle), false, 1.0)
		if key != "suppression" and float(effect.get("fraction", 0.)) > 0.:
			_rim_box(canvas, p, OVER_CELL, Color(color, 0.88 * settle), float(effect.fraction))
		else:
			canvas.draw_rect(Rect2(p + Vector2(0.5, 0.5), Vector2(OVER_CELL - 1, OVER_CELL - 1)),
					Color(color, 0.42 * settle), false, 1.0)

		# Crisp inward-snapping corner lock calipers on status acquisition
		if t < 1.0:
			var pad := (1. - settle) * 3.5
			var arm := 3.0
			var cal_a := (1. - smoothstep(0.45, 1.0, t)) * 0.82
			var ctl := p - Vector2(pad, pad) + Vector2(0.5, 0.5)
			var cbr := p + Vector2(OVER_CELL, OVER_CELL) + Vector2(pad, pad) - Vector2(0.5, 0.5)
			var cal_c := Color(color.lerp(Color.WHITE, 0.4), cal_a)
			canvas.draw_polyline(PackedVector2Array([ctl + Vector2(0, arm), ctl, ctl + Vector2(arm, 0)]), cal_c, 1.0, false)
			canvas.draw_polyline(PackedVector2Array([cbr - Vector2(0, arm), cbr, cbr - Vector2(arm, 0)]), cal_c, 1.0, false)

		var icon_rect := Rect2(p + Vector2.ONE, Vector2(TILE, TILE))
		canvas.draw_texture_rect_region(ATLAS, Rect2(icon_rect.position + Vector2.DOWN, icon_rect.size),
				_regions[key], Color(0.010, 0.022, 0.040, 0.90 * settle))
		canvas.draw_texture_rect_region(ATLAS, icon_rect, _regions[key],
				Color(color.lerp(Color.WHITE, 0.55 * (1. - settle)), settle))


static func tint(key: String) -> Color:
	match key:
		"stun", "jam", "suppression", "dry", "drain":
			return Color("c98281")
		"shred", "recovery_down", "layer_recovery_down", "shield_down", "crit_down":
			return Color("ad99b9")
		"untargetable", "immune", "ew_immune", "barrier", "guard", "repair", "charge", "link":
			return Color("78b8aa")
	return Color("baaa7d")


## Drain the square rim clockwise from twelve o'clock. Each side owns
## one corner. The mask and the stack number always stay legible.
static func _rim(canvas: CanvasItem, p: Vector2, color: Color, fraction: float) -> void:
	_rim_box(canvas, p, CELL, color, fraction)


static func _rim_box(canvas: CanvasItem, p: Vector2, box_size: int, color: Color, fraction: float) -> void:
	var side := box_size - 1
	var half := box_size / 2
	var lengths := [side - half, side, side, side, half]
	const STEPS := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP, Vector2.RIGHT]
	var lost := roundi((1.0 - clampf(fraction, 0.0, 1.0)) * 4 * side)
	var at := p + Vector2(half, 0)
	for i in STEPS.size():
		var dir: Vector2 = STEPS[i]
		var length: int = lengths[i]
		var skip := mini(lost, length)
		if skip < length:
			var start := at + dir * skip
			var last := at + dir * (length - 1)
			canvas.draw_rect(Rect2(start.min(last), (last - start).abs() + Vector2.ONE), color)
		at += dir * length
		lost -= skip


static func draw_row(canvas: CanvasItem, left: Vector2, row: Array, effects: Dictionary) -> void:
	var sf := _stack_font()
	var etch := Color(0.010, 0.022, 0.038, 0.94)
	for i in row.size():
		var key: String = row[i]
		var p := (left + Vector2(i * STEP, 0)).round()
		# Smoked optical slate cell + recessed 1px dark obsidian etched inner rim
		canvas.draw_rect(Rect2(p, Vector2(CELL, CELL)), Color(0.027, 0.049, 0.078, 0.78))
		canvas.draw_rect(Rect2(p + Vector2(1.5, 1.5), Vector2(CELL - 3, CELL - 3)),
				Color(0.010, 0.022, 0.038, 0.82), false, 1.0)
		canvas.draw_rect(Rect2(p + Vector2(0.5, 0.5), Vector2(CELL - 1, CELL - 1)),
				Color(0.24, 0.36, 0.45, 0.48), false, 1.0)
		if key.begins_with("+"):
			var ov_fs := mini(FONT.s(11), 11)
			canvas.draw_string(sf, p + Vector2(0, 15), key,
					HORIZONTAL_ALIGNMENT_CENTER, CELL, ov_fs, etch)
			canvas.draw_string(sf, p + Vector2(0, 14), key,
					HORIZONTAL_ALIGNMENT_CENTER, CELL, ov_fs, Color("d4e4ec"))
			continue
		var state: Dictionary = effects[key]
		var col := tint(key)
		_rim(canvas, p, Color(col.lightened(0.10), 0.84), state.fraction)
		var icon_rect := Rect2(p + Vector2(3, 3), Vector2(TILE, TILE))
		canvas.draw_texture_rect_region(ATLAS, Rect2(icon_rect.position + Vector2.DOWN, icon_rect.size),
				_regions[key], Color(0.010, 0.022, 0.038, 0.82))
		canvas.draw_texture_rect_region(ATLAS, icon_rect,
				_regions[key], col.lerp(Color("dce9ef"), 0.22))
		if state.stacks > 1:
			var label := str(mini(99, state.stacks))
			var font_size := mini(FONT.s(9), 10)
			var at := p + Vector2(0, CELL - 2)
			canvas.draw_string_outline(sf, at + Vector2.DOWN, label, HORIZONTAL_ALIGNMENT_RIGHT,
					CELL - 2, font_size, 1, etch)
			canvas.draw_string(sf, at + Vector2.DOWN, label, HORIZONTAL_ALIGNMENT_RIGHT,
					CELL - 2, font_size, etch)
			canvas.draw_string(sf, at, label, HORIZONTAL_ALIGNMENT_RIGHT,
					CELL - 2, font_size, Color("e6f0f5"))
