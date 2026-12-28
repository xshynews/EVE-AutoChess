extends RefCounted

const Field := preload("../field.gd")
const PLASMA := preload("catalyst.gdshader")
const FUSE := 2.0
const LAND := .6
const COOL := Color("33ffae")
const HOT := Color("ff3520")
const GOLD := Color("ffba3d")
var pods: Array[Node3D] = []
var origins: Array[Vector3] = []
var drop_sites: Array[Vector3] = []
var centers: Array[Vector3] = []
var core := StandardMaterial3D.new()


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(0,0,0), 14.3, -12, 46)
	f.ship(&"catalyst", Vector3.ZERO, 3.65, Vector3.RIGHT, true)
	f.ship(&"talwar", Vector3(1.59,0,-3.78) if f.board_preview else Vector3(-3.85,0,-1.21),
			2.53, Vector3(-.26,0,1) if f.board_preview else Vector3(.78,0,.74))
	f.ship(&"stabber", Vector3(3.53,0,-1.3), 2.64, Vector3(-.4,0,1.))
	f.ship(&"rifter", Vector3(1.42,0,3.42), 2.04, Vector3(-.78,0,-.66))
	var alloy := StandardMaterial3D.new()
	alloy.albedo_color = Color("537269")
	alloy.metallic = .7
	alloy.roughness = .31
	core.emission_enabled = true
	var globe := SphereMesh.new()
	globe.radius = .193
	globe.height = .41
	var hoop := TorusMesh.new()
	hoop.inner_radius = .209
	hoop.outer_radius = .305
	hoop.rings = 12
	hoop.ring_segments = 6
	var lug := BoxMesh.new()
	lug.size = Vector3(.099,.33,.085)
	for i in 5:
		var pod := Node3D.new()
		f.fleet.add_child(pod)
		pods.append(pod)
		var ray := Vector3.FORWARD.rotated(Vector3.UP, i*TAU/5.-.21)
		centers.append(ray*f.CELL+Vector3.UP*.19)
		if f.live:
			drop_sites.append(f.to_global(ray*f.combat.cell()+Vector3.UP*.19))
		origins.append(f.hardpoint(ray+Vector3.UP*.56))
		_part(pod,globe,core,Vector3.ZERO)
		for s in [-1,1]:
			_part(pod,hoop,alloy,Vector3.UP*s*.113)
		for j in 4:
			var dir := Vector3.BACK.rotated(Vector3.UP,j*TAU/4.)
			_part(pod,lug,alloy,dir*.292)
			_part(pod,globe,core,dir*.318+Vector3.UP*.148).scale = Vector3.ONE*.23


func _part(pod: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	pod.add_child(part)
	part.position = at
	return part


func _lob(i: int, t: float) -> Vector3:
	var u := clampf((t-.05)/(LAND-.05),0.,1.)
	return origins[i].lerp(centers[i],u) + Vector3.UP*4.*u*(1.-u)*(1.4+i*.18)


func draw(f: Field, t: float) -> void:
	if f.live:
		for i in centers.size(): centers[i] = f.to_local(drop_sites[i])
	var heat := clampf((t-LAND)/FUSE,0.,1.)
	var beat := fposmod(2.*heat+5.*heat*heat, 1.)
	var tick := exp(-beat*5.)
	var tint := COOL.lerp(GOLD, smoothstep(.03,.54,heat)).lerp(HOT,smoothstep(.53,.93,heat))
	core.emission = tint
	core.albedo_color = tint
	core.emission_energy_multiplier = 2.2+3.8*tick
	var age := t-LAND-FUSE
	for i in 5:
		var pod := pods[i]
		var p := centers[i]
		pod.visible = t >= .05 and age < 0.
		if age >= 0.:
			_detonate(f, i, p, age)
		elif pod.visible:
			pod.position = _lob(i,t)
			pod.rotation = Vector3(.41*sin(3.*t+i), t*3.+PI*heat*heat, .29*cos(t+i))
			if t < LAND+.18:
				var tail := PackedVector3Array()
				for j in 15:
					tail.append(_lob(i,t-.18+j*.18/14.))
				f.ribbon(tail,.11,COOL,1.57,.0)
			var armed := smoothstep(.5,.73,t)
			f.flare(pod.position, 1.36+tick*.45, tint, 1.3+tick*2.65,.48)
			f.flash(pod.position,tint,1.3+2.5*tick,2.87)
			f.ring(p,1.25*armed,tint,.52+.41*tick,6,i*.2)
			f.ring(f.ground(p),1.25*armed,tint,.39+.24*tick,6,i*.2)
			f.ring(p,.41+.84*beat,tint,(1.-beat)*armed*.81,7)
	if age >= 0.:
		f.ring(f.ground(f.combat.origin() if f.live else Vector3.ZERO),(f.combat.cell() if f.live else f.CELL)+age*4.2,GOLD,.61*exp(-age*2.),1)


static func _detonate(f: Field, i: int, p: Vector3, age: float) -> void:
	var u := clampf(age/.98,0.,1.)
	var r := (.24+2.71*(1.-exp(-u*7.)))*(1.+.1*sin(i*31.))
	var fire := 1.-smoothstep(.06,.84,u)
	if fire > 0.:
		var mat := f.layer(PLASMA,p+Vector3.UP*u*.74,f.view.basis,Vector3.ONE*r,fire)
		mat.set_shader_parameter("age", u)
		mat.set_shader_parameter("seed", float(i)*11.6)
	f.flare(p,2.69,Color("a5ffce"),5.7*exp(-u*14.),.62)
	f.flash(p,COOL.lerp(GOLD,u),5.9*exp(-u*6.),3.7)
	f.ring(p,r*.96,GOLD,.51*fire,1,.1*i)
	f.burst(p,age/1.16,GOLD,45,3.43,6+i,p.normalized()*.39)
	f.burst(p,age/.66,COOL,18,2.23,24+i)
	for j in 18:
		var v := f.radial(i*44+j)
		var tip := p+(v+Vector3.UP*.54)*4.*(1.-exp(-age*3.3))-Vector3.UP*age*age*3.17
		if tip.y > f.FLOOR_Y and age < 1.34:
			f.segment(tip-v*.22,tip,.062,HOT,1.-age*.7,.17)
