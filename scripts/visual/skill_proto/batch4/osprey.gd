extends RefCounted

const Field := preload("../field.gd")
const ARRAY := preload("osprey.gdshader")
const SEA := Color("53ffe6")
const PEARL := Color("c4faff")
var nodes: Array[MeshInstance3D] = []
var shells: Array[MeshInstance3D] = []


func _optic(f: Field, mesh: Mesh, mode: int) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = ShaderMaterial.new()
	part.material_override.shader = ARRAY
	part.material_override.set_shader_parameter("mode", mode)
	f.fleet.add_child(part)
	return part


func arrange(f: Field) -> void:
	f.ship(&"osprey", Vector3.ZERO, 2.87, Vector3.RIGHT, true)
	f.ship(&"drake", Vector3(3.75, .03, -.75), 2.08, Vector3.LEFT)
	f.ship(&"ferox", Vector3(2.25, 0, 2.94) if f.board_preview else Vector3(-3.58, 0, .94),
			2.05, Vector3.LEFT if f.board_preview else Vector3.RIGHT)
	f.frame_camera(Vector3(0, -.08, 0), 11.7, -11, 29)
	var cut := SurfaceTool.new()
	cut.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6.) * .165
		var b := a.rotated(Vector3.UP, TAU / 6.)
		for pole: Vector3 in [Vector3.UP * .4, Vector3.DOWN * .31]:
			cut.set_normal((a - pole).cross(b - pole).normalized())
			cut.add_vertex(a)
			cut.add_vertex(b)
			cut.add_vertex(pole)
	var crystal := cut.commit()
	for i in 6:
		nodes.append(_optic(f, crystal, 1))
	var sphere := SphereMesh.new()
	sphere.radius = 1.
	sphere.height = 2.
	sphere.radial_segments = 96
	for i in 5:
		shells.append(_optic(f, sphere, 2 if i < 2 else 3))


func draw(f: Field, t: float) -> void:
	var deploy := f.window(t, .06, .77, 4.43, 5.08)
	var sing := f.window(t, .59, .88, 2.07, 2.93)
	var shield := f.window(t, .57, 1.01, 4.57, 4.96)
	var points := PackedVector3Array()
	for i in 6:
		var gem := nodes[i]
		var a := TAU * i / 6. + t * .44
		var p := Vector3(2.18 * cos(a), .11 + .25 * sin(t * 3.5 + i * PI), 1.85 * sin(a)) * deploy
		gem.visible = deploy > .001
		gem.transform = Transform3D(Basis(Vector3.UP, t * 3. + a).scaled(Vector3.ONE * maxf(.001, deploy)), p)
		gem.material_override.set_shader_parameter("clock", t + i)
		points.append(p)
		f.flare(p, .72, SEA, deploy * (.46 + sing * .37), .42)
		f.flare(p + Vector3.UP * .35, .31, PEARL, deploy)
		var shadow := f.layer(ARRAY, f.ground(p), f.HORIZONTAL, Vector3.ONE * .91, .22 * deploy)
		shadow.set_shader_parameter("mode", 0)
	if deploy > .05:
		points.append(points[0])
		f.ribbon(points, .024, SEA, .48 * deploy)
		for i in 6:
			var string := PackedVector3Array()
			for j in 25:
				var u := j / 24.
				var dy := sin(PI * u) * sin(TAU * u * 2. + t * 16.) * (.075 + .083 * sing)
				string.append(points[i].lerp(points[i+1], u) + Vector3.UP * dy)
			f.ribbon(string, .03, PEARL, .52 * deploy)
	for i in shells.size():
		var shell := shells[i]
		var amp := shield
		if i < 2:
			shell.scale = Vector3(1.83, .96, 1.37) * (.91 + i * .116 + .035 * sin(t * 9. + i))
			amp *= .45 if i == 0 else .28
		else:
			var age := t - .66 - .295 * (i - 2)
			amp = .47 * f.window(age, .01, .25, .92, 1.32)
			shell.scale = Vector3(1., .49, 1.) * (1.36 + 3.14 * maxf(age, 0.))
		shell.visible = amp > 0.
		shell.material_override.set_shader_parameter("clock", t + .13 * i)
		shell.material_override.set_shader_parameter("gain", amp)
	f.flash(Vector3.UP * 1.03, SEA, .77 * shield, 2.97)
	# Phase bars oscillate for one second from the leading wave's arrival.
	for p in f.enemies:
		var hit := t - .66 - (p.length() - 1.36) / 3.14
		var stun := f.window(hit, 0., .083, .9, 1.)
		f.flare(p + Vector3.UP * .17, 1.53, SEA, f.window(hit, 0., .06, .1, .38) * 2.)
		f.flash(p + Vector3.UP * .63, SEA, stun * 1.66, 2.)
		if stun > 0.:
			var bars := f.layer(ARRAY, p + Vector3.UP * .86, f.view.basis, Vector3(.66, .4, 1.), stun)
			bars.set_shader_parameter("mode", 4)
