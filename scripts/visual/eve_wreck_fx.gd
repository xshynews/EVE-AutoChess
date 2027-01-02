extends Node3D
class_name EveWreckFx

## Driven by the BattleFX clock, including pause, fast-forward and clear().
const DURATION := 3.5
const DELAY := 0.76 # Cross over under the existing reactor fireball.
const EMBER := preload("res://scripts/visual/wreck_ember.gdshader")
const SPARK_COUNT := 9

var _origin: Vector3
var _drift: Vector3
var _attitude: Basis
var _spin: Vector3
var _materials: Array[ShaderMaterial] = []


func configure(visual: EveShipVisual, drift: Vector3, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 17
	var span := maxf(visual.fx_hull_span(), 0.1)
	_attitude = visual.fx_basis_world()
	_origin = visual.fx_center_world() - _attitude.x * span * 0.085
	_drift = drift - _attitude.y * 0.045
	_spin = Vector3(rng.randf_range(-0.6, 0.6), 0.43, -0.67).normalized()
	var inverse := Transform3D(_attitude, _origin).affine_inverse()
	var pattern := rng.randf_range(0.0, 50.0)
	# Reuse immutable hull geometry only. No shield pool, engine nodes, scripts,
	# collision, team ring or references to the original visual survive here.
	for surface in visual._fx_surfaces:
		var source: MeshInstance3D = surface.node
		if not is_instance_valid(source) or not source.is_inside_tree() or source.mesh == null:
			continue
		var part := MeshInstance3D.new()
		part.mesh = source.mesh
		part.transform = inverse * source.global_transform
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in part.mesh.get_surface_count():
			var mat := _material()
			mat.set_shader_parameter("death_seed", pattern)
			mat.set_shader_parameter("mesh_to_hull", part.transform.scaled(Vector3.ONE / span))
			# Keep the panel relief beneath the soot, without the live paint or lights.
			var original := source.get_active_material(i) as ShaderMaterial
			if original:
				mat.set_shader_parameter("normal_tex", original.get_shader_parameter("normal_tex"))
				mat.set_shader_parameter("albedo_tex", original.get_shader_parameter("albedo_tex"))
			part.set_surface_override_material(i, mat)
		add_child(part)
	_sparks(span, rng)
	advance(0.0)


func _material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = EMBER
	_materials.append(mat)
	return mat


func _sparks(span: float, rng: RandomNumberGenerator) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = QuadMesh.new()
	batch.instance_count = SPARK_COUNT
	batch.custom_aabb = AABB(-Vector3.ONE * span, Vector3.ONE * span * 2.0)
	for i in SPARK_COUNT:
		var direction := Vector3(rng.randf_range(0.1, 1.0), rng.randf_range(-1.0, 1.0),
				rng.randf_range(-1.0, 1.0)).normalized()
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3.RIGHT * span * 0.16))
		batch.set_instance_custom_data(i, Color(direction.x, direction.y, direction.z, rng.randf()))
	var sparks := MultiMeshInstance3D.new()
	sparks.name = "Sparks"
	sparks.multimesh = batch
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := _material()
	mat.set_shader_parameter("spark", true)
	mat.set_shader_parameter("span", span)
	sparks.material_override = mat
	add_child(sparks)


func advance(elapsed: float) -> void:
	var t := elapsed - DELAY
	visible = t >= 0.0 and t < DURATION
	if not visible:
		return
	var rotation_basis := _attitude * Basis(_spin, t * 0.52)
	global_transform = Transform3D(rotation_basis * 0.74, _origin + _drift * elapsed)
	var fade := smoothstep(0.0, 0.24, t) * (1.0 - smoothstep(DURATION - 0.92, DURATION, t))
	for mat in _materials:
		mat.set_shader_parameter("age", t)
		mat.set_shader_parameter("fade", fade)
