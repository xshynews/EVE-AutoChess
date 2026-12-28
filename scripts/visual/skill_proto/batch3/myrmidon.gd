extends "shot.gd"

const PANE := preload("myrmidon_bulkhead.gdshader")
const PLATE := preload("myrmidon_armor.gdshader")
const JADE := Color("4fffc9")
const BASE := Vector3(0,-1.16,0)
const SIZE := Vector3(5.,4.18,5.)
var panels: MeshInstance3D
var plated: Array[MeshInstance3D] = []


# Dual of a subdivided icosahedron. Adjacent cells share one spherical
# triangle center at every corner, including the twelve pentagonal keystones.
func _split(a: Vector3,b: Vector3,c: Vector3,depth: int,cells: Dictionary) -> void:
	if depth > 0:
		var d := (a+b).normalized()
		var e := (b+c).normalized()
		var g := (a+c).normalized()
		_split(a,d,g,depth-1,cells)
		_split(b,e,d,depth-1,cells)
		_split(c,g,e,depth-1,cells)
		_split(d,e,g,depth-1,cells)
	else:
		var center := (a+b+c).normalized()
		for p: Vector3 in [a,b,c]:
			cells.get_or_add(p,[]).append(center)


func _geodesic() -> ArrayMesh:
	var corners: Array[Vector3] = []
	for a in [-1.,1.]:
		for b in [-1.,1.]:
			var phi: float = b*(1.+sqrt(5.))*.5
			corners.append(Vector3(a,phi,0).normalized())
			corners.append(Vector3(0,a,phi).normalized())
			corners.append(Vector3(phi,0,a).normalized())
	var cells := {}
	for i in corners.size():
		for j in i:
			for k in j:
				var a := corners[i]
				var b := corners[j]
				var c := corners[k]
				if minf(a.dot(b),minf(b.dot(c),c.dot(a))) > .4:
					_split(a,b,c,2,cells)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis: Vector3 in cells:
		if axis.y < -.18:
			continue
		var ring: Array = cells[axis]
		var right := axis.cross(Vector3(1,.3,.2)).normalized()
		var up := axis.cross(right)
		ring.sort_custom(func(a: Vector3,b: Vector3):
			return atan2(a.dot(up),a.dot(right)) < atan2(b.dot(up),b.dot(right)))
		var delay := f.rand01(81.*axis.z+axis.x)*.13
		for i in ring.size():
			st.set_normal(axis)
			st.set_uv2(Vector2(axis.y,delay))
			st.set_uv(Vector2(0,0))
			st.add_vertex(axis)
			st.set_uv(Vector2(-1,1))
			st.add_vertex(ring[i])
			st.set_uv(Vector2(1,1))
			st.add_vertex(ring[(i+1)%ring.size()])
	return st.commit()


func arrange() -> void:
	place("myrmidon",Y*.37,2.89)
	place("vexor",Vector3(-2.57,.06,.83),1.99)
	place("thorax",Vector3(2.48,0,.93),2.24)
	place("tristan",Vector3(2.07,.02,-2.03),1.77)
	f.frame_camera(-Y*.22,13.96,-11.,24.)
	panels = attach(_geodesic(),PANE)
	panels.position = BASE
	panels.scale = SIZE
	if f.live:
		panels.scale *= f.combat.cell()/f.CELL
		return
	for i in hulls.size():
		for part: MeshInstance3D in parts(hulls[i]):
			var armor := attach(part.mesh,PLATE)
			armor.transform = f.part_transform(part)
			armor.material_override.set_shader_parameter("center",bounds[i].get_center())
			armor.material_override.set_shader_parameter("span",bounds[i].size)
			armor.material_override.set_shader_parameter("delay",.26+i*.23)
			plated.append(armor)


func draw(t: float) -> void:
	if f.live:
		# The arena can grant plates to allies entering an active field.
		while f.combat.armor_materials.size() <= f.combat.ids.size():
			var i := f.combat.armor_materials.size()
			var plate := ShaderMaterial.new()
			plate.shader = PLATE
			plate.set_shader_parameter("delay",maxf(.26+i*.23,t))
			f.combat.armor(i-1,plate)
		for mat in f.combat.armor_materials:
			mat.set_shader_parameter("clock",t)
			mat.set_shader_parameter("gain",f.window(t,.08,.39,5.12,5.72))
	var life := f.window(t,.08,.39,5.12,5.72)
	panels.material_override.set_shader_parameter("clock",t)
	panels.material_override.set_shader_parameter("gain",life)
	for armor in plated:
		armor.material_override.set_shader_parameter("clock",t)
		armor.material_override.set_shader_parameter("gain",life)
	var seed_light := f.window(t,0.,.35,.42,1.51)
	f.flare(f.caster+Y*.65,2.38,JADE,seed_light*1.93)
	f.flash(f.caster+Z*.65,JADE,seed_light*2.61,3.)
	for k in f.enemies.size():
		var u := smoothstep(.24+.22*k,.61+.22*k,t)
		if u > 0. and u < 1.:
			var p := f.caster.lerp(f.enemies[k],u)+Y*.84*sin(PI*u)
			f.flare(p,.81,JADE,1.4)
			f.segment(p-(f.enemies[k]-f.caster)*.42,p,.09,JADE,1.3)
	for i in 74:
		var a := i*TAU/74.
		var u := fposmod(t*.32+f.rand01(i),1.)
		var p := BASE+Vector3(cos(a)*panels.scale.x*.986,1.18*u,sin(a)*panels.scale.z*.986)
		f.segment(p-Y*.17,p,.029,JADE,life*sin(u*PI)*1.24)
	# Interference hits the surface at a grazing angle and skates away.
	var strike := Vector4(0.,1.,0.,-2.)
	for i in 4:
		var age := t-1.27-i*.92
		if age < -.31 or age > 1.2:
			continue
		var axis := Vector3(1. if i%2 == 1 else -1.,.81,.29+.53*f.rand01(i)).normalized()
		var normal := (axis/panels.scale).normalized()
		var point := BASE+axis*panels.scale
		var incoming := (-normal-Y*1.37+Z*.34).normalized()
		var v := incoming if age < 0. else incoming.bounce(normal)
		var head := point+v*age*8.2
		var strength := f.window(age,-.31,-.16,.05,.64)
		for j in 7:
			var tail := head-v*(1.02+.74*f.rand01(j))
			var shift := f.radial(j)*.15
			f.segment(tail+shift,head+shift,.043,Color("ae89ff"),1.48*strength)
		if age >= 0.:
			strike = Vector4(axis.x,axis.y,axis.z,t-age)
		f.flare(point,1.9,Color("a3ffef"),f.window(age,-.04,.03,.09,.51)*2.)
		f.burst(point,age*1.32,JADE,49,1.6,i,normal*.52)
	panels.material_override.set_shader_parameter("strike",strike)
