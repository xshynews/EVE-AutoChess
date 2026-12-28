extends RefCounted

const Field := preload("../field.gd")
const PLUME := preload("corax.gdshader")
const BURST := preload("corax_bloom.gdshader")
const CYAN := Color("2ad3ff")
const BLUE := Color("3178ff")
const CORE := Color("ff9d22")
const TARGET := Vector3(6.81,0,0)
const BENDS := [Vector3(-.4,2.69,-1.85),Vector3(-.78,1.48,-.62),Vector3(.33,.47,1.17),Vector3(.2,.0,2.93)]
const MARKS := [Vector3(-.52,.47,-.75),Vector3(-1.35,.22,.05),Vector3(-1.01,.06,.61),Vector3(.15,-.12,1.)]
var tubes: Array[Vector3] = []
var torpedoes: Array[Node3D] = []
var sheath := ShaderMaterial.new()


var contacts: Array[Vector3] = []


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.46,.26,0),18.66,-14,32)
	f.ship(&"corax",Vector3(-6.94,0,0),4.69,Vector3.RIGHT,true)
	f.ship(&"maelstrom",TARGET,4.69,Vector3(-1.,0.,.58))
	sheath.shader = PLUME
	for i in 4:
		tubes.append(f.hardpoint(Vector3(.15+i*.21,.63,(-1.5+i)*.59)))
		var rocket := Node3D.new()
		f.fleet.add_child(rocket)
		torpedoes.append(rocket)
		_casing(rocket)
		# Separate plasma jacket and exposed incandescent tandem penetrators.
		for j in 3:
			var part := MeshInstance3D.new()
			var capsule := SphereMesh.new()
			capsule.radial_segments = 28
			capsule.rings = 14
			part.mesh = capsule
			rocket.add_child(part)
			if j == 2:
				part.scale = Vector3(1.62,.505,.505)
				part.material_override = sheath
			else:
				part.scale = Vector3(.68,.14,.14) if j == 0 else Vector3(.45,.205,.205)
				part.position.x = .355 if j == 0 else -.29
				var burn := StandardMaterial3D.new()
				burn.albedo_color = Color("552911")
				burn.emission_enabled = true
				burn.emission = Color("ff800b") if j == 0 else Color("ff4704")
				burn.emission_energy_multiplier = 3.85 if j == 0 else 1.78
				part.material_override = burn


func _casing(rocket: Node3D) -> void:
	var graphite := StandardMaterial3D.new()
	graphite.albedo_color = Color("1d344a")
	graphite.roughness = .26
	graphite.metallic = .63
	# Split ferrules and four stabilizers enclose the exposed warheads.
	for station: Vector3 in [Vector3(-.51,.108,.16),Vector3(-.035,.13,.107),Vector3(.64,.082,.103)]:
		var collar := MeshInstance3D.new()
		var shell := CylinderMesh.new()
		shell.top_radius = station.y
		shell.bottom_radius = station.y*.92
		shell.height = station.z
		collar.mesh = shell
		collar.material_override = graphite
		collar.rotation.z = -PI*.5
		collar.position.x = station.x
		rocket.add_child(collar)
	var rail := BoxMesh.new()
	rail.size = Vector3(.92,.04,.052)
	var fin := BoxMesh.new()
	fin.size = Vector3(.39,.19,.038)
	for j in 4:
		var angle := j*PI*.5
		for mesh in [rail,fin]:
			var blade := MeshInstance3D.new()
			blade.mesh = mesh
			blade.material_override = graphite
			var offset := Vector3(-.47,.16,0.) if mesh == fin else Vector3(.04,.092,0)
			blade.position = offset.rotated(Vector3.RIGHT,angle)
			blade.basis = Basis(Vector3.RIGHT,angle)*Basis(Vector3.BACK,-.27 if mesh == fin else -.035)
			rocket.add_child(blade)


func _point(i: int, u: float) -> Vector3:
	u = clampf(u,0.,1.)
	return tubes[i].lerp(contacts[i] if not contacts.is_empty() else TARGET+MARKS[i], u)+BENDS[i]*sin(PI*u)


func draw(f: Field,t: float) -> void:
	if f.live:
		contacts.resize(4)
		for i in 4: contacts[i] = f.combat.contact(0,MARKS[i])
	sheath.set_shader_parameter("clock",t)
	for i in 4:
		var launch := .225+.148*i
		var u := (t-launch)/1.12
		var prime := f.window(u,-.19,.0,.087,.32)
		var tube := tubes[i]
		f.flash(tube,CYAN,3.7*prime,2.55)
		f.flare(tube,1.16,CYAN,3.31*prime)
		var torpedo := torpedoes[i]
		torpedo.visible = u >= 0. and u < 1.
		if u < 0.:
			continue
		var tip := _point(i,u)
		var axis := (_point(i,u+.006)-_point(i,u-.006)).normalized()
		if torpedo.visible:
			var up := Vector3.BACK.cross(axis).normalized()
			torpedo.transform = Transform3D(Basis(axis,up,axis.cross(up)),tip)
			f.flare(tip+axis*.41,.49,CORE,.69,.27)
			f.flare(tip-axis*.68,.67,CYAN,1.16,.12)
			for j in 14:
				var eddy := f.rand01(i*49+j)
				var aft := _point(i,u-.23*eddy) + f.radial(i*98+j)*.27
				f.segment(aft-axis*.22,aft,.033,CYAN,.72*(1.-eddy))
		if u < 1.46:
			var fade := 1.-smoothstep(1.,1.46,u)
			var tail := PackedVector3Array()
			for k in 26:
				tail.append(_point(i,minf(1.,u-.61+.54*k/25.)))
			f.ribbon(tail,.205,BLUE,.95*fade,0.)
			for sign_z: int in [-1,1]:
				var thread := PackedVector3Array()
				for k in 26:
					var q := k/25.
					var bias := Vector3.UP.rotated(Vector3.RIGHT,q*5.+t*5.+i)*sign_z*(.15+.19*(1.-q))
					thread.append(tail[k]+bias)
				f.ribbon(thread,.032,CYAN,.6*fade,.0,.98)
		if u >= 1.:
			var age := (u-1.)*1.12
			_breakthrough(f,i,age,tip)
			f.restore_shield(f.caster,f.extent+Vector3(.39,.61,.42),age,Color("299fff"))
			if i == 3:
				var settle := f.window(age,0.,.08,.25,.86)
				f.ring(f.ground(f.caster),2.45+.6*settle,CYAN,.82*settle,6)


static func _breakthrough(f: Field, i: int, age: float, p: Vector3) -> void:
	if age >= 1.:
		return
	var blue := exp(-age*6.62)
	f.flash(p+Vector3.UP*.42,BLUE,blue*7.,3.6)
	f.flare(p,2.07,CYAN,3.62*blue,.54)
	var r := 2.26*(1.-exp(-age*8.))
	var mat := f.layer(BURST,p,f.view.basis,Vector3.ONE*(r+.04),1.-smoothstep(.09,.63,age))
	mat.set_shader_parameter("age",age)
	mat.set_shader_parameter("index",float(i))
	f.burst(p,age/.53,CYAN,31,2.25,71+i)
	f.ring(f.ground(p),r,BLUE,.55*exp(-age*2.65),7)
	var dt := age-.091
	if dt >= 0.:
		var heat := exp(-dt*5.)
		f.burst(p,dt/.79,CORE,49,2.73,87+i,Vector3(.41,.22,.0))
		f.flare(p,1.93,CORE,4.4*heat)
		f.flash(p+Vector3.BACK*.61,CORE,5.*heat,2.83)
