extends Node3D
class_name EvePdCharacter

## EVE PaperDoll 人物模型与服装运行时控制器（不含捏脸雕刻）。
## 负责加载男女主骨架、装配服装/头发/配件网格、调用乒乓 GPU 合成器烘焙 4 张图集，
## 并按 PortraitTools 规则绑定着色器与 CutMask 防穿模参数。

signal rebuilt

const SHADER_AVATAR := preload("res://scripts/visual/paperdoll/pd_avatar_brdf.gdshader")
const SHADER_AVATAR_TRANS := preload("res://scripts/visual/paperdoll/pd_avatar_trans.gdshader")
const SHADER_HAIR_OPAQUE := preload("res://scripts/visual/paperdoll/pd_hair_opaque.gdshader")
const SHADER_HAIR_TRANS := preload("res://scripts/visual/paperdoll/pd_hair_trans.gdshader")
const SHADER_EYE := preload("res://scripts/visual/paperdoll/pd_eye.gdshader")
const SHADER_GLASS := preload("res://scripts/visual/paperdoll/pd_glass.gdshader")
const SHADER_BASIC := preload("res://scripts/visual/paperdoll/pd_basic.gdshader")

var gender: String = "female"
var hair_darkness: float = 0.25
var auto_fill_nude: bool = true
var atlas_size: Vector2i = Vector2i(1024, 512)
var mask_size: Vector2i = Vector2i(512, 256)
var cloth_enabled: bool = true
var wind_velocity: Vector3 = Vector3(1.1, 0.0, 0.35)
var wind_turbulence: float = 0.55

var _modifiers: Array[Dictionary] = []
var _active_modifiers: Array[Dictionary] = []
var _skel_root: Node3D = null
var _skeleton: Skeleton3D = null
var _parts_root: Node3D = null
var _compositor: EvePdCompositor = null
var _cloth: EvePdCloth = null
var _cloth_debug := false
var _atlases: Dictionary = {} # diffuse, specular, normal, mask -> ImageTexture
var _rebuild_gen := 0
var _rebuild_queued := false
## 同一进程内复用烘焙结果：大厅每次重进都会重新实例化角色，但图集只由 DNA 决定。
const ATLAS_CACHE_LIMIT := 8
static var _atlas_cache: Dictionary = {}


func _ready() -> void:
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		atlas_size = Vector2i(mini(atlas_size.x, 512), mini(atlas_size.y, 256))
		mask_size = Vector2i(mini(mask_size.x, 512), mini(mask_size.y, 256))
	_ensure_nodes()


func _process(delta: float) -> void:
	if _cloth != null and cloth_enabled:
		_cloth.step_sim(delta)


func set_cloth_enabled(v: bool) -> void:
	cloth_enabled = v
	if _cloth != null:
		_cloth.set_enabled(v)


func set_wind(vel: Vector3, turbulence: float = -1.0) -> void:
	wind_velocity = vel
	if turbulence >= 0.0:
		wind_turbulence = turbulence
	if _cloth != null:
		_cloth.set_wind(vel, turbulence)


func set_cloth_debug_colliders(v: bool) -> void:
	_cloth_debug = v
	if _cloth != null:
		_cloth.set_debug_colliders(v)


func reset_cloth() -> void:
	if _cloth != null:
		_cloth.reset()


func get_cloth_stats() -> Dictionary:
	if _cloth == null:
		return {"enabled": cloth_enabled, "mesh_count": 0, "active_particles": 0, "active_edges": 0, "collider_count": 0, "max_disp_m": 0.0, "last_step_ms": 0.0, "meshes": []}
	return _cloth.get_stats()


func step_cloth_manual(dt: float) -> void:
	if _cloth != null and cloth_enabled:
		_cloth.step_sim(dt)


func get_skeleton() -> Skeleton3D:
	return _skeleton


func _ensure_nodes() -> void:
	if _compositor == null:
		_compositor = EvePdCompositor.new()
		_compositor.name = "Compositor"
		add_child(_compositor)
	if _parts_root == null:
		_parts_root = Node3D.new()
		_parts_root.name = "Parts"
		add_child(_parts_root)


func get_atlases() -> Dictionary:
	return _atlases


func get_active_modifiers() -> Array[Dictionary]:
	return _active_modifiers


func load_preset(id_or_path: String) -> bool:
	var dna := EvePdCatalog.load_preset(id_or_path)
	if dna.is_empty():
		return false
	load_dna(dna)
	return true


func load_dna(dna: Dictionary) -> void:
	gender = String(dna.get("gender", "female")).to_lower()
	hair_darkness = float(dna.get("hair_darkness", 0.25))
	auto_fill_nude = bool(dna.get("auto_fill_nude", true))
	_modifiers.clear()
	for m in dna.get("modifiers", []):
		if m is Dictionary:
			_modifiers.append((m as Dictionary).duplicate(true))
	if dna.has("skin_tone"):
		set_skin_tone(dna["skin_tone"], false)
	rebuild_deferred()


func to_dna(id: String = "custom_character") -> Dictionary:
	return {
		"schema_version": 1,
		"id": id,
		"name": id,
		"gender": gender,
		"hair_darkness": hair_darkness,
		"auto_fill_nude": auto_fill_nude,
		"modifiers": _modifiers.duplicate(true),
	}


func set_part(respath: String, color_variation: String = "", colors: Array = [], weight: float = 1.0, trigger_rebuild: bool = true) -> void:
	var rp := respath.to_lower().strip_edges()
	if not EvePdCatalog.has_part(gender, rp):
		return
	var part := EvePdCatalog.get_part(gender, rp)
	var cat := String(part.get("category", rp.split("/")[0]))
	var grp := String(part.get("group", ""))
	# 替换同 category（若含 group 则替换同 category/group）
	for i in range(_modifiers.size() - 1, -1, -1):
		var m := _modifiers[i]
		var mp := String(m.get("path", "")).to_lower()
		var mc := String(m.get("category", mp.split("/")[0]))
		if mc == cat:
			if grp.is_empty():
				_modifiers.remove_at(i)
			elif mp.begins_with(cat + "/" + grp + "/"):
				_modifiers.remove_at(i)
	var entry := {"path": rp, "category": cat, "weight": weight, "tuck": true}
	if not color_variation.is_empty():
		entry["color_variation"] = color_variation
	if not colors.is_empty():
		entry["colors"] = colors
	_modifiers.append(entry)
	if trigger_rebuild:
		rebuild_deferred()


func remove_category(category_or_group: String, trigger_rebuild: bool = true) -> void:
	var k := category_or_group.to_lower().strip_edges()
	for i in range(_modifiers.size() - 1, -1, -1):
		var mp := String(_modifiers[i].get("path", "")).to_lower()
		var mc := String(_modifiers[i].get("category", mp.split("/")[0]))
		if mc == k or mp == k or mp.begins_with(k + "/"):
			_modifiers.remove_at(i)
	if trigger_rebuild:
		rebuild_deferred()


func set_colors(category_or_path: String, c1: Color, c2: Color = Color(0.5, 0.5, 0.5, 1.0), c3: Color = Color(0.5, 0.5, 0.5, 1.0), trigger_rebuild: bool = true) -> void:
	var k := category_or_path.to_lower().strip_edges()
	var arr := [[c1.r, c1.g, c1.b, c1.a], [c2.r, c2.g, c2.b, c2.a], [c3.r, c3.g, c3.b, c3.a]]
	for m in _modifiers:
		var mp := String(m.get("path", "")).to_lower()
		var mc := String(m.get("category", mp.split("/")[0]))
		if mc == k or mp == k or mp.begins_with(k + "/"):
			m["colors"] = arr.duplicate(true)
			m.erase("color_variation")
	if trigger_rebuild:
		rebuild_deferred()


func set_pattern(category_or_path: String, pattern_id: String, pattern_colors: Array = [], uv_xform: Array = [0.0, 0.0, 4.0, 4.0], rot_deg: float = 0.0, trigger_rebuild: bool = true) -> void:
	var k := category_or_path.to_lower().strip_edges()
	for m in _modifiers:
		var mp := String(m.get("path", "")).to_lower()
		var mc := String(m.get("category", mp.split("/")[0]))
		if mc == k or mp == k or mp.begins_with(k + "/"):
			m["pattern"] = pattern_id
			if not pattern_colors.is_empty():
				m["pattern_colors"] = pattern_colors
			m["pattern_transform"] = uv_xform
			m["pattern_rotation"] = rot_deg
	if trigger_rebuild:
		rebuild_deferred()


func set_skin_tone(tone: Variant, trigger_rebuild: bool = true) -> void:
	var rgba := [0.580392, 0.443137, 0.356863, 1.0]
	if tone is String or tone is StringName:
		var map: Dictionary = EvePdCatalog.catalog().get("skin_type_colors", {})
		var key := String(tone).to_lower()
		if map.has(key):
			rgba = map[key]
	elif tone is Color:
		var c := tone as Color
		rgba = [c.r, c.g, c.b, 1.0]
	elif tone is Array and (tone as Array).size() >= 3:
		rgba = [float(tone[0]), float(tone[1]), float(tone[2]), 1.0]
	var found := false
	for m in _modifiers:
		var mc := String(m.get("category", String(m.get("path", "")).split("/")[0])).to_lower()
		if mc == "skintone":
			m["colors"] = [rgba.duplicate(), rgba.duplicate(), rgba.duplicate()]
			found = true
	if not found:
		var tones := EvePdCatalog.list_parts(gender, "skintone")
		if not tones.is_empty():
			_modifiers.append({
				"path": String(tones[0].get("respath", "")),
				"category": "skintone",
				"weight": 1.0,
				"colors": [rgba.duplicate(), rgba.duplicate(), rgba.duplicate()],
			})
	if trigger_rebuild:
		rebuild_deferred()


func set_hair_darkness(v: float, trigger_rebuild: bool = true) -> void:
	hair_darkness = clampf(v, 0.0, 1.0)
	if trigger_rebuild:
		rebuild_deferred()


func rebuild_deferred() -> void:
	if _rebuild_queued:
		return
	_rebuild_queued = true
	call_deferred(&"_run_queued_rebuild")


func _run_queued_rebuild() -> void:
	_rebuild_queued = false
	if not is_instance_valid(self) or not is_inside_tree() or is_queued_for_deletion():
		return
	await rebuild()
	if not is_instance_valid(self) or not is_inside_tree() or is_queued_for_deletion(): return


## 完整异步重建：解析规则 -> 烘焙 4 张图集 -> 加载主骨架与蒙皮网格 -> 绑定材质。
func rebuild() -> void:
	if not is_instance_valid(self) or not is_inside_tree() or is_queued_for_deletion():
		return
	_ensure_nodes()
	_rebuild_gen += 1
	var my_gen := _rebuild_gen

	_active_modifiers = EvePdRules.resolve_active_modifiers(gender, _modifiers, auto_fill_nude)
	var cache_key := [gender, hair_darkness, auto_fill_nude, atlas_size, mask_size, JSON.stringify(_modifiers)]
	var baked: Dictionary = _atlas_cache.get(cache_key, {})
	if baked.is_empty():
		var steps := EvePdRules.build_all_composite_steps(gender, _active_modifiers, hair_darkness)
		baked = await _compositor.bake_all(steps, atlas_size, mask_size)
		if not is_instance_valid(self) or not is_inside_tree() or is_queued_for_deletion(): return
		if my_gen != _rebuild_gen or baked.is_empty():
			return
	else:
		_compositor.cancel()
	# Dictionary preserves insertion order. Refresh recency even on a hit.
	_atlas_cache.erase(cache_key)
	_atlas_cache[cache_key] = baked
	if _atlas_cache.size() > ATLAS_CACHE_LIMIT:
		_atlas_cache.erase(_atlas_cache.keys().front())
	_atlases = baked
	_rebuild_skeleton()
	_rebuild_meshes()
	rebuilt.emit()


func _rebuild_skeleton() -> void:
	if _cloth != null:
		_cloth.clear()
		_cloth = null
	if is_instance_valid(_skel_root):
		if _skel_root.get_parent() == self:
			remove_child(_skel_root)
		_skel_root.queue_free()
		_skel_root = null
		_skeleton = null
	var ps := EvePdCatalog.get_skeleton_scene(gender)
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return
	inst.name = "SkeletonRoot"
	add_child(inst)
	_skel_root = inst
	_skeleton = _find_skeleton(inst)


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null


func _rebuild_meshes() -> void:
	for c in _parts_root.get_children():
		_parts_root.remove_child(c)
		c.queue_free()

	# 仅实例化最后一个带网格的 head 部件，避免 head_generic 与血统头重叠
	var active_head_rp := ""
	for m in _active_modifiers:
		var part: Dictionary = m["part"]
		if String(m["category"]) == "head" and not (part.get("meshes", []) as Array).is_empty():
			active_head_rp = String(m["respath"])

	var brdf_lut := EvePdCatalog.get_shared_texture("brdflibrary.png")
	var ndotl_lut := EvePdCatalog.get_shared_texture("ndotllibrary.png")
	var gen_refl := EvePdCatalog.get_shared_texture("generic_reflection.png")
	var eye_refl := EvePdCatalog.get_shared_texture("eye_reflection.png")
	var glass_refl := EvePdCatalog.get_shared_texture("glass_reflection.png")
	var head_tan := EvePdCatalog.get_shared_texture("headtangents.png")
	var gray50 := EvePdCatalog.get_shared_texture("50gray.png")

	for m in _active_modifiers:
		var part: Dictionary = m["part"]
		var rp := String(m["respath"])
		var cat := String(m["category"])
		if cat == "head" and rp != active_head_rp:
			continue
		if rp.begins_with("dependants/ragdoll/"):
			continue
		var meshes_def: Array = part.get("meshes", [])
		if meshes_def.is_empty():
			continue
		var holder := Node3D.new()
		holder.name = rp.replace("/", "_")
		_parts_root.add_child(holder)

		# 按 .glb 路径分组加载
		var by_glb := {}
		for md in meshes_def:
			var gp := String((md as Dictionary).get("glb", ""))
			if not gp.is_empty():
				if not by_glb.has(gp):
					by_glb[gp] = []
				(by_glb[gp] as Array).append(md)

		for gp in by_glb.keys():
			if not ResourceLoader.exists(String(gp)):
				continue
			var ps := load(String(gp)) as PackedScene
			if ps == null:
				continue
			var inst := ps.instantiate()
			holder.add_child(inst)
			var inst_meshes: Array[MeshInstance3D] = []
			_collect_meshes(inst, inst_meshes)
			if _skeleton == null:
				var found_sk := _find_skeleton(inst)
				if found_sk != null:
					if is_instance_valid(_skel_root) and _skel_root != found_sk:
						_skel_root.queue_free()
					found_sk.reparent(self, false)
					found_sk.name = "MasterSkeleton"
					_skeleton = found_sk
					_skel_root = found_sk
			var md_list: Array = by_glb[gp]
			for md in md_list:
				var mdict: Dictionary = md
				var target_name := String(mdict.get("node_name", mdict.get("name", "")))
				var mi := _match_mesh_instance(inst_meshes, target_name)
				if mi == null or mi.mesh == null:
					continue
				if _skeleton != null and mi.get_parent() != _skeleton:
					var old_skin := mi.skin
					mi.reparent(_skeleton, false)
					mi.skeleton = NodePath("..")
					if old_skin != null:
						mi.skin = old_skin
				mi.set_meta(&"pd_part", rp)
				mi.set_meta(&"pd_cat", cat)
				mi.set_meta(&"pd_mesh_name", String(mdict.get("node_name", mi.name)))
				mi.set_meta(&"pd_glb", String(gp))
				_bind_mesh_materials(mi, mdict, m, brdf_lut, ndotl_lut, gen_refl, eye_refl, glass_refl, head_tan, gray50)
			if _skeleton != null and inst != _skeleton:
				inst.queue_free()

	_rebuild_cloth()


func _rebuild_cloth() -> void:
	if _cloth != null:
		_cloth.clear()
		_cloth = null
	if not is_instance_valid(_skeleton):
		return
	var mod_by_rp := {}
	for m in _active_modifiers:
		mod_by_rp[String(m.get("respath", ""))] = m
	_cloth = EvePdCloth.new(_skeleton, gender)
	_cloth.enabled = cloth_enabled
	_cloth.set_wind(wind_velocity, wind_turbulence)
	for c in _skeleton.get_children():
		if not (c is MeshInstance3D):
			continue
		var mi := c as MeshInstance3D
		if not mi.has_meta(&"pd_part"):
			continue
		var rp := String(mi.get_meta(&"pd_part"))
		var cat := String(mi.get_meta(&"pd_cat", ""))
		var mname := String(mi.get_meta(&"pd_mesh_name", mi.name))
		var glb_p := String(mi.get_meta(&"pd_glb", ""))
		var ov := _load_cloth_override(mod_by_rp.get(rp, {}), glb_p)
		_cloth.register_mesh(mi, rp, cat, mname, ov)
	if _cloth_debug:
		_cloth.set_debug_colliders(true)


func _load_cloth_override(mod_item: Dictionary, glb_path: String) -> Dictionary:
	var out := {}
	var part: Dictionary = mod_item.get("part", {})
	if part.get("cloth") is Dictionary:
		out.merge(part["cloth"] as Dictionary, true)
	if not glb_path.is_empty():
		var cp := glb_path.get_base_dir().path_join("cloth.json")
		if FileAccess.file_exists(cp):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(cp))
			if parsed is Dictionary:
				out.merge(parsed as Dictionary, true)
	var raw_mod: Dictionary = mod_item.get("mod", {})
	if raw_mod.get("cloth") is Dictionary:
		out.merge(raw_mod["cloth"] as Dictionary, true)
	return out


func _collect_meshes(n: Node, out: Array[MeshInstance3D]) -> void:
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c, out)


func _match_mesh_instance(list: Array[MeshInstance3D], target_name: String) -> MeshInstance3D:
	var low := target_name.to_lower()
	for mi in list:
		if mi.name.to_lower() == low:
			return mi
	for mi in list:
		if mi.name.to_lower().begins_with(low) or low.begins_with(mi.name.to_lower()):
			return mi
	return list[0] if list.size() == 1 else null


func _bind_mesh_materials(
	mi: MeshInstance3D,
	mdict: Dictionary,
	mod_item: Dictionary,
	brdf_lut: Texture2D,
	ndotl_lut: Texture2D,
	gen_refl: Texture2D,
	eye_refl: Texture2D,
	glass_refl: Texture2D,
	head_tan: Texture2D,
	gray50: Texture2D
) -> void:
	var cat := String(mod_item.get("category", ""))
	var mesh_name := String(mdict.get("name", ""))
	var areas: Array = mdict.get("areas", [])
	var surfaces: Array = mdict.get("surfaces", [])
	var is_masking_cat := cat in EvePdRules.MASKING_CATEGORIES or cat == "head"
	var diff_t: Texture2D = _atlases.get("diffuse")
	var spec_t: Texture2D = _atlases.get("specular")
	var nrm_t: Texture2D = _atlases.get("normal")
	var mask_t: Texture2D = _atlases.get("mask")

	for si in range(mi.mesh.get_surface_count()):
		var mat_idx := si
		if si < surfaces.size():
			mat_idx = int((surfaces[si] as Dictionary).get("materialIndex", si))
		var area := _find_area(areas, mat_idx)
		var area_name := String(area.get("name", ""))
		var fx_name := String(area.get("effect_name", "")).to_lower()
		var fx_path := String(area.get("effect_path", "")).to_lower()
		var batch := String(area.get("batch", "opaque")).to_lower()
		var params: Dictionary = area.get("params", {})
		var extra_tex: Dictionary = area.get("extra_textures", {})
		var tuv := EvePdRules.resolve_area_uv_rect(mod_item, mesh_name, area_name, fx_name, batch)

		# 跳过纯泪膜/透明叠加层避免空白高光块
		if fx_name.begins_with("c_eyewetness") or fx_path.find("eyewetness") >= 0:
			var empty_m := ShaderMaterial.new()
			empty_m.shader = SHADER_GLASS
			empty_m.set_shader_parameter("diffuse_color", Color(1, 1, 1, 0.0))
			empty_m.set_shader_parameter("transparency_color", Color(1, 1, 1, 0.0))
			mi.set_surface_override_material(si, empty_m)
			mi.visible = not fx_name.begins_with("c_eyewetness") or mi.mesh.get_surface_count() > 1
			continue

		if fx_name.begins_with("c_eyes") or fx_path.find("eyeshader") >= 0:
			var sm := ShaderMaterial.new()
			sm.shader = SHADER_EYE
			sm.set_shader_parameter("diffuse_tex", diff_t)
			sm.set_shader_parameter("specular_tex", spec_t)
			sm.set_shader_parameter("normal_tex", nrm_t)
			sm.set_shader_parameter("eye_refl_tex", eye_refl)
			sm.set_shader_parameter("has_refl", eye_refl != null)
			sm.set_shader_parameter("transform_uv0", tuv)
			sm.set_shader_parameter("diffuse_color", _c4(params.get("MaterialDiffuseColor"), Color.WHITE))
			if params.has("EyeOptions2"):
				sm.set_shader_parameter("eye_options2", _v4(params["EyeOptions2"], Vector4(500, 50, 3.6, 0)))
			mi.set_surface_override_material(si, sm)
			continue

		if fx_path.find("glassshader") >= 0:
			var sm := ShaderMaterial.new()
			sm.shader = SHADER_GLASS
			sm.set_shader_parameter("diffuse_tex", diff_t)
			sm.set_shader_parameter("glass_refl_tex", glass_refl)
			sm.set_shader_parameter("has_refl", glass_refl != null)
			sm.set_shader_parameter("transform_uv0", tuv)
			sm.set_shader_parameter("diffuse_color", _c4(params.get("MaterialDiffuseColor"), Color(0.2, 0.25, 0.3, 0.5)))
			sm.set_shader_parameter("transparency_color", _c4(params.get("GlassTransparencyColor"), Color(0.2, 0.25, 0.3, 0.5)))
			sm.set_shader_parameter("glow_color", _c4(params.get("GlowColor"), Color(0, 0, 0, 0)))
			mi.set_surface_override_material(si, sm)
			continue

		if fx_name.begins_with("c_teeth") or fx_name.begins_with("c_tongue") or fx_path.find("portraitbasic") >= 0:
			var sm := ShaderMaterial.new()
			sm.shader = SHADER_BASIC
			sm.set_shader_parameter("diffuse_tex", diff_t)
			sm.set_shader_parameter("specular_tex", spec_t)
			sm.set_shader_parameter("normal_tex", nrm_t)
			sm.set_shader_parameter("transform_uv0", tuv)
			sm.set_shader_parameter("diffuse_color", _c4(params.get("MaterialDiffuseColor"), Color.WHITE))
			mi.set_surface_override_material(si, sm)
			continue

		if fx_path.find("hair") >= 0 or fx_name.find("hair") >= 0:
			var sm_op := ShaderMaterial.new()
			sm_op.shader = SHADER_HAIR_OPAQUE
			var sm_tr := ShaderMaterial.new()
			sm_tr.shader = SHADER_HAIR_TRANS
			var tan_t := head_tan if fx_name.begins_with("c_hair_head") else gray50
			if extra_tex.has("TangentMap"):
				var et := EvePdCatalog.load_texture(String(extra_tex["TangentMap"]))
				if et != null:
					tan_t = et
			for sm in [sm_op, sm_tr]:
				sm.set_shader_parameter("diffuse_tex", diff_t)
				sm.set_shader_parameter("specular_tex", spec_t)
				sm.set_shader_parameter("normal_tex", nrm_t)
				sm.set_shader_parameter("tangent_tex", tan_t)
				sm.set_shader_parameter("transform_uv0", tuv)
				sm.set_shader_parameter("diffuse_color", _c4(params.get("MaterialDiffuseColor"), Color.WHITE))
				if params.has("HairParameters"):
					sm.set_shader_parameter("hair_params", _v4(params["HairParameters"], Vector4(0.25, 1, 0.25, 0)))
				if params.has("HairSpecularFactors1"):
					sm.set_shader_parameter("hair_spec_factors1", _v4(params["HairSpecularFactors1"], Vector4(1, 0.1, 70, 1)))
				if params.has("HairSpecularColor1"):
					sm.set_shader_parameter("hair_spec_color1", _c4(params["HairSpecularColor1"], Color.WHITE))
				if params.has("HairSpecularFactors2"):
					sm.set_shader_parameter("hair_spec_factors2", _v4(params["HairSpecularFactors2"], Vector4(0.5, -0.1, 100, 1)))
				if params.has("HairSpecularColor2"):
					sm.set_shader_parameter("hair_spec_color2", _c4(params["HairSpecularColor2"], Color.WHITE))
			sm_op.next_pass = sm_tr
			mi.set_surface_override_material(si, sm_op)
			continue

		# 半透明非头发/非眼镜表面（睫毛 Eyelashes、眼影 AO EyeShadow、C_SkinShiny_Tans 贴花带等）
		var low_mname := mesh_name.to_lower()
		var is_lash_or_shadow := low_mname.find("lash") >= 0 or low_mname.find("brow") >= 0 or low_mname.find("eyeshadow") >= 0 or fx_name.find("eyelash") >= 0
		if batch == "transparent" or is_lash_or_shadow:
			var sm_t := ShaderMaterial.new()
			sm_t.shader = SHADER_AVATAR_TRANS
			sm_t.set_shader_parameter("diffuse_tex", diff_t)
			sm_t.set_shader_parameter("specular_tex", spec_t)
			sm_t.set_shader_parameter("normal_tex", nrm_t)
			sm_t.set_shader_parameter("cut_mask_tex", mask_t)
			sm_t.set_shader_parameter("transform_uv0", tuv)
			sm_t.set_shader_parameter("diffuse_color", _c4(params.get("MaterialDiffuseColor"), Color.WHITE))
			sm_t.set_shader_parameter("spec_color", _c4(params.get("MaterialSpecularColor"), Color.WHITE))
			var tcmi := 0.0
			if not is_lash_or_shadow and is_masking_cat and not fx_name.begins_with("c_skin_head"):
				tcmi = 1.0
			sm_t.set_shader_parameter("cut_mask_influence", tcmi)
			mi.set_surface_override_material(si, sm_t)
			continue

		# 默认：Avatar / Cloth BRDF
		var sm := ShaderMaterial.new()
		sm.shader = SHADER_AVATAR
		sm.set_shader_parameter("diffuse_tex", diff_t)
		sm.set_shader_parameter("specular_tex", spec_t)
		sm.set_shader_parameter("normal_tex", nrm_t)
		sm.set_shader_parameter("cut_mask_tex", mask_t)
		sm.set_shader_parameter("brdf_lut", brdf_lut)
		sm.set_shader_parameter("ndotl_lut", ndotl_lut)
		sm.set_shader_parameter("refl_tex", gen_refl)
		sm.set_shader_parameter("has_refl", gen_refl != null)
		var is_skin := fx_name.begins_with("c_skin") and cat in ["head", "topinner", "bottominner", "hands", "feet", "dependants"]
		sm.set_shader_parameter("is_skin", is_skin)
		sm.set_shader_parameter("is_double_mat", fx_path.find("double") >= 0)
		sm.set_shader_parameter("transform_uv0", tuv)
		sm.set_shader_parameter("diffuse_color", _c4(params.get("MaterialDiffuseColor"), Color.WHITE))
		sm.set_shader_parameter("spec_color", _c4(params.get("MaterialSpecularColor"), Color.WHITE))
		if params.has("MaterialSpecularCurve"):
			sm.set_shader_parameter("spec_curve", _v4(params["MaterialSpecularCurve"], Vector4(0, 50, 0, 0)))
		if params.has("MaterialSpecularFactors"):
			sm.set_shader_parameter("spec_factors", _v4(params["MaterialSpecularFactors"], Vector4(1, 0, 0, 0)))
		if params.has("MaterialLibraryID"):
			sm.set_shader_parameter("mat_lib_id", _v4(params["MaterialLibraryID"], Vector4.ZERO))
		if params.has("Material2SpecularColor"):
			sm.set_shader_parameter("mat2_spec_color", _c4(params["Material2SpecularColor"], Color.WHITE))
		if params.has("Material2SpecularCurve"):
			sm.set_shader_parameter("mat2_spec_curve", _v4(params["Material2SpecularCurve"], Vector4(5, 20, 1, 0)))
		if params.has("Material2SpecularFactors"):
			sm.set_shader_parameter("mat2_spec_factors", _v4(params["Material2SpecularFactors"], Vector4(0.5, 1, 0, 0)))
		if params.has("Material2LibraryID"):
			sm.set_shader_parameter("mat2_lib_id", _v4(params["Material2LibraryID"], Vector4.ZERO))
		if params.has("MaterialCutoutColor"):
			sm.set_shader_parameter("cutout_color", _c4(params["MaterialCutoutColor"], Color(0, 0, 0, 0)))
		if params.has("MaterialCubeReflection"):
			sm.set_shader_parameter("cube_refl", _v4(params["MaterialCubeReflection"], Vector4(0, 0, 1, 0)))
		if params.has("MaterialCubeReflectionColor"):
			sm.set_shader_parameter("cube_refl_color", _c4(params["MaterialCubeReflectionColor"], Color.WHITE))
		if params.has("SkinGlowThreshold"):
			sm.set_shader_parameter("skin_glow_threshold", float(params["SkinGlowThreshold"]))
		if params.has("SkinGlowColor"):
			sm.set_shader_parameter("skin_glow_color", _c4(params["SkinGlowColor"], Color.WHITE))

		# CutMaskInfluence：原版 ConfigureMaskedShader（PaperDollFactory.cpp:1815-1846）
		var cmi := 0.0
		var has_cmi := params.has("CutMaskInfluence")
		if has_cmi:
			cmi = float(params["CutMaskInfluence"])
		if is_masking_cat and not fx_name.begins_with("c_skin_head") and cat in ["topinner", "bottominner", "dependants"]:
			if batch == "opaque" and has_cmi:
				cmi = 0.999
			elif batch == "decal" and absf(cmi - 0.85) > 0.001 and absf(cmi - 0.999) > 0.001:
				cmi = 1.01
		sm.set_shader_parameter("cut_mask_influence", cmi)

		if extra_tex.has("NormalDetailMap"):
			var nd := EvePdCatalog.load_texture(String(extra_tex["NormalDetailMap"]))
			if nd != null:
				sm.set_shader_parameter("normal_detail_tex", nd)
				sm.set_shader_parameter("has_normal_detail", true)
				sm.set_shader_parameter("normal_detail_strength", float(params.get("NormalDetailStrength", 0.5)))
				sm.set_shader_parameter("normal_detail_tiling", float(params.get("NormalDetailTiling", 8.0)))

		mi.set_surface_override_material(si, sm)


func _find_area(areas: Array, mat_idx: int) -> Dictionary:
	for a in areas:
		var ai := int((a as Dictionary).get("index", 0))
		var cnt := int((a as Dictionary).get("count", 1))
		if mat_idx >= ai and mat_idx < ai + cnt:
			return a as Dictionary
	return areas[0] as Dictionary if not areas.is_empty() else {}


static func _v4(v: Variant, fb: Vector4) -> Vector4:
	if v is Vector4:
		return v
	if v is Array and (v as Array).size() >= 4:
		return Vector4(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
	if v is Array and (v as Array).size() == 3:
		return Vector4(float(v[0]), float(v[1]), float(v[2]), 1.0)
	return fb


static func _c4(v: Variant, fb: Color) -> Color:
	if v is Color:
		return v
	if v is Array and (v as Array).size() >= 3:
		return Color(float(v[0]), float(v[1]), float(v[2]), float(v[3]) if (v as Array).size() >= 4 else 1.0)
	return fb
