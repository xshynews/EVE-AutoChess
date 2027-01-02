extends Node3D

# Cyno_JumpIN / PLAY, graphic 21006. See README.md for source paths and bindings.
const Curves := preload("curves.gd")
const UBER := preload("../jump_in.gdshader")
const GLOW := preload("glow.gdshader")
const WORMHOLE := preload("wormhole.res")
const CONE := preload("cone2_fixeduvs_z.res")
const ELECTRO := preload("fx_electro_04a.ctex")
const GRADIENT := preload("gradient_02.ctex")
const GLOBE := preload("whiteglobe.ctex")
const SHARP := preload("whitesharphifi.res")
const IMPACT := 1.8
const END := 2.42076
const UNITS_PER_HULL := 12.0
const LOCAL_SCALE := 0.3 * 1.4
const QUARTER_TURN := Basis(Vector3.RIGHT, PI / 2.0)
const ENERGY_ROTATION := Basis(Quaternion(0.70698458, 0, 0, 0.707228899))
# Keep the two serialized randconst offsets stable across replays.
const OFFSET_A := 0.529648721
const OFFSET_B := 0.26520589

var _plane := QuadMesh.new()
var _ball: MeshInstance3D
var _energy: MeshInstance3D
var _glow_in: MeshInstance3D
var _glow_out: MeshInstance3D
var _expl_1: MeshInstance3D
var _expl_2: MeshInstance3D
var _blast: MeshInstance3D
var _distortion: MeshInstance3D


func _part(mesh: Mesh, shader: Shader, parameters: Dictionary) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var material := ShaderMaterial.new()
	material.shader = shader
	for key in parameters:
		material.set_shader_parameter(key, parameters[key])
	part.material_override = material
	part.mesh = mesh
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


func _init() -> void:
	_ball = _part(WORMHOLE, preload("reflection.gdshader"), {
		"normal_map": preload("warptunnel3_n.ctex"),
		"gradient_map": preload("wormholegradient.ctex"),
		"environment_map": preload("res://assets/backgrounds/caldari-c06-starfield.webp"),
	})
	_energy = _part(WORMHOLE, UBER, {
		"diffuse_1": ELECTRO, "diffuse_2": ELECTRO, "mask_map": preload("photonsmartbomb.ctex"),
		"diffuse_color": Vector3(20.00008, 16.549086, 13.803977),
		"scroll_1": Vector4(-0.2, -0.2, 0, OFFSET_B),
		"scroll_2": Vector4(-0.5, -1, OFFSET_A, 0),
	})
	_glow_in = _part(_plane, GLOW, {"diffuse_map": GLOBE, "diffuse_color": Vector3(1, 0.458824, 0.372549)})
	_glow_out = _part(_plane, GLOW, {"diffuse_map": GLOBE, "diffuse_color": Vector3(0.32549, 0.078431, 0.039216)})
	_expl_1 = _part(_plane, GLOW, {"diffuse_map": SHARP, "diffuse_color": Vector3(0.980392, 0.466667, 0.470588)})
	_expl_2 = _part(_plane, GLOW, {"diffuse_map": SHARP, "diffuse_color": Vector3(0.980392, 0.466667, 0.466667)})
	_blast = _part(CONE, UBER, {
		"blast": true, "diffuse_1": preload("lightning_09.ctex"), "diffuse_2": ELECTRO,
		"mask_map": GRADIENT, "diffuse_color": Vector3(0.917647, 0.117647, 0.135294),
		"transform_1": Vector4(0, 0, 1, 0.4), "transform_2": Vector4(0, 0, 2, 0.5),
		"scroll_1": Vector4(-0.05, 0.3, OFFSET_A, OFFSET_A),
		"scroll_2": Vector4(0.05, 0.39, OFFSET_B, OFFSET_B), "fresnel_bias": 1.0,
	})
	_distortion = _part(CONE, preload("distortion.gdshader"), {
		"normal_map": preload("warptunnel2_n.ctex"), "mask_map": GRADIENT,
	})


func _glow(part: MeshInstance3D, billboard: Transform3D, diameter: float, brightness: float) -> void:
	part.visible = diameter > 0.0 and brightness > 0.0
	if part.visible:
		part.transform = billboard.scaled_local(Vector3.ONE * diameter)
		part.material_override.set_shader_parameter("brightness", brightness)


func sample_at(camera: Transform3D, point: Vector3, hull_length: float, time: float) -> void:
	# One uniform conversion for the whole graph. The two parent scales stay intact.
	transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * hull_length / UNITS_PER_HULL), point)
	# Tr2Transform modifier 100 aims the vortex mouth at the camera. Modifier 1
	# keeps the four unit planes parallel to the image plane, even off center.
	var forward := point.direction_to(camera.origin)
	var up := forward.cross(camera.basis.x).normalized()
	var aligned := Basis(up.cross(forward), up, forward)
	var origin := -forward * 10.0 * LOCAL_SCALE
	var billboard := Transform3D(camera.basis, origin)
	_ball.visible = time < 2.0
	if _ball.visible:
		var ball := Transform3D(aligned * QUARTER_TURN, origin)
		_ball.transform = ball.scaled_local(LOCAL_SCALE * Vector3(
				Curves.sample(Curves.BALL_SCALE_X, time), Curves.sample(Curves.BALL_SCALE_Y, time),
				Curves.sample(Curves.BALL_SCALE_Z, time)))
		var reflection := _ball.material_override as ShaderMaterial
		reflection.set_shader_parameter("translation_x", Curves.sample(Curves.BALL_TEX_TRANSLATE, time))
		reflection.set_shader_parameter("fade", Curves.sample(Curves.BALL_FADE, time))

	var width := Curves.sample(Curves.ENERGY_SCALE_X, time)
	_energy.visible = width > 0.0
	if _energy.visible:
		var vortex := Transform3D(aligned * ENERGY_ROTATION, origin)
		_energy.transform = vortex.scaled_local(LOCAL_SCALE * Vector3(width,
				Curves.sample(Curves.ENERGY_SCALE_Y, time), width))
		var energy := _energy.material_override as ShaderMaterial
		energy.set_shader_parameter("clock", time)
		energy.set_shader_parameter("gain", Curves.sample(Curves.ENERGY_FADE_Y, time))
		energy.set_shader_parameter("fresnel_bias", Curves.sample(Curves.ENERGY_FADE_Z, time))
		energy.set_shader_parameter("transform_1", Vector4(Curves.sample(Curves.ENERGY_TEX_TRANSLATE1_X, time),
				Curves.sample(Curves.ENERGY_TEX_TRANSLATE1_Y, time), 1, 1))
		energy.set_shader_parameter("transform_2", Vector4(Curves.sample(Curves.ENERGY_TEX_TRANSLATE2_X, time),
				Curves.sample(Curves.ENERGY_TEX_TRANSLATE2_Y, time), 1, 2))

	_glow(_glow_in, billboard, LOCAL_SCALE * 6.0 * Curves.sample(Curves.GLOW_SCALE_IN, time),
			0.77044 * Curves.sample(Curves.GLOW_FADE_IN, time))
	_glow(_glow_out, billboard, LOCAL_SCALE * 30.0 * Curves.sample(Curves.GLOW_SCALE_OUT, time),
			0.248113 * Curves.sample(Curves.GLOW_FADE_OUT, time))
	var diameter := LOCAL_SCALE * Curves.sample(Curves.EXPL_SCALE, time)
	_glow(_expl_1, billboard, diameter, 2.0 * Curves.sample(Curves.EXPL_GLOW1_FADE, time))
	_glow(_expl_2, billboard, diameter * 0.12, 4.0 * Curves.sample(Curves.EXPL_GLOW2_FADE, time))

	# blast_local is independent of camera alignment. ma1 and dt1 have identical fades.
	var fade := Curves.sample(Curves.BLAST_FADE, time)
	_blast.visible = time > IMPACT and fade > 0.0
	_distortion.visible = _blast.visible
	if _blast.visible:
		var size := 1.5 * Curves.sample(Curves.BLAST_SCALE, time)
		_blast.basis = QUARTER_TURN.scaled(Vector3.ONE * size)
		_distortion.basis = _blast.basis
		_blast.material_override.set_shader_parameter("clock", time)
		_blast.material_override.set_shader_parameter("gain", 5.0 * fade)
		_distortion.material_override.set_shader_parameter("clock", time)
		_distortion.material_override.set_shader_parameter("fade", fade)
