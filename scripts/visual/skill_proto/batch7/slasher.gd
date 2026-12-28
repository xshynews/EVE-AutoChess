extends RefCounted

const Field := preload("../field.gd")
const PULSE := preload("slasher_pulse.gdshader")
const BREAK := preload("slasher_fracture.gdshader")
const IONS := preload("slasher.gdshader")
const CELL := Field.CELL
const COBALT := Color("335dff")
const CYAN := Color("56dbff")
const RED := Color("ff365b")
const POSITIONS := [Vector3(-2.23, 0, 1.07), Vector3(.14, 0, -2.47), Vector3(2.23, 0, 1.07)]
const LAUNCH := .525
const CONTACT := .795
var positions := POSITIONS
var wave: MeshInstance3D
var shields: Array[MeshInstance3D] = []


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(0., .02, .06), 9.91, 5., 42.)
	f.ship("slasher", Vector3.ZERO, 1.97, Vector3.RIGHT, true)
	if f.board_preview:
		positions = [Vector3(1.13,0,2.22), Vector3(2.49,0,0), Vector3(1.13,0,-2.22)]
	if f.live:
		positions = []
		for i in f.combat.ids.size(): positions.append(f.combat.target(i))
	for i in positions.size():
		var p: Vector3 = positions[i]
		f.ship(["tristan","incursus","punisher"][i%3], p, 1.86, Vector3.LEFT)
		var shield := f._instance(f._ball, BREAK)
		shield.reparent(f.fleet, false)
		shield.position = p
		shield.scale = Vector3(1.18,.77,.89)
		shields.append(shield)
	wave = f._instance(f._ball, PULSE)
	wave.reparent(f.fleet, false)


func _ion(f: Field, p: Vector3, axes: Basis, w: float, h: float, gain: float, kind: int) -> void:
	if gain > .001:
		var mat := f.layer(IONS, p, axes, Vector3(w,h,1), gain)
		mat.set_shader_parameter("kind", kind)


func draw(f: Field, t: float) -> void:
	if f.live: positions = f.enemies
	var eye := f.view.basis
	var u := clampf((t-LAUNCH)/.302, 0., 1.)
	var radius := (f.combat.cell() if f.live else CELL)*(.061+.939*(1.-pow(1.-u,1.47)))
	var discharge := Field.window(t, LAUNCH-.018, LAUNCH+.055, CONTACT+.049, CONTACT+.451)
	var charge := Field.window(t, .05, LAUNCH, LAUNCH+.039, CONTACT+.04)
	wave.visible = discharge > .001
	if wave.visible:
		wave.scale = Vector3.ONE*radius
		wave.material_override.set_shader_parameter("clock", t)
		wave.material_override.set_shader_parameter("gain", discharge)
	_ion(f, eye.z*.41, eye, 2.98, 2.36, charge, 0)
	_ion(f, eye.z*.39, eye, 1.21, .78, discharge*.28, 0)
	_ion(f, Field.ground(Vector3.ZERO), Field.HORIZONTAL, radius*1.18, radius*1.18, .45*discharge, 1)
	f.flash(Vector3.UP*.74, COBALT, 5.7*charge, 3.26)
	if t < LAUNCH:
		for j in 47:
			var v := Field.radial(j)*1.6
			var q := fposmod(Field.rand01(j)+t*1.52,1.)
			f.segment(v*(1.21-q), v*(1.-q), .034, CYAN, charge*sin(q*PI))
	elif discharge > .001:
		for j in 79:
			var v := Field.radial(j)*radius
			var k := .91+.13*Field.rand01(j+21)
			f.segment(v*(k-.18), v*k, .025+.027*Field.rand01(j), CYAN, discharge*.89)
	for i in positions.size():
		_strip(f, i, t-CONTACT)


func _strip(f: Field, i: int, age: float) -> void:
	var p: Vector3 = positions[i]
	var power := Field.window(age, -.6, -.28, .061, .57)
	var shield := shields[i]
	if f.live: shield.position = p
	shield.visible = power > .001
	if shield.visible:
		shield.material_override.set_shader_parameter("age", age)
		shield.material_override.set_shader_parameter("gain", power)
	if age < -.085:
		return
	var eye := f.view.basis
	var shock := Field.window(age, -.085, .0, .023, .32)
	var contact := p*.77+Vector3.UP*.25
	_ion(f, contact, eye, 1.51, 1.33, shock*.68, 0)
	f.flash(contact+Vector3.UP*.27, CYAN, 3.45*shock, 2.27)
	if age >= 0. and age < 1.61:
		for j in 34:
			var k := 73*i+j
			var u := age/(.44+1.16*Field.rand01(k+33))
			if u >= 1.:
				continue
			var v := Field.radial(k)*Vector3(1.05,.69,.84)
			var push := p.normalized()*(.51+Field.rand01(k+13))
			var pos := p+v+(v*.68+push)*(1.-pow(1.-u,3.))+Vector3.UP*.38*u
			var spin := k+u*(2.1+Field.rand01(k)*7.)
			var size := .071+.137*Field.rand01(k)
			var axes := eye.rotated(eye.z,spin).rotated(eye.y,spin*.88)
			_ion(f, pos, axes, size, size*.69, (1.-u)*1.06, 2)
			f.segment(pos-(v+push)*(.126*(1.-u)), pos, .026, CYAN, (1.-u)*.81)
	var shred := Field.window(age, 0., .14, 4.56, 5.)
	if shred > .001:
		_residue(f, p, i, shred)


func _residue(f: Field, p: Vector3, i: int, gain: float) -> void:
	for j in 5:
		var key := i*557+j*83
		var a := j*1.26+f.t*(.68+.083*i)
		var noise := key+floori(f.t*14.)
		var path := PackedVector3Array()
		for k in 19:
			var theta := a+.077*k
			var v := Vector3(1.04*cos(theta), .41*sin(2.*theta+i), .79*sin(theta))
			path.append(p+v+Field.radial(noise+k)*.084)
		var power := gain*(.38+.62*Field.rand01(noise))
		var tint := RED if j == 1 or j == 4 else CYAN
		f.ribbon(path, .051, tint, power, .13, .84, .19)
		f.ribbon(path, .136, tint, power*.34, .05, .61)
	_ion(f, Field.ground(p), Field.HORIZONTAL, 1.44, 1.28, .29*gain, 3)
