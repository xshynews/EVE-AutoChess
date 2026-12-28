extends RefCounted

enum Layer { FLARE, LANCE, FIRE, SPILL }

const Field := preload("../field.gd")
const SOLAR := preload("executioner.gdshader")
const COALS := preload("executioner_coals.gdshader")
var center := Vector3(6.38, 0., 0.)
const LAUNCH := .48
const IMPACT := .75
const BURN_SCALE := .53
var fires: Array[Vector3] = []
var hot_skin := ShaderMaterial.new()
var strike: Vector3
var shooter: Node3D
var start: Vector3


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.57, .49, 0.), 17.62, -17., 26.)
	# Sample the victim as the active mesh before switching to the firing ship.
	f.ship("moa", center, 4.21, Vector3(-1, 0, .36), true)
	var victim := f.fleet.get_child(0)
	hot_skin.shader = COALS
	f.skin(victim, hot_skin)
	strike = f.hardpoint(Vector3(-.83, .16, .44))
	for i in 22:
		var x := -.94 + (i % 11)*.184
		var z := .54 if i < 11 else -.57
		fires.append(f.hardpoint(Vector3(x, .7+.3*Field.rand01(i), z)))
	f.ship("executioner", Vector3(-6.63, .07, 0), 3.94, Vector3.RIGHT, true)
	shooter = f.fleet.get_child(1)
	start = shooter.position


func _solar(f: Field, mode: int, p: Vector3, axes: Basis, w: float, h: float, power: float, seed_id := 0.) -> void:
	if power > .001:
		var mat := f.layer(SOLAR, p, axes, Vector3(w, h, 1), power)
		mat.set_shader_parameter("mode", mode)
		mat.set_shader_parameter("seed_id", seed_id)


func draw(f: Field, t: float) -> void:
	if f.live:
		strike = f.combat.contact(0,Vector3(-.83,.16,.44))
		for i in fires.size():
			fires[i] = f.combat.contact(0,Vector3(-.94+(i%11)*.184,.7+.3*Field.rand01(i),.54 if i<11 else -.57))
	if f.live:
		center = f.combat.target()
	var eye := f.view.basis
	var age := t - IMPACT
	var warm := Field.window(t, .06, LAUNCH, .57, .98)
	var d := f.muzzle.direction_to(strike)
	var up := eye.z.cross(d).normalized()
	var axes := Basis(d, up, d.cross(up))
	var u := smoothstep(LAUNCH, IMPACT, t)
	var tip := f.muzzle.lerp(strike, u)
	var kick := Field.window(t, .47, .54, .56, .85)
	shooter.position = start - d*.156*kick
	_solar(f, Layer.FLARE, f.muzzle, eye, 2.15, 1.43, warm)
	f.flash(f.muzzle+Vector3.UP*.25, Color("ff8021"), 2.*warm, 2.4)
	if t < LAUNCH:
		for i in 18:
			var v := Field.radial(i)*1.18
			var q := fposmod(3.*t+Field.rand01(i), 1.)
			var p := f.muzzle+v*(1.-q)
			f.segment(p+v*.15, p, .041, Color("ff9528"), q*warm)
	if t > LAUNCH and age < .38:
		var span := maxf(.02, tip.distance_to(f.muzzle))
		_solar(f, Layer.LANCE, f.muzzle.lerp(tip, .5), axes, span*.5, .47, 1.-smoothstep(.01, .38, age))
		_solar(f, Layer.FLARE, tip, eye, 1.41, 1.19, 1.-smoothstep(.0, .23, age))
		_solar(f, Layer.SPILL, Field.ground(tip), Field.HORIZONTAL, 2., .93, .38*(1.-smoothstep(.0, .38, age)))
	var burn := Field.window(age, -.01, .21, 2.82, 3.03)
	hot_skin.set_shader_parameter("clock", t)
	hot_skin.set_shader_parameter("gain", burn*BURN_SCALE)
	if age <= 0. or age > 3.64:
		return
	var pulse := exp(-fposmod(age, 1.)*7.) if age < 3. else 0.
	_solar(f, Layer.FLARE, strike, eye, 2.62, 2.59, 1.1*exp(-age*4.))
	_solar(f, Layer.SPILL, Field.ground(center), Field.HORIZONTAL, 3.77, 2.56, BURN_SCALE*burn*(.41+.21*pulse))
	f.flash(strike+Vector3.UP*.67, Color("ff5a0c"), BURN_SCALE*3.9*(burn+pulse), 3.82)
	f.flash(center+Vector3(.5, 1., .53), Color("ff7b1a"), BURN_SCALE*burn*(2.4+sin(18.*age)), 3.46)
	for i in fires.size():
		var p := fires[i]
		var lit := Field.window(age, (p.x-strike.x)*.075, (p.x-strike.x)*.075+.21, 2.64+.22*Field.rand01(i), 3.04)
		var height := BURN_SCALE*(.98+Field.rand01(i+11)*1.32)*(.81+.23*pulse+.16*sin(t*9.+i*3.))
		var width := BURN_SCALE*(.47+.32*Field.rand01(i+3))
		var wind := .17+.22*sin(i+age*3.)
		var axis := eye.rotated(eye.z, -wind)
		_solar(f, Layer.FIRE, p+axis.y*(height*.38), axis, width, height*.58, lit*BURN_SCALE, float(i))
	# Embers inherit the height of their particular burning plate.
	for i in 76:
		var life := .54+.88*Field.rand01(i+42)
		var q := fposmod(age/life + Field.rand01(i), 1.)
		var born := age-q*life
		if born < 0. or born > 2.97:
			continue
		var v := (Field.radial(i+79)*1.38 + Vector3(1.04, 2.36, 0))*BURN_SCALE
		var p := fires[i%fires.size()] + v*q + Vector3.RIGHT*.19*sin(t*6.+i)
		var col := Color("ff5614").lerp(Color("ffdd58"), Field.rand01(i+8))
		f.segment(p-v*(.01+.062*Field.rand01(i+34)), p, .024+.045*Field.rand01(i+9), col, 1.09*(1.-q))
	if age < .69:
		for i in 66:
			var v := Field.radial(i)*(.57+Field.rand01(i+9)*1.84)
			var p := strike + v*(1.-exp(-age*6.))
			f.segment(p-v*(.22*exp(-age*6.)+.024), p, .054, Color("ffa125"), exp(-age*3.8))
