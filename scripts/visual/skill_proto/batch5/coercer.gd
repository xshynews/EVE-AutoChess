extends RefCounted

const Field := preload("../field.gd")
const FRACTURE := preload("coercer.gdshader")
const ICE := Color("51dcff")
const LAVA := Color("ff8b24")
const SUN := Color("ffdf79")
const CENTER := Vector3(6.75, 0, 0)
const BEATS := [.49, .99, 1.54]
var guns: Array[Vector3] = []
var cap := MeshInstance3D.new()
var plates := ShaderMaterial.new()
var armor: Node3D
var rest: Vector3


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.36, 0, 0), 18.66, -19, 31)
	f.ship(&"coercer", Vector3(-6.88, 0, .15), 4.85, Vector3(.87, 0, -.51), true)
	for side in [.8, .54, -.39]:
		guns.append(f.hardpoint(Vector3(side, .68, .83)))
	f.ship(&"drake", CENTER, 4.32, Vector3(-1, 0, .38))
	armor = f.fleet.get_child(-1)
	rest = armor.position
	var mesh := fracture_mesh(f)
	plates.shader = FRACTURE
	cap.mesh = mesh
	cap.material_override = plates
	cap.position = CENTER
	cap.extra_cull_margin = 3.
	f.fleet.add_child(cap)


static func fracture_mesh(f: Field) -> ImmediateMesh:
	# Tessellate a convex hex cap. Each tile carries a stable release vector
	# and a distance to the hit, shared by all six of its triangles.
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(-7, 8):
		for i in range(-7, 8):
			var mid := Vector2(i+.5*(j&1), j*.8660254)*.43
			var r := mid.length()
			if r > 2.54:
				continue
			var seed_id := i+18*j+181
			var drift := f.radial(seed_id)
			for edge in 6:
				for k: int in [-1, edge, edge+1]:
					var corner := Vector2.ZERO if k < 0 else Vector2.DOWN.rotated(TAU*k/6.)
					var xy := mid + .247*corner
					mesh.surface_set_uv(corner)
					mesh.surface_set_uv2(Vector2(r, f.rand01(seed_id)))
					mesh.surface_set_color(Color((drift.x+1.)*.5, (drift.y+1.)*.5, (drift.z+1.)*.5))
					mesh.surface_add_vertex(Vector3(-2.5+.297*xy.length_squared(), xy.x*.86, xy.y))
	mesh.surface_end()
	return mesh


func draw(f: Field, t: float) -> void:
	if f.live:
		cap.position = f.combat.target()
		cap.basis = f.combat.shot_frame()
	plates.set_shader_parameter("age", t-.55)
	var recoil := 0.
	for i in 3:
		var dt: float = t-BEATS[i]
		if dt < -.28 or dt > 1.27:
			continue
		var ice := i == 0
		var port := guns[i]
		var mark := CENTER + [Vector3(-2.51,0,0), Vector3(-1.38,.22,.63), Vector3(-.59,.28,.74)][i] as Vector3
		if f.live: mark = f.combat.contact(0,mark-CENTER)
		var tint := ICE if ice else LAVA
		var hot := Color("c3fbff") if ice else SUN
		var prime := f.window(dt,-.27,-.022,.062,.3)
		var beam := f.window(dt,0.,.027,.138,.28)
		f.flare(port, 1.33, tint, prime*3.1)
		f.flash(port, tint, prime*3.7, 2.8)
		if beam > .001:
			var end := port.lerp(mark, smoothstep(0.,.06,dt))
			f.segment(port, end, .41 if ice else .29, tint, beam*1.65, .83)
			f.segment(port, end, .092, hot, beam*4.6, 1.)
			for s: int in [-1, 1]:
				var offset := Vector3.UP*s*(.16 if ice else .105)
				f.segment(port+offset, end+offset*.46, .024, hot, beam*.95, .9)
			f.flare(end, 1.8, hot, beam*3.1)
		var age := dt-.06
		if age < 0.:
			continue
		recoil += .14*sin(minf(age*17., PI))*exp(-age*3.)
		var blow := exp(-age*7.)
		f.flash(mark+Vector3(0,.33,.6), tint, 8.*blow, 4.4)
		f.flare(mark, 2.91, tint, 4.75*blow, .72)
		f.ring(f.ground(mark), 2.1*(1.-exp(-age*6.)), tint, .55*exp(-age*3.), 7)
		if ice:
			f.burst(mark, age/.69, ICE, 56, 2.65, 12, Vector3.LEFT*.32)
			continue
		f.burst(mark, age/.74, SUN, 66, 2.42, 54*i, Vector3(.13,.22,.23))
		# Hot, heavy chips arc downward independently of the flash.
		for k in 54:
			var key := 124*i + k
			var u := age/(.55+.61*f.rand01(key+3.))
			if u >= 1.:
				continue
			var v := f.radial(key)*Vector3(2.15,1.17,1.64)+Vector3(.3,1.26,.42)
			var tip := mark+u*v*1.9-Vector3.UP*(4.6*u*u)
			if tip.y < f.FLOOR_Y:
				continue
			var tangent := 1.9*v-Vector3.UP*(9.2*u)
			var size := .043+.11*f.rand01(key+8.)
			f.segment(tip-tangent*.07, tip, size, LAVA, 1.04*(1.-u))
			f.segment(tip-tangent*.016, tip, size, SUN, 2.1*(1.-u), .86)
			if k%6 == 0:
				f.flare(tip, size*2.7, LAVA, .8*(1.-u), 0.)
	armor.position = rest+Vector3.RIGHT*recoil
