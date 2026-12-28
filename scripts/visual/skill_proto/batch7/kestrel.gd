extends RefCounted

const Field := preload("../field.gd")
const MOTOR := preload("kestrel.gdshader")
const BLOOM := preload("kestrel_frost.gdshader")
const CYAN := Color("41cdff")
const FROST := Color("a2e6ff")
const TARGET := Vector3(6.42, 0, -.29)
const FLIGHT := .86
const PORTS := [
	Vector3(.14, .68, -.92), Vector3(.14, .68, .92),
	Vector3(.48, .16, -.72), Vector3(.48, .16, .72),
]
const HITS := [
	Vector3(-1.29, .27, -.18), Vector3(-.55, .31, .51),
	Vector3(.22, .51, .18), Vector3(.92, .27, .54),
]
var pods: Array[Vector3] = []


var contacts: Array[Vector3] = []


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(.1, .38, 0.), 17.28, 5., 38.)
	f.ship("kestrel", Vector3(-6.61, 0, .36), 3.42, Vector3.RIGHT, true)
	for port in PORTS:
		pods.append(f.hardpoint(port))
	f.ship("drake", TARGET, 4.46, Vector3.LEFT)


func _course(i: int, u: float) -> Vector3:
	# Stagger the loft of each pair while keeping the turns close to the shot.
	var a := pods[i]
	var d: Vector3 = contacts[i] if not contacts.is_empty() else TARGET+HITS[i]
	var s := -1. if i%2 == 0 else 1.
	var lift := (2.55 if i < 2 else 1.12) + .32*s
	var depth := .50 if i < 2 else .68
	var b := a.lerp(d, .17)+Vector3(0, lift*1.14, depth*s)
	var c := a.lerp(d, .78)+Vector3(0, lift, depth*.69*s)
	return a.bezier_interpolate(b, c, d, u*(.79+.21*u))


static func _frost(f: Field, p: Vector3, size: float, gain: float, age: float, floor_light := false) -> void:
	if gain < .001:
		return
	var axes := Field.HORIZONTAL if floor_light else f.view.basis
	var m := f.layer(BLOOM, p, axes, Vector3.ONE*size, gain)
	m.set_shader_parameter("age", age)
	m.set_shader_parameter("spill", floor_light)


func draw(f: Field, t: float) -> void:
	if f.live:
		contacts.resize(4)
		for i in 4: contacts[i] = f.combat.contact(0,HITS[i])
	for i in 4:
		var dt := t-.24-.117*i
		var age := dt-FLIGHT
		var pod := pods[i]
		var fire := Field.window(dt, -.126, .02, .075, .34)
		var vapor_light := Field.window(dt, .07, .23, .33, .91)
		_frost(f, pod, 1.46, fire*.72, 0.)
		_frost(f, pod, .82, vapor_light*.41, -.1)
		f.flash(pod+Vector3.UP*.22, CYAN, fire*1.71+.47*vapor_light, 2.)
		_frost(f, Field.ground(pod), 1.37, fire*.35, 0., true)
		if dt < 0. or age >= .98:
			continue
		var u := minf(1., dt/FLIGHT)
		var start := maxf(0., (dt-.91)/FLIGHT)
		var power := 1.-smoothstep(-.02, .51, age)
		if power > .001:
			var points := PackedVector3Array()
			var vapor := PackedVector3Array()
			for n in 55:
				var q := lerpf(start, u, n/54.)
				var old := dt-FLIGHT*q
				var p := _course(i, q)
				points.append(p)
				vapor.append(p+Vector3(.0, sin(57.*q+3.*t+i), cos(37.*q+t))*.047*old)
			f.ribbon(vapor, .224, Color("3895ff"), .42*power, .08, .93)
			f.ribbon(points, .109, CYAN, 1.79*power, .04)
			f.ribbon(points, .033, FROST, 1.53*power, .15)
		if age < 0.:
			var tip := _course(i, u)
			var tangent := _course(i, u-.01).direction_to(tip)
			var y := f.view.basis.z.cross(tangent).normalized()
			var axes := Basis(tangent, y, tangent.cross(y))
			f.layer(MOTOR, tip, axes, Vector3(.67, .24, 1), 1.)
			_frost(f, tip-tangent*.261, .76, .31, -.1)
			_frost(f, Field.ground(tip), 1.04, .21, 0., true)
		else:
			_impact(f, _course(i, 1.), i, age)


static func _impact(f: Field, p: Vector3, i: int, age: float) -> void:
	var k := 1.-exp(-age*8.)
	var power := exp(-age*4.9)
	_frost(f, p, .97+1.69*k, power*1.19, age)
	_frost(f, Field.ground(p), 1.45+k, power*.63, age, true)
	f.flash(p+Vector3.UP*.38, CYAN, 6.1*power, 3.37)
	for j in 47:
		var key := j+i*191
		var life := age/(.19+.72*Field.rand01(key))
		if life >= 1.:
			continue
		var v := Field.radial(key)*(.42+1.43*Field.rand01(key+8))
		v.y = absf(v.y)*.92
		var end := p+v*(1.-pow(1.-life, 3.))+Vector3.DOWN*.46*life*life
		f.segment(end-v*(.024+.28*power), end, .029+.027*Field.rand01(key+5),
				FROST if j%3 else CYAN, 1.09*(1.-life))
