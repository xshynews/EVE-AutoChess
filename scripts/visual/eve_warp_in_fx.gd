extends Node3D
class_name EveWarpInFx

## A presentation layer over a ship already placed at its destination.
const DURATION := 0.35
const EXIT_TIME := 0.16
const WARP := preload("res://scripts/visual/warp_in.gdshader")
const ACTIVE := &"_eve_warp_in"

var _ship: EveShipVisual
var _axis: Vector3
var _age := 0.0
var _streak: MeshInstance3D
var _exit: MeshInstance3D
var _transparency := {}


static func play(parent_node: Node, ship_visual: EveShipVisual, team: int) -> EveWarpInFx:
	if not is_instance_valid(parent_node) or not parent_node.is_inside_tree() \
			or not is_instance_valid(ship_visual) or ship_visual.is_queued_for_deletion() \
			or not ship_visual.is_inside_tree() or not is_instance_valid(ship_visual.hull_root) \
			or not ship_visual.hull_root.is_inside_tree():
		return null
	if ship_visual.has_meta(ACTIVE):
		return ship_visual.get_meta(ACTIVE)
	var fx := new() as EveWarpInFx
	fx.name = "WarpIn"
	fx._ship = ship_visual
	fx._axis = Vector3(0.0, -0.12, -1.0 if team == 0 else 1.0).normalized()
	ship_visual.set_meta(ACTIVE, fx)
	parent_node.add_child(fx)
	fx._streak = fx._quad("Tunnel", false)
	fx._exit = fx._quad("Ripple", true)
	# Only the render instances fade. Leave fit, picking, hit overlays, shield
	# patches, team markers and the simulator's position completely untouched.
	for surface in ship_visual._fx_surfaces:
		var mesh = surface.node
		if not is_instance_valid(mesh) or not mesh.is_inside_tree() or mesh.mesh == null:
			continue
		fx._transparency[mesh] = mesh.transparency
	fx._process(0.0)
	return fx


func _quad(label: String, ripple: bool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = WARP
	mat.set_shader_parameter("ripple", ripple)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION or not is_instance_valid(_ship) or _ship.is_queued_for_deletion() \
			or not _ship.is_inside_tree() or not _ship.is_visible_in_tree():
		finish()
		return
	# Sample after snap_facing and throughout a drag or board-to-combat resize.
	global_position = _ship.fx_center_world()
	var span := clampf(_ship.fx_hull_span(), 1.2, 6.5)
	var camera := get_viewport().get_camera_3d()
	var eye := global_position.direction_to(camera.global_position) if camera else Vector3.UP
	var side := eye.cross(_axis)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var t := clampf(_age / EXIT_TIME, 0.0, 1.0)
	var tip := global_position - _axis * (span * 3.6 * (1.0 - t) * (1.0 - t))
	var tail := span * lerpf(3.8, 0.1, smoothstep(0.09, 0.29, _age))
	_streak.global_transform = Transform3D(Basis(_axis * tail, side * span * 0.62,
			_axis.cross(side)), tip - _axis * (tail * 0.5))
	_exit.global_transform = Transform3D(Basis(side.cross(eye), side, eye) * (span * 1.52), tip)
	_exit.material_override.set_shader_parameter("foreshortening", maxf(0.31, absf(eye.dot(_axis))))
	_exit.material_override.set_shader_parameter("age", _age)
	_streak.material_override.set_shader_parameter("age", _age)
	var reveal := smoothstep(0.105, 0.18, _age)
	for mesh in _transparency:
		if is_instance_valid(mesh):
			mesh.transparency = lerpf(1.0, _transparency[mesh], reveal)


func finish() -> void:
	_restore()
	hide()
	queue_free()


func _exit_tree() -> void:
	_restore()


func _restore() -> void:
	if is_instance_valid(_ship):
		_ship.remove_meta(ACTIVE)
	for mesh in _transparency:
		if is_instance_valid(mesh):
			mesh.transparency = _transparency[mesh]
	_transparency.clear()
	_ship = null
