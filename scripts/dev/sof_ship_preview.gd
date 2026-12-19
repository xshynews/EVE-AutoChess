extends Node3D

## 舰船 SOF / 1P 皮肤 / 3P SKINR / DCC 原创皮肤包交互式预览与热重载工作台。
## 支持：
##   - 舰船 / 1P 与自定义皮肤切换 / 对比原版开关 / 星云 IBL 切换
##   - PBR 模式（sof_4slot / full_pbr）、模板 Shader 切换、自发光色与强度
##   - 完整 4 槽材质编辑（Diffuse / Fresnel / Gloss / 4 种质感预设 / 官方 1,347 材质检索）
##   - 双槽 SKINR 图案投影与 5 种 BLEND_MODE
##   - DCC Skin Kit 目录直连与自动热重载（每 0.8s 轮询修改时间，无需先 pack 或重新导入）
##   - 完整配方保存到 user://custom_skins/ 与 512×320 缩略图导出

const ENV_MAPS := {
	"Amarr A03": "res://assets/backgrounds/amarr-a03-nebula-4096.png",
	"Caldari C02": "res://assets/backgrounds/caldari-c02-nebula-4096.png",
	"Caldari C07": "res://assets/backgrounds/caldari-c07-nebula-4096.png",
	"Gallente G03": "res://assets/backgrounds/gallente-g03-nebula-4096.png",
	"None (Gradient)": "",
}

const BLEND_MODES: PackedStringArray = ["overlay", "subtract", "exclusion", "nested", "nested_inverted"]
const SHADER_TEMPLATES: PackedStringArray = ["standard", "iridescent", "pulse_flow", "galactic", "hologram", "quad_oil"]
const PBR_MODES: PackedStringArray = ["sof_4slot", "full_pbr"]
const FINISH_PRESETS := {
	"哑光": {"fresnel": [0.03, 0.03, 0.03], "gloss": 0.22},
	"烤漆": {"fresnel": [0.055, 0.055, 0.06], "gloss": 0.72},
	"金属": {"fresnel": [0.58, 0.60, 0.64], "gloss": 0.78},
	"镀铬": {"fresnel": [0.92, 0.94, 0.97], "gloss": 0.94},
}
const HOT_RELOAD_INTERVAL := 0.8

var _pivot: Node3D
var _cam_rig: Node3D
var _cam: Camera3D
var _ship_node: Node3D
var _ctrl: EveSofShip
var _yaw := 0.65
var _pitch := -0.25
var _dist := 4.5
var _dragging := false
var _auto_spin := true
var _syncing_ui := false
var _active_slot := 1

var _panel: PanelContainer
var _scroll: ScrollContainer
var _opt_ship: OptionButton
var _opt_skin: OptionButton
var _btn_compare: CheckButton
var _opt_env: OptionButton
var _opt_pbr: OptionButton
var _opt_shader: OptionButton
var _col_glow: ColorPickerButton
var _sld_glow_int: HSlider
var _slot_btns: Array[Button] = []
var _col_diffuse: ColorPickerButton
var _col_fresnel: ColorPickerButton
var _sld_gloss: HSlider
var _edt_mat_search: LineEdit
var _opt_mat_lib: OptionButton
var _opt_pat1: OptionButton
var _opt_blend: OptionButton
var _chk_mirror: CheckBox
var _sld_yaw: HSlider
var _sld_pitch: HSlider
var _sld_scale: HSlider
var _sld_dirt: HSlider
var _col_pat: ColorPickerButton
var _edt_kit_dir: LineEdit
var _chk_hot_reload: CheckBox
var _dlg_kit: FileDialog
var _lbl_status: Label

var _skin_entries: Array[Dictionary] = []
var _patterns: Array = []
var _compare_snapshot: Dictionary = {}
var _compare_was_kit := ""
var _active_kit_dir := ""
var _kit_mtimes: Dictionary = {}
var _reload_accum := 0.0
var _ui_canvas: CanvasLayer


func _ready() -> void:
	_setup_scene()
	_setup_ui()
	get_viewport().size_changed.connect(_fit_panel_height)
	_fit_panel_height()
	var ships := EveSofCatalog.list_ships()
	for s in ships:
		_opt_ship.add_item(s)
	_patterns = EveSofCatalog.list_skinr_patterns()
	_opt_pat1.add_item("(None)")
	for p in _patterns:
		_opt_pat1.add_item(String(p.get("id", "")))
	_refresh_material_search("")
	if not ships.is_empty():
		_load_ship(ships[0])


func _setup_scene() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var smat := PanoramaSkyMaterial.new()
	smat.panorama = EveSofCatalog.load_texture(ENV_MAPS["Amarr A03"])
	sky.sky_material = smat
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.15
	env.glow_hdr_threshold = 1.35
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 2.6
	sun.light_color = Color(1.0, 0.96, 0.90)
	sun.rotation_degrees = Vector3(-35, 42, 0)
	add_child(sun)

	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.75
	rim.light_color = Color(0.65, 0.80, 1.0)
	rim.rotation_degrees = Vector3(20, -135, 0)
	add_child(rim)

	_pivot = Node3D.new()
	add_child(_pivot)

	_cam_rig = Node3D.new()
	add_child(_cam_rig)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.near = 0.05
	_cam.far = 500.0
	_cam_rig.add_child(_cam)
	_update_camera()


func _setup_ui() -> void:
	_ui_canvas = CanvasLayer.new()
	add_child(_ui_canvas)

	_panel = PanelContainer.new()
	_panel.position = Vector2(12, 12)
	_panel.custom_minimum_size = Vector2(332, 200)
	_panel.size = Vector2(332, 610)
	_ui_canvas.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_panel.add_child(margin)

	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(_scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	_scroll.add_child(vb)

	var title := Label.new()
	title.text = "EVE SOF / SKINR / DCC 预览台"
	vb.add_child(title)

	_opt_ship = OptionButton.new()
	_opt_ship.item_selected.connect(func(i: int): _load_ship(_opt_ship.get_item_text(i)))
	vb.add_child(_row("舰船", _opt_ship))

	_opt_skin = OptionButton.new()
	_opt_skin.clip_text = true
	_opt_skin.item_selected.connect(_on_skin_selected)
	vb.add_child(_row("皮肤", _opt_skin))

	var top_hb := HBoxContainer.new()
	var chk_spin := CheckBox.new()
	chk_spin.text = "自动旋转"
	chk_spin.button_pressed = _auto_spin
	chk_spin.toggled.connect(func(v: bool): _auto_spin = v)
	top_hb.add_child(chk_spin)

	_btn_compare = CheckButton.new()
	_btn_compare.text = "对比原版"
	_btn_compare.toggled.connect(_on_compare_toggled)
	top_hb.add_child(_btn_compare)
	vb.add_child(top_hb)

	_opt_env = OptionButton.new()
	for k in ENV_MAPS.keys():
		_opt_env.add_item(k)
	_opt_env.item_selected.connect(_on_env_selected)
	vb.add_child(_row("星云 IBL", _opt_env))

	# --- 渲染模式 / Shader / 自发光 / 击杀 ---
	vb.add_child(HSeparator.new())
	var sec_sh := Label.new()
	sec_sh.text = "着色器与自发光"
	vb.add_child(sec_sh)

	_opt_pbr = OptionButton.new()
	for m in PBR_MODES:
		_opt_pbr.add_item(m)
	_opt_pbr.item_selected.connect(func(i: int):
		if not _syncing_ui and _ctrl != null:
			_ctrl.set_pbr_mode(PBR_MODES[i]))
	vb.add_child(_row("PBR 模式", _opt_pbr))

	_opt_shader = OptionButton.new()
	for st in SHADER_TEMPLATES:
		_opt_shader.add_item(st)
	_opt_shader.item_selected.connect(func(i: int):
		if not _syncing_ui and _ctrl != null:
			_ctrl.set_shader_override(SHADER_TEMPLATES[i]))
	vb.add_child(_row("模板 Shader", _opt_shader))

	var glow_hb := HBoxContainer.new()
	_col_glow = ColorPickerButton.new()
	_col_glow.custom_minimum_size = Vector2(54, 24)
	_col_glow.color = Color.WHITE
	_col_glow.color_changed.connect(func(c: Color):
		if not _syncing_ui and _ctrl != null:
			var lin := c.srgb_to_linear()
			_ctrl.set_glow_color([lin.r, lin.g, lin.b]))
	glow_hb.add_child(_col_glow)
	_sld_glow_int = _slider(0.0, 6.0, 1.0, func(v: float):
		if not _syncing_ui and _ctrl != null:
			_ctrl.set_glow_intensity(v))
	_sld_glow_int.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	glow_hb.add_child(_sld_glow_int)
	vb.add_child(_row("自发光/强", glow_hb))

	# --- 4 槽材质编辑器 ---
	vb.add_child(HSeparator.new())
	var s_lbl := Label.new()
	s_lbl.text = "4 槽材质编辑 (Diffuse / Fresnel / Gloss)"
	vb.add_child(s_lbl)

	var slot_hb := HBoxContainer.new()
	for i in range(4):
		var b := Button.new()
		b.text = "Mtl%d" % (i + 1)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var slot := i + 1
		b.pressed.connect(func(): _select_slot(slot))
		slot_hb.add_child(b)
		_slot_btns.append(b)
	vb.add_child(slot_hb)

	var df_hb := HBoxContainer.new()
	_col_diffuse = ColorPickerButton.new()
	_col_diffuse.custom_minimum_size = Vector2(72, 24)
	_col_diffuse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col_diffuse.color_changed.connect(func(c: Color):
		if not _syncing_ui and _ctrl != null:
			var lin := c.srgb_to_linear()
			_ctrl.set_material_slot(_active_slot, {"diffuse": [lin.r, lin.g, lin.b]})
			_update_slot_button_tint())
	_col_fresnel = ColorPickerButton.new()
	_col_fresnel.custom_minimum_size = Vector2(72, 24)
	_col_fresnel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_col_fresnel.color_changed.connect(func(c: Color):
		if not _syncing_ui and _ctrl != null:
			var lin := c.srgb_to_linear()
			_ctrl.set_material_slot(_active_slot, {"fresnel": [lin.r, lin.g, lin.b]}))
	var ld := Label.new(); ld.text = "D"
	var lf := Label.new(); lf.text = "F"
	df_hb.add_child(ld); df_hb.add_child(_col_diffuse); df_hb.add_child(lf); df_hb.add_child(_col_fresnel)
	vb.add_child(_row("漫反/菲涅", df_hb))

	_sld_gloss = _slider(0.0, 1.0, 0.6, func(v: float):
		if not _syncing_ui and _ctrl != null:
			_ctrl.set_material_slot(_active_slot, {"gloss": v}))
	vb.add_child(_row("光泽 Gloss", _sld_gloss))

	var pre_hb := HBoxContainer.new()
	for pname in FINISH_PRESETS.keys():
		var pb := Button.new()
		pb.text = pname
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pdict: Dictionary = FINISH_PRESETS[pname]
		pb.pressed.connect(func():
			if _ctrl != null:
				_ctrl.set_material_slot(_active_slot, pdict.duplicate(true))
				_sync_active_slot_controls())
		pre_hb.add_child(pb)
	vb.add_child(pre_hb)

	_edt_mat_search = LineEdit.new()
	_edt_mat_search.placeholder_text = "检索官方 1,347 材质 (如 gold / satin)..."
	_edt_mat_search.text_changed.connect(_refresh_material_search)
	vb.add_child(_edt_mat_search)

	var ml_hb := HBoxContainer.new()
	_opt_mat_lib = OptionButton.new()
	_opt_mat_lib.clip_text = true
	_opt_mat_lib.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var btn_apply_mat := Button.new()
	btn_apply_mat.text = "套用"
	btn_apply_mat.pressed.connect(_on_apply_library_material)
	ml_hb.add_child(_opt_mat_lib)
	ml_hb.add_child(btn_apply_mat)
	vb.add_child(ml_hb)

	# --- SKINR 图案 ---
	vb.add_child(HSeparator.new())
	_opt_pat1 = OptionButton.new()
	_opt_pat1.clip_text = true
	_opt_pat1.item_selected.connect(func(_i: int): _apply_custom_pattern())
	vb.add_child(_row("图案 1", _opt_pat1))

	_col_pat = ColorPickerButton.new()
	_col_pat.custom_minimum_size = Vector2(60, 24)
	_col_pat.color = Color(0.95, 0.72, 0.22)
	_col_pat.color_changed.connect(func(_c: Color): _apply_custom_pattern())
	vb.add_child(_row("图案色", _col_pat))

	_opt_blend = OptionButton.new()
	for bm in BLEND_MODES:
		_opt_blend.add_item(bm)
	_opt_blend.item_selected.connect(func(_i: int): _apply_custom_pattern())
	vb.add_child(_row("混合模式", _opt_blend))

	_chk_mirror = CheckBox.new()
	_chk_mirror.text = "镜像投影"
	_chk_mirror.button_pressed = true
	_chk_mirror.toggled.connect(func(_v: bool): _apply_custom_pattern())
	vb.add_child(_chk_mirror)

	_sld_yaw = _slider(-1.0, 1.0, 0.5, func(_v: float): _apply_custom_pattern())
	_sld_pitch = _slider(-0.95, 0.95, 0.0, func(_v: float): _apply_custom_pattern())
	_sld_scale = _slider(0.05, 1.0, 0.45, func(_v: float): _apply_custom_pattern())
	_sld_dirt = _slider(-1.0, 1.0, -0.5, func(v: float):
		if not _syncing_ui and _ctrl != null: _ctrl.set_dirt_level(v))
	vb.add_child(_row("Yaw", _sld_yaw))
	vb.add_child(_row("Pitch", _sld_pitch))
	vb.add_child(_row("Scale", _sld_scale))
	vb.add_child(_row("灰尘", _sld_dirt))

	# --- DCC Kit 热重载 ---
	vb.add_child(HSeparator.new())
	var sec_kit := Label.new()
	sec_kit.text = "DCC Kit 热重载（免 pack）"
	vb.add_child(sec_kit)

	var kp_hb := HBoxContainer.new()
	_edt_kit_dir = LineEdit.new()
	_edt_kit_dir.placeholder_text = "选择含 skin.meta.json 的目录"
	_edt_kit_dir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var btn_browse := Button.new()
	btn_browse.text = "浏览"
	btn_browse.pressed.connect(func(): _dlg_kit.popup_centered(Vector2i(720, 460)))
	kp_hb.add_child(_edt_kit_dir)
	kp_hb.add_child(btn_browse)
	vb.add_child(kp_hb)

	var kb_hb := HBoxContainer.new()
	var btn_load_kit := Button.new()
	btn_load_kit.text = "加载 Kit"
	btn_load_kit.pressed.connect(func(): _load_kit_dir(_edt_kit_dir.text))
	var btn_reload_kit := Button.new()
	btn_reload_kit.text = "立即重载"
	btn_reload_kit.pressed.connect(func():
		var d := _active_kit_dir if not _active_kit_dir.is_empty() else _edt_kit_dir.text
		_load_kit_dir(d))
	_chk_hot_reload = CheckBox.new()
	_chk_hot_reload.text = "自动"
	_chk_hot_reload.button_pressed = true
	kb_hb.add_child(btn_load_kit)
	kb_hb.add_child(btn_reload_kit)
	kb_hb.add_child(_chk_hot_reload)
	vb.add_child(kb_hb)

	_dlg_kit = FileDialog.new()
	_dlg_kit.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_dlg_kit.access = FileDialog.ACCESS_FILESYSTEM
	_dlg_kit.dir_selected.connect(func(d: String):
		_edt_kit_dir.text = d
		_load_kit_dir(d))
	_ui_canvas.add_child(_dlg_kit)

	# --- 保存 / 导出缩略图 ---
	vb.add_child(HSeparator.new())
	var sv_hb := HBoxContainer.new()
	var btn_save := Button.new()
	btn_save.text = "保存 JSON"
	btn_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_save.pressed.connect(_on_save_custom)
	var btn_thumb := Button.new()
	btn_thumb.text = "导出缩略图"
	btn_thumb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_thumb.pressed.connect(_on_export_thumbnail)
	sv_hb.add_child(btn_save)
	sv_hb.add_child(btn_thumb)
	vb.add_child(sv_hb)

	_lbl_status = Label.new()
	_lbl_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_lbl_status)

	_select_slot(1)


func _fit_panel_height() -> void:
	if _panel == null or get_viewport() == null:
		return
	var vh := get_viewport().get_visible_rect().size.y
	var target_h := clampf(vh - 24.0, 260.0, 610.0)
	_panel.size = Vector2(332.0, target_h)
	_panel.custom_minimum_size = Vector2(332.0, target_h)


func _row(lbl_text: String, ctrl: Control) -> HBoxContainer:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = lbl_text
	l.custom_minimum_size = Vector2(78, 0)
	hb.add_child(l)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(ctrl)
	return hb


func _slider(mn: float, mx: float, val: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = 0.01
	s.value = val
	s.value_changed.connect(cb)
	return s


func _select_slot(slot: int) -> void:
	_active_slot = clampi(slot, 1, 4)
	for i in range(_slot_btns.size()):
		_slot_btns[i].set_pressed_no_signal(i + 1 == _active_slot)
	_sync_active_slot_controls()


func _update_slot_button_tint() -> void:
	if _ctrl == null:
		return
	for i in range(_slot_btns.size()):
		var m: Dictionary = _ctrl._current_slots.get(str(i + 1), {})
		var d: Array = m.get("diffuse", [0.5, 0.5, 0.5])
		if d.size() >= 3:
			var sc := Color(clampf(float(d[0]), 0.0, 1.0), clampf(float(d[1]), 0.0, 1.0), clampf(float(d[2]), 0.0, 1.0)).linear_to_srgb()
			_slot_btns[i].modulate = sc.lerp(Color.WHITE, 0.35)


func _sync_active_slot_controls() -> void:
	if _ctrl == null:
		return
	_syncing_ui = true
	var m: Dictionary = _ctrl._current_slots.get(str(_active_slot), {})
	var d: Array = m.get("diffuse", [0.5, 0.5, 0.5])
	if d.size() >= 3:
		_col_diffuse.color = Color(clampf(float(d[0]), 0.0, 1.0), clampf(float(d[1]), 0.0, 1.0), clampf(float(d[2]), 0.0, 1.0)).linear_to_srgb()
	var f: Array = m.get("fresnel", [0.05, 0.05, 0.05])
	if f.size() >= 3:
		_col_fresnel.color = Color(clampf(float(f[0]), 0.0, 1.0), clampf(float(f[1]), 0.0, 1.0), clampf(float(f[2]), 0.0, 1.0)).linear_to_srgb()
	_sld_gloss.value = clampf(float(m.get("gloss", 0.6)), 0.0, 1.0)
	_syncing_ui = false


func _sync_all_controls_from_ctrl() -> void:
	if _ctrl == null:
		return
	_syncing_ui = true
	_opt_pbr.selected = maxi(0, PBR_MODES.find(_ctrl._current_pbr_mode))
	var sh_key := "standard" if _ctrl._current_shader_override.is_empty() else _ctrl._current_shader_override
	var sh_idx := SHADER_TEMPLATES.find(sh_key)
	_opt_shader.selected = sh_idx if sh_idx >= 0 else 0
	var gc := _ctrl._current_glow_color
	var g_peak := maxf(1.0, maxf(gc.x, maxf(gc.y, gc.z)))
	_col_glow.color = Color(clampf(gc.x / g_peak, 0.0, 1.0), clampf(gc.y / g_peak, 0.0, 1.0), clampf(gc.z / g_peak, 0.0, 1.0)).linear_to_srgb()
	_sld_glow_int.value = clampf(_ctrl._glow_intensity, 0.0, 6.0)
	_sld_dirt.value = clampf(_ctrl._dirt_level, -1.0, 1.0)
	_syncing_ui = false
	_update_slot_button_tint()
	_sync_active_slot_controls()


func _refresh_material_search(query: String) -> void:
	_opt_mat_lib.clear()
	var names := EveSofCatalog.list_all_material_names(query, false)
	var limit := mini(names.size(), 60)
	for i in range(limit):
		_opt_mat_lib.add_item(names[i])
	if names.is_empty():
		_opt_mat_lib.add_item("(无匹配)")


func _on_apply_library_material() -> void:
	if _ctrl == null or _opt_mat_lib.selected < 0:
		return
	var nm := _opt_mat_lib.get_item_text(_opt_mat_lib.selected)
	if nm == "(无匹配)":
		return
	var md := EveSofCatalog.get_material(nm)
	if md.is_empty():
		return
	_ctrl.set_material_slot(_active_slot, md.duplicate(true))
	_update_slot_button_tint()
	_sync_active_slot_controls()
	_lbl_status.text = "Mtl%d <- %s" % [_active_slot, nm]


func _load_ship(id: String) -> void:
	if is_instance_valid(_ship_node):
		_ship_node.queue_free()
	_btn_compare.set_pressed_no_signal(false)
	_compare_snapshot.clear()
	_active_kit_dir = ""
	_kit_mtimes.clear()
	_ship_node = EveSofShip.instantiate(StringName(id))
	if _ship_node == null:
		_lbl_status.text = "加载失败: " + id
		return
	_ctrl = EveSofShip.controller_of(_ship_node)
	var max_d := float(_ctrl.ship_def.get("max_dim", 100.0))
	var sc := 3.0 / maxf(max_d, 0.01)
	_ship_node.scale = Vector3.ONE * sc
	_pivot.add_child(_ship_node)
	_opt_skin.clear()
	_opt_skin.add_item("default")
	_skin_entries = EveSofCatalog.list_skins_for_ship(id)
	for e in _skin_entries:
		_opt_skin.add_item(String(e.get("name", e.get("id", ""))))
	_on_env_selected(_opt_env.selected)
	_sync_all_controls_from_ctrl()
	_lbl_status.text = "%s | %d 套皮肤" % [id, _skin_entries.size()]


func _on_skin_selected(i: int) -> void:
	if _ctrl == null:
		return
	_btn_compare.set_pressed_no_signal(false)
	_compare_snapshot.clear()
	_active_kit_dir = ""
	_kit_mtimes.clear()
	if i == 0:
		_ctrl.reset_to_default()
	else:
		var e: Dictionary = _skin_entries[i - 1]
		_ctrl.apply_skin_id(String(e.get("id", "")))
	_sync_all_controls_from_ctrl()


func _on_compare_toggled(show_default: bool) -> void:
	if _ctrl == null:
		return
	if show_default:
		_compare_snapshot = _ctrl.export_recipe("_compare_tmp")
		_compare_was_kit = _active_kit_dir
		_ctrl.reset_to_default()
		_lbl_status.text = "对比模式：显示原版默认涂装"
	else:
		if not _compare_was_kit.is_empty():
			_load_kit_dir(_compare_was_kit)
		elif not _compare_snapshot.is_empty():
			_ctrl.apply_skin(_compare_snapshot)
		_compare_snapshot.clear()
		_compare_was_kit = ""
		_sync_all_controls_from_ctrl()
		_lbl_status.text = "已恢复编辑涂装"


func _on_env_selected(i: int) -> void:
	if i < 0 or _ctrl == null:
		return
	var key := _opt_env.get_item_text(i)
	var p := String(ENV_MAPS.get(key, ""))
	var tex := EveSofCatalog.load_texture(p) if not p.is_empty() else null
	_ctrl.set_env_map(tex)
	for c in get_children():
		if c is WorldEnvironment:
			var smat := (c as WorldEnvironment).environment.sky.sky_material as PanoramaSkyMaterial
			if smat != null:
				smat.panorama = tex


func _apply_custom_pattern() -> void:
	if _syncing_ui or _ctrl == null:
		return
	var bm: String = BLEND_MODES[maxi(0, _opt_blend.selected)]
	if _opt_pat1.selected <= 0:
		_ctrl.apply_patterns([], bm)
		return
	var pinfo: Dictionary = _patterns[_opt_pat1.selected - 1]
	var lin := _col_pat.color.srgb_to_linear()
	_ctrl.apply_patterns([{
		"texture": pinfo.get("texture", ""),
		"mirrored": _chk_mirror.button_pressed,
		"projection_u": pinfo.get("projection_u", "clamp"),
		"projection_v": pinfo.get("projection_v", "clamp"),
		"target_areas": [1, 1, 1, 1],
		"projection": {
			"yaw": _sld_yaw.value,
			"pitch": _sld_pitch.value,
			"twist": 0.0,
			"offset_x": 0.0,
			"offset_y": 0.0,
			"scale_ratio": _sld_scale.value,
		},
		"material": {"diffuse": [lin.r, lin.g, lin.b], "fresnel": [0.06, 0.06, 0.06], "gloss": 0.75},
	}], bm)


func _load_kit_dir(kit_dir: String) -> void:
	if _ctrl == null:
		return
	var kd := kit_dir.strip_edges().replace("\\", "/")
	if kd.is_empty():
		_lbl_status.text = "请先指定 Kit 目录"
		return
	var res := _ctrl.apply_skin_from_kit_dir(kd)
	if not bool(res.get("ok", false)):
		_lbl_status.text = "Kit 加载失败: " + String(res.get("error", "未知错误"))
		return
	_active_kit_dir = kd
	_kit_mtimes = _scan_kit_mtimes(kd)
	_btn_compare.set_pressed_no_signal(false)
	_sync_all_controls_from_ctrl()
	var loaded: Array = res.get("textures_loaded", [])
	_lbl_status.text = "Kit 已重载 (%d 张贴图): %s" % [loaded.size(), ", ".join(loaded)]


func _scan_kit_mtimes(kit_dir: String) -> Dictionary:
	var out := {}
	for fn in ["skin.meta.json", "skin.json"]:
		var fp := kit_dir.path_join(fn)
		if FileAccess.file_exists(fp):
			out[fp] = FileAccess.get_modified_time(fp)
	var da := DirAccess.open(kit_dir)
	if da != null:
		da.list_dir_begin()
		while true:
			var fn := da.get_next()
			if fn.is_empty():
				break
			if not da.current_is_dir() and fn.ends_with(".gdshader"):
				var fp := kit_dir.path_join(fn)
				out[fp] = FileAccess.get_modified_time(fp)
		da.list_dir_end()
	var td := kit_dir.path_join("textures")
	var tda := DirAccess.open(td)
	if tda != null:
		tda.list_dir_begin()
		while true:
			var fn := tda.get_next()
			if fn.is_empty():
				break
			if not tda.current_is_dir() and (fn.ends_with(".png") or fn.ends_with(".gdshader")):
				var fp := td.path_join(fn)
				out[fp] = FileAccess.get_modified_time(fp)
		tda.list_dir_end()
	return out


func _on_save_custom() -> void:
	if _ctrl == null:
		return
	var sid := "custom_%s_%d" % [_ctrl.ship_id, Time.get_unix_time_from_system()]
	var recipe := _ctrl.export_recipe(sid, "Custom " + _ctrl.ship_id)
	var saved := EveSofCatalog.save_custom_skin(recipe)
	_lbl_status.text = "已保存: " + saved


func _on_export_thumbnail() -> void:
	if _ctrl == null:
		return
	DirAccess.make_dir_recursive_absolute(EveSofCatalog.USER_SKINS_DIR)
	_ui_canvas.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_ui_canvas.visible = true
	if img == null or img.is_empty():
		_lbl_status.text = "缩略图导出失败（当前后端无帧缓冲图像）"
		return
	img.resize(512, 320, Image.INTERPOLATE_LANCZOS)
	var fp := "%sthumb_%s_%d.png" % [EveSofCatalog.USER_SKINS_DIR, _ctrl.ship_id, Time.get_unix_time_from_system()]
	img.save_png(fp)
	_lbl_status.text = "已导出缩略图: " + fp


func _process(delta: float) -> void:
	if _auto_spin and is_instance_valid(_pivot):
		_pivot.rotate_y(delta * 0.25)
	if _chk_hot_reload != null and _chk_hot_reload.button_pressed and not _active_kit_dir.is_empty() and not _btn_compare.button_pressed:
		_reload_accum += delta
		if _reload_accum >= HOT_RELOAD_INTERVAL:
			_reload_accum = 0.0
			var cur := _scan_kit_mtimes(_active_kit_dir)
			if cur != _kit_mtimes:
				_load_kit_dir(_active_kit_dir)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = clampf(_dist * 0.9, 1.0, 20.0)
			_update_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = clampf(_dist * 1.1, 1.0, 20.0)
			_update_camera()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.008
		_pitch = clampf(_pitch - mm.relative.y * 0.008, -1.45, 1.45)
		_update_camera()


func _update_camera() -> void:
	_cam_rig.rotation = Vector3(_pitch, _yaw, 0.0)
	_cam.position = Vector3(0.0, 0.0, _dist)
