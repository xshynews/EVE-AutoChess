extends Control

## Live 3D animated human commander comms visor for the bottom-left tactical console.
## Renders real-time skeletal breathing, board-survey head motion, order nods,
## tactical hand-raise command gestures, damage flinch recoil, and RF comms glitch.
const KITS := preload("res://scripts/starchess/sc_commander_kits.gd")

const VISOR_SHADER := """
shader_type canvas_item;

uniform vec4 accent : source_color = vec4(0.41, 0.71, 0.84, 1.0);
uniform float glitch = 0.0;
uniform float alert = 0.0;
uniform float scan_phase = 0.0;
uniform float circle_mask = 0.0;

float h11(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	if (glitch > 0.001) {
		float band = floor(uv.y * 26.0);
		float shift = (h11(band + floor(scan_phase * 38.0)) - 0.5) * 0.095 * glitch;
		uv.x = clamp(uv.x + shift, 0.004, 0.996);
	}
	vec4 src = texture(TEXTURE, uv);
	if (glitch > 0.01) {
		float r_ch = texture(TEXTURE, clamp(uv + vec2(0.014 * glitch, 0.0), vec2(0.0), vec2(1.0))).r;
		float b_ch = texture(TEXTURE, clamp(uv - vec2(0.012 * glitch, 0.0), vec2(0.0), vec2(1.0))).b;
		src.r = mix(src.r, r_ch, 0.72);
		src.b = mix(src.b, b_ch, 0.72);
	}
	// Subtle hard-sci-fi optical comms grade & scanline micro-raster.
	float luma = dot(src.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 graded = mix(vec3(luma) * vec3(0.86, 0.98, 1.10), src.rgb, 0.84);
	float raster = 0.97 + 0.03 * sin(UV.y * 210.0 + scan_phase * 5.0);
	graded *= raster;
	float sweep = exp(-pow((UV.y - fract(scan_phase * 0.28)) / 0.045, 2.0));
	graded += accent.rgb * (0.065 * sweep);
	if (alert > 0.001) {
		graded = mix(graded, graded * vec3(1.32, 0.68, 0.70) + vec3(0.16, 0.02, 0.03), alert * 0.65);
	}
	vec2 edge = min(UV, 1.0 - UV);
	float vig = smoothstep(0.0, 0.08, edge.x) * smoothstep(0.0, 0.10, edge.y);
	float bottom_fade = 1.0 - smoothstep(0.84, 1.0, UV.y) * 0.36;
	float alpha = 0.96;
	if (circle_mask > 0.5) {
		float d = length(UV - vec2(0.5, 0.5)) * 2.0;
		if (d > 1.0) {
			discard;
		}
		alpha = 1.0;
	}
	COLOR = vec4(graded * (0.76 + 0.24 * vig) * bottom_fade, alpha);
}
"""

var _roster := KITS.playable_commanders()
var _commander_idx := -1
var _vp: SubViewport
var _world: World3D
var _root_3d: Node3D
var _cam: Camera3D
var _char: EvePdCharacter
var _char_ready := false
var _key_light: OmniLight3D
var _rim_light: OmniLight3D
var _fill_light: OmniLight3D
var _display: TextureRect
var _visor_mat: ShaderMaterial
var _accent := Color("68b5d6")
var _circle_mode := false
var _time := 0.0
var _order_age := 9.0
var _cast_age := 9.0
var _hit_age := 9.0
var voice_level := 0.18


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = false
	_build_visor_world()
	if _commander_idx >= 0:
		_load_officer(_commander_idx)


func _exit_tree() -> void:
	if is_instance_valid(_char):
		_char.queue_free()
		_char = null
	if is_instance_valid(_vp):
		_vp.queue_free()
		_vp = null
	_world = null


func _build_visor_world() -> void:
	_world = World3D.new()
	_vp = SubViewport.new()
	_vp.name = "LiveCommanderVP"
	_vp.world_3d = _world
	_vp.transparent_bg = false
	_vp.handle_input_locally = false
	_vp.gui_disable_input = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.size = Vector2i(184, 216)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)

	_root_3d = Node3D.new()
	_vp.add_child(_root_3d)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.014, 0.024, 0.040, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.16, 0.26, 0.38, 1.0)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	we.environment = env
	_root_3d.add_child(we)

	_cam = Camera3D.new()
	_cam.fov = 20.0
	_cam.near = 0.08
	_cam.far = 10.0
	_root_3d.add_child(_cam)
	_cam.look_at_from_position(Vector3(0.16, 1.59, 1.24), Vector3(0.0, 1.565, 0.0), Vector3.UP)

	# High-contrast cold-blue / warm-amber bridge comms lighting to sculpt facial planes cleanly.
	_key_light = OmniLight3D.new()
	_key_light.position = Vector3(0.72, 1.88, 0.86)
	_key_light.light_color = Color("ffe0ba")
	_key_light.light_energy = 1.38
	_key_light.omni_range = 3.2
	_root_3d.add_child(_key_light)

	_fill_light = OmniLight3D.new()
	_fill_light.position = Vector3(-0.84, 1.66, 0.56)
	_fill_light.light_color = Color("4fb2f0")
	_fill_light.light_energy = 1.16
	_fill_light.omni_range = 3.0
	_root_3d.add_child(_fill_light)

	_rim_light = OmniLight3D.new()
	_rim_light.position = Vector3(0.66, 1.96, -0.78)
	_rim_light.light_color = Color("ffd093")
	_rim_light.light_energy = 3.4
	_rim_light.omni_range = 2.8
	_root_3d.add_child(_rim_light)

	_display = TextureRect.new()
	_display.mouse_filter = MOUSE_FILTER_IGNORE
	_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_display.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_display.texture = _vp.get_texture()
	_visor_mat = ShaderMaterial.new()
	_visor_mat.shader = Shader.new()
	_visor_mat.shader.code = VISOR_SHADER
	_visor_mat.set_shader_parameter("circle_mask", 1.0 if _circle_mode else 0.0)
	_display.material = _visor_mat
	add_child(_display)


# 圆形头像模式：只保留圆内画面，外圈金属环与经验弧由 HUD 绘制。
func set_circle_mode(enabled: bool) -> void:
	_circle_mode = enabled
	if _visor_mat != null:
		_visor_mat.set_shader_parameter("circle_mask", 1.0 if enabled else 0.0)
	_apply_camera_framing()
	queue_redraw()


func set_commander(idx: int, accent := Color("68b5d6")) -> void:
	var clamped := clampi(idx, 0, maxi(0, _roster.size() - 1))
	_accent = accent
	if _visor_mat != null:
		_visor_mat.set_shader_parameter("accent", _accent)
	if clamped == _commander_idx and is_instance_valid(_char):
		return
	_commander_idx = clamped
	if is_node_ready():
		_load_officer(clamped)


func react(kind: String) -> void:
	match kind:
		"cast", "awaken":
			_cast_age = 0.0
		"hit":
			_hit_age = 0.0
		_:
			_order_age = 0.0


func _commander_dna(idx: int) -> Dictionary:
	var cid: String = _roster[idx].id
	match cid:
		KITS.MERCHANT, KITS.MIMIC:
			return preload("res://scripts/starchess/sc_officer_style.gd").new_officer_dna(cid == KITS.MERCHANT)
		KITS.WARP, KITS.MOTHERHIVE:
			var dna := EvePdCatalog.load_preset("res://assets/paperdoll/presets/civiremaleclothing.json").duplicate(true)
			for m in dna.get("modifiers", []):
				if m is Dictionary:
					var p := String(m.get("path", ""))
					if p == "outer/jacketcm01":
						m["colors"] = [[0.10, 0.16, 0.24, 1.0], [0.28, 0.39, 0.50, 1.0], [0.16, 0.22, 0.29, 1.0]]
						m.erase("color_variation")
			if cid == KITS.MOTHERHIVE:
				dna.modifiers = dna.modifiers.filter(func(part): return part.path != "hair/hair_mohawkcut_01")
				for part: Dictionary in dna.modifiers:
					if part.path == "outer/jacketcm01":
						part.colors = [[.045, .18, .155, 1.], [.33, .45, .38, 1.], [.075, .115, .12, 1.]]
			return dna
		KITS.TENDER:
			var dna := EvePdCatalog.load_preset("res://assets/paperdoll/presets/custom_aura_female.json").duplicate(true)
			for m in dna.get("modifiers", []):
				if m is Dictionary and String(m.get("path", "")) == "topouter/bodysuitau":
					m.erase("color_variation")
					m["colors"] = [[0.08, 0.12, 0.15, 1.0], [0.16, 0.44, 0.38, 1.0], [0.14, 0.19, 0.23, 1.0]]
			return dna
		KITS.GATE, KITS.EMPRESS:
			var dna := EvePdCatalog.load_preset("res://assets/paperdoll/presets/custom_amarr_robe.json").duplicate(true)
			var emp := cid == KITS.EMPRESS
			for part: Dictionary in dna.modifiers:
				if part.path == "outer/robef01":
					if emp:
						part.colors = [[.12, .115, .13, 1.], [.52, .38, .18, 1.], [.21, .11, .10, 1.]]
					else:
						part.colors[1] = [.49, .36, .17, 1.]
				elif part.path == "hair/hair_long_01" and emp:
					part.path = "hair/hair_braidedbun_01"
					part.colors = [[.09, .07, .065, 1.], [.16, .12, .095, 1.], [.26, .19, .14, 1.]]
			return dna
		_:
			var dna := EvePdCatalog.load_preset("res://assets/paperdoll/presets/amarrfemaleclothing.json").duplicate(true)
			dna["skin_tone"] = "c8"
			for m in dna.get("modifiers", []):
				if m is Dictionary and String(m.get("path", "")) == "outer/jacketaf01":
					m["colors"] = [[0.15, 0.12, 0.11, 1.0], [0.09, 0.10, 0.12, 1.0], [0.33, 0.18, 0.12, 1.0]]
					m.erase("color_variation")
			return dna


func _load_officer(idx: int) -> void:
	if _root_3d == null or DisplayServer.get_name() == "headless":
		return
	if is_instance_valid(_char):
		_char.queue_free()
		_char = null
	_char_ready = false
	var ch := EvePdCharacter.new()
	ch.name = "VisorOfficer"
	ch.atlas_size = Vector2i(512, 256)
	ch.mask_size = Vector2i(256, 128)
	ch.rotation.y = -0.22
	_root_3d.add_child(ch)
	_char = ch
	ch.rebuilt.connect(_on_officer_rebuilt, CONNECT_ONE_SHOT)
	var dna := _commander_dna(idx)
	if not dna.is_empty():
		ch.load_dna(dna)


func _on_officer_rebuilt() -> void:
	if not is_instance_valid(_char):
		return
	_char_ready = true
	_apply_camera_framing()
	_pose_officer(0.0)


func _apply_camera_framing() -> void:
	if _cam == null:
		return
	var tall := true
	if is_instance_valid(_char):
		tall = _char.gender == "male"
	var eye_y := 1.665 if tall else 1.565
	if _circle_mode:
		# [WHY] 圆上沿在额头宽度处会往下收，镜头稍拉远且视点略抬高，给发际线/额头留出余量。
		_cam.position = Vector3(0.15, eye_y + 0.03, 1.46 if tall else 1.40)
		_cam.look_at(Vector3(-0.01, eye_y + 0.005, 0.0), Vector3.UP)
	else:
		_cam.position = Vector3(0.15, eye_y + 0.015, 1.22 if not tall else 1.28)
		_cam.look_at(Vector3(-0.01, eye_y - 0.02, 0.0), Vector3.UP)


func _process(delta: float) -> void:
	_time += delta
	_order_age = minf(9.0, _order_age + delta)
	_cast_age = minf(9.0, _cast_age + delta)
	_hit_age = minf(9.0, _hit_age + delta)

	var order_env := exp(-_order_age * 4.2) * sin(minf(1.0, _order_age / 0.55) * PI) if _order_age < 0.8 else 0.0
	var cast_env := sin(clampf(_cast_age / 1.05, 0.0, 1.0) * PI) if _cast_age < 1.05 else 0.0
	var hit_env := (1.0 - clampf(_hit_age / 0.62, 0.0, 1.0)) if _hit_age < 0.62 else 0.0

	var idle_talk := 0.14 + 0.09 * (.5 + .5 * sin(_time * 3.1)) * (.5 + .5 * cos(_time * 1.7))
	voice_level = clampf(idle_talk + 0.65 * order_env + 0.82 * cast_env + 0.55 * hit_env, 0.08, 1.0)

	if _visor_mat != null:
		_visor_mat.set_shader_parameter("scan_phase", _time)
		_visor_mat.set_shader_parameter("glitch", hit_env * hit_env + 0.18 * cast_env)
		_visor_mat.set_shader_parameter("alert", hit_env)
	if _fill_light != null:
		_fill_light.light_color = Color("4fb2f0").lerp(Color("ff4458"), hit_env * 0.75)

	if _char_ready and is_instance_valid(_char):
		_pose_officer(_time)
	queue_redraw()


func _pose_officer(t: float) -> void:
	var sk := _char.get_skeleton()
	if not is_instance_valid(sk):
		return
	var breath := sin(t * 1.48)
	# Continuous board-surveying head pan + organic micro-glance so the portrait feels alive at all times.
	var survey_yaw := sin(t * 0.64) * 0.095 + sin(t * 1.52 + 0.8) * 0.032
	var survey_pitch := -0.025 + cos(t * 0.82) * 0.026 + breath * 0.008
	var survey_roll := sin(t * 0.53 + 0.4) * 0.024

	# Order affirmative nod ("order")
	var nod := 0.0
	if _order_age < 0.65:
		var u := _order_age / 0.65
		nod = sin(u * PI * 1.5) * (1.0 - u) * 0.16

	# Active skill / awakening command gesture ("cast")
	var cast_k := 0.0
	if _cast_age < 1.05:
		var u := _cast_age / 1.05
		cast_k = smoothstep(0.0, 0.22, u) * (1.0 - smoothstep(0.68, 1.0, u))

	# Damage recoil flinch ("hit")
	var flinch := 0.0
	if _hit_age < 0.58:
		var u := _hit_age / 0.58
		flinch = sin(u * TAU * 2.2) * pow(1.0 - u, 2.2) * 0.18

	_set_bone_euler(sk, "Spine", Vector3(-0.015 + breath * 0.010 + nod * 0.22 - flinch * 0.35, survey_yaw * 0.18, flinch * 0.25))
	_set_bone_euler(sk, "Spine2", Vector3(-0.012 + breath * 0.012 + cast_k * 0.04, survey_yaw * 0.24 + cast_k * 0.10, 0.0))
	_set_bone_euler(sk, "Neck", Vector3(survey_pitch * 0.35 + nod * 0.45, survey_yaw * 0.38 + flinch * 0.45, survey_roll * 0.4))
	_set_bone_euler(sk, "Head", Vector3(
		survey_pitch * 0.65 + nod * 0.75 - cast_k * 0.06 - absf(flinch) * 0.35,
		0.20 + survey_yaw * 0.68 + cast_k * 0.14 - flinch * 0.75,
		survey_roll * 0.6 + flinch * 0.35
	))

	# Right arm: resting parade posture, rising into an authoritative tactical comms/command gesture on cast/order!
	var lift := maxf(cast_k, (0.38 * sin((_order_age / 0.65) * PI)) if _order_age < 0.65 else 0.0)
	_pose_visor_arm(sk, "Right", lift)
	_pose_visor_arm(sk, "Left", 0.0)


static func _pose_visor_arm(sk: Skeleton3D, side: String, lift: float) -> void:
	var arm := sk.find_bone(side + "Arm")
	var forearm := sk.find_bone(side + "ForeArm")
	if arm < 0 or forearm < 0:
		return
	var mirror := 1.0 if side == "Left" else -1.0
	var axis := sk.get_bone_global_rest(arm).basis.x.normalized()
	var drop := lerpf(1.18, 0.68, lift)
	var fwd := lerpf(0.18, -0.58, lift)
	var twist := lerpf(0.28, -0.22, lift)
	var swing := Quaternion(Vector3.RIGHT, fwd) * Quaternion(Vector3.BACK, -mirror * drop)
	_apply_bone_quat(sk, side + "Arm", swing * Quaternion(axis, twist))
	var bind_bend := axis.angle_to(sk.get_bone_global_rest(forearm).basis.x)
	var target_bend := deg_to_rad(lerpf(28.0, 106.0, lift))
	_set_bone_local_euler(sk, side + "ForeArm", Vector3(0.0, 0.0, bind_bend - target_bend))


static func _set_bone_local_euler(sk: Skeleton3D, bone_name: String, local_euler: Vector3) -> void:
	var bi := sk.find_bone(bone_name)
	if bi < 0:
		return
	var l_rest := sk.get_bone_rest(bi).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(bi, (l_rest * Quaternion.from_euler(local_euler)).normalized())


static func _set_bone_euler(sk: Skeleton3D, bone_name: String, euler_rad: Vector3) -> void:
	_apply_bone_quat(sk, bone_name, Quaternion.from_euler(euler_rad))


static func _apply_bone_quat(sk: Skeleton3D, bone_name: String, delta_q: Quaternion) -> void:
	var bi := sk.find_bone(bone_name)
	if bi < 0:
		return
	var pbi := sk.get_bone_parent(bi)
	var g_rest := sk.get_bone_global_rest(bi).basis.get_rotation_quaternion()
	var p_rest := sk.get_bone_global_rest(pbi).basis.get_rotation_quaternion() if pbi >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(bi, (p_rest.inverse() * delta_q * g_rest).normalized())


func _draw() -> void:
	if _circle_mode:
		return
	var r := Rect2(Vector2.ZERO, size)
	var rim := Color("ff4d5e") if _hit_age < 0.45 else _accent
	# Precision 1px corner optical brackets & LIVE telemetry pulse dot (zero heavy 4-sided box).
	var arm := 8.0
	var c := Color(rim.lerp(Color("eef5fa"), 0.35), 0.78)
	draw_polyline(PackedVector2Array([Vector2(0, arm), Vector2(0, 0), Vector2(arm, 0)]), c, 1.0, false)
	draw_polyline(PackedVector2Array([Vector2(r.size.x - arm, 0), Vector2(r.size.x, 0), Vector2(r.size.x, arm)]), c, 1.0, false)
	draw_polyline(PackedVector2Array([Vector2(0, r.size.y - arm), Vector2(0, r.size.y), Vector2(arm, r.size.y)]), c, 1.0, false)
	draw_polyline(PackedVector2Array([Vector2(r.size.x - arm, r.size.y), Vector2(r.size.x, r.size.y), Vector2(r.size.x, r.size.y - arm)]), c, 1.0, false)
	var pulse := 0.55 + 0.45 * sin(_time * 4.2)
	draw_circle(Vector2(8.0, 8.0), 2.2, Color(rim.lightened(0.28), pulse))
