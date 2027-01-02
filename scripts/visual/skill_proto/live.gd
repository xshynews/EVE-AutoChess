extends RefCounted

## One binding per cast. The prototype owns its normal draw passes and pools.
## Only the simulator advances the clock. Never animate an arena node directly.
const METRES := EveShipVisual.METERS_PER_UNIT
const CELL := EveShipDatabase.CELL_METERS / METRES

var stage
var first: Dictionary
var key: String
var visuals: Dictionary
var source: EveShipVisual
var ids: Array
var shots := {}
var _salvo_offset := 0.
var movement := {}
var burns := {}
var ignited := false
var stunned := {}
var links := []
var ended := INF
var age := 0.
var length: float
var extra_fire_time := 0.
var unit := 1.
var _last := {}
var _parts := {}
var _points: Dictionary[int, PackedVector3Array] = {}
var _frame_points: Dictionary[int, Vector3] = {}
var _sampling := false
var _inverse: Transform3D
var _uniform_frame: Transform3D
var _uniform_frame_set := false
var salvo_jets: Array[MeshInstance3D] = []
var salvo_focus := -INF
var salvo_compensation := false
var suppress_spikes := false
var grades_layers := false
static var _local_vertices: Dictionary[int, PackedVector3Array] = {}
static var _local_corners: Dictionary[int, PackedVector3Array] = {}
static var _shared_quad: QuadMesh
static var _shared_ball: SphereMesh
static var _shared_tube: CylinderMesh
var _block_min := PackedVector3Array()
var _block_max := PackedVector3Array()
var _block_start := PackedInt32Array()
const BLOCK_SIZE := 64
var _frame_radii: Dictionary[int, Vector3] = {}
var _contacts := {}
var _anchors := {}
var armor_materials: Array[ShaderMaterial] = []
var _layers: Array[Dictionary] = []
var _uniforms: Array[ShaderMaterial] = []
var _gains: Dictionary[ShaderMaterial, float] = {}
var accent := 1.
var _active_id: int
var _next_slot := 0


func setup(field, e: Dictionary, nodes: Dictionary, camera: Camera3D, index: int) -> void:
	stage = field
	first = e
	key = e.ship
	visuals = nodes
	source = nodes[e.source_id]
	accent = SIGNATURE_OPACITY if source.ship.cost == 5 else ROUTINE_OPACITY
	ids = e.targets.duplicate()
	length = field.LENGTHS[index]
	_last[e.target_id] = e.to / METRES
	match key:
		"myrmidon": ids.erase(e.source_id)
		"algos":
			# Lv.40 can supply multiple repair recipients. Reserve the last slot for fire.
			ids.append(_nearest(false, e.to / METRES))
		"moa": ids.append(_nearest(true, e.to / METRES))
		"burst": ids.push_front(_lowest_shield())
		"abaddon", "incursus": _path_targets()
		"omen", "harbinger", "slasher", "brutix", "talwar":
			var center: Vector3 = e.to / METRES if key == "brutix" else e.from / METRES
			for node: EveShipVisual in nodes.values():
				if not node.ship.alive or node.ship.team == source.ship.team or node.ship.id in ids:
					continue
				var delta := node.fx_center_world() - center
				if (key == "talwar" and delta.dot(source.ship.body.aim_dir) > 0.) or delta.length() <= CELL:
					ids.append(node.ship.id)
	field.build_live(camera)
	share_geometry(field)
	field.select_skill(index)
	if key in ["typhoon","raven","dominix","augoror","omen","osprey","scorpion","talwar","myrmidon","maller","hurricane","slasher","exequror","vexor"]:
		field.enemies.resize(ids.size())
	_points.clear()
	_block_min.clear()
	_block_max.clear()
	_block_start.clear()
	_sync()


static func share_geometry(field: Node3D) -> void:
	# Field configures the same primitives for every live cast. Only share
	# their geometry, never the strip mesh, layer pools or shader uniforms.
	if not _shared_quad:
		_shared_quad = field._quad
		_shared_ball = field._ball
		_shared_tube = field._tube
	else:
		field._quad = _shared_quad
		field._ball = _shared_ball
		field._tube = _shared_tube


func _nearest(friendly: bool, point: Vector3) -> int:
	var best := INF
	var choice: int = first.target_id if friendly else -1
	for node: EveShipVisual in visuals.values():
		if not is_instance_valid(node) or not node.is_inside_tree() or not node.ship: continue
		if not node.ship.alive or (node.ship.team == source.ship.team) != friendly:
			continue
		var dist := node.fx_center_world().distance_squared_to(point)
		if dist < best:
			choice = node.ship.id
			best = dist
	return choice


func _lowest_shield() -> int:
	var choice := source
	for node: EveShipVisual in visuals.values():
		if node.ship.alive and node.ship.team == source.ship.team and node.ship.hp.shield < choice.ship.hp.shield:
			choice = node
	return choice.ship.id


func _path_targets() -> void:
	var a: Vector3 = first.from / METRES
	var b: Vector3 = first.to / METRES
	if key == "incursus": b = a + a.direction_to(b) * CELL * 2.
	for node: EveShipVisual in visuals.values():
		if node.ship.team == source.ship.team or not node.ship.alive or node.ship.id in ids:
			continue
		var p := node.fx_center_world()
		if p.distance_to(Geometry3D.get_closest_point_to_segment(p,a,b)) <= CELL*.5:
			ids.append(node.ship.id)


func accept(e: Dictionary) -> void:
	_last[e.target_id] = e.to / METRES
	match e.kind:
		"end": ended = e.elapsed
		"move": movement = e
		"field": ignited = true
		"burn": burns[e.target_id] = e.elapsed
		"barrier":
			if key == "myrmidon" and e.target_id != first.source_id and e.target_id not in ids:
				ids.append(e.target_id)
				stage.enemies.append(point(e.target_id))
		"status":
			if e.effect == "stun": stunned[e.target_id] = e.elapsed
		"link":
			if links.is_empty() or links[0].time != e.time: links.clear()
			links.append(e)
			ids = links.map(func(item): return item.target_id)
			if key == "exequror": stage.enemies.resize(ids.size())
		"repair":
			match key:
				"burst", "bantam": ids[0] = e.target_id
				"moa": ids[1] = e.target_id
		"block":
			if key == "tristan": ids[0] = e.target_id
		"shot":
			if key == "maelstrom":
				# Reuse one volley of slots. The simulator's events are read-only.
				var slot := posmod(e.index, maxi(1, first.count))
				if e.index == 0: ids.clear()
				while slot >= ids.size(): ids.append(e.target_id)
				ids[slot] = e.target_id
				var strike := e.duplicate()
				strike.index = slot
				strike.elapsed -= _salvo_offset
				shots[slot] = strike
				return
			shots[e.index] = e
			match key:
				"vexor": ids[e.drone] = e.target_id
				"algos": ids[ids.size() - 1] = e.target_id
				"thorax", "inquisitor", "punisher": ids[0] = e.target_id
				"ferox":
					if e.index == 0: ids.clear()
					ids.append(e.target_id)


func _world(id: int) -> Vector3:
	var node: EveShipVisual = visuals.get(id)
	if is_instance_valid(node) and node.is_inside_tree():
		_last[id] = node.fx_center_world()
		return _last[id]
	return _last[id] if _last.has(id) else first.to / METRES


func point(id: int) -> Vector3:
	if not _sampling: return stage.to_local(_world(id))
	if not _frame_points.has(id):
		_frame_points[id] = _inverse * _world(id)
	return _frame_points[id]


func target(i := 0) -> Vector3:
	return point(_id(i))


func is_active(id: int) -> bool:
	var node: EveShipVisual = visuals.get(id)
	return is_instance_valid(node) and node.is_inside_tree() and node.ship != null and node.ship.alive


func _id(i: int) -> int:
	return ids[posmod(i,ids.size())] if not ids.is_empty() else first.source_id


func shot(i: int) -> Vector3:
	return point(shots[i].target_id) if shots.has(i) else target(i)


func origin() -> Vector3:
	return stage.to_local(movement.get("to",first.from) / METRES)


func destination() -> Vector3:
	if not movement.is_empty():
		if age >= movement.elapsed + movement.duration:
			return point(movement.target_id)
		return stage.to_local(movement.destination / METRES)
	return target()


func cell() -> float:
	return CELL / unit


func receiver(slot: int) -> int:
	if (key == "raven" or key == "rokh") and shots.has(slot):
		return shots[slot].target_id
	return _id(slot)


func facing(id: int) -> Basis:
	var node: EveShipVisual = visuals.get(id)
	if not is_instance_valid(node) or not node.is_inside_tree() or not is_instance_valid(stage) or not stage.is_inside_tree(): return Basis.IDENTITY
	return stage.global_basis.orthonormalized().inverse()*node.fx_basis_world()


func radii(id: int) -> Vector3:
	if _frame_radii.has(id):
		return _frame_radii[id]
	var node: EveShipVisual = visuals.get(id)
	if not is_instance_valid(node) or not node.is_inside_tree(): return Vector3.ONE
	var basis := node.fx_basis_world()
	var size := Vector3(node.fx_transverse_extent(basis.x),node.fx_transverse_extent(basis.y),
			node.fx_transverse_extent(basis.z))/unit + Vector3(.42,.61,.47)
	_frame_radii[id] = size
	return size


func shot_frame(slot := 0) -> Basis:
	var axis: Vector3 = stage.muzzle.direction_to(target(slot))
	if axis.is_zero_approx(): return Basis.IDENTITY
	var up := Vector3.UP if absf(axis.y)<.99 else Vector3.BACK
	return Basis(axis,up,axis.cross(up)).orthonormalized()


func _frame() -> void:
	var basis := source.fx_basis_world()
	var center := source.fx_center_world()
	# Keep the authored origin for travel trails. The end comes from the move event.
	if not movement.is_empty() and movement.target_id == first.source_id:
		center = movement.to / METRES
	var pose := Transform3D(basis.scaled(Vector3.ONE*unit),center-basis*stage.caster*unit)
	if stage.global_transform != pose:
		stage.global_transform = pose
	stage.update_view()


func _sync() -> void:
	_frame_radii.clear()
	_frame_points.clear()
	_frame()
	_inverse = stage.global_transform.affine_inverse()
	var primary := _id(0)
	var dest := _world(primary)
	if _sampling: _frame_points[primary] = _inverse*dest
	stage.muzzle = _inverse*source.fx_mount_world(dest)
	for i in stage.enemies.size():
		stage.enemies[i] = target(i)
	if not _uniforms.is_empty() and (not _uniform_frame_set or _uniform_frame != _inverse):
		_uniform_frame = _inverse
		_uniform_frame_set = true
		for mat in _uniforms:
			mat.set_shader_parameter(&"field_from_world",_inverse)
	for layer in _layers:
		var id: int = first.source_id if layer.slot == -1 else _id(layer.slot)
		if id != layer.id:
			_fill_layer(layer,id)
		if layer.mat in armor_materials:
			layer.mat.set_shader_parameter("center",point(id))
		for pair in layer.parts:
			if not is_instance_valid(pair[0]) or not pair[0].is_inside_tree():
				layer.id = -1
				continue
			var mesh: MeshInstance3D = pair[0]
			if not valid_part(pair[1]):
				mesh.hide()
				_parts.erase(id)
				layer.id = -1
				continue
			var part: MeshInstance3D = pair[1]
			var shown := part.is_visible_in_tree()
			if mesh.visible != shown: mesh.visible = shown
			if shown and mesh.global_transform != part.global_transform:
				mesh.global_transform = part.global_transform


## Classify individual draw passes, never a whole cast by its duration.
## These materials carry sustained fields. A detonation, projectile or
## single-hull shield in the same cast keeps its own accent.
const FILMS := [
	preload("batch3/myrmidon_bulkhead.gdshader"),
	preload("batch2/scorpion_jet.gdshader"),
	preload("raven_crust.gdshader"),
	preload("raven_ash.gdshader"),
	preload("vortex.gdshader"),
	preload("gravity_lens.gdshader"),
]
const SOLAR := preload("batch4/omen.gdshader")
const SIGIL := preload("sigil.gdshader")
const FILM_OPACITY := .26
const ROUTINE_OPACITY := .48
const SIGNATURE_OPACITY := .80


func _opacity(mesh: GeometryInstance3D, mat: ShaderMaterial) -> float:
	if mat.shader in FILMS:
		return FILM_OPACITY
	# Pooled shaders also draw small locks and short shock fronts.
	# Only the persistent, cell-sized ground passes use the film tier.
	if mesh.global_basis.x.length() >= CELL:
		if mat.shader == SIGIL or mat.shader == SOLAR:
			return FILM_OPACITY
		if key == "raven" and mat.shader == stage.RING and mat.get_shader_parameter("style") == stage.PERIMETER:
			return FILM_OPACITY
	return accent


func _grade_fx(node: Node) -> void:
	if node is Node3D and not node.visible: return
	if node is GeometryInstance3D:
		# Custom additive passes write their own ALPHA. Scale their authored
		# radiance directly, once even for skins shared by multiple hull parts.
		var mat := node.material_override as ShaderMaterial
		if mat and not _gains.has(mat):
			var gain = mat.get_shader_parameter("gain")
			if gain is float:
				_gains[mat] = gain
				mat.set_shader_parameter("gain", gain * _opacity(node, mat))
	for i in node.get_child_count():
		_grade_fx(node.get_child(i))


# The start event gives the first volley duration even for permanent casts.
# Repeat only the steady section, then resume the authored decay on "end".
func _channel_sample(start: float, finish: float) -> float:
	if age < finish or ended <= finish: return age
	if is_inf(ended) or age < ended:
		return start + fposmod(age - finish, finish - start)
	return finish + (age - ended)


func draw_at(now: float) -> bool:
	age = maxf(0.,now-first.time)
	if not is_instance_valid(stage) or not stage.is_inside_tree(): return false
	if not is_instance_valid(source) or not source.is_inside_tree() or not source.ship or not source.ship.alive:
		return false
	if age >= ended and (ended < first.duration-.06 or key in ["inquisitor","raven","tristan","stabber"]):
		return false
	var sample := age
	var stop := length
	# The preview condenses long channels. Keep the release, then play the
	# original sustain and decay against the duration of this activation.
	match key:
		"maelstrom":
			var volley: float = first.duration
			length = volley + 1.54
			stop = length
			sample = _channel_sample(1., volley) if volley > 1. else age
			# The renderer subtracts shot times from the looped clock. Move both
			# together so shells in flight keep their exact impact time.
			var offset := age - sample
			if not is_equal_approx(offset, _salvo_offset):
				for strike: Dictionary in shots.values():
					strike.elapsed += _salvo_offset - offset
				_salvo_offset = offset
		"talwar":
			sample = _channel_sample(1.21, 3.37) # Six wall pulses.
		"tempest":
			sample = _channel_sample(.4, 2.6) # One 2.2 s salvo.
		"raven":
			if ignited: stop = ended
		"thorax":
			# Repeat a steady portion of the authored five-second burst (16 Hz).
			# Keep the original warmup and impact tail even after multiple kills.
			if age >= 5.0 and extra_fire_time > 0.:
				if age < 5.0 + extra_fire_time:
					sample = 3.0 + fposmod(age - 5.0, 2.0)
				else:
					sample = age - extra_fire_time
		"rokh":
			stop = first.duration+.6
		"exequror", "augoror", "hyperion", "rupture":
			var sustain := 5. if key == "exequror" else float(first.duration)
			if key == "exequror" and not burns.is_empty(): stop += first.duration-sustain
			if age > 1. and sustain > 1.:
				var channel_age := _channel_sample(lerpf(1., sustain, .7), sustain) if key == "augoror" else age
				sample = 1.+(minf(channel_age,sustain)-1.)*(length-2.)/(sustain-1.)+maxf(0.,channel_age-sustain)
		"inquisitor":
			if is_inf(ended) and age >= 6.: sample = 3.+fposmod(age-3.,3.)
		"punisher":
			if first.count > 8 and age >= 2.285: sample -= 2.285
	if sample >= stop:
		return false
	# Restore the authored sample before the next draw. Some passes hold
	# their value for several frames and pooled meshes can switch roles.
	if not grades_layers:
		for mat in _gains:
			mat.set_shader_parameter(&"gain", _gains[mat])
	_gains.clear()
	# Only cache within this sample. Events and camera queries outside
	# draw_at() must observe the current, potentially interpolated pose.
	_sampling = true
	_sync()
	stage.t = sample
	stage.advance(0.)
	_sampling = false
	# Batch 2 Hyperion writes its accent into UV2 in geometry.gd. None
	# of its four passes has a gain uniform to restore or scale.
	if not grades_layers and key != "hyperion":
		_grade_fx(stage)
	return true


## Pose-only anchors absorb preview recoil, visibility and staging. Real mesh
## buffers are read only for hull sampling, additive skins and phase echoes.
func bind_ship(id: StringName, center: Vector3, size: float, active: bool) -> void:
	var caster: bool = active and id == StringName(key)
	var slot := -1 if caster else _next_slot
	if not caster:
		_next_slot += 1
		stage.enemies.append(target(slot))
	var marker := Node3D.new()
	marker.position = center
	stage.fleet.add_child(marker)
	_anchors[marker] = slot
	if not active: return
	_active_id = first.source_id if caster else _id(slot)
	if caster:
		var basis := source.fx_basis_world()
		var span := Vector3(source.fx_transverse_extent(basis.x),source.fx_transverse_extent(basis.y),
				source.fx_transverse_extent(basis.z))
		unit = maxf(.001,2.*span[span.max_axis_index()]/size)
		stage.extent = span/unit
		stage.caster = center
		_sync()
		if key in ["hyperion","rupture"]:
			stage.hull_points = _vertices(_active_id)


func parts(marker: Node3D, victim := -1) -> Array:
	if victim >= 0: return _meshes(victim)
	var slot: int = _anchors[marker]
	return _meshes(first.source_id if slot < 0 else _id(slot))


static func valid_part(part: Variant) -> bool:
	return is_instance_valid(part) and part is MeshInstance3D and part.is_inside_tree() and part.mesh != null


func _meshes(id: int) -> Array:
	if not is_active(id):
		_parts.erase(id)
		return []
	if not _parts.has(id):
		_parts[id] = _model_parts(visuals.get(id)).filter(valid_part)
	return _parts[id]


static func _model_parts(node: EveShipVisual) -> Array:
	if not is_instance_valid(node) or not is_instance_valid(node.model_root): return []
	var meshes := node.model_root.find_children("*","MeshInstance3D",true,false)
	if node.model_root is MeshInstance3D: meshes.push_front(node.model_root)
	return meshes


static func prewarm_hull(node: EveShipVisual) -> void:
	# Prime the heavy samplers only when their real hull is staged.
	match String(node.ship.ship_key):
		"scythe", "dominix", "hyperion", "typhoon", "raven", "apocalypse", \
				"tempest", "maelstrom", "megathron", "rokh":
			for part: MeshInstance3D in _model_parts(node):
				if part.mesh: _mesh_vertices(part.mesh)


static func _invalidate_vertices(mesh_id: int) -> void:
	_local_vertices.erase(mesh_id)
	_local_corners.erase(mesh_id)


static func _mesh_vertices(mesh: Mesh) -> PackedVector3Array:
	var mesh_id := mesh.get_instance_id()
	if _local_vertices.has(mesh_id):
		return _local_vertices[mesh_id]
	# Instance IDs do not retain unloaded hulls. Prune only on misses and
	# invalidate in-place edits even when the mesh keeps the same RID.
	for old_id in _local_vertices.keys():
		if not is_instance_id_valid(old_id):
			_invalidate_vertices(old_id)
	var local := PackedVector3Array()
	for surface in mesh.get_surface_count():
		var vertices: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		local.append_array(vertices)
	_local_vertices[mesh_id] = local
	# Cache all eight corners, not a transformed center/size estimate.
	# Multiplying corners and vertices by the same Transform3D keeps the
	# bounds conservative even under nonuniform scale and float rounding.
	var corners := PackedVector3Array()
	for start in range(0,local.size(),BLOCK_SIZE):
		var low := local[start]
		var high := low
		for j in range(start+1,mini(start+BLOCK_SIZE,local.size())):
			low = low.min(local[j])
			high = high.max(local[j])
		for mask in 8:
			corners.append(Vector3(high.x if mask & 1 else low.x,
					high.y if mask & 2 else low.y, high.z if mask & 4 else low.z))
	_local_corners[mesh_id] = corners
	mesh.changed.connect(_invalidate_vertices.bind(mesh_id), Object.CONNECT_ONE_SHOT)
	return local


func _vertices(id: int) -> PackedVector3Array:
	if not _points.has(id):
		var points := PackedVector3Array()
		var inverse: Transform3D = stage.global_transform.affine_inverse()
		for part in _meshes(id):
			if not valid_part(part):
				_parts.erase(id)
				continue
			var tr: Transform3D = inverse*part.global_transform
			var local := _mesh_vertices(part.mesh)
			var corners: PackedVector3Array = tr*_local_corners[part.mesh.get_instance_id()]
			for start in range(0,corners.size(),8):
				var low := corners[start]
				var high := low
				for j in range(start+1,start+8):
					low = low.min(corners[j])
					high = high.max(corners[j])
				_block_start.append(points.size()+(start >> 3)*BLOCK_SIZE)
				_block_min.append(low)
				_block_max.append(high)
			points.append_array(tr*local)
		_block_start.append(points.size())
		_points[id] = points
	return _points[id]


func hardpoint(relative: Vector3) -> Vector3:
	if _active_id != first.source_id:
		return contact(0,relative)
	var probe: Vector3 = stage.caster+relative*stage.extent
	var closest: Vector3 = stage.muzzle
	var best := INF
	var points := _vertices(_active_id)
	# Reject blocks in original surface order, including a short block
	# at the end of each part. Equal distances keep the first vertex.
	for block in _block_min.size():
		var nearest := probe.clamp(_block_min[block],_block_max[block])
		if nearest.distance_squared_to(probe) >= best: continue
		for j in range(_block_start[block],_block_start[block+1]):
			var distance := points[j].distance_squared_to(probe)
			if distance < best:
				best = distance
				closest = points[j]
	return closest


## Sample the actual receiver once per socket. Cache in hull coordinates so
## moving and banking targets do not leave a hit suspended in space.
func contact(slot: int, relative := Vector3.ZERO) -> Vector3:
	var id := _id(slot)
	var node: EveShipVisual = visuals.get(id)
	if not is_instance_valid(stage) or not stage.is_inside_tree(): return Vector3.ZERO
	if not is_instance_valid(node) or not node.is_inside_tree() or not is_instance_valid(source) or not source.is_inside_tree(): return point(id)
	if not _contacts.has(id): _contacts[id] = {}
	var sites: Dictionary = _contacts[id]
	if not sites.has(relative):
		var center := node.fx_center_world()
		var dir := source.fx_center_world()-center
		if dir.is_zero_approx(): dir = node.fx_basis_world().y*node.fx_hull_span()
		var patch := Vector2(relative.z+relative.x*.36,relative.y)
		var hit := node.fx_contact_world(center+dir,false,patch)
		sites[relative] = node.hull_root.to_local(hit)
	var world := node.hull_root.to_global(sites[relative])
	return _inverse*world if _sampling else stage.to_local(world)


func track_material(mat: ShaderMaterial) -> void:
	if mat not in _uniforms:
		_uniforms.append(mat)
		mat.set_shader_parameter("field_from_world",stage.global_transform.affine_inverse())


func skin(marker: Node3D, mat: ShaderMaterial) -> void:
	track_material(mat)
	var layer := {"slot":_anchors[marker],"mat":mat,"id":-1,"parts":[]}
	_layers.append(layer)
	_fill_layer(layer,first.source_id if layer.slot == -1 else _id(layer.slot))


func armor(slot: int, mat: ShaderMaterial) -> void:
	armor_materials.append(mat)
	track_material(mat)
	var id := int(first.source_id) if slot < 0 else _id(slot)
	mat.set_shader_parameter("span",stage.extent*2. if slot < 0 else radii(id)*2.)
	var layer := {"slot":slot,"mat":mat,"id":id,"parts":[]}
	_layers.append(layer)
	_fill_layer(layer,id)


func _fill_layer(layer: Dictionary, id: int) -> void:
	for pair in layer.parts:
		if is_instance_valid(pair[0]): pair[0].queue_free()
	layer.parts.clear()
	layer.id = id
	for part in _meshes(id):
		if not valid_part(part):
			_parts.erase(id)
			continue
		var mesh := MeshInstance3D.new()
		mesh.mesh = part.mesh
		mesh.material_override = layer.mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stage.add_child(mesh)
		mesh.global_transform = part.global_transform
		layer.parts.append([mesh,part])
