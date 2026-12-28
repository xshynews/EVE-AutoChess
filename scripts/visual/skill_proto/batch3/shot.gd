extends RefCounted

# Only staging and mesh ownership live here. The controller swaps the entire
# fleet (including attachments) while Field pools the transient light and strips.
const Field := preload("../field.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
var f: Field
var hulls: Array[Node3D] = []
var rest: Array[Vector3] = []
var bounds: Array[AABB] = []
var vertices: Array[PackedVector3Array] = []


func arrange() -> void:
	pass


func draw(_time: float) -> void:
	pass


func parts(model: Node3D) -> Array[Node]:
	if f.live: return f.hull_meshes(model)
	var meshes := model.find_children("*","MeshInstance3D",true,false)
	if model is MeshInstance3D:
		meshes.push_front(model)
	return meshes


func place(id: StringName, center: Vector3, length: float, heading := X) -> void:
	f.ship(id,center,length,heading,hulls.is_empty())
	var model := f.fleet.get_child(-1) as Node3D
	hulls.append(model)
	rest.append(model.position)
	var box := AABB(center,Vector3.ZERO)
	for part: MeshInstance3D in parts(model):
		box = box.merge(f.part_transform(part)*part.get_aabb())
	bounds.append(box)
	vertices.append(PackedVector3Array())


# Pick actual deck positions once at assembly, never during playback.
func deck(index: int, relative: Vector3) -> Vector3:
	if index == 0:
		return f.hardpoint(relative)
	if f.live: return f.combat.contact(index-1,relative)
	if vertices[index].is_empty():
		for part: MeshInstance3D in parts(hulls[index]):
			for i in part.mesh.get_surface_count():
				var points: PackedVector3Array = part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
				vertices[index].append_array(part.global_transform*points)
	var target := bounds[index].get_center()+bounds[index].size*relative*.5
	var best := INF
	var result := target
	for p in vertices[index]:
		var d := p.distance_squared_to(target)
		if d < best:
			best = d
			result = p
	return result


func hulls_clear() -> bool:
	for i in hulls.size():
		if not hulls[i].visible:
			continue
		var a := bounds[i]
		a.position += hulls[i].position-rest[i]
		for j in i:
			var b := bounds[j]
			b.position += hulls[j].position-rest[j]
			if hulls[j].visible and a.intersects(b):
				return false
	return true


func attach(mesh: Mesh, shader: Shader) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = shader
	node.material_override = mat
	f.fleet.add_child(node)
	return node


# Local X runs along the shot. Local Y spans the visible beam width.
func along(a: Vector3, b: Vector3) -> Basis:
	var axis := a.direction_to(b)
	var across := (f.view.origin-a).cross(axis).normalized()
	return Basis(axis,across,axis.cross(across))
