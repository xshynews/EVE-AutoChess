extends RefCounted
class_name EveSofShip

## 舰船 SOF / 1P 皮肤 / 3P SKINR 运行时控制器。
## 可独立挂载任意 `ship_id` 的 `hull.glb`，也由 `EveShipModel.instantiate()` 自动调用。

const SHADERS := {
	"quad": preload("res://scripts/visual/sof/ship_sof_quad.gdshader"),
	"quad_detail": preload("res://scripts/visual/sof/ship_sof_quad_detail.gdshader"),
	"quad_heat": preload("res://scripts/visual/sof/ship_sof_heat.gdshader"),
	"quad_sails": preload("res://scripts/visual/sof/ship_sof_sails.gdshader"),
	"quad_glass": preload("res://scripts/visual/sof/ship_sof_glass.gdshader"),
	"quad_oil": preload("res://scripts/visual/sof/ship_sof_oil.gdshader"),
}

var ship_id: String = ""
var ship_def: Dictionary = {}
static var _live_instances: Array[WeakRef] = []
static var _since_prune := 0
static var _compat_checked: bool = false
static var _is_compat_renderer: bool = false


static func instantiated_count() -> int:
	# 仅统计仍在场景树中的存活节点；历史实例化过不能作为当前战场已走 SOF 的证据。
	var alive: Array[WeakRef] = []
	var in_tree := 0
	for ref in _live_instances:
		var obj: Variant = ref.get_ref() if ref != null else null
		if obj == null or not is_instance_valid(obj):
			continue
		var node := obj as Node3D
		if node == null or node.is_queued_for_deletion():
			continue
		alive.append(ref)
		if node.is_inside_tree(): in_tree += 1
	_live_instances = alive
	_since_prune = 0
	return in_tree


static func _is_compat() -> bool:
	if not _compat_checked:
		_compat_checked = true
		_is_compat_renderer = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	return _is_compat_renderer


static func _to_shader_color(v: Vector3) -> Vector3:
	# [WHY] EVE SOF 配方中的 diffuse/dust 为线性空间数值；Forward+ / Mobile
	#       在着色器内按线性计算后再做 ACES/sRGB 编码，而 gl_compatibility (GLES3)
	#       直接在 sRGB 空间光照与输出，若直接传入线性 0.08~0.15 会让舰船漆黑。
	#       注：fresnel (F0) 保持线性（0.04 绝缘体不被抬成 0.23 泛白，避免冲淡哑光漆饱和度）。
	if not _is_compat():
		return v
	const INV_GAMMA := 1.0 / 2.2
	return Vector3(pow(maxf(v.x, 0.0), INV_GAMMA), pow(maxf(v.y, 0.0), INV_GAMMA), pow(maxf(v.z, 0.0), INV_GAMMA))
var root: Node3D = null
var _area_materials: Array[Dictionary] = [] # [{area_def, mesh_instance, surface, mat: ShaderMaterial, base_shader: String}]
var _attach_root: Node3D = null
var _env_map: Texture2D = null
var _env_intensity: float = 0.72
var _direct_intensity: float = 1.0
var _glow_intensity: float = 1.0
var _dirt_level: float = -0.5
var _current_skin: Dictionary = {}
var _current_slots: Dictionary = {} # "1".."4" -> {diffuse, fresnel, gloss, dust, heat_glow}
var _current_patterns: Array = []
var _current_blend_mode: String = "overlay"
var _current_pbr_mode: String = "sof_4slot"
var _current_shader_override: String = ""
var _current_shader_params: Dictionary = {}
var _current_glow_color: Vector3 = Vector3.ONE
var _current_base_dir: String = ""


static func instantiate(id: StringName, skin: Variant = null, env_map: Texture2D = null) -> Node3D:
	var k := String(id)
	var sdef := EveSofCatalog.get_ship_def(k)
	if sdef.is_empty():
		return null
	var glb_path := String(sdef.get("hull_glb", ""))
	if glb_path.is_empty() or not ResourceLoader.exists(glb_path):
		return null
	var ps: PackedScene = load(glb_path) as PackedScene
	if ps == null:
		return null
	var inst: Node = ps.instantiate()
	var node: Node3D = inst as Node3D
	if node == null:
		node = Node3D.new()
		node.add_child(inst)
	node.name = "SofShip_%s" % k
	var ctrl := EveSofShip.new()
	ctrl._bind(k, sdef, node, env_map)
	if skin != null:
		if skin is String or skin is StringName:
			ctrl.apply_skin_id(String(skin))
		elif skin is Dictionary:
			ctrl.apply_skin(skin)
	node.set_meta(&"sof_controller", ctrl)
	node.set_meta(&"sof_canonical_axes", true)
	node.set_meta(&"sof_ship_id", k)
	_live_instances.append(weakref(node))
	_since_prune += 1
	if _since_prune >= 32: instantiated_count()
	return node


static func controller_of(node: Node) -> EveSofShip:
	if node == null or not node.has_meta(&"sof_controller"):
		return null
	return node.get_meta(&"sof_controller") as EveSofShip


func _bind(id: String, sdef: Dictionary, node: Node3D, env_map: Texture2D) -> void:
	ship_id = id
	ship_def = sdef
	root = node
	_dirt_level = float(sdef.get("initial_dirt_level", -0.5))
	_env_map = EveSofCatalog.to_mipmapped_env(env_map if env_map != null else EveSofCatalog.get_default_env_map())

	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(node, meshes)
	if meshes.is_empty():
		return
	var mi := meshes[0]
	var mesh: Mesh = mi.mesh
	if mesh == null:
		return

	# 用 surfaceIndex -> materialIndex 匹配 SOF areas
	var surfaces: Array = sdef.get("surfaces", [])
	var areas: Array = sdef.get("areas", [])
	var surf_to_mat_idx := {}
	for s in surfaces:
		surf_to_mat_idx[int(s.get("surfaceIndex", 0))] = int(s.get("materialIndex", 0))

	for si in range(mesh.get_surface_count()):
		var mat_idx: int = int(surf_to_mat_idx.get(si, si))
		var area_def := _find_area_for_mat_index(areas, mat_idx)
		if area_def.is_empty():
			continue
		var sm := _build_area_material(area_def)
		mi.set_surface_override_material(si, sm)
		_area_materials.append({
			"area_def": area_def,
			"mesh_instance": mi,
			"surface": si,
			"mat": sm,
			"base_shader": String(area_def.get("shader", "quad")),
		})

	reset_to_default()


func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)


func _find_area_for_mat_index(areas: Array, mat_idx: int) -> Dictionary:
	for a in areas:
		var ai := int(a.get("area_index", -1))
		var cnt := int(a.get("area_count", 1))
		if mat_idx >= ai and mat_idx < ai + cnt:
			return a
	return areas[0] if not areas.is_empty() else {}


func _build_area_material(area_def: Dictionary, shader_override: String = "", uncached: bool = false, base_dir: String = "") -> ShaderMaterial:
	var base_kind := String(area_def.get("shader", "quad"))
	var skind := shader_override if (not shader_override.is_empty() and shader_override != "standard") else base_kind
	var sh: Shader = null
	if SHADERS.has(skind):
		sh = SHADERS[skind] as Shader
	else:
		sh = EveSofCatalog.load_shader(skind, uncached, base_dir)
	if sh == null:
		sh = SHADERS.get(base_kind, SHADERS["quad"]) as Shader
		skind = base_kind
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_apply_area_textures(sm, area_def.get("textures", {}), skind, uncached, base_dir)
	sm.set_shader_parameter("alpha_cutout", bool(area_def.get("alpha_cutout", false)))
	var ev: Dictionary = area_def.get("extra_vectors", {})
	if ev.has("DetailSelector"):
		sm.set_shader_parameter("detail_selector", _v4(ev["DetailSelector"], Vector4(1, 0, 0, 0)))
	if ev.has("Detail1Data"):
		sm.set_shader_parameter("detail1_data", _v4(ev["Detail1Data"], Vector4(8, 0, 0, 0)))
	if ev.has("Detail2Data"):
		sm.set_shader_parameter("detail2_data", _v4(ev["Detail2Data"], Vector4(16, 0, 0, 0)))
	if ev.has("Detail3Data"):
		sm.set_shader_parameter("detail3_data", _v4(ev["Detail3Data"], Vector4(32, 0, 0, 0)))
	if ev.has("DetailAlbedoColor"):
		sm.set_shader_parameter("detail_albedo", _v3(ev["DetailAlbedoColor"], Vector3(0.5, 0.5, 0.5)))
	if ev.has("DetailFresnelColor"):
		sm.set_shader_parameter("detail_fresnel", _v3(ev["DetailFresnelColor"], Vector3(0.04, 0.04, 0.04)))
	if ev.has("SailsDetailData"):
		sm.set_shader_parameter("sails_detail_data", _v4(ev["SailsDetailData"], Vector4(1, 0, 0, 0)))
	sm.set_shader_parameter("general_data", _v4(area_def.get("general_data", [1, 1, 0, 0]), Vector4(1, 1, 0, 0)))
	sm.set_shader_parameter("glow_color", _v3(area_def.get("glow_color", [1, 1, 1]), Vector3.ONE))
	sm.set_shader_parameter("heat_glow_color", _v3(area_def.get("heat_glow_color", [0, 0, 0]), Vector3.ZERO))
	_apply_lighting_uniforms(sm)
	return sm


func _apply_area_textures(sm: ShaderMaterial, tex_dict: Dictionary, skind: String, uncached: bool = false, base_dir: String = "") -> void:
	var alb := _fetch_tex(tex_dict.get("albedo", ""), uncached, base_dir)
	var nrm := _fetch_tex(tex_dict.get("normal", ""), uncached, base_dir)
	var rmpg := _fetch_tex(tex_dict.get("rmpg", ""), uncached, base_dir)
	var dirt := _fetch_tex(tex_dict.get("dirt", ""), uncached, base_dir)
	var orm := _fetch_tex(tex_dict.get("orm", ""), uncached, base_dir)
	var em := _fetch_tex(tex_dict.get("emissive", ""), uncached, base_dir)
	if alb != null:
		sm.set_shader_parameter("albedo_tex", alb)
	if nrm != null:
		sm.set_shader_parameter("normal_tex", nrm)
	if rmpg != null:
		sm.set_shader_parameter("rmpg_tex", rmpg)
	if dirt != null:
		sm.set_shader_parameter("dirt_tex", dirt)
	if orm != null:
		sm.set_shader_parameter("orm_tex", orm)
		sm.set_shader_parameter("has_orm_tex", true)
	if em != null:
		sm.set_shader_parameter("emissive_tex", em)
		sm.set_shader_parameter("has_emissive_tex", true)
	if skind == "quad":
		var dn := EveSofCatalog.get_common_texture("dirtdetailnoise.png")
		if dn != null:
			sm.set_shader_parameter("dust_noise_tex", dn)
	elif skind == "quad_heat":
		var hn := EveSofCatalog.get_common_texture("noise.png")
		if hn != null:
			sm.set_shader_parameter("heat_noise_tex", hn)
	elif skind == "quad_detail":
		for i in [1, 2, 3]:
			var dt := _fetch_tex(tex_dict.get("detail%d" % i, ""), uncached, base_dir)
			if dt != null:
				sm.set_shader_parameter("detail%d_tex" % i, dt)
	elif skind == "quad_sails":
		var st := _fetch_tex(tex_dict.get("sails_detail", ""), uncached, base_dir)
		if st != null:
			sm.set_shader_parameter("sails_detail_tex", st)
			sm.set_shader_parameter("has_sails_detail", true)
	elif skind == "quad_oil":
		var ot := _fetch_tex(tex_dict.get("oil_lut", ""), uncached, base_dir)
		if ot == null:
			ot = EveSofCatalog.get_common_texture("oil_film_lut.png")
		if ot != null:
			sm.set_shader_parameter("oil_lut_tex", ot)


static func _fetch_tex(val: Variant, uncached: bool, base_dir: String) -> Texture2D:
	if val is Texture2D:
		return val as Texture2D
	var p := String(val)
	if p.is_empty():
		return null
	return EveSofCatalog.load_texture(p, uncached, base_dir)


func _apply_lighting_uniforms(sm: ShaderMaterial) -> void:
	sm.set_shader_parameter("has_env_map", _env_map != null)
	if _env_map != null:
		sm.set_shader_parameter("env_map", _env_map)
	sm.set_shader_parameter("env_intensity", _env_intensity)
	sm.set_shader_parameter("direct_intensity", _direct_intensity)
	sm.set_shader_parameter("glow_intensity", _glow_intensity)
	sm.set_shader_parameter("dirt_level", _dirt_level)


func set_env_map(tex: Texture2D, intensity: float = -1.0) -> void:
	_env_map = EveSofCatalog.to_mipmapped_env(tex)
	if intensity >= 0.0:
		_env_intensity = intensity
	for item in _area_materials:
		_apply_lighting_uniforms(item["mat"] as ShaderMaterial)


func set_lighting(env_int: float, direct_int: float, glow_int: float = 1.0) -> void:
	_env_intensity = env_int
	_direct_intensity = direct_int
	_glow_intensity = glow_int
	for item in _area_materials:
		_apply_lighting_uniforms(item["mat"] as ShaderMaterial)


func set_dirt_level(level: float) -> void:
	_dirt_level = clampf(level, -2.0, 1.0)
	for item in _area_materials:
		(item["mat"] as ShaderMaterial).set_shader_parameter("dirt_level", _dirt_level)


func set_glow_color(col: Variant) -> void:
	_current_glow_color = _v3(col, Vector3.ONE)
	for item in _area_materials:
		(item["mat"] as ShaderMaterial).set_shader_parameter("glow_color", _current_glow_color)


func set_glow_intensity(val: float) -> void:
	_glow_intensity = clampf(val, 0.0, 16.0)
	for item in _area_materials:
		(item["mat"] as ShaderMaterial).set_shader_parameter("glow_intensity", _glow_intensity)


func set_pbr_mode(mode: String) -> void:
	_current_pbr_mode = "full_pbr" if mode == "full_pbr" else "sof_4slot"
	var is_full := _current_pbr_mode == "full_pbr"
	for item in _area_materials:
		var ad: Dictionary = item["area_def"]
		var base_kind := String(item.get("base_shader", ad.get("shader", "quad")))
		var sm: ShaderMaterial = item["mat"]
		# 非玻璃子区在无显式 shader_override 时切到 ship_sof_quad 以统一支持 full_pbr
		if is_full and _current_shader_override.is_empty() and base_kind != "quad" and base_kind != "quad_glass":
			var target_sh := SHADERS["quad"] as Shader
			if sm.shader != target_sh:
				var new_sm := _build_area_material(ad, "quad", false, _current_base_dir)
				for pkey in ["albedo_tex", "normal_tex", "rmpg_tex", "dirt_tex", "orm_tex", "has_orm_tex", "emissive_tex", "has_emissive_tex"]:
					var pv: Variant = sm.get_shader_parameter(pkey)
					if pv != null:
						new_sm.set_shader_parameter(pkey, pv)
				_write_material_slots(new_sm, _current_slots)
				new_sm.set_shader_parameter("glow_color", _current_glow_color)
				_apply_lighting_uniforms(new_sm)
				(item["mesh_instance"] as MeshInstance3D).set_surface_override_material(int(item["surface"]), new_sm)
				item["mat"] = new_sm
				sm = new_sm
		sm.set_shader_parameter("full_pbr", is_full)


func set_shader_override(alias_or_path: String, params: Dictionary = {}, uncached: bool = false) -> void:
	_current_shader_override = "" if (alias_or_path.is_empty() or alias_or_path == "standard") else alias_or_path
	_current_shader_params = params.duplicate(true)
	for item in _area_materials:
		var ad: Dictionary = item["area_def"]
		var base_kind := String(item.get("base_shader", ad.get("shader", "quad")))
		if base_kind == "quad_glass":
			continue
		var target_kind := _current_shader_override if not _current_shader_override.is_empty() else base_kind
		var prev_sm: ShaderMaterial = item["mat"]
		var sm := _build_area_material(ad, target_kind, uncached, _current_base_dir)
		# 保留当前贴图覆写
		for pkey in ["albedo_tex", "normal_tex", "rmpg_tex", "dirt_tex", "orm_tex", "has_orm_tex", "emissive_tex", "has_emissive_tex"]:
			var pv: Variant = prev_sm.get_shader_parameter(pkey)
			if pv != null:
				sm.set_shader_parameter(pkey, pv)
		sm.set_shader_parameter("full_pbr", _current_pbr_mode == "full_pbr")
		_write_material_slots(sm, _current_slots)
		var prev_gd: Variant = prev_sm.get_shader_parameter("general_data")
		if prev_gd != null:
			sm.set_shader_parameter("general_data", prev_gd)
		sm.set_shader_parameter("glow_color", _current_glow_color)
		_apply_shader_params(sm, _current_shader_params, uncached, _current_base_dir)
		_apply_lighting_uniforms(sm)
		(item["mesh_instance"] as MeshInstance3D).set_surface_override_material(int(item["surface"]), sm)
		item["mat"] = sm
	if not _current_patterns.is_empty():
		apply_patterns(_current_patterns, _current_blend_mode, uncached)


func set_shader_param(param_name: String, value: Variant) -> void:
	_current_shader_params[param_name] = value
	for item in _area_materials:
		_apply_single_shader_param(item["mat"] as ShaderMaterial, param_name, value, false, _current_base_dir)


func get_attachment_count() -> int:
	if not is_instance_valid(_attach_root):
		return 0
	var cnt := 0
	for c in _attach_root.get_children():
		if not c.is_queued_for_deletion():
			cnt += 1
	return cnt


func _clear_attachments() -> void:
	if is_instance_valid(_attach_root):
		for c in _attach_root.get_children():
			c.queue_free()


func _apply_attachments(attachments: Array, base_dir: String) -> void:
	_clear_attachments()
	if attachments.is_empty() or not is_instance_valid(root):
		return
	if not is_instance_valid(_attach_root):
		_attach_root = Node3D.new()
		_attach_root.name = "_SkinAttachments"
		root.add_child(_attach_root)
	for i in range(attachments.size()):
		var a_v: Variant = attachments[i]
		if not (a_v is Dictionary):
			continue
		var a: Dictionary = a_v
		var sp := EveSofCatalog.resolve_path(String(a.get("scene", "")), base_dir)
		if sp.is_empty() or not ResourceLoader.exists(sp):
			continue
		var ps := load(sp) as PackedScene
		if ps == null:
			continue
		var inst := ps.instantiate()
		if inst == null:
			continue
		inst.name = String(a.get("name", "Attach_%d" % i))
		if inst is Node3D:
			var n3 := inst as Node3D
			n3.position = _v3(a.get("position", [0, 0, 0]), Vector3.ZERO)
			n3.rotation_degrees = _v3(a.get("rotation_deg", [0, 0, 0]), Vector3.ZERO)
			n3.scale = _v3(a.get("scale", [1, 1, 1]), Vector3.ONE)
		_attach_root.add_child(inst)


func reset_to_default() -> void:
	_clear_attachments()
	_current_skin = {}
	_current_slots.clear()
	_current_patterns.clear()
	_current_blend_mode = "overlay"
	_current_pbr_mode = "sof_4slot"
	_current_shader_override = ""
	_current_shader_params.clear()
	_current_base_dir = ""
	_current_glow_color = Vector3.ONE
	_glow_intensity = 1.0
	_dirt_level = float(ship_def.get("initial_dirt_level", -0.5))
	for item in _area_materials:
		var ad: Dictionary = item["area_def"]
		var base_kind := String(item.get("base_shader", ad.get("shader", "quad")))
		var orig_sh: Shader = SHADERS.get(base_kind, SHADERS["quad"]) as Shader
		var sm: ShaderMaterial = item["mat"]
		if sm.shader != orig_sh:
			sm = _build_area_material(ad, base_kind)
			(item["mesh_instance"] as MeshInstance3D).set_surface_override_material(int(item["surface"]), sm)
			item["mat"] = sm
		sm.set_shader_parameter("full_pbr", false)
		sm.set_shader_parameter("has_orm_tex", false)
		sm.set_shader_parameter("has_emissive_tex", false)
		sm.set_shader_parameter("orm_tex", null)
		sm.set_shader_parameter("emissive_tex", null)
		_apply_area_textures(sm, ad.get("textures", {}), base_kind)
		_write_material_slots(sm, ad.get("materials", {}))
		sm.set_shader_parameter("general_data", _v4(ad.get("general_data", [1, 1, 0, 0]), Vector4(1, 1, 0, 0)))
		var gc := _v3(ad.get("glow_color", [1, 1, 1]), Vector3.ONE)
		sm.set_shader_parameter("glow_color", gc)
		sm.set_shader_parameter("heat_glow_color", _v3(ad.get("heat_glow_color", [0, 0, 0]), Vector3.ZERO))
		sm.set_shader_parameter("pattern_blend_mode", EveSofMath.blend_mode_to_int(String(ad.get("blend_mode", "overlay"))))
		_clear_patterns(sm)
		_apply_lighting_uniforms(sm)
	var base_pats: Array = ship_def.get("patterns", [])
	if not base_pats.is_empty():
		apply_patterns(base_pats, "overlay")
	if not _area_materials.is_empty():
		var ad0: Dictionary = _area_materials[0]["area_def"]
		_current_slots = ad0.get("materials", {}).duplicate(true)
		_current_glow_color = _v3(ad0.get("glow_color", [1, 1, 1]), Vector3.ONE)


func apply_skin_id(skin_id: String) -> bool:
	if skin_id.is_empty() or skin_id == "default":
		reset_to_default()
		return true
	var recipe := EveSofCatalog.load_skin_for_ship(ship_id, skin_id)
	if recipe.is_empty():
		return false
	apply_skin(recipe)
	return true


func apply_skin(recipe: Dictionary, uncached: bool = false, direct_textures: Dictionary = {}) -> void:
	reset_to_default()
	if recipe.is_empty():
		return
	_current_skin = recipe.duplicate(true)
	_current_base_dir = String(recipe.get("_base_dir", ""))
	var faction_id := int(recipe.get("faction_id", ship_def.get("faction_id", EveSofMath.DEFAULT_FALLBACK_FACTION_ID)))

	# 1. 合并材质槽：skinr_slots（经 AREA_MAPS 映射） + materials（直接 1..4 覆盖）
	var merged_slots: Dictionary = {}
	var skinr_slots: Dictionary = recipe.get("skinr_slots", {})
	for sname in ["primary_nanocoating", "secondary_nanocoating", "tertiary_nanocoating", "tech_area"]:
		if skinr_slots.has(sname):
			var idx := EveSofMath.map_faction_material_slot(faction_id, sname)
			if idx >= 1 and idx <= 4:
				merged_slots[str(idx)] = _resolve_material_dict(skinr_slots[sname])
	var raw_mats: Dictionary = recipe.get("materials", {})
	for k in ["1", "2", "3", "4"]:
		if raw_mats.has(k):
			merged_slots[k] = _resolve_material_dict(raw_mats[k])

	var bm_str := String(recipe.get("blend_mode", "overlay"))
	var bm_int := EveSofMath.blend_mode_to_int(bm_str)
	_current_blend_mode = bm_str
	_current_pbr_mode = "full_pbr" if String(recipe.get("pbr_mode", "sof_4slot")) == "full_pbr" else "sof_4slot"
	_current_shader_override = String(recipe.get("shader_override", ""))
	if _current_shader_override == "standard":
		_current_shader_override = ""
	_current_shader_params = (recipe.get("shader_params", {}) as Dictionary).duplicate(true) if recipe.get("shader_params") is Dictionary else {}

	if recipe.has("dirt_level"):
		_dirt_level = float(recipe["dirt_level"])
	if recipe.has("glow_intensity"):
		_glow_intensity = float(recipe["glow_intensity"])
	if recipe.has("glow_color"):
		_current_glow_color = _v3(recipe["glow_color"], Vector3.ONE)

	var ov_by_area := {}
	for ov in recipe.get("area_overrides", []):
		if ov is Dictionary:
			ov_by_area[int(ov.get("area_index", -1))] = ov

	for item in _area_materials:
		var ad: Dictionary = item["area_def"]
		var a_idx := int(ad.get("area_index", 0))
		var sm: ShaderMaterial = item["mat"]
		var base_kind := String(item.get("base_shader", ad.get("shader", "quad")))
		var skind := base_kind
		var ov: Dictionary = ov_by_area.get(a_idx, {})
		if ov.has("shader_override") and not String(ov["shader_override"]).is_empty():
			skind = String(ov["shader_override"])
		elif ov.has("shader") and not String(ov["shader"]).is_empty():
			skind = String(ov["shader"])
		elif not _current_shader_override.is_empty() and base_kind != "quad_glass":
			skind = _current_shader_override

		var area_pbr := String(ov.get("pbr_mode", _current_pbr_mode))
		if area_pbr == "full_pbr" and skind != "quad" and skind != "quad_glass" and not ov.has("shader_override") and _current_shader_override.is_empty():
			skind = "quad"

		if skind != base_kind or uncached:
			sm = _build_area_material(ad, skind, uncached, _current_base_dir)
			(item["mesh_instance"] as MeshInstance3D).set_surface_override_material(int(item["surface"]), sm)
			item["mat"] = sm
		if ov.has("textures") and ov["textures"] is Dictionary:
			_apply_area_textures(sm, ov["textures"] as Dictionary, skind, uncached, _current_base_dir)
		if not direct_textures.is_empty() and base_kind != "quad_glass":
			_apply_area_textures(sm, direct_textures, skind, uncached, _current_base_dir)

		sm.set_shader_parameter("full_pbr", area_pbr == "full_pbr")

		# glass 保持自身材质参数（除非显式 area_override）
		if base_kind != "quad_glass" or ov.has("materials"):
			var area_slots: Dictionary = ad.get("materials", {}).duplicate(true)
			for k in merged_slots.keys():
				area_slots[k] = merged_slots[k]
			if ov.has("materials") and ov["materials"] is Dictionary:
				for k in (ov["materials"] as Dictionary).keys():
					area_slots[str(k)] = _resolve_material_dict((ov["materials"] as Dictionary)[k])
			_write_material_slots(sm, area_slots)
		if recipe.has("general_data"):
			sm.set_shader_parameter("general_data", _v4(recipe["general_data"], Vector4(1, 1, 0, 0)))
		if recipe.has("glow_color"):
			sm.set_shader_parameter("glow_color", _current_glow_color)
		if recipe.has("heat_glow_color") and skind == "quad_heat":
			var hgc := _v3(recipe["heat_glow_color"], Vector3.ZERO)
			if hgc.length_squared() > 0.0:
				sm.set_shader_parameter("heat_glow_color", hgc)
		sm.set_shader_parameter("pattern_blend_mode", bm_int)
		_apply_shader_params(sm, _current_shader_params, uncached, _current_base_dir)
		if ov.has("shader_params") and ov["shader_params"] is Dictionary:
			_apply_shader_params(sm, ov["shader_params"] as Dictionary, uncached, _current_base_dir)
		_apply_lighting_uniforms(sm)

	for k in merged_slots.keys():
		_current_slots[k] = merged_slots[k]

	# 2. 应用图案（最多 2 槽），若 skinr_slots 指定了 pattern_material 则回填
	var pats: Array = []
	var raw_pats: Array = recipe.get("patterns", [])
	for i in range(mini(raw_pats.size(), 2)):
		var p: Dictionary = (raw_pats[i] as Dictionary).duplicate(true)
		var pm_key := "pattern_material" if i == 0 else "secondary_pattern_material"
		if not p.has("material") and skinr_slots.has(pm_key):
			p["material"] = skinr_slots[pm_key]
		pats.append(p)
	if not pats.is_empty():
		apply_patterns(pats, bm_str, uncached)

	# 3. 挂载 3D 挂件
	if recipe.has("attachments") and recipe["attachments"] is Array:
		_apply_attachments(recipe["attachments"] as Array, _current_base_dir)


## 从 DCC 美术包目录直接热加载（无需先执行 pack，自动在内存中合并 rmpg_r/g/b/a 或 ao/roughness/metallic）。
func apply_skin_from_kit_dir(kit_dir: String) -> Dictionary:
	var kd := kit_dir.strip_edges().replace("\\", "/")
	if kd.is_empty():
		return {"ok": false, "error": "空目录"}
	var meta_path := kd.path_join("skin.meta.json")
	if not FileAccess.file_exists(meta_path):
		meta_path = kd.path_join("skin.json")
	if not FileAccess.file_exists(meta_path):
		return {"ok": false, "error": "找不到 skin.meta.json 或 skin.json"}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not (parsed is Dictionary):
		return {"ok": false, "error": "JSON 解析失败: " + meta_path}
	var recipe: Dictionary = (parsed as Dictionary).duplicate(true)
	recipe["_base_dir"] = kd

	var tex_dir := kd.path_join("textures")
	var direct := {}
	var loaded: Array[String] = []
	for pair in [["albedo", "albedo.png"], ["normal", "normal.png"], ["dirt", "dirt.png"], ["emissive", "emissive_rgb.png"], ["emissive", "emissive.png"]]:
		var slot_k := String(pair[0])
		if direct.has(slot_k):
			continue
		var fp := tex_dir.path_join(String(pair[1]))
		if FileAccess.file_exists(fp):
			var t := EveSofCatalog.load_texture(fp, true)
			if t != null:
				direct[slot_k] = t
				loaded.append(String(pair[1]))

	# RMPG：优先直接读 rmpg.png，否则按 rmpg_r/g/b/a 实时打包
	var rmpg_direct := tex_dir.path_join("rmpg.png")
	if FileAccess.file_exists(rmpg_direct):
		var rt := EveSofCatalog.load_texture(rmpg_direct, true)
		if rt != null:
			direct["rmpg"] = rt
			loaded.append("rmpg.png")
	else:
		var packed_rmpg := _pack_channels_image([
			tex_dir.path_join("rmpg_r_roughness.png"),
			tex_dir.path_join("rmpg_g_material_id.png"),
			tex_dir.path_join("rmpg_b_paint_mask.png"),
			tex_dir.path_join("rmpg_a_glow.png"),
		], [255, 0, 0, 0], 1024, 1)
		if packed_rmpg != null:
			direct["rmpg"] = packed_rmpg
			loaded.append("rmpg(r/g/b/a)")

	# ORM：优先 orm.png，否则按 ao/roughness/metallic 打包
	var orm_direct := tex_dir.path_join("orm.png")
	if FileAccess.file_exists(orm_direct):
		var ot := EveSofCatalog.load_texture(orm_direct, true)
		if ot != null:
			direct["orm"] = ot
			loaded.append("orm.png")
	else:
		var packed_orm := _pack_channels_image([
			tex_dir.path_join("ao.png"),
			tex_dir.path_join("roughness.png"),
			tex_dir.path_join("metallic.png"),
			"",
		], [255, 128, 0, 255], 1024)
		if packed_orm != null:
			direct["orm"] = packed_orm
			loaded.append("orm(a/r/m)")

	apply_skin(recipe, true, direct)
	return {"ok": true, "textures_loaded": loaded, "meta_path": meta_path}


static func _pack_channels_image(paths: Array, defaults: Array, max_dim: int = 1024, nearest_channel: int = -1) -> ImageTexture:
	var imgs: Array = [null, null, null, null]
	var w := 0
	var h := 0
	for i in range(4):
		var p := String(paths[i])
		if not p.is_empty() and FileAccess.file_exists(p):
			var im := Image.load_from_file(p)
			if im != null and not im.is_empty():
				imgs[i] = im
				if im.get_width() > w: w = im.get_width()
				if im.get_height() > h: h = im.get_height()
	if w <= 0 or h <= 0:
		return null
	if max_dim > 0 and maxi(w, h) > max_dim:
		var s := float(max_dim) / float(maxi(w, h))
		w = maxi(1, roundi(float(w) * s))
		h = maxi(1, roundi(float(h) * s))
	var ch_bytes: Array = [null, null, null, null]
	for i in range(4):
		if imgs[i] != null:
			var im := imgs[i] as Image
			if im.get_width() != w or im.get_height() != h:
				im.resize(w, h, Image.INTERPOLATE_NEAREST if i == nearest_channel else Image.INTERPOLATE_BILINEAR)
			if im.get_format() != Image.FORMAT_L8:
				# 取 R 通道（避免 MaterialMap 被亮度加权）
				if im.get_format() != Image.FORMAT_RGBA8:
					im.convert(Image.FORMAT_RGBA8)
				var raw := im.get_data()
				var mono := PackedByteArray()
				mono.resize(w * h)
				for px in range(w * h):
					mono[px] = raw[px * 4]
				ch_bytes[i] = mono
			else:
				ch_bytes[i] = im.get_data()
	var n := w * h
	var out := PackedByteArray()
	out.resize(n * 4)
	var d0 := int(defaults[0]); var d1 := int(defaults[1]); var d2 := int(defaults[2]); var d3 := int(defaults[3])
	var has0 := ch_bytes[0] != null; var has1 := ch_bytes[1] != null; var has2 := ch_bytes[2] != null; var has3 := ch_bytes[3] != null
	var b0: PackedByteArray = ch_bytes[0] if has0 else PackedByteArray()
	var b1: PackedByteArray = ch_bytes[1] if has1 else PackedByteArray()
	var b2: PackedByteArray = ch_bytes[2] if has2 else PackedByteArray()
	var b3: PackedByteArray = ch_bytes[3] if has3 else PackedByteArray()
	for px in range(n):
		var o := px * 4
		out[o] = b0[px] if has0 else d0
		out[o + 1] = b1[px] if has1 else d1
		out[o + 2] = b2[px] if has2 else d2
		out[o + 3] = b3[px] if has3 else d3
	var res_img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)
	res_img.generate_mipmaps()
	return ImageTexture.create_from_image(res_img)


func export_recipe(id: String, display_name: String = "") -> Dictionary:
	var rec := {
		"schema_version": 1,
		"id": id,
		"name": display_name if not display_name.is_empty() else id,
		"kind": "custom",
		"ship_ids": [ship_id],
		"pbr_mode": _current_pbr_mode,
		"blend_mode": _current_blend_mode,
		"dirt_level": _dirt_level,
		"glow_intensity": _glow_intensity,
		"glow_color": [_current_glow_color.x, _current_glow_color.y, _current_glow_color.z, 1.0],
		"materials": _current_slots.duplicate(true),
		"patterns": _current_patterns.duplicate(true),
	}
	if not _current_shader_override.is_empty():
		rec["shader_override"] = _current_shader_override
	if not _current_shader_params.is_empty():
		rec["shader_params"] = _current_shader_params.duplicate(true)
	if _current_skin.has("area_overrides") and _current_skin["area_overrides"] is Array and not (_current_skin["area_overrides"] as Array).is_empty():
		rec["area_overrides"] = (_current_skin["area_overrides"] as Array).duplicate(true)
	if _current_skin.has("attachments") and _current_skin["attachments"] is Array and not (_current_skin["attachments"] as Array).is_empty():
		rec["attachments"] = (_current_skin["attachments"] as Array).duplicate(true)
	return rec


func _apply_shader_params(sm: ShaderMaterial, params: Dictionary, uncached: bool, base_dir: String) -> void:
	for k in params.keys():
		_apply_single_shader_param(sm, String(k), params[k], uncached, base_dir)


func _apply_single_shader_param(sm: ShaderMaterial, pname: String, val: Variant, uncached: bool, base_dir: String) -> void:
	if val is Array:
		var a := val as Array
		if a.size() == 2:
			sm.set_shader_parameter(pname, Vector2(float(a[0]), float(a[1])))
		elif a.size() == 3:
			sm.set_shader_parameter(pname, Vector3(float(a[0]), float(a[1]), float(a[2])))
		elif a.size() >= 4:
			sm.set_shader_parameter(pname, Vector4(float(a[0]), float(a[1]), float(a[2]), float(a[3])))
	elif val is String:
		var s := String(val).to_lower()
		if s.ends_with(".png") or s.ends_with(".jpg") or s.ends_with(".jpeg") or s.ends_with(".webp") or s.ends_with(".tga"):
			var t := EveSofCatalog.load_texture(String(val), uncached, base_dir)
			if t != null:
				sm.set_shader_parameter(pname, t)
	elif val is bool or val is int or val is float or val is Color or val is Vector2 or val is Vector3 or val is Vector4 or val is Texture2D:
		sm.set_shader_parameter(pname, val)


func set_material_slot(slot_1_to_4: int, mat_dict: Dictionary) -> void:
	if slot_1_to_4 < 1 or slot_1_to_4 > 4:
		return
	var existing: Dictionary = (_current_slots.get(str(slot_1_to_4), {}) as Dictionary).duplicate(true)
	var resolved := _resolve_material_dict(mat_dict)
	for k in resolved.keys():
		existing[k] = resolved[k]
	_current_slots[str(slot_1_to_4)] = existing
	for item in _area_materials:
		var ad: Dictionary = item["area_def"]
		if String(ad.get("shader", "quad")) == "quad_glass":
			continue
		_write_material_slots(item["mat"] as ShaderMaterial, _current_slots)


func set_pattern_blend_mode(blend_mode_name: String) -> void:
	var bm := EveSofMath.blend_mode_to_int(blend_mode_name)
	for item in _area_materials:
		(item["mat"] as ShaderMaterial).set_shader_parameter("pattern_blend_mode", bm)


func apply_patterns(patterns: Array, blend_mode_name: String = "overlay", uncached: bool = false) -> void:
	_current_patterns = patterns.duplicate(true)
	_current_blend_mode = blend_mode_name
	var center := _v3(ship_def.get("ellipsoid_center", [0, 0, 0]), Vector3.ZERO)
	var radii := _v3(ship_def.get("ellipsoid_radius", [100, 100, 100]), Vector3(100, 100, 100))
	var max_r := maxf(radii.x, maxf(radii.y, radii.z))
	var bm := EveSofMath.blend_mode_to_int(blend_mode_name)

	for item in _area_materials:
		var sm: ShaderMaterial = item["mat"]
		var skind := String((item["area_def"] as Dictionary).get("shader", "quad"))
		if skind == "quad_glass" or skind == "quad_oil":
			continue
		sm.set_shader_parameter("pattern_blend_mode", bm)
		_clear_patterns(sm)
		for i in range(mini(patterns.size(), 2)):
			var slot := i + 1
			var p: Dictionary = patterns[i]
			var tex_path := String(p.get("texture", ""))
			if tex_path.is_empty() and p.has("ref"):
				for sp in EveSofCatalog.list_skinr_patterns():
					if String(sp.get("id", "")) == String(p["ref"]):
						tex_path = String(sp.get("texture", ""))
						break
			var tex := EveSofCatalog.load_texture(tex_path, uncached, _current_base_dir)
			if tex == null:
				continue
			sm.set_shader_parameter("pattern%d_enabled" % slot, true)
			sm.set_shader_parameter("pattern%d_tex" % slot, tex)
			sm.set_shader_parameter("pattern%d_mirrored" % slot, bool(p.get("mirrored", false)))
			sm.set_shader_parameter("pattern%d_clamp_uv" % slot, bool(p.get("clamp_uv", false)))
			sm.set_shader_parameter("pattern%d_proj_u" % slot, EveSofMath.proj_mode_to_int(String(p.get("projection_u", "clamp"))))
			sm.set_shader_parameter("pattern%d_proj_v" % slot, EveSofMath.proj_mode_to_int(String(p.get("projection_v", "clamp"))))
			sm.set_shader_parameter("pattern%d_target" % slot, _v4(p.get("target_areas", [1, 1, 1, 1]), Vector4.ONE))

			var pos := Vector3.ZERO
			var rot := Quaternion.IDENTITY
			var scl := Vector3.ONE * max_r
			if p.has("transform"):
				var tr: Dictionary = p["transform"]
				pos = _v3(tr.get("position", [0, 0, 0]), Vector3.ZERO)
				rot = _quat(tr.get("rotation", [0, 0, 0, 1]))
				scl = _v3(tr.get("scaling", [1, 1, 1]), Vector3.ONE)
			elif p.has("projection"):
				var pr: Dictionary = p["projection"]
				var res := EveSofMath.compute_pattern_projection(
					center, radii,
					float(pr.get("offset_x", 0.0)),
					float(pr.get("offset_y", 0.0)),
					float(pr.get("yaw", 0.5)),
					float(pr.get("pitch", 0.0)),
					float(pr.get("twist", 0.0))
				)
				pos = res["position"]
				rot = res["rotation"]
				var s_mult := float(pr.get("scale_multiplier", max_r))
				var s_val := EveSofMath.ratio_to_pattern_scale(float(pr.get("scale_ratio", 0.5)), s_mult)
				scl = Vector3(s_val, s_val, s_val)
			var inv_xf := EveSofMath.build_inv_mask_transform(pos, rot, scl)
			sm.set_shader_parameter("pattern%d_inv_xform" % slot, inv_xf)

			var pmat := _resolve_material_dict(p.get("material", {}))
			sm.set_shader_parameter("pmtl%d_diffuse" % slot, _to_shader_color(_v3(pmat.get("diffuse", [0.8, 0.8, 0.8]), Vector3(0.8, 0.8, 0.8))))
			sm.set_shader_parameter("pmtl%d_fresnel" % slot, _v3(pmat.get("fresnel", [0.04, 0.04, 0.04]), Vector3(0.04, 0.04, 0.04)))
			sm.set_shader_parameter("pmtl%d_gloss" % slot, float(pmat.get("gloss", 0.5)))


func _clear_patterns(sm: ShaderMaterial) -> void:
	sm.set_shader_parameter("pattern1_enabled", false)
	sm.set_shader_parameter("pattern2_enabled", false)


func _resolve_material_dict(src: Variant) -> Dictionary:
	if not (src is Dictionary):
		return {}
	var d: Dictionary = src
	var base := {}
	if d.has("ref") and not String(d["ref"]).is_empty():
		base = EveSofCatalog.get_material(String(d["ref"])).duplicate(true)
	for k in ["diffuse", "fresnel", "gloss", "dust", "heat_glow"]:
		if d.has(k):
			base[k] = d[k]
	return base


func _write_material_slots(sm: ShaderMaterial, slots: Dictionary) -> void:
	var gloss4 := Vector4(0.4, 0.6, 0.6, 0.8)
	for i in [1, 2, 3, 4]:
		var m: Dictionary = slots.get(str(i), {})
		if m.is_empty():
			continue
		if m.has("diffuse"):
			sm.set_shader_parameter("mtl%d_diffuse" % i, _to_shader_color(_v3(m["diffuse"], Vector3(0.5, 0.5, 0.5))))
		if m.has("fresnel"):
			sm.set_shader_parameter("mtl%d_fresnel" % i, _v3(m["fresnel"], Vector3(0.04, 0.04, 0.04)))
		if m.has("dust"):
			sm.set_shader_parameter("mtl%d_dust" % i, _to_shader_color(_v3(m["dust"], Vector3(0.05, 0.05, 0.05))))
		if m.has("heat_glow"):
			sm.set_shader_parameter("mtl%d_heat" % i, _v4(m["heat_glow"], Vector4(1.0, 0.025, 4.0, 0.002)))
		if m.has("gloss"):
			var g := float(m["gloss"])
			if i == 1: gloss4.x = g
			elif i == 2: gloss4.y = g
			elif i == 3: gloss4.z = g
			else: gloss4.w = g
	sm.set_shader_parameter("mtl_gloss", gloss4)


static func _v3(v: Variant, fb: Vector3) -> Vector3:
	if v is Vector3:
		return v
	if v is Color:
		return Vector3(v.r, v.g, v.b)
	if v is Array and v.size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return fb


static func _v4(v: Variant, fb: Vector4) -> Vector4:
	if v is Vector4:
		return v
	if v is Color:
		return Vector4(v.r, v.g, v.b, v.a)
	if v is Array and v.size() >= 4:
		return Vector4(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
	if v is Array and v.size() == 3:
		return Vector4(float(v[0]), float(v[1]), float(v[2]), 1.0)
	return fb


static func _quat(v: Variant) -> Quaternion:
	if v is Quaternion:
		return v.normalized()
	if v is Array and v.size() >= 4:
		return Quaternion(float(v[0]), float(v[1]), float(v[2]), float(v[3])).normalized()
	return Quaternion.IDENTITY
