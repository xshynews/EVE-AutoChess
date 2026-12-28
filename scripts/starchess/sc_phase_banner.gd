extends "res://scripts/starchess/sc_surface.gd"

const SC_ICONS := preload("res://scripts/starchess/sc_icons.gd")
const Surface := preload("res://scripts/starchess/sc_surface.gd")

## The same phase emblem moves from the opening flare to the live clock.
enum Phase { PREP, BATTLE, AUCTION }
const PHASE_ICONS := [&"ready", &"engage", &"auction"]
const INKS := [Color("68b5d6"), Color("df5460"), Color("e2be78")]
const VEIL_BG := Color("04080e")
const TITLE_ICE := Color("f2f7fb")
const TITLE_UPPER := Color("f8fcff")
const TITLE_LOWER := Color("b4c7d6")
const OBSIDIAN_ETCH := Color(0.012, 0.024, 0.043, 0.90)
const HAIRLINE_RGB := Color(0.82, 0.90, 0.96, 1.0)
const VEIL_XS := [-1.0, -0.58, -0.24, 0.24, 0.58, 1.0]
const VEIL_WX := [0.0, 0.44, 0.94, 0.94, 0.44, 0.0]
const VEIL_YS := [-1.0, -0.54, -0.18, 0.18, 0.54, 1.0]
const VEIL_WY := [0.0, 0.52, 1.0, 1.0, 0.52, 0.0]
const OPEN := .36
const HOLD := .61
const GLIDE := .61
const CLASH := .25
const DURATION := OPEN + HOLD + GLIDE
const RESULT_LEAD := .46
const RESULT_EXIT := .54
const ORIGIN := Vector2(960, 546)
const AUCTION_ORIGIN := Vector2(960, 192)
# The auction has a wide header. Reserve separate horizontal slots for
# the docked title (including its wings) and the pulsing final seconds.
const AUCTION_DOCK := Vector2(960, 63)
const AUCTION_CLOCK := Vector2(1140, 260)

static var _font_telemetry: FontVariation
static var _font_num: FontVariation

var phase := Phase.PREP
var age := 0.
var _round := 1
var _dock := Vector2.ZERO
var _versus := Vector2i.ZERO
var _outcome := &""
var _outcome_ink := ACCENT
var _cover := 0.
var _has_damage_receipt := false
var _rcpt_loss := 0
var _rcpt_prev := 60
var _rcpt_life := 60
var _exit := 0.
var _retreat: Tween
var _aperture: Surface
var _slit_clip: Surface
var _upper_clip: Surface
var _clip_icon := &""
var _clip_center := Vector2.ZERO
var _clip_lower_col := Color.TRANSPARENT
var _clip_upper_col := Color.TRANSPARENT
var _clip_gleam_a := 0.


static func _ensure_banner_fonts() -> void:
	if _font_num != null:
		return
	_font_telemetry = FontVariation.new()
	_font_telemetry.base_font = BOLD
	_font_telemetry.spacing_glyph = 2
	_font_telemetry.opentype_features = {"tnum": 1, "kern": 0}

	_font_num = FontVariation.new()
	_font_num.base_font = BOLD
	_font_num.spacing_glyph = 1
	_font_num.opentype_features = {"tnum": 1, "kern": 0}


static func _etched_text(canvas: CanvasItem, font: Font, x: float, cy: float, width: float,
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


func _ready() -> void:
	_ensure_banner_fonts()
	_aperture = Surface.new()
	_aperture.show_behind_parent = true
	add_child(_aperture)
	_aperture.draw.connect(_draw_aperture)

	_slit_clip = Surface.new()
	_slit_clip.clip_contents = true
	_slit_clip.mouse_filter = MOUSE_FILTER_IGNORE
	_slit_clip.visible = false
	_aperture.add_child(_slit_clip)
	_slit_clip.draw.connect(_draw_slit_lower)

	_upper_clip = Surface.new()
	_upper_clip.clip_contents = true
	_upper_clip.mouse_filter = MOUSE_FILTER_IGNORE
	_slit_clip.add_child(_upper_clip)
	_upper_clip.draw.connect(_draw_slit_upper)


func _sync_clips() -> void:
	if not _slit_clip or not _upper_clip:
		return
	_ensure_banner_fonts()
	if not _outcome.is_empty():
		var fade_in := smoothstep(0., .12, age)
		var a := (1. - _exit) * fade_in
		var open_t := _expo_out(age / .24)
		var retract := 1. - smoothstep(.0, .96, _exit)
		if a <= .005 or (open_t * retract) <= .005:
			_slit_clip.visible = false
			return
		var cy := 296. + 8. * (1. - open_t) - 14. * _exit
		var half_h := maxf(1., 42. * smoothstep(.01, .22, age) * retract)
		var slit_r := Rect2(roundf(960. - 360.), roundf(cy - half_h), 720., roundf(half_h * 2.))
		_clip_icon = _outcome
		_clip_center = Vector2(960., cy + 12.)
		_clip_lower_col = Color(TITLE_LOWER.lerp(_outcome_ink, .24), a)
		_clip_upper_col = Color(TITLE_UPPER.lerp(_outcome_ink, .08), a)
		_clip_gleam_a = a * (1. - smoothstep(.08, .36, age))
		_slit_clip.visible = true
		_slit_clip.position = slit_r.position
		_slit_clip.size = slit_r.size
		var split_y := roundf(_clip_center.y + 1.)
		_upper_clip.position = Vector2.ZERO
		_upper_clip.size = Vector2(slit_r.size.x, clampf(split_y - slit_r.position.y, 0., slit_r.size.y))
		_slit_clip.queue_redraw()
		_upper_clip.queue_redraw()
		return

	var u := clampf((age - OPEN - HOLD) / GLIDE, 0., 1.)
	if u > .001:
		_slit_clip.visible = false
		return
	var open_t_b := _expo_out(age / .28)
	var split_t := smoothstep(.02, .26, age)
	var vis := smoothstep(0., .12, age)
	if vis <= .005 or split_t <= .005:
		_slit_clip.visible = false
		return
	var ink: Color = INKS[phase]
	var start_pt := AUCTION_ORIGIN if phase == Phase.AUCTION else ORIGIN
	var at := start_pt + Vector2(0., 5. * (1. - open_t_b))
	var half_b := maxf(1., 43. * split_t)
	var slit_b := Rect2(roundf(at.x - 360.), roundf(at.y - half_b), 720., roundf(half_b * 2.))
	var ga := smoothstep(.01, .16, age)
	_clip_icon = PHASE_ICONS[phase]
	_clip_center = Vector2(at.x, at.y + 12.)
	_clip_lower_col = Color(TITLE_LOWER.lerp(ink, .18), ga)
	_clip_upper_col = Color(TITLE_UPPER, ga)
	_clip_gleam_a = ga * (1. - smoothstep(.10, .36, age))
	_slit_clip.visible = true
	_slit_clip.position = slit_b.position
	_slit_clip.size = slit_b.size
	var split_yb := roundf(_clip_center.y + 1.)
	_upper_clip.position = Vector2.ZERO
	_upper_clip.size = Vector2(slit_b.size.x, clampf(split_yb - slit_b.position.y, 0., slit_b.size.y))
	_slit_clip.queue_redraw()
	_upper_clip.queue_redraw()


func _mark_dirty() -> void:
	_sync_clips()
	queue_redraw()
	if _aperture:
		_aperture.show_behind_parent = true
		_aperture.queue_redraw()


func announce(next: Phase, round_no: int, clock_center: Vector2, faces := Vector2i.ZERO) -> void:
	# Let the last rendered title lift off the clock before the new broadcast.
	# At a round boundary the full-screen veil already covers the old title.
	# Coalesce same-phase setup calls during the opening slit (< OPEN) so initialization never double-flashes.
	var handoff := age >= OPEN and _cover == 0. and modulate.a > 0.
	if handoff:
		dismiss()
	elif _retreat:
		_retreat.kill()
	_outcome = &""
	_exit = 0.
	accessibility_name = ["备战阶段", "战斗阶段", "竞拍阶段"][next]
	accessibility_description = ""
	_has_damage_receipt = false
	phase = next
	_versus = faces
	_round = round_no
	_dock = AUCTION_DOCK if phase == Phase.AUCTION else clock_center + Vector2(0, 48)
	age = 0.
	z_index = 6
	if handoff:
		_retreat.tween_callback(_broadcast)
	else:
		_broadcast()


func dismiss() -> void:
	set_process(false)
	if _retreat:
		_retreat.kill()
	_retreat = create_tween().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_retreat.tween_property(self, "modulate:a", 0., .28)
	_retreat.parallel().tween_property(self, "position:y", -18., .28)


func _broadcast() -> void:
	modulate.a = 1.
	position.y = 0.
	set_process(true)
	_mark_dirty()


func _process(delta: float) -> void:
	age = minf(DURATION, age + delta)
	_cover = maxf(0., _cover - delta / .48)
	_mark_dirty()
	if age >= DURATION:
		set_process(false)


func commander_damage(pilot: String, loss: int, life: int) -> void:
	accessibility_description = "%s −%d  %d → %d" % [pilot, loss, life + loss, life]
	_has_damage_receipt = true
	_rcpt_loss = loss
	_rcpt_prev = life + loss
	_rcpt_life = life


# Open the framing rails during the volley. The damage receipt appears only
# after contact, and the exit follows the actual remaining time of the take.
func resolve_round(title: String, winner: int, after_contact: float, remaining: float) -> void:
	if _outcome.is_empty():
		if _retreat:
			_retreat.kill()
		position.y = 0.
		modulate.a = 1.
	set_process(false)
	accessibility_name = title
	_outcome = &"victory" if winner == 0 else (&"defeat" if winner == 1 else &"draw")
	_outcome_ink = Color("cfb37c") if winner == 0 else (Color("c45a62") if winner == 1 else STEEL)
	if winner < 0:
		_has_damage_receipt = false
	age = after_contact + RESULT_LEAD
	_exit = 1. - smoothstep(.06, RESULT_EXIT, remaining)
	_cover = clampf(1. - remaining / .36, 0., 1.)
	_mark_dirty()


static func _expo_out(u: float) -> float:
	var t := clampf(u, 0., 1.)
	return 1. if t >= .999 else (1. - pow(2., -10. * t))


static func _draw_mist_veil(canvas: CanvasItem, center: Vector2, half_w: float,
		half_h: float, peak_alpha: float) -> void:
	if peak_alpha <= .004 or half_w <= 4. or half_h <= 3.:
		return
	for iy in 5:
		var y0: float = center.y + float(VEIL_YS[iy]) * half_h
		var y1: float = center.y + float(VEIL_YS[iy + 1]) * half_h
		var wy0: float = float(VEIL_WY[iy])
		var wy1: float = float(VEIL_WY[iy + 1])
		for ix in 5:
			var x0: float = center.x + float(VEIL_XS[ix]) * half_w
			var x1: float = center.x + float(VEIL_XS[ix + 1]) * half_w
			var wx0: float = float(VEIL_WX[ix])
			var wx1: float = float(VEIL_WX[ix + 1])
			var c00 := Color(VEIL_BG, peak_alpha * wx0 * wy0)
			var c10 := Color(VEIL_BG, peak_alpha * wx1 * wy0)
			var c11 := Color(VEIL_BG, peak_alpha * wx1 * wy1)
			var c01 := Color(VEIL_BG, peak_alpha * wx0 * wy1)
			var p00 := Vector2(x0, y0)
			var p10 := Vector2(x1, y0)
			var p11 := Vector2(x1, y1)
			var p01 := Vector2(x0, y1)
			if (ix < 2) == (iy < 2):
				canvas.draw_polygon(PackedVector2Array([p00, p10, p11]), PackedColorArray([c00, c10, c11]))
				canvas.draw_polygon(PackedVector2Array([p00, p11, p01]), PackedColorArray([c00, c11, c01]))
			else:
				canvas.draw_polygon(PackedVector2Array([p00, p10, p01]), PackedColorArray([c00, c10, c01]))
				canvas.draw_polygon(PackedVector2Array([p10, p11, p01]), PackedColorArray([c10, c11, c01]))


static func _draw_hairline_rail(canvas: CanvasItem, cx: float, y: float, span: float,
		accent: Color, alpha: float, tick_alpha := .80, vernier_dir := 0.) -> void:
	if span <= 3. or alpha <= .005:
		return
	var x0 := roundf(cx - span * .5)
	var x3 := roundf(cx + span * .5)
	var taper := minf(68., span * .22)
	var x1 := x0 + taper
	var x2 := x3 - taper
	var y0 := roundf(y)
	var y1 := y0 + 1.
	var c_zero := Color(HAIRLINE_RGB, 0.0)
	var c_mid := Color(HAIRLINE_RGB, 0.26 * alpha)
	canvas.draw_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]),
			PackedColorArray([c_zero, c_mid, c_mid, c_zero]))
	if x2 > x1:
		canvas.draw_rect(Rect2(x1, y0, x2 - x1, 1.), c_mid, true)
	canvas.draw_polygon(PackedVector2Array([Vector2(x2, y0), Vector2(x3, y0), Vector2(x3, y1), Vector2(x2, y1)]),
			PackedColorArray([c_mid, c_zero, c_zero, c_mid]))
	if tick_alpha > .01:
		var tick_w := minf(10., span * .16)
		if tick_w >= 2.:
			canvas.draw_rect(Rect2(roundf(cx - tick_w * .5), y0 - .5, roundf(tick_w), 2.),
					Color(accent, tick_alpha * alpha), true)
	if absf(vernier_dir) > .1 and span > 180.:
		var offsets := [72., 126., 180., 234.]
		for oi in offsets.size():
			var dx := float(offsets[oi])
			if dx >= span * .44:
				break
			var major := (oi % 2) == 1
			var th := (5.0 if major else 2.8) * vernier_dir
			var tc := Color(accent if major else HAIRLINE_RGB, (.38 if major else .20) * alpha)
			for sgn: float in [-1., 1.]:
				var tx := roundf(cx + sgn * dx) + .5
				canvas.draw_line(Vector2(tx, y0 + .5), Vector2(tx, y0 + .5 + th), tc, 1.0, false)


func _draw_slit_lower() -> void:
	var center := (_clip_center - _slit_clip.position).round()
	SC_ICONS.draw_t2(_slit_clip, Rect2(center - Vector2(20, 20), Vector2(40, 40)), _clip_icon, _clip_lower_col)
	if _clip_gleam_a > .01:
		var ray := Vector2(78. * _clip_gleam_a, 0.)
		_slit_clip.draw_line(center - ray, center + ray, Color(TITLE_UPPER, .46 * _clip_gleam_a), 1., false)


func _draw_slit_upper() -> void:
	var center := (_clip_center - _slit_clip.position).round()
	SC_ICONS.draw_t2(_upper_clip, Rect2(center - Vector2(20, 20), Vector2(40, 40)), _clip_icon, _clip_upper_col)


func _draw_round(center: Vector2, ink: Color, alpha: float) -> void:
	var at := center.round()
	SC_ICONS.draw_t2(_aperture, Rect2(at - Vector2(30, 12), Vector2(24, 24)), &"round", Color(Color.WHITE, alpha))
	_etched_text(_aperture, _font_telemetry, at.x, at.y, 32., "%02d" % _round, 15,
			Color(ink.lerp(TITLE_ICE, .48), alpha), CENTER)


func _draw_aperture() -> void:
	_ensure_banner_fonts()
	if not _outcome.is_empty():
		_draw_outcome_plaque()
		return
	var open_t := _expo_out(age / .28)
	var split_t := smoothstep(.02, .26, age)
	var fade_in := smoothstep(0., .12, age)
	var u := clampf((age - OPEN - HOLD) / GLIDE, 0., 1.)
	var t := u * u * u * (10. + u * (6. * u - 15.))
	var retract := 1. - smoothstep(.0, .46, t)
	var vis := fade_in * retract
	if vis <= .005:
		return
	var ink: Color = INKS[phase]
	var impact := maxf(0., age - CLASH) if phase == Phase.BATTLE else 0.
	var kick := sin(impact * 24.) * exp(-impact * 14.)
	var start_pt := AUCTION_ORIGIN if phase == Phase.AUCTION else ORIGIN
	var at := start_pt.lerp(_dock, t) + Vector2(0., 5. * (1. - open_t) * retract)
	var rail_span := 660. * _expo_out(age / .20) * retract
	var half_split := 43. * split_t

	_draw_mist_veil(_aperture, at + Vector2(0., 1.), 456. * (.34 + .66 * open_t), 66., .48 * vis)

	# Dune / EVE Citadel Horizon Split Vector Rails + vertical Vernier registration ticks.
	_draw_hairline_rail(_aperture, at.x, at.y - half_split, rail_span, ink, vis, .92, 1.)
	_draw_hairline_rail(_aperture, at.x, at.y + half_split + 2., rail_span, ink, vis, .92, -1.)
	if age < .32:
		var laser_a := (1. - smoothstep(.12, .32, age)) * vis
		var l_span := 760. * _expo_out(age / .16)
		_aperture.draw_line(Vector2(at.x - l_span * .5, at.y - half_split), Vector2(at.x + l_span * .5, at.y - half_split),
				Color(TITLE_ICE, .78 * laser_a), 1.15, false)
		_aperture.draw_line(Vector2(at.x - l_span * .5, at.y + half_split + 2.), Vector2(at.x + l_span * .5, at.y + half_split + 2.),
				Color(TITLE_ICE, .78 * laser_a), 1.15, false)

	# Sleek architectural horizon wing calipers & fine vector strokes (replaces chunky solid arrows).
	for sign_x: float in [-1., 1.]:
		var base_x := at.x + sign_x * lerpf(40., 64., open_t)
		var cy := roundf(at.y + 11.) + .5
		var br_x := roundf(base_x + sign_x * 4. * kick) + .5
		_aperture.draw_polyline(PackedVector2Array([
			Vector2(br_x - sign_x * 5., cy - 11.), Vector2(br_x, cy - 11.),
			Vector2(br_x, cy + 11.), Vector2(br_x - sign_x * 5., cy + 11.)
		]), Color(ink.lerp(TITLE_ICE, .35), .72 * vis), 1.0, false)
		for i in 2:
			var reach := smoothstep(.04 * i, .24 + .04 * i, age)
			var cx := br_x + sign_x * (12. + i * 11. * reach)
			var chev_a := vis * reach * (.74 - i * .26)
			if chev_a > .02:
				_aperture.draw_polyline(PackedVector2Array([
					Vector2(cx - sign_x * 4., cy - 6.), Vector2(cx + sign_x * 2., cy), Vector2(cx - sign_x * 4., cy + 6.)
				]), Color(ink.lerp(TITLE_ICE, .28), chev_a), 1.15, true)
		var wx0 := br_x + sign_x * 34.
		var wx1 := wx0 + sign_x * (92. * open_t)
		_aperture.draw_line(Vector2(wx0, cy), Vector2(wx1, cy), Color(ink, .38 * vis), 1.0, false)
		_aperture.draw_line(Vector2(wx1, cy - 3.), Vector2(wx1, cy + 3.), Color(HAIRLINE_RGB, .36 * vis), 1.0, false)

	var sig_blink := eve_blink_alpha(age / .26, 2) * vis
	_draw_round(at - Vector2(0, 24), ink, sig_blink)

	if u <= .001 and age < .34:
		var swipe_box := Rect2(at.x - 204., at.y - 14., 408., 52.)
		eve_probe_swipe(_aperture, swipe_box, age / .34, ink, true, false)

	if phase == Phase.BATTLE:
		_draw_matchup_plaque(at, vis * smoothstep(.03, .16, age))


func _draw_matchup_plaque(origin: Vector2, a: float) -> void:
	if a <= .01:
		return
	# Both formations lock onto the same centre mark.
	var lock_t := _expo_out((age - .04) / .26)
	var after := maxf(0., age - CLASH)
	var lock_flash := exp(-after * 9.5) if age >= CLASH else 0.
	var slide := roundf(52. * (1. - lock_t))
	var my := roundf(origin.y + 94. + 6. * (1. - a))
	var ally_ink := Color("68b5d6")
	var foe_ink := Color("df5460")
	var gold_ink := Color("e2be78")

	_draw_mist_veil(_aperture, Vector2(origin.x, my), 420., 46., .46 * a)
	_draw_hairline_rail(_aperture, origin.x, my + 38., 560. * smoothstep(0., .24, age), gold_ink, a, .74, 0.)

	# Opposing asymmetric smoked-slate telemetry wings.
	for side: float in [-1., 1.]:
		var is_ally := side < 0.
		var seat_ink := ally_ink if is_ally else foe_ink
		var wing_w := 112.
		var wing_h := 52.
		var wx := (origin.x - 34. - wing_w - slide) if is_ally else (origin.x + 34. + slide)
		var wing := Rect2(roundf(wx), roundf(my - wing_h * .5), wing_w, wing_h)

		_aperture.draw_rect(wing, Color("050911", .88 * a), true)
		_aperture.draw_rect(wing, Color(HAIRLINE_RGB.lerp(seat_ink, .28), (.22 + .16 * lock_flash) * a), false, 1.0)
		var edge_x := wing.position.x if is_ally else (wing.end.x - 2.)
		_aperture.draw_rect(Rect2(edge_x, wing.position.y + 4., 2., wing.size.y - 8.), Color(seat_ink, .88 * a), true)

		var av_p := Vector2(wing.end.x - 26. if is_ally else wing.position.x + 26., my)
		_aperture.avatar(av_p, _versus.x if is_ally else _versus.y, 44., seat_ink, a)
		holo_brackets(_aperture, Rect2(av_p - Vector2(23., 23.), Vector2(46., 46.)),
				Color(seat_ink, .72 * a), 6., false, 1.0, false)

		var badge_x := wing.position.x + 18. if is_ally else wing.end.x - 40.
		SC_ICONS.draw_t3(_aperture, Rect2(badge_x, my - 11., 22., 22.),
				&"ally" if is_ally else &"enemy", Color(seat_ink, a))
		if age >= CLASH and after < .24:
			eve_probe_swipe(_aperture, wing, clampf(after / .24, 0., 1.), seat_ink, true, is_ally)

	# Central registration ticks.
	var cx := roundf(origin.x) + .5
	_aperture.draw_line(Vector2(cx, my - 33.), Vector2(cx, my - 15.), Color(HAIRLINE_RGB, .40 * a), 1.0, false)
	_aperture.draw_line(Vector2(cx, my + 15.), Vector2(cx, my + 33.), Color(HAIRLINE_RGB, .40 * a), 1.0, false)
	for vy: float in [-26., -20., 20., 26.]:
		_aperture.draw_line(Vector2(cx - 3., my + vy), Vector2(cx + 3., my + vy), Color(gold_ink, .42 * a), 1.0, false)

	for side: float in [-1., 1.]:
		var tip := Vector2(cx + side * lerpf(14., 7., lock_t), my)
		var ink := ally_ink if side < 0. else foe_ink
		_aperture.draw_polyline(PackedVector2Array([tip + Vector2(side * 7., -8.), tip,
				tip + Vector2(side * 7., 8.)]), Color(ink.lerp(TITLE_ICE, .45 * lock_flash), a), 1.5, true)
	solid_diamond(_aperture, Vector2(cx, my), 3., Color(gold_ink, a * lock_t))


func _draw_outcome_plaque() -> void:
	var fade_in := smoothstep(0., .12, age)
	var a := (1. - _exit) * fade_in
	if a <= .005:
		return
	var open_t := _expo_out(age / .24)
	var retract := 1. - smoothstep(.0, .96, _exit)
	var span_k := open_t * retract
	if span_k <= .005:
		return
	var cy := 296. + 8. * (1. - open_t) - 14. * _exit
	var receipt := _expo_out((age - RESULT_LEAD) / .22) if _has_damage_receipt and age > RESULT_LEAD else 0.
	var ink := _outcome_ink

	_draw_mist_veil(_aperture, Vector2(960., cy + 16. * receipt),
			464. * (.34 + .66 * open_t), 68. + 24. * receipt, .48 * a)
	var rail_w := 640. * span_k
	_draw_hairline_rail(_aperture, 960., cy - 43., rail_w, ink, a, .90, 1.)
	_draw_hairline_rail(_aperture, 960., cy + 44. + 40. * receipt, rail_w, ink, a, .90, -1.)

	var hdr_a := eve_blink_alpha(age / .24, 2) * a
	_draw_round(Vector2(960., cy - 25.), ink, hdr_a)

	if age < .34:
		eve_probe_swipe(_aperture, Rect2(748., cy - 14., 424., 52.), age / .34, ink, true, false)

	if receipt > .01:
		var r_age := clampf((age - RESULT_LEAD) / .26, 0., 1.)
		var r_vis := receipt * a
		_draw_hairline_rail(_aperture, 960., cy + 43., 440. * receipt * retract, ink, .72 * r_vis, 0., 0.)
		var ry := roundf(cy + 64. + 5. * (1. - receipt))
		var rcpt_box := Rect2(830., ry - 14., 260., 28.)
		_aperture.draw_rect(rcpt_box, Color("060b12", .56 * r_vis), true)
		_aperture.draw_rect(rcpt_box, Color(HAIRLINE_RGB.lerp(ink, .25), .20 * r_vis), false, 1.0)
		_aperture.draw_rect(Rect2(rcpt_box.position.x, rcpt_box.position.y + 4., 2., rcpt_box.size.y - 8.),
				Color(ink, .82 * r_vis), true)
		_aperture.draw_rect(Rect2(rcpt_box.end.x - 2., rcpt_box.position.y + 4., 2., rcpt_box.size.y - 8.),
				Color(ink, .82 * r_vis), true)

		var ally_hit := _outcome == &"defeat"
		SC_ICONS.draw_t3(_aperture, Rect2(842., ry - 10., 20., 20.), &"ally" if ally_hit else &"enemy",
				Color(ACCENT if ally_hit else RED, r_vis))
		_etched_text(_aperture, _font_num, 866., ry, 58., "−%d" % _rcpt_loss, 16, Color(RED, r_vis), CENTER)
		SC_ICONS.draw_t3(_aperture, Rect2(942., ry - 10., 20., 20.), &"hull", Color(TITLE_ICE, r_vis))
		_etched_text(_aperture, _font_num, 972., ry, 106., "%02d → %02d" % [_rcpt_prev, _rcpt_life],
				15, Color(TITLE_ICE, r_vis), CENTER)
		if r_age < .98:
			eve_probe_swipe(_aperture, rcpt_box, r_age, ink, true, false)


func _draw() -> void:
	if not _outcome.is_empty():
		if _cover > 0.:
			draw_rect(sky_bounds(), Color(SHADOW, smoothstep(0., 1., _cover)))
		return
	if _cover > 0.:
		draw_rect(sky_bounds(), Color(SHADOW, smoothstep(0., 1., _cover)))
	var u := clampf((age - OPEN - HOLD) / GLIDE, 0., 1.)
	if u <= .001:
		return
	var open_t := _expo_out(age / .26)
	var t := u * u * u * (10. + u * (6. * u - 15.))
	var retract := 1. - smoothstep(.0, .44, t)
	var ink: Color = INKS[phase]
	var start_pt := AUCTION_ORIGIN if phase == Phase.AUCTION else ORIGIN
	var at := start_pt.lerp(_dock, t) + Vector2(0., 10. * (1. - open_t) * retract)
	var side := roundf(lerpf(40., 24., t))
	var center := at + Vector2(0., 12. * (1. - smoothstep(0., .44, t)))
	var rect := Rect2((center - Vector2.ONE * side * .5).round(), Vector2.ONE * side)
	SC_ICONS.draw_t2(self, rect, PHASE_ICONS[phase], TITLE_ICE.lerp(ink, .24 * t))
