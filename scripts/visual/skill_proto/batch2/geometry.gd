extends RefCounted

# A small immediate-mode triangle writer. Each material gets a single surface
# with UV, linear tint, HDR strength and a shader-specific scalar per vertex.
const Field := preload("../field.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const WHITE := Color.WHITE

var f: Field
var eye: Basis
var models: Array[Node3D] = []
var rest: Array[Vector3] = []
var boxes: Array[AABB] = []
var surfaces := {}
var materials := {}
var mesh: ImmediateMesh
var drawing := false
var _gain_scale := 1.
var time := 0.


func build(stage: Field) -> void:
	f = stage
	arrange()
	eye = f.view.basis


func arrange() -> void:
	pass


func place(id: StringName, center: Vector3, size: float, facing := X) -> void:
	f.ship(id,center,size,facing,models.is_empty())
	var model := f.fleet.get_child(-1) as Node3D
	models.append(model)
	rest.append(model.position)
	var box := AABB(center,Vector3.ZERO)
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		box = box.merge(part.global_transform*part.get_aabb())
	if model is MeshInstance3D:
		box = box.merge(model.global_transform*model.get_aabb())
	boxes.append(box)


func hulls_clear() -> bool:
	for i in models.size():
		var a := boxes[i]
		a.position += models[i].position-rest[i]
		for j in i:
			var b := boxes[j]
			b.position += models[j].position-rest[j]
			if a.intersects(b):
				return false
	return true


func render(t: float) -> void:
	time = t
	eye = f.view.basis
	for surface: ImmediateMesh in surfaces.values():
		surface.clear_surfaces()
	for i in models.size():
		models[i].position = rest[i]
	draw(t)
	finish()


func draw(_t: float) -> void:
	pass


func finish() -> void:
	if drawing:
		mesh.surface_end()
		drawing = false
		mesh = null


func use(shader: Shader, priority := 0) -> void:
	finish()
	# This batch packs intensity into UV2 instead of a material uniform.
	if f.live: _gain_scale = f.combat.accent
	if not surfaces.has(shader):
		var instance := MeshInstance3D.new()
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.mesh = ImmediateMesh.new()
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.render_priority = priority
		instance.material_override = mat
		f.fleet.add_child(instance)
		surfaces[shader] = instance.mesh
		materials[shader] = mat
	materials[shader].set_shader_parameter("clock",time)
	mesh = surfaces[shader]


func vertex(p: Vector3, u: float, v: float, tint: Color, gain: float, param: float) -> void:
	if not drawing:
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		drawing = true
	mesh.surface_set_uv(Vector2(u,v))
	mesh.surface_set_uv2(Vector2(gain*_gain_scale,param))
	mesh.surface_set_color(tint)
	mesh.surface_add_vertex(p)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, gain: float, param := 0., u := 0., v := 1.) -> void:
	vertex(a,u,0.,tint,gain,param)
	vertex(b,u,1.,tint,gain,param)
	vertex(c,v,1.,tint,gain,param)
	vertex(a,u,0.,tint,gain,param)
	vertex(c,v,1.,tint,gain,param)
	vertex(d,v,0.,tint,gain,param)


func panel(p: Vector3, dx: Vector3, dy: Vector3, tint: Color, gain: float, param := 0.) -> void:
	quad(p-dx-dy,p-dx+dy,p+dx+dy,p+dx-dy,tint,gain,param)


func strip(a: Vector3, b: Vector3, wa: float, wb: float, tint: Color, gain: float, param := 0.) -> void:
	var side := (b-a).cross(f.view.origin-a).normalized()
	quad(a-side*wa,a+side*wa,b+side*wb,b-side*wb,tint,gain,param)


func path(points: PackedVector3Array, wa: float, wb: float, tint: Color, gain: float, param := 0.) -> void:
	var n := points.size()-1
	var old := Vector3.ZERO
	for i in points.size():
		var tangent := points[mini(i+1,n)]-points[maxi(i-1,0)]
		var u := float(i)/n
		var side := tangent.cross(f.view.origin-points[i]).normalized()*lerpf(wa,wb,u)
		if i:
			quad(points[i-1]-old,points[i-1]+old,points[i]+side,points[i]-side,tint,gain,param,float(i-1)/n,u)
		old = side


static func r(n: float) -> float:
	return Field.rand01(n)


static func gate(t: float, start: float, full: float, fall: float, stop: float) -> float:
	return Field.window(t,start,full,fall,stop)


# Find a visible attachment on a target using the staged GLB, once at setup.
func contact(i: int, offset: Vector3) -> Vector3:
	if f.live: return f.combat.contact(i,offset)
	var target := f.enemies[i]+offset
	var closest := target
	var best := INF
	var model := models[i+1]
	var parts := model.find_children("*","MeshInstance3D",true,false)
	if model is MeshInstance3D:
		parts.append(model)
	for part: MeshInstance3D in parts:
		for s in part.mesh.get_surface_count():
			var points: PackedVector3Array = part.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for p in part.global_transform*points:
				var d := p.distance_squared_to(target)
				if d < best:
					best = d
					closest = p
	return closest
