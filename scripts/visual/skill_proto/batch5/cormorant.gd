extends RefCounted

const Field := preload("../field.gd")
const CAGE := preload("cormorant.gdshader")
const BLUE := Color("378bff")
const VIOLET := Color("9861ff")
const ION := Color("aaeaff")
var target := Vector3(6.91,0,0)
var strike := target+Vector3(-1.84,.22,0)
var envelope := Basis.IDENTITY
var receiver: EveShipVisual
const HIT := 1.05
const SNAP := HIT+.105
var missile := Node3D.new()
var source: Vector3
var bubble := MeshInstance3D.new()
var cage := ShaderMaterial.new()
var hull_anchor: Node3D
var rest: Vector3
var hull: Array[ShaderMaterial] = []


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.5,.18,0),18.98,-16,27)
	f.ship(&"cormorant",Vector3(-7.11,0,.18),4.84,Vector3.RIGHT,true)
	source = f.hardpoint(Vector3(.64,.93,.27))
	f.ship(&"typhoon",target,4.3,Vector3.LEFT)
	hull_anchor = f.fleet.get_child(-1)
	rest = hull_anchor.position
	if f.live:
		receiver = f.combat.visuals.get(f.combat.ids[0])
		if is_instance_valid(receiver):
			f.tree_exiting.connect(receiver.fx_set_skill_gain.bind(f.combat.first.serial,1.))
	for piece in hull_anchor.find_children("*","MeshInstance3D",true,false):
		for i in piece.mesh.get_surface_count():
			var mat := piece.get_active_material(i) as ShaderMaterial
			if mat and mat not in hull:
				hull.append(mat)
	var shape := SphereMesh.new()
	shape.radius = 1.
	shape.height = 2.
	shape.radial_segments = 80
	shape.rings = 48
	bubble.mesh = shape
	cage.shader = CAGE
	bubble.material_override = cage
	bubble.position = target
	bubble.scale = Vector3(2.68,1.52,1.9)
	f.fleet.add_child(bubble)
	f.fleet.add_child(missile)
	# Silver dart, cobalt induction jacket and paired tail vanes.
	_stage(-.38,.38,.087,.087,Color("1b408e"))
	_stage(-.06,.29,.084,.085,Color("b9d5ee"))
	_stage(.17,.17,.106,.1,BLUE,1.03)
	_stage(.41,.31,.105,.009,Color("e1eeff"))
	_stage(-.605,.082,.062,.06,ION,4.6)
	for i in 4:
		var vane := MeshInstance3D.new()
		var fin := BoxMesh.new()
		fin.size = Vector3(.29,.109,.023)
		vane.mesh = fin
		missile.add_child(vane)
		vane.rotation.x = i*PI*.5
		vane.position = Vector3(-.432,.101,0).rotated(Vector3.RIGHT,vane.rotation.x)


func _stage(x: float, length: float, base: float, tip: float, color: Color, heat := 0.) -> void:
	var part := MeshInstance3D.new()
	var barrel := CylinderMesh.new()
	barrel.bottom_radius = base
	barrel.top_radius = tip
	barrel.height = length
	barrel.radial_segments = 12
	var metal := StandardMaterial3D.new()
	metal.albedo_color = color
	metal.metallic = .56
	metal.roughness = .27
	metal.emission_enabled = heat > 0.
	metal.emission = color
	metal.emission_energy_multiplier = heat
	part.mesh = barrel
	part.material_override = metal
	part.rotation.z = -PI*.5
	part.position.x = x
	missile.add_child(part)


func _path(t: float) -> Vector3:
	var u := clampf((t-.31)/(HIT-.31),0.,1.)
	return source.lerp(strike,u)+Vector3(0.,2.18,-.69)*sin(PI*u)


func draw(f: Field,t: float) -> void:
	if f.live:
		target = f.combat.target()
		strike = f.combat.contact(0,Vector3(-.82,.22,0))
		var id: int = f.combat.ids[0]
		envelope = f.combat.facing(id)*Basis.from_scale(f.combat.radii(id)/Vector3(2.68,1.52,1.9))
		bubble.transform = Transform3D(envelope*Basis.from_scale(Vector3(2.68,1.52,1.9)),target)
	var hit := t-HIT
	var stun := t-SNAP
	var drift := Vector3.ZERO if f.live else Vector3.RIGHT*(maxf(-hit,0.)-.66*maxf(stun-1.,0.))
	hull_anchor.position = rest+drift
	var dim := f.window(stun,-.012,.01,.99,1.04)
	var reboot := f.window(stun,.98,1.01,1.16,1.32)
	var flicker := f.rand01(floorf(t*38.))
	var power := (1.-dim)*(1.-.87*flicker*reboot)+.14*pow(flicker,7.)*dim
	var gain := .18+.64*power
	for mat in hull:
		mat.set_shader_parameter("albedo_gain",gain)
	if is_instance_valid(receiver):
		receiver.fx_set_skill_gain(f.combat.first.serial,gain/.82)
	for s in [-1,1]:
		var engine := target+drift+Vector3(2.07,0,s*.25)
		var aft := Vector3.RIGHT
		if f.live:
			aft = -envelope.x.normalized()
			engine = target+envelope*Vector3(-2.07,0,s*.25)
		f.segment(engine+aft*power,engine,.14,BLUE,1.3*power)
		f.flare(engine,.66,ION,power*1.38)
	cage.set_shader_parameter("age",stun)
	cage.set_shader_parameter("gain",dim)
	var prime := f.window(t,.02,.3,.39,.55)
	f.flash(source,BLUE,4.*prime,3.4)
	f.flare(source,1.8,BLUE,3.6*prime)
	missile.visible = t > .31 and hit < 0.
	if missile.visible:
		var center := _path(t)
		var axis := (_path(t+.004)-_path(t-.004)).normalized()
		var up := Vector3.BACK.cross(axis).normalized()
		missile.transform = Transform3D(Basis(axis,up,axis.cross(up)).rotated(axis,t*16.), center)
		f.flare(center-axis*.6,1.33,BLUE,3.3)
		f.flare(center+axis*.49,.56,ION,1.81)
	if t > .31 and hit < .28:
		for j in 3:
			var ion := PackedVector3Array()
			for i in 30:
				var mark := t-.39*(1.-i/29.)
				var split := Vector3.UP.rotated(Vector3.RIGHT,mark*18.)*(j-1)*.119
				ion.append(_path(mark)+split)
			f.ribbon(ion,.18 if j == 1 else .039, BLUE if j == 1 else ION, (1.-smoothstep(.0,.28,hit))*1.26,0.)
	if hit < 0.:
		return
	if stun < 0.:
		var pull := -stun/(SNAP-HIT)
		f.ring(target,2.97*pull,ION,1.7,7,0.,f.view.basis)
		for j in 41:
			var v := f.radial(j+428)
			f.segment(target+v*(pull*3.+.87),target+v*pull*3.,.053,BLUE,1.51)
		f.flare(strike if f.live else target+Vector3.LEFT*1.8,2.74,ION,4.4*(1.-pull))
		return
	f.flash(target+Vector3.UP,BLUE,6.1*exp(-stun*7.),4.8)
	f.ring(f.ground(target),2.51+.18*sin(11.*t),VIOLET,.51*dim,6)
	f.ring(target,4.33*(1.-exp(-stun*6.)),BLUE,.92*exp(-stun*3.),7)
	if dim <= 0.:
		return
	for i in 9:
		_arc(f,i,stun,dim)


func _arc(f: Field, i: int, t: float, power: float) -> void:
	var jump := floori(t*13.+i*.381)
	var root := 71*i+137*jump
	var turn := i*TAU/9.+t*1.16
	var line := PackedVector3Array()
	for j in 33:
		var u := j/32.
		var theta := PI*(u*.91+.046)
		var phi := turn+u*1.18+.22*sin(u*12.+i+t*13.)
		var n := Vector3(-cos(theta),sin(theta)*cos(phi),sin(theta)*sin(phi))
		var p := target+envelope*(n*Vector3(2.62,1.63,1.89))+f.radial(root+j)*.134
		line.append(p)
		if j == 8 or j == 19:
			var foot := p.lerp(target,.61)
			f.ribbon(PackedVector3Array([p,p.lerp(foot,.42)+f.radial(root+j+62)*.31,foot]),.044,VIOLET,.93*power)
		if j == 14 and i%3 == 0:
			f.flare(p,1.1,ION,2.5*power,.43)
	var strength := power*(.4+f.rand01(root))
	f.ribbon(line,.185,VIOLET,strength*.73,.22,.29,.24)
	f.ribbon(line,.042,ION,strength*1.71,.37,.55,.16)
