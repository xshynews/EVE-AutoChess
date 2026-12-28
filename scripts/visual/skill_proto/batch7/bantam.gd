extends RefCounted

const Field := preload("../field.gd")
const AURA := preload("bantam.gdshader")
const HONEYCOMB := preload("bantam_shield.gdshader")
var ally := Vector3(3.09, 0., -.69)
var receiver := ally+Vector3(-1.82, .19, .32)
const SKY := Color("409eff")
const AQUA := Color("5dffec")
var shell: MeshInstance3D
var emitter: Vector3


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.54, .1, 0), 12.14, -7., 31.)
	f.ship("bantam", Vector3(-4.02, 0, .74), 3.23, Vector3.RIGHT, true)
	emitter = f.hardpoint(Vector3(.87, .59, .13))
	f.ship("caracal", ally, 3.86, Vector3.RIGHT)
	shell = f._instance(f._ball, HONEYCOMB)
	shell.reparent(f.fleet, false)
	shell.position = ally
	shell.scale = Vector3(2.39, 1.24, 1.51)


func _aura(f: Field, p: Vector3, size: float, power: float, mode: int) -> void:
	if power > .001:
		var axes := Field.HORIZONTAL if mode == 1 else f.view.basis
		var mat := f.layer(AURA, p, axes, Vector3.ONE*size, power)
		mat.set_shader_parameter("mode", mode)


func draw(f: Field, t: float) -> void:
	if f.live:
		ally = f.combat.target()
		receiver = f.combat.contact(0,Vector3(-.8,.2,.3))
		shell.position = ally
		shell.basis = f.combat.facing(f.combat.ids[0])*Basis.from_scale(f.combat.radii(f.combat.ids[0]))
	var drive := Field.window(t, .06, .44, 3.68, 4.06)
	var charge := Field.window(t, .69, .95, 3.94, 4.53)
	var cycle := fposmod(t-.71, 1.)
	var beat := pow(1.-cycle, 2.)
	var mat: ShaderMaterial = shell.material_override
	mat.set_shader_parameter("clock", t)
	mat.set_shader_parameter("gain", charge)
	mat.set_shader_parameter("rise", cycle)
	_aura(f, emitter, 1.93, drive*(.64+.31*beat), 0)
	_aura(f, Field.ground(emitter), 1.82, .38*drive, 1)
	f.flash(emitter+Vector3.UP*.39, SKY, 2.3*drive, 3.1)
	_link(f, t, drive)
	_aura(f, receiver, 2.01, charge*(.66+.4*beat), 0)
	_aura(f, Field.ground(ally), 2.93, (.39+.26*beat)*charge, 1)
	f.flash(ally+Vector3.UP*1.22, AQUA, charge*(1.36+beat*2.), 3.4)
	# A few amber short circuits at the missing cells, quenched on first contact.
	for j in 9:
		var p := ally+Vector3(.86, .4, .25)+Field.radial(j)*.4
		var u := fposmod(t*2.62+Field.rand01(j), 1.)
		f.segment(p, p+Vector3.UP*.31*u, .033, Color("ff9a45"), (1.-smoothstep(.55,.94,t))*sin(PI*u))
	_orbits(f, t, charge)


func _link(f: Field, t: float, gain: float) -> void:
	var end := smoothstep(.38, .71, t)
	if end <= 0. or gain < .002:
		return
	var axis := emitter.direction_to(receiver)
	var side := axis.cross(Vector3.UP).normalized()
	var up := side.cross(axis)
	var head := emitter.lerp(receiver, end)
	f.segment(emitter, head, .34, SKY, .54*gain, .98)
	f.segment(emitter, head, .084, Color("bbfaff"), gain*2.24, .85)
	for i in 2:
		var coil := PackedVector3Array()
		for n in 93:
			var u := n*end/92.
			var theta := u*TAU*2.48-t*5.35+i*PI
			var offset := (side*cos(theta)+up*sin(theta))*(.076+.273*sin(PI*u))
			coil.append(emitter.lerp(receiver, u)+offset)
		f.ribbon(coil, .076, SKY if i == 0 else AQUA, 1.18*gain, .75, .82)
		f.ribbon(coil, .223, SKY, .31*gain)
	for j in 24:
		var u := fposmod(t*1.13+j*.38196, 1.)
		if u > end:
			continue
		var a := u*TAU*2.48-t*5.35+j*PI
		var v := (side*cos(a)+up*sin(a))*(.141+.37*sin(PI*u))
		_aura(f, emitter.lerp(receiver, u)+v, .081+Field.rand01(j)*.095, .81*gain, 2)


func _orbits(f: Field, t: float, gain: float) -> void:
	if gain < .001:
		return
	for j in 2:
		var u := fposmod((t-.68)*.5+j*.5, 1.)
		var power := gain*sin(PI*u)
		var y := lerpf(-1.34, 1.71, u)
		var r := sqrt(maxf(.15, 1.-y*y*.36))
		for k in 3:
			var arc := PackedVector3Array()
			for i in 31:
				var a := k*TAU/3.+t*(.71+j*.4)+i*.051
				var p := ally+Vector3(2.68*r*cos(a), y, 1.87*r*sin(a))
				arc.append(p)
				if i%5 == 0:
					_aura(f, p, .092+Field.rand01(i+11*k)*.124, .96*power, 2)
			f.ribbon(arc, .026, AQUA, power*.83, .025)
	for i in 56:
		var u := fposmod(t*(.37+.32*Field.rand01(i))+Field.rand01(i+77), 1.)
		var a := t*.34+i*2.4
		var p := ally+Vector3(cos(a)*2.37, -1.22+3.1*u, sin(a)*1.46)
		f.segment(p, p+Vector3.UP*(.047+.16*Field.rand01(i)), .037, AQUA, gain*sin(PI*u))
