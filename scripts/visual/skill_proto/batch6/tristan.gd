extends RefCounted

enum Layer { LINK, TRACER, CATCH, IMPACT, SPILL }

const Field := preload("../field.gd")
const Drone := preload("../drone.gd")
const SPILL_MS := [0, 59, 143]
const GUARD := preload("tristan.gdshader")
const JADE := Color("50ffb4")
const RED := Color("ff4d2d")
const FIRST_HIT := 1.55
const CYCLE := 3.25
const LIFE := 20.
var bay: Vector3
var socket: Vector3
var enemy: Vector3
var escort := Drone.new("monitor",2.24,Color("abf0da"),JADE)
var barrier := MeshInstance3D.new()
var shield := ShaderMaterial.new()


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.25, .22, .25), 12.55, -16., 24.)
	f.ship("talwar", Vector3(4.44, .11, -.43), 3.5, Vector3(-1, 0, .22), true)
	enemy = f.hardpoint(Vector3(-1., .06, .04))
	f.ship("tristan", Vector3(-4.25, .43, .04), 4.35, Vector3.RIGHT, true)
	bay = f.hardpoint(Vector3(.57, -.29, .69))
	socket = f.hardpoint(Vector3(.98, .2, .42))
	# The curved cap's apex is local zero and its outward normal is local +Z.
	var cap := QuadMesh.new()
	cap.size = Vector2(2.44, 2.44)
	cap.subdivide_width = 31
	cap.subdivide_depth = 31
	barrier.mesh = cap
	shield.shader = GUARD
	shield.set_shader_parameter("mode", Layer.CATCH)
	barrier.material_override = shield
	barrier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.fleet.add_child(barrier)
	f.fleet.add_child(escort)
	escort.route(_flight,.18,.18+LIFE,.22)


func _orbit(t: float) -> Vector3:
	# Ease through the interception point without freezing or reversing.
	var phase := (t-FIRST_HIT)*TAU/CYCLE
	var a := phase-.29*sin(phase)-.23
	return Vector3(-.98+.57*cos(a), .61+.37*sin(a+.49), 1.29*sin(a))


func _flight(t: float) -> Vector3:
	if t < .82:
		return Drone.transfer(bay,bay+Vector3(.85,.83,-1.4),_orbit,.82,.64,maxf(0.,(t-.18)/.64))
	return _orbit(t)


func _glow(f: Field, mode: int, p: Vector3, axes: Basis, w: float, h: float, strength: float) -> void:
	if strength > .001:
		var m := f.layer(GUARD, p, axes, Vector3(w, h, 1), strength)
		m.set_shader_parameter("mode", mode)


func draw(f: Field, t: float) -> void:
	if f.live: enemy = f.combat.contact(0)
	var eye := f.view.basis
	var launch := Field.window(t, .04, .29, .37, .8)
	_glow(f, Layer.LINK, bay, eye, 1.45, 1.36, launch)
	f.flash(bay+Vector3.BACK*.14, JADE, launch*2.1, 1.74)
	# Both the launch and the fade belong inside the 20-second deployment.
	escort.fly(f,t,.4)
	barrier.visible = false
	if not escort.visible:
		return
	var life := Field.window(t,.18,.4,19.81,.18+LIFE)
	var age := fposmod(t-FIRST_HIT, CYCLE)
	var left := CYCLE-age
	var lock := Field.window(age, CYCLE-.71, CYCLE-.27, CYCLE, CYCLE+.01) if age > 1. else 1.-smoothstep(.12, .63, age)
	var shot_time := t+(left if age > 1. else -age)
	var spot := _orbit(shot_time)
	var u := smoothstep(.19, .81, t)
	var pos := escort.position
	var stop := spot + spot.direction_to(enemy)*.96
	var normal := stop.direction_to(enemy)
	if normal.is_zero_approx(): normal = spot.direction_to(enemy)
	if normal.is_zero_approx(): normal = Vector3.RIGHT
	var up := Vector3.UP if absf(normal.y) < .999 else Vector3.BACK
	var facing := Basis.looking_at(normal, up, true)
	var absorb := exp(-age*5.3)
	# The drone keeps moving while the projected barrier holds its intercept.
	_glow(f, Layer.SPILL, Field.ground(pos), Field.HORIZONTAL, 1.95, 1.35, (.37+.23*absorb)*life)
	var tail := escort.transform*Vector3(-.12,.036,0)
	var flow := PackedVector3Array()
	var return_pulse := clampf((age-.024)/.42, 0., 1.)
	var wave := Field.window(age, .01, .09, .38, .56)
	for j in 37:
		var q := j/36.
		var ripple := .085*sin(q*8.-t*5.)-.23
		flow.append(socket.lerp(tail, q)+Vector3(.0, ripple, .21)*sin(q*PI))
	var light := .69+.23*cos(t*9.)
	f.ribbon(flow, .061, JADE, (light+wave)*u*life, 1., 1.)
	_glow(f, Layer.LINK, socket, eye, 1.35, 1.16, u*life*(light*.63+wave*return_pulse))
	_glow(f, Layer.LINK, flow[roundi(36.*(1.-return_pulse))], eye, 1., .93, wave)
	f.flash(socket+Vector3.UP*.28, JADE, wave*return_pulse*2.55, 2.34)
	if left < .46 or age < .29:
		var travel := -left if left < .46 else age
		var heat := Field.window(travel, -.46, -.31, -.16, .23)
		var tip := enemy.lerp(stop, clampf(1.+travel/.32, 0., 1.))
		_glow(f, Layer.TRACER, enemy, eye, 1.47, 1., heat)
		f.flash(enemy+Vector3.UP*.27, RED, heat*2.4, 2.42)
		if travel > -.32:
			var strength := 1.-smoothstep(0., .158, travel)
			f.segment(enemy, tip, .081, RED, 2.36*strength, .23)
			f.segment(enemy.lerp(tip, .54), tip, .135, Color("ff7532"), 2.2*strength)
			_glow(f, Layer.TRACER, tip, eye, 1.23, .83, strength)
	var screen := absorb + .23*lock
	barrier.visible = screen > .001
	barrier.transform = Transform3D(facing, stop)
	shield.set_shader_parameter("gain", screen)
	shield.set_shader_parameter("clock", t)
	_glow(f, Layer.IMPACT, stop, eye, 1.71, 1.61, absorb)
	f.flash(stop + Vector3.UP*.32, JADE, absorb*2.52, 2.4)
	for i in SPILL_MS.size():
		var elapsed: float = age-SPILL_MS[i]*.001
		if elapsed < 0. or elapsed >= .74:
			continue
		var origin := stop+facing.x*(.37*sin(i*2.25))
		_glow(f,Layer.IMPACT,origin,eye,.86,.73,.91*exp(-elapsed*22.))
		for j in 22:
			var seed_id := 22*i+j
			var q := elapsed/(.29+.45*Field.rand01(seed_id))
			if q >= 1.:
				continue
			var v := Field.radial(seed_id+4)*Vector3(1.26,1.53,.71)
			v.z = absf(v.z)+.19
			v = facing*v
			var p := origin+v*(1.-pow(1.-q,2.5))
			f.segment(p-v*(.04+.25*(1.-q)),p,.039,JADE if j%3 else RED,1.1*(1.-q))
