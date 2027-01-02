extends Node2D

## One non-interactive overlay per arena. Simulator time owns effect
## deadlines. The arena's pausable presentation clock owns transient feedback.
const Bar := preload("res://scripts/ui/eve_unit_bar.gd")
const Level := preload("res://scripts/ui/eve_level_badge.gd")
const Icons := preload("res://scripts/ui/eve_keyword_icons.gd")
const Status := preload("res://scripts/ui/eve_status_icons.gd")
const FONT := preload("res://scripts/ui/eve_font.gd")
const SHATTER_SHADER := preload("res://scripts/ui/eve_bar_shatter.gdshader")
const EQUIPMENT := preload("res://scripts/data/sc_equip_table.gd")
const DESIGNS := preload("res://scripts/data/sc_ship_design_table.gd")
const SkillMeta := preload("res://scripts/starchess/sc_skill_meta.gd")
const HARDWARE := preload("res://scripts/starchess/sc_hardware_icons.gd")
const JEWELS := {1: Color("8ca2b4"), 2: Color("7cc6e2"), 3: Color("e4c47e"), 4: Color("c3a8e6"), 5: Color("f0939b")}
const T2_TINT := Color("c8bca0")
const SURGE_TIME := .45
const LOCK_TIME := .36
const PRELOCK := .045
const GAIN_OFFSET := 42.
const BEAM_CLEARANCE := 48.
const ROW_STAGGER := .040
const EMPTY := {}
const NO_SLOTS := []

# Combat dimensions. Prep keeps its existing rail width and hit rectangle.
const RAIL_WIDTH := 64
const BADGE_HEIGHT := 14
const HEADER_HEIGHT := BADGE_HEIGHT + 2
const DEFENSE_HEIGHT := 7
const CAP_Y := 1 + DEFENSE_HEIGHT + 2
const CAP_HEIGHT := 3
const STACK_HEIGHT := CAP_Y + CAP_HEIGHT + 1
const CAP_CELLS := 5
const CAP_GAP := 1.4
# Indexed by shield, armor, hull, in simulator order.
const ALLY_FILL: Array[Color] = [Color("4fd8ff"), Color("34d08c"), Color("7ab4ff")]
const ALLY_SOCKET: Array[Color] = [Color("102a38"), Color("102c22"), Color("132338")]
const ENEMY_FILL: Array[Color] = [Color("ff7396"), Color("ff963c"), Color("e83845")]
const ENEMY_SOCKET: Array[Color] = [Color("381622"), Color("382012"), Color("331015")]
const ALLY_ACCENT := Color("4fd8ff")
const ENEMY_ACCENT := Color("ff4654")
const LEVEL_INK := {0: Color("7b91a3"), 10: Color("c8dae8"), 40: Color("7cdbff"), 100: Color("f4d58a")}
const BYPASS_TIME := .28

# Keep the render transform out of projection and picking.
# A wreck retains its last paint even if its visual is removed on the lethal tick.
class MeterFace extends Node2D:
	const ENTER := .34
	const EXIT := .30
	const EXIT_SHATTER := .72
	const HITSTOP := .085
	const END_LOCK := .040
	const FILL_END := .115
	const SHATTER_PAD := Vector2(76., 48.)
	var bar: Bar
	var ship: EveShip
	var state: Dictionary
	var casting: bool
	var clock: float
	var pips: int
	var header: Dictionary
	var prep_ally := false
	var rect: Rect2
	var age := 0.
	var leaving := false
	var shattered := false
	var occlusion := 1.0
	var reveal_age := INF
	var from_alpha := 0.
	var from_scale := .08
	var _shatter_quad: Node2D
	var _shatter_mat: ShaderMaterial
	var _impact_u := .52
	var _shatter_level := 1
	var stacked := false
	# Defense vectors follow the simulator's shield, armor, hull order.
	var _max_hp := Vector3.ZERO
	var _rail_width := 0
	var _cell_width := 0.
	var _cell_steps := 0
	var _widths := Vector3i.ZERO
	var _fills := Vector4i.ZERO
	var _ready_cap := false
	var _level := 0
	var _digits := ""
	var _badge_width := 0
	var _bonus := Vector2i.ZERO
	var _last_hp := Vector3(-1., -1., -1.)
	var _trail := Vector3.ZERO
	var _hit_until := Vector2.ZERO
	var _flags := Vector2i.ZERO
	var _animating := false
	var equipment: Array = []

	# Reserve one seam between present layers. Pin undersized slices first,
	# then split the remaining pixels by the remaining base HP, without barriers.
	static func _slice_widths(maxima: Vector3, rail_width := RAIL_WIDTH) -> Vector3i:
		const MIN_SLICE := 3
		var widths := Vector3i.ZERO
		var layers := int(maxima.x > 0.) + int(maxima.y > 0.) + int(maxima.z > 0.)
		var remaining := rail_width - maxi(0, layers - 1)
		var total := maxima.x + maxima.y + maxima.z
		for _pass in layers - 1:
			var smallest := -1
			for i in 3:
				if maxima[i] > 0. and (smallest < 0 or maxima[i] < maxima[smallest]):
					smallest = i
			if maxima[smallest] * remaining >= MIN_SLICE * total:
				break
			widths[smallest] = MIN_SLICE
			remaining -= MIN_SLICE
			total -= maxima[smallest]
			maxima[smallest] = 0.
		var edge := 0
		var sum := 0.
		for i in 3:
			if maxima[i] <= 0.: continue
			sum += maxima[i]
			var next := roundi(remaining * sum / total)
			widths[i] = next - edge
			edge = next
		return widths

	static func _pixels(hp: float, maximum: float, width: int) -> int:
		if width <= 0 or hp <= 0. or maximum <= 0.: return 0
		if hp >= maximum: return width
		return clampi(roundi(width * hp / maximum), 1, width - 1)

	func update_stack(now: float, delta: float, hits: Vector2, fresh: bool) -> bool:
		if _level != state.level:
			_level = state.level
			_digits = str(_level)
			_badge_width = maxi(16, _digits.length() * 8 + 6)
		var maxima := Vector3(ship.max_hp.shield, ship.max_hp.armor, ship.max_hp.hull).max(Vector3.ZERO)
		var resized: bool = maxima != _max_hp or _rail_width != state.width
		if resized:
			_max_hp = maxima
			_rail_width = state.width
			_widths = _slice_widths(maxima, _rail_width)
			_cell_width = (_rail_width - (CAP_CELLS - 1) * CAP_GAP) / CAP_CELLS
			_cell_steps = ceili(_cell_width)
		var hp := Vector3(ship.hp.shield, ship.hp.armor, ship.hp.hull)
		var extra := Vector2.ZERO
		for pool in ship.skill_barriers:
			if pool.left <= 0. or pool.until <= now: continue
			if pool.layer == &"shield": extra.x += pool.left
			if pool.layer == &"armor": extra.y += pool.left
		var shield_max := maxima.x + extra.x
		var armor_max := maxima.y + extra.y
		var cap: float = state.cap if not stacked or ship.skill_cap_max > 0. else 0.
		var ready := cap >= .9
		var fills := Vector4i(_pixels(hp.x + extra.x, shield_max, _widths.x),
				_pixels(hp.y + extra.y, armor_max, _widths.y), _pixels(hp.z, maxima.z, _widths.z),
				_pixels(cap, 1., CAP_CELLS * _cell_steps))
		var bonus := Vector2i(_pixels(extra.x, shield_max, _widths.x), _pixels(extra.y, armor_max, _widths.y))
		var flags := Vector2i(int(ship.is_flagship), int(ship.is_focused))
		var dirty := fresh or resized or fills != _fills or ready != _ready_cap or bonus != _bonus \
				or flags != _flags or hits != Vector2.ZERO
		_ready_cap = ready
		var was_animating := _animating
		if fresh:
			_last_hp = hp
			_hit_until = Vector2.ZERO
		# Also catch scripted HP changes without attack receipts. Expired pools
		# and layout changes never count as hits.
		if hp.x + extra.x > 0.:
			if hp.y < _last_hp.y: hits.x = clock + BYPASS_TIME
			if hp.z < _last_hp.z: hits.y = clock + BYPASS_TIME
		_hit_until = _hit_until.max(hits)
		for i in 3:
			if fresh or resized or hp[i] > _last_hp[i]:
				_trail[i] = fills[i]
			elif hp[i] < _last_hp[i]:
				_trail[i] = maxf(_trail[i], _fills[i])
			elif _trail[i] > fills[i]:
				_trail[i] = Bar._decay(_trail[i], fills[i], bar.hull_hit_age if i == 2 else bar.hit_age, delta)
			else:
				_trail[i] = fills[i]
		_last_hp = hp
		_fills = fills
		_bonus = bonus
		_flags = flags
		_animating = maxf(_hit_until.x, _hit_until.y) > clock or bar.heal_age < .44 \
				or bar.break_age < .16 or bar.cast_age < .19 or bar.interrupt_age < .28 \
				or _trail.x > fills.x or _trail.y > fills.y or _trail.z > fills.z
		return dirty or was_animating != _animating or (_animating and delta > 0.)

	func _draw_stack(sweep := 1.) -> void:
		var enemy := ship.team != 0
		var colors: Array[Color] = ENEMY_FILL if enemy else ALLY_FILL
		var sockets: Array[Color] = ENEMY_SOCKET if enemy else ALLY_SOCKET
		var inset := (rect.size.x - _rail_width - 2.) * .5
		var body := Rect2(inset, 0, _rail_width + 2, rect.size.y)
		draw_rect(body, Color("140608") if enemy else Color("040d14"))
		var x := inset + 1.
		var edge := x + roundf(_rail_width * sweep)
		# Paint in reverse damage order, leaving the backing visible at seams.
		for i in range(2, -1, -1):
			var width := _widths[i]
			if width == 0: continue
			var track := Rect2(x, 1, width, DEFENSE_HEIGHT if stacked else Bar.HP_HEIGHT)
			var revealed := maxi(0, int(edge - x))
			var fill := mini(_fills[i], revealed)
			var bonus: int = _bonus[i] if i < 2 else 0
			_draw_layer(track, fill, minf(_trail[i], revealed), bonus, colors[i], sockets[i])
			if i > 0:
				_draw_bypass(track, fill, _hit_until[i - 1], colors[i])
			elif bar.break_age < .16:
				var flash := Color("ffe1eb") if enemy else Color("d4faff")
				draw_rect(track, Color(flash, .55 * (1. - bar.break_age / .16)))
			x += width + 1
		_draw_cells(inset + 1., sweep)
		if sweep >= .45: _draw_level()
		if sweep < 1.: return
		if not stacked:
			Bar._frame(self, body, state.stars - 1, clock)
		if ship.is_flagship: draw_rect(Rect2(inset + 1., 0, 11, 1), Bar.CHAMPAGNE)
		if ship.is_focused: draw_rect(Rect2(body.end.x - 7., 0, 6, 1), ENEMY_ACCENT if enemy else ALLY_ACCENT)
		if not stacked: return
		for tier in int(state.stars) - 1:
			draw_rect(Rect2(0, 1 + tier * 4, 1, 3), Bar.GOLD)
			draw_rect(Rect2(RAIL_WIDTH + 1, 1 + tier * 4, 1, 3), Bar.GOLD)
		if pips > 0:
			var ink: Color = Icons.MEDAL_INK[mini(pips, 3) - 1]
			for i in mini(pips, 8):
				draw_rect(Rect2(RAIL_WIDTH - 2 - i * 5, STACK_HEIGHT - 1, 3, 1), ink)

	func _draw_layer(track: Rect2, fill: int, trail: float, bonus: int, ink: Color, socket: Color) -> void:
		draw_rect(track, socket)
		var tip := minf(trail, track.size.x)
		if tip > fill:
			var start := track.position + Vector2.RIGHT * fill
			var whole := floori(tip) - fill
			if whole > 0:
				draw_rect(Rect2(start, Vector2(whole, track.size.y)), Color(Color.WHITE, .36))
			# Fade the fractional last pixel as the trail catches up to the fill.
			draw_rect(Rect2(start + Vector2.RIGHT * whole, Vector2(1, track.size.y)),
					Color(Color.WHITE, .36 * (tip - floorf(tip))))
		if fill <= 0: return
		track.size.x = fill
		draw_rect(track, ink)
		bonus = mini(bonus, fill)
		var gleam := Color("ffe1cb") if ship.team != 0 else Bar.MINT
		if bonus > 0:
			draw_rect(Rect2(track.end - Vector2(bonus, track.size.y), Vector2(bonus, track.size.y)), Color(gleam, .62))
		if bar.heal_age < .44:
			draw_rect(track, Color(gleam, .32 * sin(PI * bar.heal_age / .44)))

	func _draw_bypass(track: Rect2, fill: int, until: float, ink: Color) -> void:
		if clock >= until: return
		var t := 1. - smoothstep(.045, BYPASS_TIME, clock + BYPASS_TIME - until)
		# Inset the stroke and clamp the notch even for an empty or repaired slice.
		draw_rect(track, Color(ink.lightened(.8), .82 * t))
		draw_rect(track.grow(-.5), Color(ink, t), false, 1.)
		var edge := track.position.x + mini(fill, int(track.size.x) - 1)
		draw_rect(Rect2(edge, track.position.y, 1, track.size.y), Color(Color.WHITE, t))

	func _draw_cells(start: float, sweep: float) -> void:
		var y := CAP_Y if stacked else Bar.HP_HEIGHT + 2
		var height := CAP_HEIGHT if stacked else 2
		var total := roundi(_fills.w * sweep)
		var lit := Color("ffca28") if casting else (Color("ffe04d") if _ready_cap else Color("f2b724"))
		var socket := Color("482831") if ship.team != 0 else Color("233748")
		if bar.interrupt_age < .28:
			var interrupt := Color("e45b59") if ship.team != 0 else Color("7ab4ff")
			socket = socket.lerp(interrupt, 1. - smoothstep(.04, .28, bar.interrupt_age))
		elif bar.cast_age < .19:
			socket = socket.lerp(Color("ffe070"), 1. - smoothstep(.035, .19, bar.cast_age))
		for i in CAP_CELLS:
			var cell := Rect2(start + i * (_cell_width + CAP_GAP), y, _cell_width, height)
			var charge := clampi(total - i * _cell_steps, 0, _cell_steps)
			if charge < _cell_steps: draw_rect(cell, socket)
			if casting:
				# A cast may have already spent the entire reserve.
				draw_rect(Rect2(cell.position, Vector2(_cell_width, 1)), Color("fff0a8", .80))
			if charge > 0:
				cell.size.x *= float(charge) / _cell_steps
				draw_rect(cell, lit)

	func _draw_level() -> void:
		var width := _badge_width
		var enemy := ship.team != 0
		var top := -HEADER_HEIGHT if stacked else -Bar.BADGE_HEIGHT
		var badge := Rect2((rect.size.x - width) * .5, top, width, BADGE_HEIGHT)
		var ink: Color = LEVEL_INK[Level.tier(_level)]
		if prep_ally: ink = _prep_ink(Color("ffe5b5") if _level >= 40 else Color("e2f6ff"))
		draw_rect(badge, Color("1c090e") if enemy else Color("071620"))
		draw_rect(badge.grow(-.5), ink, false, 1.)
		draw_rect(Rect2(badge.position.x + 3, badge.end.y - 2, width - 6, 2), ENEMY_ACCENT if enemy else ALLY_ACCENT)
		draw_string(Level.tabular_font(), badge.position + Vector2(0, 11), _digits,
				HORIZONTAL_ALIGNMENT_CENTER, width, 12, ink, 0, TextServer.DIRECTION_LTR,
				TextServer.ORIENTATION_HORIZONTAL, 2.0)

	func transition(out: bool, kill_shatter := false) -> void:
		if out and leaving:
			return
		from_alpha = modulate.a
		from_scale = scale.x
		age = 0.
		leaving = out
		if leaving:
			z_index = 0
		reveal_age = INF
		shattered = out and kill_shatter
		if shattered:
			_setup_gpu_shatter()
		elif _shatter_quad != null:
			_shatter_quad.visible = false
		queue_redraw()

	func _setup_gpu_shatter() -> void:
		var rng := RandomNumberGenerator.new()
		var sid := ship.id if ship != null else 1
		rng.seed = hash([sid, roundi(clock * 1000.)])
		_impact_u = rng.randf_range(.24, .76)
		_shatter_level = maxi(1, int(state.get("level", 1)))
		var w := maxf(32., rect.size.x)
		var h := maxf(11., rect.size.y)
		var rail_w := maxf(16., float(state.get("width", w - 2.)))
		var trail_px := bar.trail if bar != null else (rail_w * .38)
		var trail_u := clampf(maxf(trail_px, rail_w * .24) / rail_w, .16, 1.0)
		var cap_u := clampf(float(state.get("cap", 0.35)), 0.0, 1.0)
		var enemy := 1 if (ship != null and ship.team != 0) else 0
		var stars := clampi(int(state.get("stars", 1)) - 1, 0, 2)

		if _shatter_quad == null:
			_shatter_quad = Node2D.new()
			_shatter_mat = ShaderMaterial.new()
			_shatter_mat.shader = SHATTER_SHADER
			_shatter_quad.material = _shatter_mat
			_shatter_quad.draw.connect(_draw_shatter_quad)
			add_child(_shatter_quad)
		_shatter_quad.visible = true
		_shatter_mat.set_shader_parameter("bar_size", Vector2(w, h))
		_shatter_mat.set_shader_parameter("hitstop_u", HITSTOP / EXIT_SHATTER)
		_shatter_mat.set_shader_parameter("impact_u", _impact_u)
		_shatter_mat.set_shader_parameter("trail_u", trail_u)
		_shatter_mat.set_shader_parameter("cap_u", cap_u)
		_shatter_mat.set_shader_parameter("team", enemy)
		_shatter_mat.set_shader_parameter("star_tier", stars)
		_shatter_mat.set_shader_parameter("seed", rng.randf_range(0.5, 97.5))
		_shatter_mat.set_shader_parameter("progress", 0.0)
		_shatter_quad.queue_redraw()

	func _draw_shatter_quad() -> void:
		var sz := Vector2(maxf(32., rect.size.x), maxf(11., rect.size.y))
		_shatter_quad.draw_rect(Rect2(-SHATTER_PAD, sz + SHATTER_PAD * 2.), Color.WHITE, true)

	func pose() -> void:
		if reveal_age < FILL_END:
			scale = Vector2.ONE
			position = rect.position
			modulate.a = 0. if reveal_age < 0. else 1.
			return
		if shattered:
			modulate.a = 1.
			scale = Vector2.ONE
			position = rect.position
			if age < HITSTOP:
				var shake := (1. - age / HITSTOP) * 1.8
				position.x += sin(age * 310.) * shake
				position.y += cos(age * 215.) * shake * .25
			if _shatter_mat != null:
				_shatter_mat.set_shader_parameter("progress", clampf(age / EXIT_SHATTER, 0., 1.))
			return
		var dur := EXIT if leaving else ENTER
		var raw_t := clampf(age / dur, 0., 1.)
		var ease_t := 1. - pow(1. - raw_t, 3.5)
		# Only a returning prep bar pulses. Live combat bars bypass this animation.
		var pulse := 0. if leaving else from_alpha * sin(PI * raw_t)
		var sx := clampf(lerpf(from_scale, .08 if leaving else 1., ease_t) - .10 * pulse, .05, 1.)
		var a_curve := smoothstep(.10, 1., raw_t) if leaving else smoothstep(0., .52, raw_t)
		modulate.a = clampf(lerpf(from_alpha, 0. if leaving else 1., a_curve) - .18 * pulse, 0., 1.) * occlusion
		scale = Vector2(sx, 1.)
		position = Vector2(roundf(rect.position.x + rect.size.x * .5 * (1. - sx)), rect.position.y)

	func _draw() -> void:
		if shattered:
			_draw_shatter_badge()
			return
		if reveal_age < FILL_END:
			_draw_reveal()
			return
		_draw_stack()
		if not header.is_empty() and not leaving:
			if stacked:
				_draw_combat_pips()
			else:
				_draw_header()
		if pips and not stacked:
			Icons.draw_pips(self, Rect2(Vector2.ZERO, rect.size), pips)

	func _draw_reveal() -> void:
		# Sweep the same layers and cells as the steady prep bar.
		var u := smoothstep(END_LOCK, FILL_END, reveal_age)
		if u > 0.: _draw_stack(u)
		var accent := ENEMY_ACCENT if ship.team != 0 else ALLY_ACCENT
		var ink := Color(accent.lerp(Color.WHITE, .78), 1. - u * .8)
		for x: float in [0., rect.size.x - 1.]:
			var edge := 0. if x == 0. else x - 3.
			draw_rect(Rect2(x, 0., 1., rect.size.y), ink)
			draw_rect(Rect2(edge, 0., 4., 1.), ink)
			draw_rect(Rect2(edge, rect.size.y - 1., 4., 1.), ink)

	func _prep_ink(color: Color) -> Color:
		# Cancel the idle rail's RGB dimming only on the rank. Keep parent fades and occlusion.
		return Color(color / self_modulate.r, .94)

	func _draw_combat_pips() -> void:
		# Fit three cells per flank, including the 1px backing on each side.
		var flank := floori((rect.size.x - _badge_width) * .5)
		var pitch := clampi(floori(flank / 3.), 3, 6)
		var pip_width := pitch - 2
		var left_y := -HEADER_HEIGHT + (11 if header.status_count > 1 else 5)
		var right_y := -HEADER_HEIGHT + (11 if header.status_count > 0 else 5)
		if header.promoted:
			var start := clampi(flank - 11, 0, 4)
			for i in 2:
				draw_rect(Rect2(start + i * 6, left_y, 4, 3), T2_TINT)
		elif header.is_sc:
			for i in 3:
				var cell := Rect2(1 + i * pitch, left_y, pip_width, 3)
				draw_rect(cell.grow_individual(1, 0, 1, 0), Color("08101a"))
				var fed := Color("f7c76b") if header.fed >= 2 else Color("6fd4ff")
				draw_rect(cell, fed if i < header.fed else Color("43596d"))
		for i in header.gear.size():
			var cell := Rect2(rect.size.x - 1 - pip_width - i * pitch, right_y, pip_width, 3)
			draw_rect(cell.grow_individual(1, 0, 1, 0), Color("08101a"))
			draw_rect(cell, JEWELS.get(header.gear[i], JEWELS[1]))
		if header.milestone and header.lock_alpha > .01:
			var ink := Color(LEVEL_INK[header.milestone], header.lock_alpha)
			draw_rect(Rect2(0, 0, 6, 1), ink)
			draw_rect(Rect2(RAIL_WIDTH - 4, 0, 6, 1), ink)

	func _draw_header() -> void:
		# All fittings share the existing 14px header. Critical status icons
		# have first claim on the cells immediately beside the digits.
		var middle := roundf(rect.size.x * .5)
		var gap := float(state.cell) * .5 + 6.
		var left := middle - gap - (16. if header.status_count > 1 else 0.)
		var right := middle + gap + (16. if header.status_count > 0 else 0.)
		if header.get("promoted", header.t2):
			var tint := _prep_ink(Color("f4d9a9")) if prep_ally else T2_TINT
			var tip := Vector2(left - 6., -11.)
			for dy: int in [0, 4]:
				var p := tip + Vector2.DOWN * dy
				var v := PackedVector2Array([p + Vector2(-4, 2.5), p, p + Vector2(4, 2.5)])
				draw_polyline(v, Level.ETCH, 2.4, true)
				draw_polyline(v, tint, 1.15, true)
		elif header.get("is_sc", false):
			# 1 base hull + 3 fed same-type copies -> T2 promotion: show 3 crisp merge-feed cells (0/3 .. 2/3).
			var fed: int = int(header.get("fed", 0))
			var pulse := 1. if stacked else .5 + .5 * sin(clock * 5.2)
			var cell_w := 5.
			var cell_h := 5.
			var pitch := 7.
			var start_x := roundf(left - 3. * pitch - 1.)
			var cy_slot := -10.
			for si in 3:
				var cell_r := Rect2(start_x + si * pitch, cy_slot, cell_w, cell_h)
				draw_rect(cell_r.grow(1.), Color(0.012, 0.025, 0.044, 0.92), true)
				if si < fed:
					var fill_c := Color("f7c76b") if fed >= 2 else Color("6fd4ff")
					if prep_ally:
						fill_c = _prep_ink(fill_c)
					draw_rect(cell_r, fill_c, true)
					draw_rect(Rect2(cell_r.position, Vector2(cell_w, 1.)), fill_c.lightened(.55), true)
				else:
					draw_rect(cell_r, Color(0.045, 0.082, 0.132, 0.86), true)
					var rim_c := Color("f5c56b", .48 + .42 * pulse) if (fed == 2 and si == 2) else Color("6f8da3", 0.56)
					draw_rect(cell_r, rim_c, false, 1.0)
		var gear_icons: Array = header.gear_icons
		if not gear_icons.is_empty():
			var icon_sz := 15. if prep_ally else 13.
			var step_x := icon_sz + 2.
			var top_y := -icon_sz - 1.
			for g: Dictionary in gear_icons:
				var q_val := int(g.get("quality", 1))
				var tint: Color = JEWELS.get(q_val, JEWELS[1])
				var box := Rect2(roundf(right + 1.), top_y, icon_sz, icon_sz)
				draw_rect(box.grow(1.), Color(0.010, 0.020, 0.036, 0.92), true)
				draw_rect(box, Color(0.032, 0.056, 0.088, 0.90), true)
				draw_rect(box, Color(tint, 0.46), false, 1.0)
				var tex := g.get("tex") as Texture2D
				if tex != null:
					draw_texture_rect(tex, box.grow(-1.), false)
				draw_rect(Rect2(box.position.x, box.end.y - 1.5, box.size.x, 1.5), Color(tint, 0.96), true)
				right += step_x
		else:
			for quality in header.gear:
				var c := Vector2(right + 3., -7.)
				var tint: Color = JEWELS.get(quality, JEWELS[1])
				var jewel := PackedVector2Array([c + Vector2(-.5,-2.25), c + Vector2(.5,-2.25),
						c + Vector2(2.25,-.5), c + Vector2(2.25,.5), c + Vector2(.5,2.25),
						c + Vector2(-.5,2.25), c + Vector2(-2.25,.5), c + Vector2(-2.25,-.5)])
				draw_polyline(jewel, Level.ETCH, 2., true)
				draw_colored_polygon(jewel, tint)
				draw_rect(Rect2(c - Vector2(1, 1.5), Vector2(2, 1)), tint.lightened(.72))
				right += 7.
		if header.milestone and header.lock_alpha > .01:
			var tick: int = header.cast_beat
			var ink: Color = Level.INK[header.milestone]
			var lock := Color(ink.lerp(Color.WHITE, .6 if tick < 2 else .08), 1. if tick < 7 else .45)
			lock.a *= header.lock_alpha
			for side: int in [-1, 1]:
				var x := (0. if side < 0 else rect.size.x) + side * (6. if tick == 0 else 3.)
				for edge: int in [-1, 1]:
					var p := Vector2(x, -1.5 if edge < 0 else rect.size.y + 1.5)
					draw_polyline(PackedVector2Array([p - Vector2(side * 6., 0), p,
							p - Vector2(0, edge * 4.)]), lock, 1.25, true)
				if header.milestone == 100:
					draw_rect(Rect2(x + side * 3., 2., 1., rect.size.y - 4.), Color(Level.GOLD, header.lock_alpha))

	func _draw_shatter_badge() -> void:
		# Synchronize the overhead level digit with the kinetic sever: crisp hitstop flash, then horizontal slit-wipe fade.
		if age > HITSTOP + .18:
			return
		var u := clampf((age - HITSTOP) / .18, 0., 1.) if age >= HITSTOP else 0.
		var alpha := 1. - smoothstep(0., 1., u)
		if alpha <= .01:
			return
		var num_f := Level.tabular_font()
		var fs := 12
		var digits := str(_shatter_level)
		var dig_w := ceilf(num_f.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var width := maxf(float(digits.length() * 8 + 2), dig_w + 4.)
		var slip := (1. - exp(-u * 9.)) * (6. if _impact_u < .5 else -6.)
		var anchor := Vector2(rect.size.x * .5 + slip, 0.)
		var at := Vector2(roundf(anchor.x - width * .5), roundf(anchor.y - 4.))
		var rank := Level.tier(_shatter_level)
		var base_ink: Color = Color("fff2cb") if rank == 100 else Level.INK[rank]
		var hot_flash := 1. - age / HITSTOP if age < HITSTOP else (1. - u) * .45
		var ink := base_ink.lerp(Color.WHITE, clampf(.24 + hot_flash * .76, 0., 1.))
		var etch := Color(0.012, 0.027, 0.047, alpha * .95)
		if u > .05:
			var line_w := (dig_w + 10.) * (1. - u * .65)
			draw_line(Vector2(anchor.x - line_w * .5, anchor.y - 7.),
					Vector2(anchor.x + line_w * .5, anchor.y - 7.),
					Color(ink, alpha * .42), 1.0, false)
		draw_string_outline(num_f, at + Vector2.DOWN, digits, HORIZONTAL_ALIGNMENT_CENTER,
				width, fs, 2, etch, 0, TextServer.DIRECTION_LTR, TextServer.ORIENTATION_HORIZONTAL, 2.0)
		draw_string(num_f, at, digits, HORIZONTAL_ALIGNMENT_CENTER, width, fs,
				Color(ink, alpha), 0, TextServer.DIRECTION_LTR, TextServer.ORIENTATION_HORIZONTAL, 2.0)


static var _name_font: FontVariation
static var _name_base: Font


static func _nameplate_font() -> FontVariation:
	var base := FONT.heavy()
	if _name_font == null or _name_base != base:
		var fv := FontVariation.new()
		fv.base_font = base
		fv.opentype_features = {"tnum": 1, "kern": 0}
		fv.spacing_glyph = 1
		fv.variation_transform = Transform2D(Vector2(0.96, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
		_name_base = base
		_name_font = fv
	return _name_font


var camera: Camera3D
var visuals: Dictionary
var selected_ship: Callable
var ui_occluders: Callable
var locked_id := -1
var top_margin := 8.0
var combat := false
var enemy_bars_hidden := false
var elapsed := 0.0
var status := Status.new()
var bars := {}
var popups := {}
var rows := {}
var kills := {}
var _clock := 0.0
var _levels := {}
var _surges := {}
var _gain_hint := {}
## 被按住显示的等级（舰船 id → 显示等级）：皇权流星飞抵前维持旧等级，落地释放后再跳级。
var level_holds := {}


func hold_level(id: int, level: int) -> void:
	level_holds[id] = maxi(1, level)
	_levels[id] = maxi(1, level)


func release_level_hold(id: int) -> void:
	level_holds.erase(id)
var _gain_leader := {}
var _cast_locks := {}
var beam_paths := PackedVector2Array()
var number_exclusions: Array[Rect2] = []
var _cast_fx
var _attackers := {}
var _bypass: Dictionary[int, Vector2] = {}
var _beam_points := PackedVector3Array()
var _last_view: Transform3D
var _last_projection: Projection
var _last_size: Vector2
var _targets := {}
var _occupied: Array[Rect2] = []
var _slots: Array[Rect2] = []
var _had_overlay := false
var _destroyed := {}
var _faces: Dictionary[int, MeterFace] = {}
var _prep := {}
var _staging := true
var _departures := {}
var _enemy_departures := {}
var _finished := false
var _initial_selection: EveShip
var _picked_id := -1
var _occlusion := {}
var _press := Vector2.INF


func _ready() -> void:
	# Project after the orbit camera and the interpolated visual transforms.
	process_priority = 50
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func reset(entering_combat := false) -> void:
	if is_instance_valid(_cast_fx):
		_cast_fx.clear()
	for id in _faces.keys():
		if entering_combat and visuals.has(id) and _faces[id].ship == visuals[id].ship:
			_faces[id].transition(false)
		else:
			_faces[id].queue_free()
			_faces.erase(id)
	combat = false
	_finished = false
	_staging = true
	_clock = 0.0
	_levels.clear()
	level_holds.clear()
	_surges.clear()
	_gain_hint.clear()
	_gain_leader.clear()
	_cast_locks.clear()
	beam_paths.clear()
	number_exclusions.clear()
	locked_id = -1
	_picked_id = -1
	_occlusion.clear()
	_initial_selection = null
	_press = Vector2.INF
	elapsed = 0.0
	bars.clear()
	popups.clear()
	rows.clear()
	kills.clear()
	_attackers.clear()
	_bypass.clear()
	_targets.clear()
	_destroyed.clear()
	_prep.clear()
	_departures.clear()
	_enemy_departures.clear()
	status = Status.new()
	queue_redraw()


func set_enemy_bars_hidden(hidden: bool) -> void:
	if enemy_bars_hidden == hidden:
		return
	enemy_bars_hidden = hidden
	if enemy_bars_hidden and not combat:
		_clear_enemy_noncombat_popups()
	queue_redraw()


func _clear_enemy_noncombat_popups() -> void:
	for id in popups.keys():
		var is_enemy := false
		if visuals.has(id) and visuals[id].ship != null and visuals[id].ship.team != 0:
			is_enemy = true
		elif _prep.has(id) and int(_prep[id].get("team", 0)) != 0:
			is_enemy = true
		elif _enemy_departures.has(id):
			is_enemy = true
		if is_enemy:
			popups.erase(id)
			_departures.erase(id)
			_enemy_departures.erase(id)


func begin() -> void:
	reset(true)
	combat = true
	Icons.medal(1)
	# The campaign pre-fills its dossier with the first friendly ship.
	# Only reveal a combat label once the player chooses a ship.
	if selected_ship.is_valid():
		_initial_selection = selected_ship.call()
	for id in visuals:
		_levels[id] = int(visuals[id].ship.get_meta(Level.META, 0))
		trigger(id, "start")


func finish(winner: int) -> void:
	_finished = true
	if is_instance_valid(_cast_fx):
		_cast_fx.clear()
	_cast_locks.clear()
	_surges.clear()
	_gain_hint.clear()
	_gain_leader.clear()
	status = Status.new()
	# Battle teardown cancels every remaining cast before publishing the result.
	for bar: Bar in bars.values():
		bar.interrupt_age = 10.
	if winner < 0: return
	for id in visuals:
		var ship: EveShip = visuals[id].ship
		if ship.alive or popups.has(id):
			trigger(id, "victory" if ship.team == winner else "defeat")


func trigger(id: int, key: String) -> void:
	if not Icons.GLYPHS.has(key): return
	# Coalesce multi-target procs of one kind instead of stacking identical art.
	var group: Dictionary = popups.get_or_add(id, {})
	if not group.has(key):
		group[key] = 0.0


func depart(id: int, world_position: Vector3) -> void:
	var is_enemy: bool = (visuals.has(id) and visuals[id].ship != null and visuals[id].ship.team != 0) \
			or (_prep.has(id) and int(_prep[id].get("team", 0)) != 0) \
			or _enemy_departures.has(id)
	if enemy_bars_hidden and not combat and is_enemy:
		popups.erase(id)
		_departures.erase(id)
		_enemy_departures.erase(id)
		return
	if is_enemy:
		_enemy_departures[id] = true
	_departures[id] = world_position
	popups.erase(id)
	trigger(id, "salvage")


func advance(delta: float) -> void:
	_clock += delta
	if not _gain_hint.is_empty() and _clock >= _gain_hint.until:
		_gain_hint.clear()
	if is_instance_valid(_cast_fx):
		_cast_fx.advance(delta)
	for id in _surges.keys():
		if _clock >= _surges[id].until:
			_surges.erase(id)
	for id in _cast_locks.keys():
		if _clock >= _cast_locks[id].until:
			_cast_locks.erase(id)
	for id in _faces.keys():
		var face := _faces[id]
		face.age += delta
		if face.leaving:
			var limit := MeterFace.EXIT_SHATTER if face.shattered else MeterFace.EXIT
			if face.age >= limit:
				face.queue_free()
				_faces.erase(id)
			else:
				face.pose()
				if face.shattered:
					face.queue_redraw()
	for id in bars:
		bars[id].advance(delta)
	for id in popups.keys():
		var group: Dictionary = popups[id]
		for key in group.keys():
			group[key] += delta
			if group[key] >= (Icons.MEDAL_TIME if key == "kill" else Icons.LIFETIME):
				group.erase(key)
		if group.is_empty():
			popups.erase(id)
			_departures.erase(id)
			_enemy_departures.erase(id)


func on_attack(event: Dictionary) -> void:
	if not event.hit or event.damage <= 0: return
	# The simulator publishes the lethal hit before confirming destruction.
	# Only consume that hit once, never a stale hit from a different ship.
	if event.get("lethal", false):
		_attackers[event.target_id] = event.source_id
	if combat and not bars.has(event.target_id):
		bars[event.target_id] = Bar.new()
	var bar: Bar = bars.get(event.target_id)
	if bar:
		var layers: Dictionary = event.get("layers", EMPTY)
		# Damage was settled before this receipt. Record it even if a same-tick
		# repair will hide the loss from the next pair of projected HP samples.
		var visual: EveShipVisual = visuals.get(event.target_id)
		if combat and visual and visual.ship.has_meta(&"sc_v21") and visual.ship.hp.shield > 0.:
			var hits: Vector2 = _bypass.get(event.target_id, Vector2.ZERO)
			if layers.get(&"armor", 0.) > 0.: hits.x = _clock + BYPASS_TIME
			if layers.get(&"hull", 0.) > 0.: hits.y = _clock + BYPASS_TIME
			if hits != Vector2.ZERO: _bypass[event.target_id] = hits
		if layers.get(&"hull", 0.) <= 0. or layers.get(&"armor", 0.) > 0. or layers.get(&"shield", 0.) > 0.:
			bar.hit_age = 0.0
		if &"shield" in event.get("breaks", NO_SLOTS):
			bar.shatter()


func destroyed(ship: EveShip) -> void:
	_bypass.erase(ship.id)
	_levels.erase(ship.id)
	_surges.erase(ship.id)
	if _gain_hint.get("id") == ship.id: _gain_hint.clear()
	_cast_locks.erase(ship.id)
	_destroyed[ship.id] = true
	if _faces.has(ship.id):
		_faces[ship.id].transition(true, true)
	trigger(ship.id, "death")
	if _attackers.has(ship.id):
		var killer: int = _attackers[ship.id]
		_attackers.erase(ship.id)
		kills[killer] = kills.get(killer, 0) + 1
		# A second kill during the first pop immediately promotes the crest.
		popups.get_or_add(killer, {})["kill"] = 0.


func notify_combat_gain(ship_id: int, value: String) -> void:
	if combat and not _finished and not value.is_empty():
		_gain_hint = {"id":ship_id, "value":value, "until":_clock + SURGE_TIME}


func notify_evolved_cast(ship_id: int, milestone: int, skill_name: String) -> void:
	var tier := Level.tier(milestone)
	if tier and not _finished:
		_cast_locks[ship_id] = {"milestone":tier, "skill":skill_name, "until":_clock + LOCK_TIME}


func _cast_started(event: Dictionary) -> void:
	var visual: EveShipVisual = visuals.get(event.source_id)
	if not is_instance_valid(visual) or not visual.ship.alive or _finished: return
	var ship := visual.ship
	var tier := Level.tier(int(ship.get_meta(Level.META, 0)))
	if not tier: return
	var skill := str(event.get("skill_name", SkillMeta.design(str(ship.ship_key)).get("skill_name", ship.ship_name)))
	var host := camera.get_parent() as EveBattleArena if is_instance_valid(camera) else null
	if not combat or not host or not is_inside_tree():
		notify_evolved_cast(ship.id, tier, skill)
		return
	# Only a real Star Chess cast needs the spatial controller. Keep the
	# shared campaign HUD independent of Star Chess surface initialization.
	if not is_instance_valid(_cast_fx):
		_cast_fx = load("res://scripts/starchess/sc_trigger_fx.gd").new()
		_cast_fx.manual_clock = true
		_cast_fx.z_index = -1
		add_child(_cast_fx)
		_cast_fx.setup(host)
	_cast_fx.play_evolved_cast(visual.fx_center_world(), skill, tier, visual)


func on_skill(e: Dictionary) -> void:
	# The live simulator publishes "start". Preview and scripted casts can
	# publish a minimal "begin" with no serial, duration or target.
	if bool(e.get("extend", false)):
		status.on_skill(e)
		return
	if e.kind in ["begin", "start"]:
		_cast_started(e)
	status.on_skill(e)
	if e.kind == "start" or e.kind == "cancel":
		if not bars.has(e.source_id): bars[e.source_id] = Bar.new()
		var bar: Bar = bars[e.source_id]
		if e.kind == "start":
			bar.discharge()
		else:
			bar.interrupt()
	elif e.kind == "repair" and e.amount > 0. and bars.has(e.target_id):
		# A second hit may conceal the repair in this frame's net HP.
		var bar: Bar = bars[e.target_id]
		if bar.heal_age > .16: bar.heal_age = 0.


## The prep controller rebuilds the entire friendly fleet with new IDs
## even for a single move. Match unchanged copies first, then upgrades.
func _sync_prep() -> void:
	var changed := _prep.size() != visuals.size()
	for id in visuals:
		var visual: EveShipVisual = visuals[id]
		if not _prep.has(id) or _prep[id].star != visual.ship.star:
			changed = true
		else:
			_prep[id].position = visual.global_position
	if not changed:
		_staging = false
		return
	var next := {}
	var old := _prep.duplicate()
	var added := []
	for id in visuals:
		var visual: EveShipVisual = visuals[id]
		var ship := visual.ship
		next[id] = {"key":ship.ship_key, "star":ship.star, "team":ship.team,
				"position":visual.global_position}
		var match_id := _find_copy(old, next[id], false)
		if match_id < 0:
			added.append(id)
		else:
			old.erase(match_id)
			if id != match_id and popups.has(match_id):
				popups[id] = popups[match_id]
				popups.erase(match_id)
	for id in added:
		var hide_enemy := enemy_bars_hidden and not combat and int(next[id].team) != 0
		var match_id := _find_copy(old, next[id], true)
		if match_id >= 0:
			if not hide_enemy and not visuals[id].ship.has_meta(Level.META):
				trigger(id, "upgrade")
			# Other copies consumed by this refit aren't sales.
			while match_id >= 0:
				old.erase(match_id)
				if id != match_id: popups.erase(match_id)
				match_id = _find_copy(old, next[id], true)
		elif not hide_enemy and not visuals[id].ship.has_meta(Level.META):
			trigger(id, "prep" if _staging else "deploy")
	for id in old:
		if enemy_bars_hidden and not combat and int(old[id].team) != 0:
			popups.erase(id)
			_departures.erase(id)
			_enemy_departures.erase(id)
		else:
			if int(old[id].team) != 0:
				_enemy_departures[id] = true
			depart(id, old[id].position)
	_prep = next
	_staging = false


static func _find_copy(previous: Dictionary, unit: Dictionary, upgrading: bool) -> int:
	for id in previous:
		var other: Dictionary = previous[id]
		if unit.team == other.team and unit.key == other.key:
			if unit.star == other.star and not upgrading: return id
			if unit.star > other.star and upgrading: return id
	return -1


## Observe clicks without consuming input intended for the dossier or camera.
## The showcase has no dossier, so it can also select a hull or its bar.
func _unhandled_input(event: InputEvent) -> void:
	if not combat or not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_press = event.position
		return
	if _press.distance_to(event.position) > 6: return
	_picked_id = -1
	var nearest := 60.0
	for id in rows:
		if rows[id].state.is_empty(): continue
		var distance: float = rows[id].center.distance_to(event.position / scale)
		if rows[id].bar_rect.has_point(event.position / scale):
			_picked_id = id
			break
		if distance < nearest:
			nearest = distance
			_picked_id = id


func _process(delta: float) -> void:
	if not is_instance_valid(camera): return
	if not combat: _sync_prep()
	for id in bars.keys():
		if not visuals.has(id): bars.erase(id)
	# Cancel fractional canvas stretch for the draw calls. Keep design sizing
	# at desktop resolutions, with a physical pixel floor on small screens.
	var stretch := get_viewport().get_final_transform().get_scale().x
	var pixel_scale := maxf(1.0, roundf(stretch))
	# In tiny viewports the pixel floor can make a meter's hit target wider
	# than the entire field. Leave at least four rails of picking space.
	var max_scale := maxf(1., get_viewport_rect().size.x / (4. * Bar.WIDTH))
	scale = Vector2.ONE * minf(pixel_scale / stretch, max_scale)
	var view := get_viewport_rect().size / scale
	var bounds := Rect2(Vector2(6,top_margin/scale.y), view - Vector2(12,top_margin/scale.y+6))
	var mouse := get_viewport().get_mouse_position() / scale
	var selection: EveShip = selected_ship.call() if selected_ship.is_valid() else null
	if selection != _initial_selection:
		_initial_selection = null
	if selection == _initial_selection:
		selection = visuals[_picked_id].ship if visuals.has(_picked_id) else null
	project(bounds, mouse, selection, delta)


func _project_beams() -> void:
	beam_paths.clear()
	if not combat: return
	var host := camera.get_parent() as EveBattleArena
	_beam_points.clear()
	if host and is_instance_valid(host.battle_fx):
		host.battle_fx.append_combat_vectors(_beam_points)
	if is_instance_valid(_cast_fx):
		_cast_fx.append_combat_vectors(_beam_points)
	for i in range(0, _beam_points.size(), 2):
		var a := _beam_points[i]
		var b := _beam_points[i + 1]
		var behind_a := camera.is_position_behind(a)
		var behind_b := camera.is_position_behind(b)
		if behind_a and behind_b: continue
		if behind_a or behind_b:
			var plane := Plane(-camera.global_basis.z, camera.global_position - camera.global_basis.z * camera.near)
			var clipped = plane.intersects_segment(a, b)
			if clipped == null: continue
			if behind_a: a = clipped
			else: b = clipped
		beam_paths.append(camera.unproject_position(a) / scale)
		beam_paths.append(camera.unproject_position(b) / scale)


# Separating axes for a finite segment and an axis-aligned bar or label.
# Testing only the endpoints misses unrelated ships midway along a shot.
static func crosses(box: Rect2, a: Vector2, b: Vector2) -> bool:
	if maxf(a.x, b.x) < box.position.x or minf(a.x, b.x) > box.end.x \
			or maxf(a.y, b.y) < box.position.y or minf(a.y, b.y) > box.end.y:
		return false
	var n := (b - a).orthogonal()
	return absf(n.dot(box.get_center() - a)) <= n.abs().dot(box.size) * .5


func crosses_beam(box: Rect2) -> bool:
	for i in range(0, beam_paths.size(), 2):
		if crosses(box, beam_paths[i], beam_paths[i + 1]): return true
	return false


# Count visible paths, not the number of ships in the simulation. A
# crowded fire lane or a narrow viewport leaves room for only two sums.
func damage_number_limit() -> int:
	return 2 if beam_paths.size() >= 8 or get_viewport_rect().size.x / scale.x < 1200. else 3


func bounds_current() -> bool:
	return camera.get_camera_transform() == _last_view and camera.get_camera_projection() == _last_projection \
			and get_viewport_rect().size == _last_size


func pick_bounds(visual: EveShipVisual, reuse: bool) -> Rect2:
	# Picking needs the unclipped hull in viewport pixels. Never reuse a
	# projection across a zoom, orbit, resize, replaced model or moving hull.
	if reuse:
		var prior: Dictionary = rows.get(visual.ship.id, EMPTY)
		if prior.get("root") == visual.hull_root and prior.get("pose") == visual.hull_root.global_transform:
			return prior.raw_hull
	return visual.hud_screen_bounds(camera)


func project(bounds: Rect2, mouse: Vector2, selection: EveShip, delta := 1. / 60.) -> void:
	_project_beams()
	# Clamp meters to the safe area while tracking hulls across the full viewport.
	var screen := Rect2(Vector2.ZERO, get_viewport_rect().size / scale)
	var name_bounds := bounds.intersection(screen.grow(-4.))
	var reuse := bounds_current()
	_last_view = camera.get_camera_transform()
	_last_projection = camera.get_camera_projection()
	_last_size = get_viewport_rect().size
	var targets := _targets
	targets.clear()
	var previous := rows
	var overlay := false
	var front_z := -INF
	var hover_id := -1
	var nearest := INF
	var hide_enemies := enemy_bars_hidden and not combat
	if hide_enemies:
		_clear_enemy_noncombat_popups()
	for id in visuals:
		var visual: EveShipVisual = visuals[id]
		var ship := visual.ship
		if hide_enemies and ship.team != 0:
			popups.erase(id)
			continue
		if ship.alive and _destroyed.erase(id):
			trigger(id, "revive")
		if ship.alive and ship.team != 0:
			front_z = maxf(front_z, ship.body.position.z)
		if not ship.alive and not popups.has(id): continue
		if camera.is_position_behind(visual.global_position): continue
		var live := combat and ship.alive
		if not live and (not visual.label_root.visible or (ship.alive and not visual.is_visible_in_tree())):
			continue
		var raw := pick_bounds(visual, reuse)
		var rect := Rect2(raw.position / scale, raw.size / scale)
		var clip := screen if live else bounds
		if not rect.intersects(clip): continue
		# Anchor partially visible ships to the part still on screen.
		rect = rect.intersection(clip)
		targets[id] = {"hull":rect, "raw_hull":raw, "pose":visual.hull_root.global_transform, "root":visual.hull_root}
		var distance := mouse.distance_squared_to(rect.get_center())
		if ship.alive and distance < nearest and (rect.grow(4).has_point(mouse) or
				(rows.has(id) and rows[id].bar_rect.has_point(mouse))):
			nearest = distance
			hover_id = id
	for id in _departures:
		if hide_enemies and _enemy_departures.has(id):
			continue
		var at: Vector3 = _departures[id]
		if camera.is_position_behind(at): continue
		var p := camera.unproject_position(at) / scale
		if bounds.has_point(p):
			targets[id] = {"hull":Rect2(p, Vector2.ZERO)}
	rows = {}
	var compact := screen.size.x < 1500
	_occupied.clear()
	_slots.clear()
	var target_ids := targets.keys()
	if combat:
		target_ids.sort()
	for id in target_ids:
		var item: Dictionary = targets[id]
		rows[id] = item
		var rect: Rect2 = item.hull
		var gap := clampf(ceilf(rect.size.y * .11), 9., 21.) if combat else 6.
		var anchor := Vector2(rect.get_center().x, rect.position.y - gap).round()
		item.anchor = anchor
		if not visuals.has(id) or not visuals[id].ship.alive: continue
		if not bars.has(id): bars[id] = Bar.new()
		if combat and rect.has_area():
			# Only floating glyphs avoid hulls and meters.
			_occupied.append(rect.grow(4.))
	for id in target_ids:
		var visual: EveShipVisual = visuals.get(id)
		var ship := visual.ship if visual else null
		var alive := ship != null and ship.alive
		var label := ""
		var effects: Dictionary = EMPTY
		var state: Dictionary = EMPTY
		var stacked := alive and combat and ship.has_meta(&"sc_v21")
		var prior: Dictionary = previous.get(id, EMPTY)
		var shown_level := int(level_holds.get(id, 0)) if alive else 0
		if alive:
			var width := RAIL_WIDTH if stacked else Bar.rail_width(ship, compact)
			state = bars[id].sample(ship, elapsed, width, shown_level)
			if combat and not _finished:
				effects = status.active(ship, elapsed)
			if id == hover_id or id == locked_id or selection == ship:
				label = ship.ship_name
		var icons := Status.overhead(effects) if not effects.is_empty() else NO_SLOTS
		if not icons.is_empty():
			var old_effects: Dictionary = prior.get("effects", EMPTY)
			for key in icons:
				effects[key].appeared = old_effects.get(key, EMPTY).get("appeared", _clock)
		var pops: Dictionary = popups.get(id, EMPTY)
		var level := int(ship.get_meta(Level.META, 0)) if alive else 0
		if alive and shown_level > 0:
			level = shown_level
		var meter := Vector2(RAIL_WIDTH + 2, STACK_HEIGHT) if stacked else (Bar.dimensions(state) if alive else Vector2.ZERO)
		var header_height := HEADER_HEIGHT if stacked else Bar.BADGE_HEIGHT
		var footprint := meter + Vector2(0, header_height) if alive else meter
		var size := footprint
		var item: Dictionary = rows[id]
		if not label.is_empty():
			var lf := _nameplate_font()
			var fs := FONT.s(13)
			item.font = lf
			item.font_size = fs
			if prior.get("label") == label and prior.get("font") == lf and prior.get("font_size") == fs:
				item.text_size = prior.text_size
				item.line_height = prior.line_height
				item.descent = prior.descent
			else:
				item.text_size = lf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).ceil()
				item.line_height = ceilf(lf.get_ascent(fs) + lf.get_descent(fs))
				item.descent = ceilf(lf.get_descent(fs))
			size.y += maxf(item.text_size.y, item.line_height) + 6.
			size.x = maxf(size.x, item.text_size.x + 16)
		var hull: Rect2 = item.hull
		var anchor: Vector2 = item.anchor
		var locked: bool = id == locked_id or selection == ship
		var reserve_name := combat and locked and not label.is_empty()
		# Clamp the whole meter, including its badge, before laying out floating glyphs.
		if reserve_name: footprint.y = size.y
		var ideal := Rect2(anchor - Vector2(meter.x * .5, footprint.y), footprint)
		ideal.position = ideal.position.clamp(bounds.position.ceil(), (bounds.end - ideal.size).floor()).round()
		var box := ideal
		var bar_rect := Rect2(Vector2(box.position.x, box.end.y - meter.y), meter)
		if reserve_name:
			box = _nameplate_box(bar_rect, size, name_bounds)
		if combat and alive:
			_occupied.append(box.grow_individual(6., 2., 6., 2.))
			_slots.append(box)
		if not label.is_empty() and not reserve_name:
			box = _nameplate_box(bar_rect, size, name_bounds)
		item.box = box
		item.center = hull.get_center()
		item.ship = ship
		item.bar_rect = bar_rect
		item.level = level
		item.locked = locked
		item.hovered = id == hover_id
		item.label = label
		item.effects = effects
		item.icons = icons
		item.state = state
		item.stacked = stacked
		item.pops = pops
		overlay = overlay or (alive and (item.locked or item.hovered)) or not icons.is_empty() or not pops.is_empty()

	# Timing glyphs reserve only their actual width and rise. A brief
	# activation should never move a health bar, even on a crowded approach.
	if combat and rows.has(hover_id) and not rows[hover_id].locked:
		_occupied.append(rows[hover_id].box)
	for id in rows:
		var item: Dictionary = rows[id]
		if item.pops.is_empty(): continue
		var count: int = item.pops.size() - int(item.pops.has("kill"))
		var size := Vector2(count * Icons.STEP, Icons.HEIGHT if count else 0)
		var top := Vector2(item.box.get_center().x, item.box.position.y - 3)
		var ideal := Rect2((top - Vector2(size.x / 2, size.y)).round(), size)
		ideal.position = ideal.position.clamp(bounds.position.ceil(), (bounds.end-size).floor())
		if combat and count > 0:
			# Reserve the full rise and leave room for the animated corner ticks.
			var popup := place(ideal, _occupied, bounds)
			if _intersects_any(popup, _occupied):
				popup = place(ideal, _slots, bounds, true)
			_occupied.append(popup.grow(4.))
			_slots.append(popup.grow(4.))
			ideal = popup
		item.popup_box = ideal
		if item.state.is_empty():
			item.box = item.popup_box
	number_exclusions.clear()
	if ui_occluders.is_valid():
		var inv := get_global_transform_with_canvas().affine_inverse()
		for raw_rect in ui_occluders.call():
			if raw_rect is Rect2:
				var occ_r: Rect2 = raw_rect
				if occ_r.has_area():
					number_exclusions.append(inv * occ_r)
	for occ_id in _occlusion.keys():
		if not rows.has(occ_id):
			_occlusion.erase(occ_id)
	for id in rows:
		var item: Dictionary = rows[id]
		# Solid panels already paint over the combat layer. Keep their masks
		# for floating numbers, and use beams only to suppress extra labels.
		if combat and not item.state.is_empty():
			item.occlusion = 1.
			item.covered = false
			item.in_beam = (item.locked or item.hovered) and crosses_beam(item.bar_rect.grow(BEAM_CLEARANCE / scale.x))
			continue
		var probe: Rect2 = item.box.grow(6.)
		var blocked := false
		for occ in number_exclusions:
			if occ.intersects(probe):
				blocked = true
				break
		var target_occ := 0.0 if blocked else 1.0
		if not _occlusion.has(id) or delta >= .24:
			_occlusion[id] = target_occ
		else:
			_occlusion[id] = move_toward(float(_occlusion[id]), target_occ, delta / (.14 if blocked else .20))
		var occ_a := float(_occlusion[id])
		item.occlusion = occ_a
		item.covered = blocked
		if not item.state.is_empty():
			var was_hidden: bool = previous.get(id, EMPTY).get("covered", true)
			if item.ship.team != 0 and not item.covered and was_hidden:
				# The caliper sweep handles this reveal. A second opacity ramp
				# would dim the finished gauge as soon as the sweep hands off.
				_occlusion[id] = 1.
				item.occlusion = 1.
				# Prep uses preview berths, independent of the card's combat cell.
				item.reveal_delay = ROW_STAGGER if item.ship.body.position.z < front_z - 1. else 0.
		if occ_a < .25 and not item.get("locked", false):
			item["hovered"] = false
	# Keep damage numbers clear of hulls, nameplates and timing glyphs.
	if combat:
		for id in rows:
			var item: Dictionary = rows[id]
			number_exclusions.append(item.hull.grow(14. / scale.x))
			number_exclusions.append(item.box.grow(5.))
			if item.has("popup_box"): number_exclusions.append(item.popup_box.grow(5.))
	_sync_faces(delta)
	_gain_leader.clear()
	if combat and not _finished:
		_place_gain(bounds)
	# Faces have their own retained draw lists. Clear the last overlay frame once.
	overlay = overlay or not _gain_leader.is_empty()
	if overlay or _had_overlay: queue_redraw()
	_had_overlay = overlay


func _header(ship: EveShip, level: int, status_count: int, face: MeterFace) -> Dictionary:
	if level <= 0:
		return EMPTY
	var id := ship.id
	var previous := int(_levels.get(id, level))
	_levels[id] = level
	if combat and not _finished and level > previous:
		var gain := level - previous + int(_surges.get(id, {}).get("gain", 0))
		_surges[id] = {"gain":gain, "until":_clock + SURGE_TIME}
	elif level < previous:
		_surges.erase(id)
		if _gain_hint.get("id") == id: _gain_hint.clear()
	# The adapter stores effect params in sc_equipment. Original slot IDs
	# and their rarities live on the card, backed by the compiled table.
	var card: Dictionary = ship.get_meta(&"sc_card_ref", EMPTY)
	var slots: Array = card.equips if card.has("equips") else ship.get_meta(&"sc_equipment", NO_SLOTS)
	var t2 := bool(ship.get_meta(&"sc_t2", false))
	var promoted := bool(ship.get_meta(&"sc_promoted", t2)) \
			or bool(card.get("tech_upgraded", false)) or int(card.get("copies", 1)) >= 4
	var fed := clampi(int(card.get("copies", 1)) - 1, 0, 3)
	var is_sc := ship.has_meta(Level.META) and not card.is_empty()
	var old := face.header
	var surge: Dictionary = _surges.get(id, EMPTY)
	var cast: Dictionary = _cast_locks.get(id, EMPTY)
	# Snapshot mutable slots so in-place refits invalidate cached textures too.
	var refit := old.is_empty() or face.equipment != slots
	if not refit and old.status_count == status_count and old.t2 == t2 and old.promoted == promoted \
			and old.fed == fed and old.is_sc == is_sc and not old.milestone and not old.gain \
			and surge.is_empty() and cast.is_empty():
		return old
	var cast_age := _clock + LOCK_TIME - float(cast.get("until", 0.))
	var header := {"t2":t2, "promoted":promoted, "fed":fed, "is_sc":is_sc, "status_count":status_count,
			"gain":surge.get("gain", 0), "beat":clampi(floori((_clock + SURGE_TIME - float(surge.get("until", 0.))) * 30.), 0, 13),
			"milestone":cast.get("milestone", 0), "cast_beat":floori(cast_age * 30.),
			"lock_alpha":1. - smoothstep(.012, PRELOCK, cast_age) if combat else 1.}
	if not refit:
		header.gear = old.gear
		header.gear_icons = old.gear_icons
		return header
	face.equipment = slots.duplicate(true)
	var gear := PackedInt32Array()
	var gear_icons: Array = []
	for slot in slots:
		var key := str(slot.get("id", "")) if slot is Dictionary else str(slot)
		var item := EQUIPMENT.find(key)
		var quality := int(slot.get("quality", item.get("quality", 1))) if slot is Dictionary else int(item.get("quality", 1))
		if not key.is_empty() or (slot is Dictionary and not slot.is_empty()):
			gear.append(quality)
			var src_dict: Dictionary = slot if (slot is Dictionary and not slot.is_empty()) else item
			if not src_dict.is_empty():
				gear_icons.append({"tex": HARDWARE.display_texture(HARDWARE.equip_texture(src_dict)), "quality": quality})
		if gear.size() == 3:
			break
	header.gear = gear
	header.gear_icons = gear_icons
	return header


# One lateral readout for the entire frame. Measured deltas take priority
# over event receipts, which may describe the very same level change.
func _place_gain(bounds: Rect2) -> void:
	var id := int(_gain_hint.get("id", -1))
	for candidate in _surges:
		if not rows.has(candidate) or rows[candidate].covered: continue
		if not _surges.has(id) or _surges[candidate].until > _surges[id].until:
			id = candidate
	if not rows.has(id) or rows[id].covered or rows[id].state.is_empty(): return
	var gain: Dictionary = _surges.get(id, _gain_hint)
	if gain.is_empty(): return
	var value: String = "+%d Lv" % gain.gain if gain.has("gain") else gain.value
	var font := FONT.heavy()
	var size := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).ceil()
	var hull: Rect2 = rows[id].hull
	var px := 1. / scale.x
	var sign_x := 1. if hull.get_center().x > bounds.get_center().x else -1.
	for side: float in [sign_x, -sign_x]:
		var edge := hull.end.x if side > 0. else hull.position.x
		var x := edge + side * GAIN_OFFSET * px - (size.x if side < 0. else 0.)
		for fraction: float in [.5, .75, .25]:
			var y := lerpf(hull.position.y, hull.end.y, fraction)
			var box := Rect2(Vector2(x, y - size.y * .5).round(), size)
			var tick := Vector2(edge + side * 18. * px, floorf(y) + .5 * px)
			var occupied := box.expand(tick).grow(2. * px)
			if not bounds.encloses(occupied) or number_exclusions.any(occupied.intersects) or crosses_beam(occupied):
				continue
			var age := _clock + SURGE_TIME - float(gain.until)
			var alpha := smoothstep(PRELOCK, .085, age) * (1. - smoothstep(.28, SURGE_TIME, age))
			_gain_leader = {"tick":tick, "end":tick + Vector2.RIGHT * side * 18. * px,
					"at":box.position + Vector2.DOWN * ceilf(font.get_ascent(12)),
					"value":value, "alpha":alpha * rows[id].occlusion}
			number_exclusions.append(occupied)
			return


func _sync_faces(delta: float) -> void:
	var hide_enemies := enemy_bars_hidden and not combat
	for id in _faces.keys():
		var face := _faces[id]
		if face.leaving:
			continue
		if not face.ship.alive:
			face.transition(true, combat)
		elif not visuals.has(id):
			face.queue_free()
			_faces.erase(id)
		elif hide_enemies and face.ship != null and face.ship.team != 0:
			if face.visible:
				face.transition(true, false)
			else:
				face.queue_free()
				_faces.erase(id)
		elif not rows.has(id) or rows[id].state.is_empty():
			face.visible = false
	for id in rows:
		var item: Dictionary = rows[id]
		if item.state.is_empty():
			continue
		var face := _faces.get(id) as MeterFace
		if not face:
			face = MeterFace.new()
			face.show_behind_parent = true
			add_child(face)
			_faces[id] = face
		elif face.leaving:
			face.transition(false)
		var fresh: bool = face.stacked != item.stacked or face.ship != item.ship or face.bar != bars[id] \
				or face.rect.size != item.bar_rect.size or not face.visible
		var header := _header(item.ship, item.level, item.icons.size(), face)
		var casting := status.casts.has(id)
		var pips: int = kills.get(id, 0)
		var dirty: bool = not item.stacked or fresh or not is_same(header, face.header) \
				or face.state.level != item.state.level or face.state.stars != item.state.stars \
				or face.state.team != item.state.team or face.casting != casting or face.pips != pips
		face.rect = item.bar_rect
		face.bar = bars[id]
		face.ship = item.ship
		face.prep_ally = not combat and item.ship.team == 0 and item.level > 0
		face.state = item.state
		face.header = header
		face.casting = casting
		face.pips = pips
		face.stacked = item.stacked
		var paint_delta := maxf(0., _clock - face.clock)
		face.clock = _clock
		face.occlusion = item.occlusion
		dirty = face.update_stack(elapsed, paint_delta, _bypass.get(id, Vector2.ZERO), fresh) or dirty
		_bypass.erase(id)
		if combat:
			# Above transient glyphs and wrecks within UnitOverlay, still below the deck.
			face.z_index = 1
			# First frame, summons and revivals all start at full size and brightness.
			face.reveal_age = INF
			face.position = face.rect.position
			face.scale = Vector2.ONE
			face.self_modulate = Color.WHITE
			face.modulate.a = 1.
			face.visible = true
		else:
			var active: bool = face.casting or _cast_locks.has(id) or item.locked or item.hovered
			var activity := 1. if active else 1. - smoothstep(.20, .42, minf(face.bar.hull_hit_age, minf(face.bar.hit_age, face.bar.cast_age)))
			var luminance := lerpf(.69, 1., activity)
			face.self_modulate = Color(luminance, luminance, luminance)
			if item.has("reveal_delay"):
				face.age = MeterFace.ENTER
				face.reveal_age = -float(item.reveal_delay)
			else:
				face.reveal_age += delta
			face.visible = face.occlusion > .01
			face.pose()
		if dirty: face.queue_redraw()


static func _nameplate_box(bar_rect: Rect2, size: Vector2, bounds: Rect2) -> Rect2:
	# The centered text has at least eight pixels of inset for glyph overhang.
	var x := roundf(bar_rect.get_center().x - size.x * .5)
	x = clampf(x, ceilf(bounds.position.x), floorf(bounds.end.x - size.x))
	return Rect2(Vector2(x, bar_rect.end.y - size.y), size)


static func _intersects_any(box: Rect2, obstacles: Array[Rect2]) -> bool:
	for obstacle in obstacles:
		if box.intersects(obstacle): return true
	return false


## Find the nearest free pixel interval for a popup or a floating number.
static func place(ideal: Rect2, placed: Array[Rect2], bounds: Rect2, all_columns := false) -> Rect2:
	var best := Rect2(ideal.position.clamp(bounds.position.ceil(), (bounds.end-ideal.size).floor()), ideal.size)
	var score := INF
	# Keep insertion order (including tie breaks) but visit shared edges once.
	var columns := {best.position.x:true}
	for other in placed:
		if not all_columns and not best.intersects(other): continue
		columns[other.position.x - ideal.size.x] = true
		columns[other.end.x] = true
	if columns.size() == 1: return best
	var candidates: Array[float] = []
	var blockers: Array[Rect2] = []
	for x: float in columns:
		if x < bounds.position.x or x + ideal.size.x > bounds.end.x: continue
		if (x-ideal.position.x)**2 >= score: continue
		candidates.clear()
		candidates.append(ideal.position.y)
		candidates.append(bounds.position.y)
		candidates.append(bounds.end.y - ideal.size.y)
		blockers.clear()
		var rounded_x := roundf(x)
		for other in placed:
			if x < other.end.x and x + ideal.size.x > other.position.x:
				candidates.append(other.position.y - ideal.size.y)
				candidates.append(other.end.y)
			if rounded_x < other.end.x and rounded_x + ideal.size.x > other.position.x:
				blockers.append(other)
		for y in candidates:
			var box := Rect2(Vector2(x,y).round(), ideal.size)
			if not bounds.encloses(box): continue
			var cost := ideal.position.distance_squared_to(box.position)
			if y > ideal.position.y: cost *= 1.45
			if cost >= score: continue
			if not _intersects_any(box, blockers):
				best = box
				score = cost
	return best


func _draw_combat_status(item: Dictionary) -> void:
	var bar_rect: Rect2 = item.bar_rect
	for i in item.icons.size():
		var key: String = item.icons[i]
		var x := bar_rect.end.x - 14 if i == 0 else bar_rect.position.x + 4
		var box := Rect2(x, bar_rect.position.y - HEADER_HEIGHT, 10, 10)
		var tint := Status.tint(key).lightened(.28)
		draw_rect(box, Color("08101a", .92))
		draw_texture_rect_region(Status.ATLAS, box, Status._regions[key], tint)
		if key != "suppression":
			var fraction := clampf(item.effects[key].get("fraction", 0.), 0., 1.)
			draw_rect(Rect2(x, box.end.y, roundf(10 * fraction), 1), tint)


func _draw() -> void:
	if not _gain_leader.is_empty():
		var a: float = _gain_leader.alpha
		draw_line(_gain_leader.tick, _gain_leader.end, Color(.57, .79, .89, .38 * a), 1. / scale.x)
		draw_string(FONT.heavy(), _gain_leader.at, _gain_leader.value, HORIZONTAL_ALIGNMENT_LEFT,
				-1, 12, Color(.83, .93, .98, .88 * a))
	for id in rows:
		var item: Dictionary = rows[id]
		var occ_a := float(item.get("occlusion", 1.0))
		if occ_a <= .03:
			continue
		var firing: bool = combat and (item.get("in_beam", false) or _cast_locks.has(id))
		if not firing and (item.locked or item.hovered) and item.ship != null and item.ship.alive:
			_draw_eve_hull_lock(item)
		var box: Rect2 = item.box
		var center := Vector2(roundf(box.get_center().x), box.end.y)
		if not item.state.is_empty():
			var rect: Rect2 = item.bar_rect
			center.y -= rect.size.y + (HEADER_HEIGHT if item.stacked else Bar.BADGE_HEIGHT)
			if item.stacked and not item.icons.is_empty():
				_draw_combat_status(item)
			elif not item.icons.is_empty():
				var status_center := Vector2(rect.get_center().x, rect.position.y - Bar.BADGE_HEIGHT * .5)
				Status.draw_overhead(self, status_center,
						item.state.cell, item.icons, item.effects, _clock)
		if not firing and not item.label.is_empty():
			var lf: Font = item.font
			var fs: int = item.font_size
			var lw: float = item.text_size.x
			var lh: float = item.line_height
			var locked_item: bool = item.get("locked", false)
			var enemy_item: bool = item.ship != null and item.ship.team != 0
			var team_ink: Color = Bar.TEAMS[1] if enemy_item else Bar.TEAMS[0]
			var plate := Rect2(roundf(center.x - lw * .5 - 7.), roundf(center.y - lh - 3.), lw + 14., lh + 2.)
			if not combat:
				draw_rect(plate, Color(0.020, 0.040, 0.068, 0.56 if locked_item else 0.42))
				draw_line(Vector2(plate.position.x, plate.position.y + 0.5),
						Vector2(plate.end.x, plate.position.y + 0.5),
						Color(0.56, 0.72, 0.84, 0.16), 1.0, false)
				var cal_col := Color(team_ink.lerp(Color.WHITE, 0.15), 0.76 if locked_item else 0.50)
				var uy := plate.end.y - 0.5
				draw_line(Vector2(plate.position.x, uy), Vector2(plate.end.x, uy), cal_col, 1.0, false)
				draw_line(Vector2(plate.position.x + 0.5, uy), Vector2(plate.position.x + 0.5, uy - 2.5), cal_col, 1.0, false)
				draw_line(Vector2(plate.end.x - 0.5, uy), Vector2(plate.end.x - 0.5, uy - 2.5), cal_col, 1.0, false)
			var at := Vector2(box.position.x, roundf(plate.end.y - item.descent - 2.))
			var etch := Color(0.010, 0.022, 0.040, 0.94)
			draw_string_outline(lf, at + Vector2.DOWN, item.label, HORIZONTAL_ALIGNMENT_CENTER,
					box.size.x, fs, 1, etch)
			draw_string(lf, at + Vector2.DOWN, item.label, HORIZONTAL_ALIGNMENT_CENTER,
					box.size.x, fs, etch)
			draw_string(lf, at, item.label, HORIZONTAL_ALIGNMENT_CENTER,
					box.size.x, fs, Color("e8f3f8") if locked_item else Bar.TEXT)
		if item.pops.is_empty(): continue
		var popup_at := Vector2(item.popup_box.position.x + Icons.STEP / 2, item.popup_box.end.y - 13)
		for key in item.pops:
			if key == "kill":
				continue
			Icons.draw_popup(self, key, popup_at, item.pops[key], combat)
			popup_at.x += Icons.STEP
	# Above timing glyphs, independent of the projected bar's anchor.
	for id in kills:
		if not rows.has(id) or not rows[id].pops.has("kill") or float(rows[id].get("occlusion", 1.0)) <= .05:
			continue
		var item: Dictionary = rows[id]
		var p := Vector2(item.bar_rect.get_center().x,item.popup_box.position.y-27)
		if p.y < top_margin/scale.y+43:
			# A hull clamped to the top margin has no space above its bar.
			var side := 1. if p.x < get_viewport_rect().size.x/scale.x*.5 else -1.
			p.x += side*(item.bar_rect.size.x*.5+49)
			p.y = top_margin/scale.y+43
		Icons.draw_medal(self,p,kills[id],item.pops.kill)


func _draw_eve_hull_lock(item: Dictionary) -> void:
	# EVE Online ActiveTargetIndicator (NativeBracketTargetIndicators.cpp): crisp rotating corner chevrons & cardinal crosshairs.
	var hull: Rect2 = item.get("hull", Rect2())
	var center: Vector2 = item.center
	var r := clampf(maxf(hull.size.x, hull.size.y) * .48, 18., 54.)
	var locked: bool = item.get("locked", false)
	var enemy: bool = item.ship.team != 0
	var base_ink := Bar.TEAMS[1] if enemy else Bar.TEAMS[0]
	var a := .86 if locked else .52
	var col := Color(base_ink.lerp(Color.WHITE, .28), a)
	var spin := (floorf(_clock * 30.) * (.65 / 30.) if locked else 0.) + PI * .25
	var arm := clampf(r * .26, 5., 10.)
	for i in 4:
		var ang := spin + float(i) * PI * .5
		var dir := Vector2.from_angle(ang)
		var tang := Vector2(-dir.y, dir.x)
		var tip := center + dir * (r + 1.5)
		draw_polyline(PackedVector2Array([
			tip + dir * arm * .55 + tang * arm * .72,
			tip,
			tip + dir * arm * .55 - tang * arm * .72,
		]), col, 1.35, true)
	if locked:
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(center + d * (r + 5.), center + d * (r + 19.), Color(base_ink, .26), 1.0, false)
