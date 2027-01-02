extends Node3D
class_name EveBackground

## One depth-tested sky shell, always sorted before the translucent board.
## The scene still owns the WorldEnvironment and panorama IBL.
const Composition := preload("res://scripts/visual/space/space_composition.gd")
const SKY_SHADER := preload("res://scripts/visual/space/deep_space.gdshader")
const SKY_RADIUS := 12_000.0
const YAW_FIX_DEG := 180.0
const SKY_PITCH_BIAS_DEG := 91.0
const SKY_RENDER_PRIORITY := -128

signal background_applied(id: String, mode: int)

var composition: Composition
## Used by the showcase to inspect the live material at orbital scale.
var planet_closeup := false:
	set(value):
		planet_closeup = value
		_update_frame(true)
var _entry: EveBackgroundLibrary.Entry
var _sky_node: MeshInstance3D
var _sky_material: ShaderMaterial
var _panoramas: Dictionary[String, Texture2D] = {}
var _camera: Camera3D
var _system_seed := 1701
var _auto_mood := true
var _applying_system := false
var _tracking := false
var _round_pending := false
var _system_age := 0.0
var _lights: Array[DirectionalLight3D] = []
var _original_lights: Array[Dictionary] = []
var _last_eye := Transform3D.IDENTITY
var _last_size := Vector2.ZERO


func _ready() -> void:
	_build_sky_node()
	process_priority = 10
	if get_parent().has_signal("ship_visual_ready"):
		get_parent().ready.connect(_bind_arena, CONNECT_ONE_SHOT)


func _bind_arena() -> void:
	var arena := get_parent()
	if arena.process_mode == PROCESS_MODE_DISABLED:
		return
	# Four distinct 4K panoramas cover all five moods. Keep them resident
	# for this arena so that changing systems also hits the IBL loader's cache.
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() == "forward_plus":
		for entry in EveBackgroundLibrary.builtin_entries():
			if entry.id in Composition.BACKGROUNDS and entry.is_valid() and not _panoramas.has(entry.path):
				_panoramas[entry.path] = null
				_warm_panorama(get_tree(), _panoramas, entry.path)
	var board := arena.get("board") as EveBoard
	if board != null:
		board.bind_battle_field(self)
	# The two direct lights belong to the arena. Leave the camera headlight,
	# exposure, IBL and combat bloom settings alone.
	for child in arena.get_children():
		if child is DirectionalLight3D and _lights.size() < 2:
			_lights.append(child)
			_original_lights.append({"basis": child.basis, "color": child.light_color, "energy": child.light_energy})
	_update_frame(true)
	var controller := arena.get_parent()
	if controller != null and ("run" in controller or "sim" in controller):
		arena.connect("ship_visual_ready", _schedule_round.unbind(2))
		if board != null:
			board.visibility_changed.connect(_schedule_round)
		_schedule_round()


# A short-lived arena can exit during a load. Finish collecting the request
# without retaining the node or blocking teardown on texture decompression.
static func _warm_panorama(tree: SceneTree, cache: Dictionary, path: String) -> void:
	if ResourceLoader.load_threaded_request(path, "Texture2D") != OK:
		cache.erase(path)
		return
	var status := ResourceLoader.load_threaded_get_status(path)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame
		status = ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		cache[path] = ResourceLoader.load_threaded_get(path)
	else:
		cache.erase(path)


# Spawn notifications precede sim.setup in the live demo. Read the seed once
# the fleet is complete. Rebuilding a fleet during prep keeps the same sky.
func _schedule_round() -> void:
	if not _round_pending:
		_round_pending = true
		_sync_round.call_deferred()


func _sync_round() -> void:
	_round_pending = false
	if not is_inside_tree():
		return
	_tracking = true
	var controller := get_parent().get_parent()
	var run := controller.get("run") as EveRunState
	var value: int
	if run != null:
		if not run.phase_changed.is_connected(_schedule_round.unbind(1)):
			run.phase_changed.connect(_schedule_round.unbind(1))
		value = run.battle_seed()
		if value == 0:
			# Unseeded runs still persist a roster seed across save/load.
			value = run.enemy_roster_seed()
		var versus := controller.get("versus") as EveMatchState
		if versus != null:
			value = hash([value, versus.global_round()])
	else:
		var sim := controller.get("sim") as EveBattleSimulator
		if sim == null:
			return
		value = sim.rng.seed
	if value == _system_seed or composition == null:
		return
	if _auto_mood:
		apply_system(value)
	else:
		_system_seed = value
		composition = Composition.new(value, composition.mood, current_id())
		_apply_composition()


## Explicit system selection keeps the arena's environment map in sync.
## When mood < 0 (normal AutoChess & StarChess rounds), retain the arena's clean
## equirectangular AutoChess skybox (e.g. caldari_c07) instead of cycling procedural dye moods.
func apply_system(value: int, mood: int = -1) -> bool:
	var previous := composition
	var arena := get_parent()
	var fallback_id: String = current_id()
	if fallback_id.is_empty() and arena != null and "background_id" in arena:
		fallback_id = String(arena.get("background_id"))
	if fallback_id.is_empty() or fallback_id == "plain_deep":
		fallback_id = "caldari_c07"
	var id: String = Composition.BACKGROUNDS[mood] if (mood >= 0 and mood < Composition.BACKGROUNDS.size()) else fallback_id
	var eff_mood := mood if mood >= 0 else maxi(0, Composition.BACKGROUNDS.find(id))
	composition = Composition.new(value, eff_mood if mood < 0 else mood, id)
	_applying_system = true
	var ok: bool = arena.set_background(id) if arena.has_method("set_background") else apply_id(id)
	_applying_system = false
	if ok:
		_system_seed = value
		_auto_mood = mood < 0
	else:
		composition = previous
	return ok


func bind_camera(cam: Camera3D) -> void:
	_camera = cam
	if _camera != null:
		_camera.far = maxf(_camera.far, SKY_RADIUS * 1.6)


# ------------------------------------------------------------------ 对外主接口

## 应用一条背景数据 —— 这是「换背景」的唯一入口
##
## 返回是否成功。失败时保持原背景不变（静默降级，不抛异常中断战斗）。
func apply_entry(entry: EveBackgroundLibrary.Entry) -> bool:
	if entry == null:
		push_warning("背景条目为空，忽略")
		return false

	# 纯色模式：交给 Environment 的 background_color
	if entry.mode == EveBackgroundLibrary.Mode.MODE_NONE:
		_sky_node.hide()
		hide()
		set_process(false)
		composition = null
		_auto_mood = false
		_restore_lights()
		_entry = entry
		background_applied.emit(entry.id, entry.mode)
		return true

	# 贴图缺失：宁可保持原样，也不要黑屏
	if not ResourceLoader.exists(entry.path):
		push_warning("背景贴图不存在：%s（保持当前背景）" % entry.path)
		return false

	var tex: Texture2D = _panoramas.get(entry.path)
	if tex == null:
		tex = load(entry.path)
	if tex == null:
		push_warning("背景贴图加载失败：%s" % entry.path)
		return false

	_entry = entry
	if not _applying_system:
		_auto_mood = entry.id == "caldari_c07" and not _tracking
		var mood := Composition.BACKGROUNDS.find(entry.id)
		composition = null
		if entry.id in Composition.LANES:
			if mood < 0:
				mood = Composition.Mood.CALDARI
			composition = Composition.new(_system_seed, mood, entry.id)
	_apply_sky(tex, entry)
	background_applied.emit(entry.id, entry.mode)
	return true


## 按 id 应用（最常用）
func apply_id(id: String) -> bool:
	var e := EveBackgroundLibrary.find(id)
	if e == null:
		push_warning("未知背景 id：%s（可用：%s）"
				% [id, ", ".join(EveBackgroundLibrary.available_ids())])
		return false
	return apply_entry(e)


## 在可用背景之间循环切换（调试按键 / 演示用）
func cycle(delta: int = 1) -> String:
	var ids := EveBackgroundLibrary.available_ids()
	if ids.is_empty():
		return ""
	var cur := _entry.id if _entry != null else ""
	var idx := ids.find(cur)
	idx = (idx + delta + ids.size() * 2) % ids.size()
	apply_id(ids[idx])
	return ids[idx]


## 实时调亮度（做视觉调试时免重跑）
func set_intensity(v: float) -> void:
	if _entry == null or _sky_material == null:
		return
	_entry.intensity = clampf(v, 0.0, 3.0)
	_push_tint()


## 当前背景 id
func current_id() -> String:
	return _entry.id if _entry != null else ""


func sample_center_uv() -> Vector2:
	if _camera == null or _sky_node == null:
		return Vector2(.5, .5)
	var fwd := -_camera.global_basis.z
	var rotation := composition.panorama if (composition != null and planet_closeup) else _sky_node.global_basis.inverse()
	var local := (rotation * fwd).normalized()
	return Vector2(fposmod(atan2(local.x, local.z) / TAU, 1.0),
			.5 - asin(clampf(local.y, -1.0, 1.0)) / PI)


func sample_center_latitude() -> Array:
	var v := sample_center_uv().y
	return [(.5 - v) * 180.0, v, v * 2048.0]


func _build_sky_node() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = SKY_RADIUS
	sphere.height = SKY_RADIUS * 2.0
	sphere.radial_segments = 96
	sphere.rings = 48
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = SKY_SHADER
	_sky_material.render_priority = SKY_RENDER_PRIORITY
	_sky_node = MeshInstance3D.new()
	_sky_node.name = "SkyBox"
	_sky_node.mesh = sphere
	_sky_node.material_override = _sky_material
	_sky_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky_node.hide()
	add_child(_sky_node)


func _apply_sky(tex: Texture2D, entry: EveBackgroundLibrary.Entry) -> void:
	show()
	_sky_node.show()
	_sky_material.set_shader_parameter("bg_texture", tex)
	_sky_material.set_shader_parameter("bg_compress", entry.highlight_compress)
	_push_tint()
	var pitch := entry.sky_pitch_bias
	if absf(pitch) < .01:
		pitch = SKY_PITCH_BIAS_DEG
	_sky_node.rotation_degrees = Vector3(pitch, YAW_FIX_DEG, 0.0)
	_apply_composition()


func _push_tint() -> void:
	_sky_material.set_shader_parameter("bg_tint", _entry.tint)
	_sky_material.set_shader_parameter("intensity", _entry.intensity)


func _apply_composition() -> void:
	# Normal gameplay uses the authentic original AutoChess equirectangular skybox (curated = false).
	# Orbital planet closeup in board_space_showcase still activates curated celestials on demand.
	var enabled := composition != null and get_parent().process_mode != PROCESS_MODE_DISABLED
	var orbital := enabled and planet_closeup
	_sky_material.set_shader_parameter("curated", orbital)
	_sky_material.set_shader_parameter("show_celestials", orbital)
	set_process(orbital)
	if orbital:
		_system_age = 0.0
		_sky_material.set_shader_parameter("system_age", 0.0)
		composition.apply(_sky_material)
		_update_frame(true)
	else:
		_restore_lights()


func _restore_lights() -> void:
	for i in _lights.size():
		_lights[i].basis = _original_lights[i].basis
		_lights[i].light_color = _original_lights[i].color
		_lights[i].light_energy = _original_lights[i].energy


func _process(delta: float) -> void:
	_system_age += delta
	_sky_material.set_shader_parameter("system_age", _system_age)
	_update_frame(false)


func _update_frame(force: bool) -> void:
	if _sky_material != null:
		var orbital := composition != null and planet_closeup and get_parent().process_mode != PROCESS_MODE_DISABLED
		_sky_material.set_shader_parameter("curated", orbital)
		_sky_material.set_shader_parameter("show_celestials", orbital)
		set_process(orbital)
		if not orbital:
			_restore_lights()
			return
	if not is_instance_valid(_camera) or composition == null:
		return
	var eye := _camera.global_transform
	var size := _camera.get_viewport().get_visible_rect().size
	if not force and eye == _last_eye and size == _last_size:
		return
	_last_eye = eye
	_last_size = size
	var frame := composition.framing(eye, size.x / maxf(size.y, 1.0))
	if planet_closeup:
		var radius := minf(.425, .48 * size.aspect() / (1.95 if composition.ring_open > 0.0 else 1.0))
		frame.planet = Vector3(.5, .5, radius)
		frame.moon = Vector3.ZERO
	_sky_material.set_shader_parameter("show_celestials", planet_closeup)
	_push_tint()
	for key in frame:
		_sky_material.set_shader_parameter(key, frame[key])
	if _lights.size() == 2:
		var key_dir: Vector3 = eye.basis * frame.key_dir
		_lights[0].global_basis = Basis.looking_at(-key_dir, eye.basis.y)
		_lights[0].light_energy = 1.24
		# Restrained cold vacuum return rim — preserve deep space shadow contrast instead of flat plastic fill.
		var fill_dir := eye.basis * Vector3(-frame.key_dir.x, .63, .89).normalized()
		_lights[1].global_basis = Basis.looking_at(-fill_dir, eye.basis.y)
		_lights[1].light_energy = .13
		_lights[0].light_color = composition.color(3).lerp(Color.WHITE, .62)
		_lights[1].light_color = composition.color(2).lerp(Color.WHITE, .72)
