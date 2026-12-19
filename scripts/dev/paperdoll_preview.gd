extends Node3D

## EVE PaperDoll 人物模型与服装交互式预览/换装工作台。

var _char: EvePdCharacter
var _cam_rig: Node3D
var _cam: Camera3D
var _yaw := 0.25
var _pitch := -0.05
var _dist := 2.4
var _target_y := 1.0
var _dragging := false

var _opt_preset: OptionButton
var _opt_tone: OptionButton
var _opt_top: OptionButton
var _opt_bottom: OptionButton
var _opt_hair: OptionButton
var _opt_motion: OptionButton
var _chk_cloth: CheckBox
var _chk_debug: CheckBox
var _sld_wind: HSlider
var _sld_wdir: HSlider
var _col_c1: ColorPickerButton
var _col_c2: ColorPickerButton
var _lbl_status: Label
var _lbl_cloth: Label
var _presets: Array[Dictionary] = []
var _top_parts: Array[Dictionary] = []
var _bottom_parts: Array[Dictionary] = []
var _hair_parts: Array[Dictionary] = []
var _whip_rem := 0.0
var _stat_accum := 0.0
var _preview_motion := "none"
var _preview_time := 0.0


func _ready() -> void:
	_setup_scene()
	_setup_ui()
	_presets = EvePdCatalog.list_presets()
	for p in _presets:
		_opt_preset.add_item("%s (%s)" % [p.get("name", ""), p.get("gender", "")])
	for i in range(1, 15):
		_opt_tone.add_item("c%d" % i)
	if not _presets.is_empty():
		_load_preset(0)


func _setup_scene() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.08, 0.09, 0.11)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	we.environment = env
	add_child(we)

	var key := DirectionalLight3D.new()
	key.light_energy = 0.90
	key.light_color = Color(1.0, 0.96, 0.92)
	key.rotation_degrees = Vector3(-25, 32, 0)
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.30
	fill.light_color = Color(0.75, 0.85, 1.0)
	fill.rotation_degrees = Vector3(-10, -48, 0)
	add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.45
	rim.light_color = Color(0.88, 0.92, 1.0)
	rim.rotation_degrees = Vector3(15, 160, 0)
	add_child(rim)

	_char = EvePdCharacter.new()
	_char.rebuilt.connect(func():
		var st := _char.get_cloth_stats()
		_lbl_status.text = "%s | %d 个部件 | 布料 %d 网格" % [_char.gender, _char.get_active_modifiers().size(), int(st.get("mesh_count", 0))]
		_sync_wind())
	add_child(_char)

	_cam_rig = Node3D.new()
	add_child(_cam_rig)
	_cam = Camera3D.new()
	_cam.fov = 35.0
	_cam.near = 0.05
	_cam.far = 100.0
	_cam_rig.add_child(_cam)
	_update_camera()


func _setup_ui() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	panel.custom_minimum_size = Vector2(290, 0)
	cl.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)

	var title := Label.new()
	title.text = "EVE PaperDoll 人物换装台"
	vb.add_child(title)

	_opt_preset = OptionButton.new()
	_opt_preset.item_selected.connect(_load_preset)
	vb.add_child(_row("预设", _opt_preset))

	_opt_tone = OptionButton.new()
	_opt_tone.item_selected.connect(func(i: int): _char.set_skin_tone("c%d" % (i + 1)))
	vb.add_child(_row("肤色", _opt_tone))

	_opt_hair = OptionButton.new()
	_opt_hair.item_selected.connect(func(i: int):
		if i > 0: _char.set_part(String(_hair_parts[i - 1].get("respath", ""))))
	vb.add_child(_row("发型", _opt_hair))

	_opt_top = OptionButton.new()
	_opt_top.item_selected.connect(func(i: int):
		if i == 0:
			_char.remove_category("outer")
			_char.remove_category("topouter")
		else:
			_char.set_part(String(_top_parts[i - 1].get("respath", ""))))
	vb.add_child(_row("外套/长袍", _opt_top))

	_opt_bottom = OptionButton.new()
	_opt_bottom.item_selected.connect(func(i: int):
		if i == 0:
			_char.remove_category("bottomouter")
		else:
			_char.set_part(String(_bottom_parts[i - 1].get("respath", ""))))
	vb.add_child(_row("下装/裙子", _opt_bottom))

	var ch := HBoxContainer.new()
	_col_c1 = ColorPickerButton.new(); _col_c1.custom_minimum_size = Vector2(90, 26); _col_c1.color = Color(0.5, 0.5, 0.5)
	_col_c2 = ColorPickerButton.new(); _col_c2.custom_minimum_size = Vector2(90, 26); _col_c2.color = Color(0.5, 0.5, 0.5)
	_col_c1.color_changed.connect(func(_c: Color): _apply_top_colors())
	_col_c2.color_changed.connect(func(_c: Color): _apply_top_colors())
	ch.add_child(_col_c1); ch.add_child(_col_c2)
	vb.add_child(_row("外套染色", ch))

	vb.add_child(HSeparator.new())
	var ct_row := HBoxContainer.new()
	_chk_cloth = CheckBox.new(); _chk_cloth.text = "布料物理"; _chk_cloth.button_pressed = true
	_chk_cloth.toggled.connect(func(v: bool): _char.set_cloth_enabled(v))
	_chk_debug = CheckBox.new(); _chk_debug.text = "碰撞体"; _chk_debug.button_pressed = false
	_chk_debug.toggled.connect(func(v: bool): _char.set_cloth_debug_colliders(v))
	ct_row.add_child(_chk_cloth); ct_row.add_child(_chk_debug)
	vb.add_child(ct_row)

	_sld_wind = HSlider.new(); _sld_wind.min_value = 0.0; _sld_wind.max_value = 4.5; _sld_wind.step = 0.05; _sld_wind.value = 1.2
	_sld_wind.value_changed.connect(func(_v: float): _sync_wind())
	vb.add_child(_row("风力", _sld_wind))

	_sld_wdir = HSlider.new(); _sld_wdir.min_value = -180.0; _sld_wdir.max_value = 180.0; _sld_wdir.step = 5.0; _sld_wdir.value = 20.0
	_sld_wdir.value_changed.connect(func(_v: float): _sync_wind())
	vb.add_child(_row("风向°", _sld_wdir))

	_opt_motion = OptionButton.new()
	for ml in ["静立 (A-Pose)", "待机呼吸", "原地走步", "持续旋转"]:
		_opt_motion.add_item(String(ml))
	_opt_motion.selected = 0
	_opt_motion.item_selected.connect(func(i: int):
		var modes := ["none", "idle", "walk", "twirl"]
		_set_preview_motion(modes[clampi(i, 0, modes.size() - 1)]))
	vb.add_child(_row("测试动作", _opt_motion))

	var mh := HBoxContainer.new()
	var b_whip := Button.new(); b_whip.text = "甩身 360°"
	b_whip.pressed.connect(func(): _whip_rem = TAU)
	var b_rst := Button.new(); b_rst.text = "重置布料"
	b_rst.pressed.connect(func(): _whip_rem = 0.0; _char.rotation.y = 0.0; _char.reset_cloth())
	mh.add_child(b_whip); mh.add_child(b_rst)
	vb.add_child(mh)

	_lbl_cloth = Label.new()
	_lbl_cloth.add_theme_font_size_override("font_size", 12)
	vb.add_child(_lbl_cloth)

	var bh := HBoxContainer.new()
	var b_full := Button.new(); b_full.text = "全身"
	b_full.pressed.connect(func(): _dist = 2.4; _target_y = 0.95; _update_camera())
	var b_face := Button.new(); b_face.text = "肖像"
	b_face.pressed.connect(func(): _dist = 0.65; _target_y = 1.62; _update_camera())
	bh.add_child(b_full); bh.add_child(b_face)
	vb.add_child(bh)

	var b_save := Button.new(); b_save.text = "保存到 user://custom_characters/"
	b_save.pressed.connect(func():
		var p := EvePdCatalog.save_custom_character(_char.to_dna("custom_%d" % Time.get_unix_time_from_system()))
		_lbl_status.text = "已保存: " + p)
	vb.add_child(b_save)

	_lbl_status = Label.new()
	vb.add_child(_lbl_status)


func _row(lbl: String, ctrl: Control) -> HBoxContainer:
	var hb := HBoxContainer.new()
	var l := Label.new(); l.text = lbl; l.custom_minimum_size = Vector2(72, 0)
	hb.add_child(l)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(ctrl)
	return hb


func _load_preset(idx: int) -> void:
	var p: Dictionary = _presets[idx]
	var g := String(p.get("gender", "female"))
	_hair_parts = EvePdCatalog.list_parts(g, "hair")
	_opt_hair.clear()
	_opt_hair.add_item("(保持)")
	for hp in _hair_parts:
		_opt_hair.add_item(String(hp.get("respath", "")))
	_top_parts = EvePdCatalog.list_parts(g, "outer") + EvePdCatalog.list_parts(g, "topouter")
	_opt_top.clear()
	_opt_top.add_item("(脱下外套)")
	for tp in _top_parts:
		_opt_top.add_item(String(tp.get("respath", "")))
	_bottom_parts = EvePdCatalog.list_parts(g, "bottomouter")
	_opt_bottom.clear()
	_opt_bottom.add_item("(脱下下装)")
	for bp in _bottom_parts:
		_opt_bottom.add_item(String(bp.get("respath", "")))
	_lbl_status.text = "烘焙图集中..."
	_char.load_preset(String(p.get("path", "")))


func _sync_wind() -> void:
	if _char == null or _sld_wind == null:
		return
	var rad := deg_to_rad(_sld_wdir.value)
	var spd := _sld_wind.value
	_char.set_wind(Vector3(cos(rad) * spd, 0.0, sin(rad) * spd), 0.55)


func _set_preview_motion(mode: String) -> void:
	_preview_motion = mode
	_preview_time = 0.0
	if _char == null:
		return
	_char.rotation.y = 0.0
	var sk := _char.get_skeleton()
	if is_instance_valid(sk):
		sk.reset_bone_poses()
	_char.reset_cloth()


func _step_preview_motion(dt: float) -> void:
	if _preview_motion == "none" or _char == null:
		return
	var sk := _char.get_skeleton()
	if not is_instance_valid(sk):
		return
	_preview_time += dt
	var t := _preview_time
	if _preview_motion == "idle":
		_set_bone_delta(sk, "Spine", Vector3.FORWARD, sin(t * 1.3) * 0.025)
		_set_bone_delta(sk, "Spine2", Vector3.RIGHT, sin(t * 2.1) * 0.022)
		_set_bone_euler(sk, "Head", Vector3(sin(t * 1.1) * 0.03, sin(t * 0.85) * 0.14, sin(t * 1.3 + 0.5) * 0.03))
		_set_bone_delta(sk, "LeftArm", Vector3.FORWARD, -0.58 + sin(t * 2.1) * 0.025)
		_set_bone_delta(sk, "RightArm", Vector3.FORWARD, 0.58 - sin(t * 2.1) * 0.025)
	elif _preview_motion == "walk":
		var w := t * 4.8
		var sw := sin(w)
		_set_bone_delta(sk, "LeftUpLeg", Vector3.RIGHT, -sw * 0.42)
		_set_bone_delta(sk, "RightUpLeg", Vector3.RIGHT, sw * 0.42)
		_set_bone_delta(sk, "LeftLeg", Vector3.RIGHT, maxf(0.0, sw) * 0.55)
		_set_bone_delta(sk, "RightLeg", Vector3.RIGHT, maxf(0.0, -sw) * 0.55)
		_set_bone_delta(sk, "Hips", Vector3.UP, sw * 0.10)
		_set_bone_delta(sk, "Spine2", Vector3.UP, -sw * 0.12)
		_set_bone_euler(sk, "LeftArm", Vector3(sw * 0.25, 0.0, -0.55))
		_set_bone_euler(sk, "RightArm", Vector3(-sw * 0.25, 0.0, 0.55))
		_set_bone_delta(sk, "Head", Vector3.UP, sin(w * 0.5) * 0.06)
	elif _preview_motion == "twirl":
		_char.rotation.y += dt * 4.2
		_set_bone_delta(sk, "LeftArm", Vector3.FORWARD, -0.42)
		_set_bone_delta(sk, "RightArm", Vector3.FORWARD, 0.42)


static func _set_bone_delta(sk: Skeleton3D, bone_name: String, axis_char: Vector3, angle_rad: float) -> void:
	_apply_bone_quat(sk, bone_name, Quaternion(axis_char.normalized(), angle_rad))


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


func _process(delta: float) -> void:
	_step_preview_motion(delta)
	if _whip_rem > 0.001 and _char != null:
		var step := minf(_whip_rem, delta * (4.0 + _whip_rem * 1.4))
		_char.rotation.y += step
		_whip_rem -= step
	_stat_accum += delta
	if _stat_accum >= 0.25 and _char != null and _lbl_cloth != null:
		_stat_accum = 0.0
		var st := _char.get_cloth_stats()
		_lbl_cloth.text = "粒子: %d | 边: %d | 耗时: %.2f ms" % [
			int(st.get("active_particles", 0)),
			int(st.get("active_edges", 0)),
			float(st.get("last_step_ms", 0.0)),
		]


func _apply_top_colors() -> void:
	_char.set_colors("outer", _col_c1.color, _col_c2.color)
	_char.set_colors("topouter", _col_c1.color, _col_c2.color)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = clampf(_dist * 0.9, 0.35, 6.0); _update_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = clampf(_dist * 1.1, 0.35, 6.0); _update_camera()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.008
		_pitch = clampf(_pitch - mm.relative.y * 0.008, -1.2, 1.2)
		_update_camera()


func _update_camera() -> void:
	_cam_rig.position = Vector3(0.0, _target_y, 0.0)
	_cam_rig.rotation = Vector3(_pitch, _yaw, 0.0)
	_cam.position = Vector3(0.0, 0.0, _dist)
