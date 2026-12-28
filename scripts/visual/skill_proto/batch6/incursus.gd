extends RefCounted

enum Layer { FLARE, PLUME, STREAK, SPILL, SHOCK }

const Field := preload("../field.gd")
const Arrival := preload("../jump_in/arrival.gd")
const WAKE := preload("incursus.gdshader")
const PHASE := preload("incursus_echo.gdshader")
const MINT := Color("49ffce")
const ORIGIN := Vector3(-3.87, 0, .62)
var dest := ORIGIN + Vector3.RIGHT * Field.CELL * 2.
var graze := Vector3(-1.36, .12, -1.14)
var impact := Vector3(2.99, .15, .76)
const LAND := .96
const SIZE := 3.26
var arrival := Arrival.new()
var hull: Node3D
var home: Vector3
var jets: Array[Vector3] = []
var echoes: Array[Node3D] = []
var films: Array[ShaderMaterial] = []
var victim: Node3D
var rest: Vector3


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(.17, 0., 0.), 13.42, 13., 37.)
	f.ship("incursus", ORIGIN, SIZE, Vector3.RIGHT, true)
	hull = f.fleet.get_child(0)
	home = hull.position
	for side in [-1., 1.]:
		jets.append(f.hardpoint(Vector3(-.96, .35, .45*side)))
	f.ship("cormorant", Vector3(-1.37, 0, -1.78), 2.41, Vector3.LEFT)
	f.ship("drake", Vector3(4.51, 0, .58), 2.91, Vector3.LEFT)
	victim = f.fleet.get_child(2)
	rest = victim.position
	f.fleet.add_child(arrival)
	# Reuse only mesh buffers. No ship materials or opaque surfaces in transit.
	for i in 3:
		var echo := Node3D.new()
		f.fleet.add_child(echo)
		var mat := ShaderMaterial.new()
		mat.shader = PHASE
		if f.live: f.combat.track_material(mat)
		for mesh: MeshInstance3D in f.hull_meshes(hull):
			var copy := MeshInstance3D.new()
			copy.mesh = mesh.mesh
			copy.material_override = mat
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			echo.add_child(copy)
			copy.transform = f.part_transform(mesh)
		echoes.append(echo)
		films.append(mat)


static func _wake(f: Field, mode: int, p: Vector3, axes: Basis, w: float, h: float, power: float) -> void:
	if power > .001:
		var mat := f.layer(WAKE, p, axes, Vector3(w, h, 1), power)
		mat.set_shader_parameter("mode", mode)


func draw(f: Field, t: float) -> void:
	if f.live:
		dest = f.combat.destination()
		impact = f.combat.contact(0)
		graze = f.combat.contact(1)
	var eye := f.view.basis
	var axis := ORIGIN.direction_to(dest)
	if axis.is_zero_approx(): axis = Vector3.RIGHT
	var side := eye.z.cross(axis).normalized()
	var travel := Basis(axis, side, axis.cross(side))
	var age := t-LAND
	var ignition := Field.window(t, .06, .52, .68, 1.04)
	var trail := Field.window(t, .64, .84, 1.02, 1.59)
	var progress := smoothstep(.65, LAND, t)
	var distance := dest-ORIGIN
	# Only two solid poses. Keep the landing and recoil behind the target's bow plane.
	hull.visible = t < .66 or age >= 0.
	hull.position = home + (distance if age >= 0. else Vector3.ZERO)
	hull.position.x -= .22 * Field.window(age, .0, .12, .18, .53)
	victim.position = rest + Vector3.RIGHT*.46*Field.window(age, 0., .16, .32, .87)
	var play := Arrival.IMPACT + age*(3. if age < 0. else 1.)
	arrival.visible = play >= 0. and play <= Arrival.END
	if arrival.visible:
		arrival.sample_at(f.view, dest, SIZE, play)
	for p in jets:
		_wake(f, Layer.FLARE, p, eye, 1.84, 1.31, ignition)
		_wake(f, Layer.PLUME, p-Vector3.RIGHT*1.14, travel, 1.2, .53, ignition)
		f.flash(p+Vector3.UP*.28, MINT, ignition*1.5, 2.38)
		_wake(f, Layer.FLARE, p+distance, eye, .84, .7, Field.window(age, .0, .055, .17, .53))
	_wake(f, Layer.SPILL, Field.ground(ORIGIN), Field.HORIZONTAL, 2.28, 1.66, ignition*.43)
	for i in echoes.size():
		var phase := t-.67-i*.079
		var power := Field.window(phase, 0., .088, .25, .56)
		echoes[i].visible = power > .001
		echoes[i].position = distance*(.012+.305*i+.108*smoothstep(.01, .42, phase))
		films[i].set_shader_parameter("gain", power*(.34+.139*i))
		films[i].set_shader_parameter("clock", t)
	var tip := ORIGIN.lerp(dest, progress)+axis*1.52
	var tail := ORIGIN-axis*1.78
	_wake(f, Layer.STREAK, tail.lerp(tip, .5), travel, tip.distance_to(tail)*.5, 1.15, trail*.76)
	_wake(f, Layer.STREAK, Field.ground(tail.lerp(tip, .5)), Field.HORIZONTAL, tip.distance_to(tail)*.5, 1.51, .235*trail)
	for n in 16:
		var offset := Field.radial(n)*(.37+.68*Field.rand01(n+85))
		var a := tail+offset*.72
		var b := tip+offset-Vector3.RIGHT*clampf(age, 0., .48)*9.
		f.segment(a.lerp(b, Field.rand01(n)*.68), b, .023+.023*Field.rand01(n+21), MINT, trail*.53)
	var cut := 0. if f.live and f.combat.ids.size()<2 else Field.window(t, .745, .82, .88, 1.21)
	_wake(f, Layer.FLARE, graze, eye, 1.67, 1.26, cut*.72)
	f.flash(graze+Vector3.UP*.33, MINT, cut*2.71, 2.53)
	if not f.live or f.combat.ids.size()>1: _shear(f, graze, t-.79, 52, Vector3(1.4, .42, .61))
	if age >= 0.:
		var shock := exp(-age*4.18)
		_wake(f, Layer.FLARE, impact, eye, 2.8, 2.28, shock)
		var wavefront := Field.TRANSVERSE.rotated(Vector3.UP, -.47)
		_wake(f, Layer.SHOCK, impact, wavefront, 1.+age*3.7, 1.+age*3.7, shock*.76)
		_wake(f, Layer.SPILL, Field.ground(impact), Field.HORIZONTAL, 2.+age*2., 2.+age*2., .65*shock)
		f.flash(impact+Vector3.UP*.43, MINT, 5.4*shock, 3.54)
		_shear(f, impact, age, 94, Vector3(.36, .11, .37))


static func _shear(f: Field, point: Vector3, age: float, count: int, push: Vector3) -> void:
	if age < 0. or age > .81:
		return
	for i in count:
		var q := age / (.29+.52*Field.rand01(i+count))
		if q >= 1.:
			continue
		var v := (Field.radial(i+count)+push) * (.39+1.96*Field.rand01(i))
		var p := point + v*(1.-pow(1.-q, 3.))
		var tint := MINT if i%4 else Color("fff1b3")
		f.segment(p-v*(.026+.29*pow(1.-q, 4.)), p, .021+.035*Field.rand01(i+9), tint, 1.08*(1.-q))
