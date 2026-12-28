extends RefCounted

const Field := preload("../field.gd")
const Arrival := preload("../jump_in/arrival.gd")
const DRIVE := preload("rifter.gdshader")
const GHOST := preload("rifter_ghost.gdshader")
const ORIGIN := Vector3(-3.2, 0, .25)
var wounded := Vector3(1.74, 0, -.5)
var landing := Vector3(1.36, 0, 1.97)
const SIZE := 2.94
const BLUE := Color("368bff")
const AMBER := Color("ffa340")
const LEAVE := .665
const LAND := .974
enum { EXHAUST, PATH, CUT, FLOOR_GLOW, WOUND }
var arrival := Arrival.new()
var pilot: Node3D
var victim: Node3D
var home: Vector3
var rest: Vector3
var echo := Node3D.new()
var film := ShaderMaterial.new()
var engines: Array[Vector3] = []
var solids: Array[Node3D] = []
var bounds: Array[AABB] = []


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.25, .0, .38), 11.5, 17., 42.)
	f.ship("rifter", ORIGIN, SIZE, Vector3.RIGHT, true)
	f.ship("coercer", wounded, 2.98, Vector3.LEFT)
	f.ship("punisher", Vector3(-.74, 0, -2.46), 2.13, Vector3.LEFT)
	pilot = f.fleet.get_child(0)
	victim = f.fleet.get_child(1)
	home = pilot.position
	rest = victim.position
	for side in [-1.,1.]:
		engines.append(f.hardpoint(Vector3(-1., .18, .66*side)))
	f.fleet.add_child(echo)
	f.fleet.add_child(arrival)
	film.shader = GHOST
	if f.live: f.combat.track_material(film)
	for i in 3:
		var model: Node3D = f.fleet.get_child(i)
		var box := AABB()
		var parts := f.hull_meshes(model)
		for mesh: MeshInstance3D in parts:
			var part := f.part_transform(mesh)*mesh.get_aabb()
			box = box.merge(part) if box.has_volume() else part
			if model == pilot:
				var image := MeshInstance3D.new()
				image.mesh = mesh.mesh
				image.material_override = film
				image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				echo.add_child(image)
				image.transform = f.part_transform(mesh)
		box.position -= model.position
		solids.append(model)
		bounds.append(box)


func hulls_clear() -> bool:
	for i in solids.size():
		if not solids[i].visible:
			continue
		var a := AABB(solids[i].position+bounds[i].position, bounds[i].size)
		for j in i:
			var b := AABB(solids[j].position+bounds[j].position, bounds[j].size)
			if solids[j].visible and a.grow(.05).intersects(b):
				return false
	return true


static func _drive(f: Field, mode: int, p: Vector3, axes: Basis, w: float, h: float, power: float) -> void:
	if power > .001:
		var m := f.layer(DRIVE, p, axes, Vector3(w, h, 1.), power)
		m.set_shader_parameter("mode", mode)


func _position(u: float) -> Vector3:
	return ORIGIN.lerp(landing, u)+Vector3(0, .84, .17)*sin(u*PI)


func draw(f: Field, t: float) -> void:
	if f.live:
		wounded = f.combat.target()
		landing = f.combat.destination()
	var eye := f.view.basis
	var age := t-LAND
	var phase := clampf((t-LEAVE)/(LAND-LEAVE), 0., 1.)
	var heat := Field.window(t, .07, .56, LEAVE, .94)
	var trail := Field.window(t, LEAVE, .82, LAND+.06, LAND+.74)
	var kick := Field.window(age, .056, .19, .24, .84)
	# The flank is outside the victim's beam. No solid mesh follows the path.
	pilot.visible = t < LEAVE or age >= 0.
	pilot.position = home+(landing-ORIGIN if age >= 0. else Vector3.ZERO)
	var recoil := Vector3(.34, .036, -.36)*kick
	victim.position = rest+recoil
	var wound := wounded+recoil+Vector3(.51, .26, .19)
	var flicker := .45+.21*sin(t*19.)+.11*cos(t*41.)
	_drive(f, WOUND, wound, eye, 1.13, 1.32, flicker)
	f.flash(wound, Color("ff5527"), flicker*1.68, 1.64)
	for j in 22:
		var u := fposmod(Field.rand01(j)+t*1.63, 1.)
		var v := (Field.radial(j)+Vector3(1.,1.4,0))*.47
		var p := wound+v*u
		f.segment(p-v*.075, p, .035, AMBER, (1.-u)*.86)
	var up := eye.z.cross(Vector3.RIGHT).normalized()
	var aft := Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up))
	for jet in engines:
		_drive(f, EXHAUST, jet-Vector3.RIGHT*.61, aft, 1.13, .84, heat)
		f.flash(jet+Vector3.UP*.25, AMBER, 2.12*heat, 2.)
	_drive(f, FLOOR_GLOW, Field.ground(ORIGIN), Field.HORIZONTAL, 2.44, 1.72, heat*.45)
	var after := Field.window(t, LEAVE, LEAVE+.041, LAND+.033, LAND+.77)
	echo.visible = after > .001
	echo.position = _position(phase*.23)-ORIGIN
	film.set_shader_parameter("clock", t)
	film.set_shader_parameter("gain", after*.76)
	if trail > .001:
		_transit(f, phase, trail)
	# PLAY reaches the original impact key exactly as the opaque Rifter returns.
	var play := Arrival.IMPACT+age*(3. if age < 0. else 1.)
	arrival.visible = play > 0. and play < Arrival.END
	if arrival.visible:
		arrival.sample_at(f.view, landing, SIZE, play)
	if age >= 0.:
		_slash(f, age, wounded+recoil)


func _transit(f: Field, phase: float, gain: float) -> void:
	var head := _position(phase)
	var eye := f.view.basis
	for j in 19:
		var v := Field.radial(j)*Vector3(.77,.49,.66)
		var arc := PackedVector3Array()
		for i in 24:
			var u := lerpf(Field.rand01(j+39)*.45,1.,i/23.)*phase
			arc.append(_position(u)+v*(1.-.81*u)+Vector3.LEFT*(1.-u))
		var power := gain*(.36+.64*Field.rand01(j+22))
		f.ribbon(arc, .027+.046*Field.rand01(j), AMBER if j%4 == 0 else BLUE, power, .02, .83)
	var axis := ORIGIN.direction_to(landing)
	var y := eye.z.cross(axis).normalized()
	var start := ORIGIN-axis*1.24
	var span := start.distance_to(head)
	_drive(f, PATH, start.lerp(head, .5), Basis(axis, y, axis.cross(y)), span*.55, 1.34, gain*.69)
	_drive(f, FLOOR_GLOW, Field.ground(head), Field.HORIZONTAL, 2.15, 1.26, .58*gain)
	if phase < 1.:
		f.segment(head-axis*1.49, head, .272, BLUE, 2.53)
		f.flash(head+Vector3.UP*.44, BLUE, 4.21, 3.58)


static func _slash(f: Field, age: float, target: Vector3) -> void:
	var eye := f.view.basis
	var power := Field.window(age, .004, .084, .151, .557)
	var center := target+eye.z*.62
	var width := 1.1+2.87*(1.-exp(-age*11.))
	_drive(f, CUT, center, eye, width, 1.21, power)
	_drive(f, FLOOR_GLOW, Field.ground(target), Field.HORIZONTAL, width, 1.44, .62*power)
	f.flash(target+Vector3.UP*.71, AMBER, 4.5*power, 3.5)
	if age > .79:
		return
	for j in 79:
		var u := age/(.28+.51*Field.rand01(j))
		if u >= 1.:
			continue
		var v := Field.radial(j)*Vector3(2.05, 1.1, 1.17)+Vector3(.46, .12, -.33)
		var p := center+v*(1.-pow(1.-u,3.))
		f.segment(p-v*(.03+.23*pow(1.-u,4.)), p, .024+.03*Field.rand01(j+6),
				BLUE if j%3 == 0 else AMBER, 1.1*(1.-u))
