extends RefCounted

const Field := preload("../field.gd")
const NEUTRON := preload("thorax.gdshader")
const MINT := Color("51ffba")
const ICE := Color("b8ffff")
const ION := Color("48bcff")
const START := .24
const FLIGHT := .36
const RATE := 16.
var ports: Array[Vector3] = []
var coils: Array[Vector3] = []
var primary: Node3D


func arrange(f: Field) -> void:
	f.ship(&"thorax", Vector3(-2.42, 0, .15), 2.95, Vector3.RIGHT, true)
	for side in [-1., 1.]:
		ports.append(f.hardpoint(Vector3(.8, .42, .65 * side)) + Vector3(.02, .021, side * .075))
		coils.append(f.hardpoint(Vector3(-.57, .73, .81 * side)))
	f.ship(&"drake", Vector3(1.73, 0, .93), 2.32, Vector3.LEFT)
	primary = f.fleet.get_child(-1)
	f.ship(&"ferox", Vector3(2.12, 0, -1.77), 2.17, Vector3.LEFT)
	f.frame_camera(Vector3(0, -.06, -.32), 8.35, -15, 30)


func draw(f: Field, t: float) -> void:
	_induction(f, t)
	# Forty trigger pulls per victim, three pellets per port per pull.
	var collapse := t - START - 39. / RATE - FLIGHT
	primary.visible = collapse < .06
	var wreck := f.enemies[0]
	if not f.live: f.flare(wreck + Vector3.UP * .18, 2.24, ICE, f.window(collapse, -.05, 0., .02, .38) * 3.4)
	if not f.live: f.burst(wreck, collapse, MINT, 88, 1.76, 9)
	for i in 2:
		var age := t - START - i * 40. / RATE
		var hit := age - FLIGHT
		if age < -.17 or hit > 2.95:
			continue
		var aim := f.combat.contact(0) if f.live else f.enemies[i] + Vector3(-.47, .145, .075)
		var power := f.window(age, -.17, .02, 2.44, 2.53)
		var flicker := pow(1. - fposmod(age * RATE, 1.), 3.)
		for j in 2:
			var a := ports[j]
			var dir := a.direction_to(aim)
			var across := dir.cross(f.view.origin - a).normalized()
			var frame := Basis(dir, across, dir.cross(across))
			var cloud := f.layer(NEUTRON, (a + aim) * .5, frame, Vector3(a.distance_to(aim) * .5, .29, 1.), 1.)
			cloud.set_shader_parameter("port", float(j))
			cloud.set_shader_parameter("pull", age * RATE)
			cloud.set_shader_parameter("transit", FLIGHT * RATE)
			f.flare(a, .63, MINT, power * (.83 + flicker), .84)
			f.segment(a - dir * .11, a + dir * (.19 + .33 * flicker), .072, ICE, power * .74)
		f.flash(ports[1] + Vector3.UP * .33, MINT, power, 1.34)
		var heat := f.window(hit, -.024, .03, 2.46, 2.75)
		var pulse := pow(1. - fposmod(hit * RATE, 1.), 2.)
		f.flare(aim, 1.04, MINT, heat * (1.42 + pulse * 1.8), .82)
		f.flash(aim + Vector3.UP * .38, MINT, heat * (1.4 + pulse), 1.72)
		var pool := f.layer(NEUTRON, f.ground(aim), f.HORIZONTAL, Vector3(1.44, .89, 1), .21 * heat)
		pool.set_shader_parameter("port", -1.)
		for j in 7:
			var shot := floori(hit * RATE) - j
			if shot < 0 or shot >= 40:
				continue
			var splash := aim + f.radial(shot + i * 40) * .166
			var life := (hit - shot / RATE) * 2.6
			f.burst(splash, life, ICE if j == 0 else MINT, 25, 1.12, shot, Vector3(-.26, .54, .11))
			f.flare(splash, .49, ICE, maxf(0., 1.48 - life * 5.), .32)


# The twin feeds follow the gun deck, independent of the downrange target.
# Group the 16 Hz pulls into slower travelling crests so the hull never strobes.
func _induction(f: Field, t: float) -> void:
	var stop := START + 80. / RATE
	var drive := f.window(t, .0, START, stop, stop + .36)
	var heat := f.window(t, .08, .89, stop - .1, stop + .65)
	if drive + heat < .002:
		return
	for i in 2:
		var side := 2. * i - 1.
		var socket := coils[i]
		var phase := fposmod((t - START) * RATE / 8. + i * .5, 1.)
		var pulse := sin(phase * PI)
		var field := PackedVector3Array()
		var fringe := PackedVector3Array()
		var crest := PackedVector3Array()
		for k in 49:
			var u := k / 48.
			var p := _feed(i, u, t)
			var twist := u * 17. - t * 6.7
			field.append(p)
			fringe.append(p + Vector3(0, sin(twist), cos(twist)) * .073 * sin(PI * u))
		for k in 15:
			crest.append(_feed(i, phase - minf(phase, .31) * (1. - k / 14.), t))
		f.ribbon(field, .21, ION, drive * .15, .33, .16)
		f.ribbon(fringe, .027, MINT, drive * .47, .23, .57, .34)
		f.ribbon(crest, .136, ION, drive * pulse * .6, .04)
		f.ribbon(crest, .05, MINT, drive * pulse, .04)
		f.flare(crest[-1], .48, ICE, drive * pulse * .73, .16)
		f.flare(socket, .83, ION, heat * (.85 + .36 * pulse), .25)
		f.flash(socket + Vector3.UP * .22, ION, heat * (.65 + .4 * pulse), 1.16)
		# Hot ions bleed away aft as the field winds down.
		for j in 17:
			var seed_id := i * 41 + j
			var age := fposmod(t * (1.4 + f.rand01(seed_id)) + f.rand01(seed_id + 20), 1.)
			var velocity := Vector3(-.61, .24, side * .31) + f.radial(seed_id + 80) * .3
			var tip := socket + velocity * age
			f.segment(tip - velocity * .13, tip, .019, ION.lerp(MINT, age), heat * sin(PI * age))


func _feed(i: int, u: float, t: float) -> Vector3:
	var a := u * 7.3 - t * 3.4 + i * PI + .23 * sin(u * 14. - t * 6.)
	var lift := Vector3(0., .08 + .27 * sin(a), (2. * i - 1.) * .12 + .31 * cos(a))
	return coils[i].lerp(ports[i], u) + lift * sin(PI * u)
