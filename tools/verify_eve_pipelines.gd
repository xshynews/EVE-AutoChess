extends Node

## 无头自动化验收：EVE 原生舰船 SOF/SKINR 与人物 PaperDoll 管线。
## 检验项：
##   1. 所有 .gdshader 加载成功且 RID 有效
##   2. EveSofMath 17 派系 AREA_MAPS、图案缩放、灰尘曲线、ComputePatternProjection、EveCustomMask 逆矩阵精确性
##   3. EveSofCatalog 材质库 / SKINR 槽位 / 图案库 / 舰船加载与 1P+自定义皮肤切换
##   4. EveShipModel.instantiate() 向后兼容（prefer_sof=true 返回 SOF 节点且带 sof_canonical_axes；prefer_sof=false 返回旧 glb）
##   5. EvePdRules DesiredOrder / 妆容组排序 / 默认裸模补全 / occludesModifiers 遮蔽 / 4 图集合成步骤构建
##   6. EvePdCharacter 预设加载与异步重建（男/女双性别 + 自定义皮肤/穿搭）

var _passed := 0
var _failed := 0


func _ready() -> void:
	await _run_all()
	print("RESULT passed=%d failed=%d" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _expect(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] " + msg)


func _run_all() -> void:
	# 1. 着色器加载检查
	var shaders := [
		"res://scripts/visual/sof/ship_sof_quad.gdshader",
		"res://scripts/visual/sof/ship_sof_quad_detail.gdshader",
		"res://scripts/visual/sof/ship_sof_heat.gdshader",
		"res://scripts/visual/sof/ship_sof_sails.gdshader",
		"res://scripts/visual/sof/ship_sof_glass.gdshader",
		"res://scripts/visual/sof/ship_sof_oil.gdshader",
		"res://scripts/visual/sof/templates/ship_skin_iridescent.gdshader",
		"res://scripts/visual/sof/templates/ship_skin_pulse_flow.gdshader",
		"res://scripts/visual/sof/templates/ship_skin_galactic.gdshader",
		"res://scripts/visual/sof/templates/ship_skin_hologram.gdshader",
		"res://scripts/visual/paperdoll/pd_composite.gdshader",
		"res://scripts/visual/paperdoll/pd_avatar_brdf.gdshader",
		"res://scripts/visual/paperdoll/pd_avatar_trans.gdshader",
		"res://scripts/visual/paperdoll/pd_hair_opaque.gdshader",
		"res://scripts/visual/paperdoll/pd_hair_trans.gdshader",
		"res://scripts/visual/paperdoll/pd_eye.gdshader",
		"res://scripts/visual/paperdoll/pd_glass.gdshader",
		"res://scripts/visual/paperdoll/pd_basic.gdshader",
	]
	for sp in shaders:
		var sh := load(sp) as Shader
		_expect(sh != null and sh.get_rid().is_valid(), "shader loaded: " + sp)

	# 2. EveSofMath 精确数值验证（对照 ShipCosmeticsDefinitions.cpp）
	_expect(EveSofMath.map_faction_material_slot(500003, "primary_nanocoating") == 4, "Amarr primary -> 4")
	_expect(EveSofMath.map_faction_material_slot(500003, "secondary_nanocoating") == 1, "Amarr secondary -> 1")
	_expect(EveSofMath.map_faction_material_slot(500001, "primary_nanocoating") == 3, "Caldari primary -> 3")
	_expect(EveSofMath.map_faction_material_slot(500002, "primary_nanocoating") == 4, "Minmatar primary -> 4")
	_expect(EveSofMath.map_faction_material_slot(500004, "tertiary_nanocoating") == 1, "Gallente tertiary -> 1")
	_expect(EveSofMath.map_faction_material_slot(999999, "primary_nanocoating") == 4, "Unknown faction fallback Amarr -> 4")

	var s0 := EveSofMath.ratio_to_pattern_scale(0.5, 100.0)
	_expect(is_equal_approx(s0, 100.0), "ratio 0.5 -> 1.0 * mult (got %.4f)" % s0)
	_expect(is_equal_approx(EveSofMath.pattern_scale_to_ratio(s0, 100.0), 0.5), "scale roundtrip 0.5")

	var d_clean := EveSofMath.calc_dirt_level_from_age(1000, 1000)
	_expect(is_equal_approx(d_clean, -2.0), "dirt age=0 -> -2.0 (got %.4f)" % d_clean)
	var d_old := EveSofMath.calc_dirt_level_from_age(0, 6048000000000 * 52) # 1 year
	_expect(d_old > 0.5 and d_old < 0.7, "dirt age=52w in (0.5, 0.7) (got %.4f)" % d_old)

	var proj := EveSofMath.compute_pattern_projection(Vector3(0, 25, -10), Vector3(215, 240, 705), 0.0, 0.0, 0.5, 0.0, 0.0)
	var p_pos: Vector3 = proj["position"]
	var p_rot: Quaternion = proj["rotation"]
	_expect(p_pos.is_finite() and p_rot.is_finite() and is_equal_approx(p_rot.length(), 1.0), "projection finite & unit quat")
	_expect(p_pos.x > 600.0, "yaw=0.5 projects from +X side (got x=%.2f)" % p_pos.x)

	var inv := EveSofMath.build_inv_mask_transform(Vector3(10, 20, 30), Quaternion.IDENTITY, Vector3(2, 4, 8))
	var pt := inv * Vector3(12, 24, 38)
	_expect(pt.is_equal_approx(Vector3(1, 1, 1)), "EveCustomMask inverse transform exact")

	# 3. EveSofCatalog & 全量 52 艘舰船对账、实例化与皮肤切换
	var ships := EveSofCatalog.list_ships()
	var indexed := EveShipAssetIndex.all()
	_expect(indexed.size() == 52, "EveShipAssetIndex has 52 ships (got %d)" % indexed.size())
	_expect(ships.size() == indexed.size(), "exported all %d SOF ships (got %d)" % [indexed.size(), ships.size()])
	_expect(EveSofCatalog.has_ship(&"abaddon"), "has abaddon SOF")
	_expect(EveSofCatalog.has_ship(&"ferox"), "has ferox SOF")
	_expect(EveSofCatalog.has_ship(&"myrmidon"), "has myrmidon SOF")
	_expect(EveSofCatalog.list_skinr_materials().size() > 100, "SKINR materials loaded")
	_expect(EveSofCatalog.list_skinr_patterns().size() >= 10, "SKINR patterns loaded")

	var all_ok_count := 0
	for sa_v in indexed:
		var sa: EveShipAssetIndex.ShipAsset = sa_v
		var sid := sa.id
		if not EveSofCatalog.has_ship(StringName(sid)):
			_expect(false, "missing SOF ship: " + sid)
			continue
		var sdef := EveSofCatalog.get_ship_def(sid)
		var exp_max := maxf(sa.dims[0], maxf(sa.dims[1], sa.dims[2]))
		var got_max := float(sdef.get("max_dim", 0.0))
		if int(sdef.get("type_id", 0)) != sa.typeid:
			_expect(false, "%s type_id mismatch: %d vs %d" % [sid, int(sdef.get("type_id", 0)), sa.typeid])
			continue
		if absf(got_max - exp_max) > 0.5:
			_expect(false, "%s max_dim mismatch: got %.2f expected %.2f" % [sid, got_max, exp_max])
			continue
		var sn := EveSofShip.instantiate(StringName(sid))
		var sctrl := EveSofShip.controller_of(sn)
		if sn == null or sctrl == null or sctrl._area_materials.is_empty() or not bool(sn.get_meta(&"sof_canonical_axes", false)):
			_expect(false, "instantiate failed for SOF ship: " + sid)
			if sn != null: sn.free()
			continue
		var sskins := EveSofCatalog.list_skins_for_ship(sid)
		if sskins.is_empty() or not sctrl.apply_skin_id(String(sskins[0]["id"])):
			_expect(false, "apply first 1P skin failed for SOF ship: " + sid)
			sn.free()
			continue
		sn.free()
		all_ok_count += 1
	_expect(all_ok_count == indexed.size(), "all %d SOF ships instantiated & applied 1P skin cleanly (ok=%d)" % [indexed.size(), all_ok_count])

	var ab := EveSofShip.instantiate(&"abaddon")
	_expect(ab != null, "instantiate abaddon SOF")
	if ab != null:
		add_child(ab)
		_expect(EveSofShip.instantiated_count() == 1, "SOF live instance count == 1 after add_child (got %d)" % EveSofShip.instantiated_count())
		var ctrl := EveSofShip.controller_of(ab)
		_expect(ctrl != null and ctrl._area_materials.size() >= 2, "abaddon has >= 2 SOF area materials")
		_expect(bool(ab.get_meta(&"sof_canonical_axes", false)), "abaddon carries sof_canonical_axes")
		var skins := EveSofCatalog.list_skins_for_ship("abaddon")
		_expect(skins.size() >= 8, "abaddon has >= 8 skins (got %d)" % skins.size())
		if not skins.is_empty():
			_expect(ctrl.apply_skin_id(String(skins[0]["id"])), "apply 1P skin succeeded")
		_expect(ctrl.apply_skin_id("custom_crimson_gold"), "apply custom_crimson_gold succeeded")
		ctrl.set_material_slot(1, {"diffuse": [0.1, 0.2, 0.3], "gloss": 0.8})
		var sm0: ShaderMaterial = ctrl._area_materials[0]["mat"]
		var d1: Vector3 = sm0.get_shader_parameter("mtl1_diffuse")
		_expect(d1.is_equal_approx(Vector3(0.1, 0.2, 0.3)), "slot 1 diffuse updated")
		# 验证全部 5 种 BLEND_MODE 映射
		_expect(EveSofMath.blend_mode_to_int("overlay") == 0, "blend overlay=0")
		_expect(EveSofMath.blend_mode_to_int("subtract") == 1, "blend subtract=1")
		_expect(EveSofMath.blend_mode_to_int("exclusion") == 2, "blend exclusion=2")
		_expect(EveSofMath.blend_mode_to_int("nested") == 3, "blend nested=3")
		_expect(EveSofMath.blend_mode_to_int("nested_inverted") == 4, "blend nested_inverted=4")

		# 3b. 原创皮肤模板 Shader、full_pbr、shader_params、attachments 与 export_recipe 往返
		ctrl.reset_to_default()
		var base_quad_sh: Shader = (ctrl._area_materials[0]["mat"] as ShaderMaterial).shader
		var base_area1_sh: Shader = (ctrl._area_materials[1]["mat"] as ShaderMaterial).shader
		for tpl_skin in ["custom_aurora_iridescent", "custom_void_galactic", "custom_cyber_pulse", "custom_holo_tactical"]:
			_expect(ctrl.apply_skin_id(tpl_skin), "apply template skin: " + tpl_skin)
			var cur_sh: Shader = (ctrl._area_materials[0]["mat"] as ShaderMaterial).shader
			_expect(cur_sh != null and cur_sh != base_quad_sh, tpl_skin + " switches shader away from ship_sof_quad")
		ctrl.reset_to_default()
		_expect((ctrl._area_materials[0]["mat"] as ShaderMaterial).shader == base_quad_sh, "reset_to_default restores area 0 shader")
		_expect((ctrl._area_materials[1]["mat"] as ShaderMaterial).shader == base_area1_sh, "reset_to_default restores area 1 shader")

		# set_material_slot 合并而非清空 fresnel/gloss
		ctrl.set_material_slot(1, {"diffuse": [0.2, 0.3, 0.4], "fresnel": [0.7, 0.5, 0.2], "gloss": 0.85})
		ctrl.set_material_slot(1, {"diffuse": [0.5, 0.1, 0.1]})
		var s1_after: Dictionary = ctrl._current_slots.get("1", {})
		_expect(is_equal_approx(float(s1_after.get("gloss", 0.0)), 0.85), "set_material_slot preserves gloss on diffuse-only edit")

		# full_pbr 覆盖全船非玻璃子区 + shader_override + shader_param
		ctrl.set_pbr_mode("full_pbr")
		for ai_i in range(ctrl._area_materials.size()):
			var asm: ShaderMaterial = ctrl._area_materials[ai_i]["mat"]
			_expect(bool(asm.get_shader_parameter("full_pbr")), "area %d has full_pbr=true" % ai_i)
		ctrl.set_shader_override("iridescent")
		ctrl.set_shader_param("irid_strength", 0.42)
		var irid_v: float = float((ctrl._area_materials[0]["mat"] as ShaderMaterial).get_shader_parameter("irid_strength"))
		_expect(is_equal_approx(irid_v, 0.42), "set_shader_param updates irid_strength (got %.3f)" % irid_v)

		# export_recipe 往返（含 pbr_mode / shader_override / patterns / glow_color）
		ctrl.set_glow_color([1.2, 0.4, 2.5])
		var pats := EveSofCatalog.list_skinr_patterns()
		if not pats.is_empty():
			ctrl.apply_patterns([{"texture": pats[0]["texture"], "material": {"diffuse": [1, 1, 1]}}], "overlay")
		var exported := ctrl.export_recipe("rt_test", "RT Test")
		_expect(String(exported.get("pbr_mode", "")) == "full_pbr", "export_recipe preserves pbr_mode")
		_expect(String(exported.get("shader_override", "")) == "iridescent", "export_recipe preserves shader_override")
		_expect((exported.get("patterns", []) as Array).size() == 1, "export_recipe preserves patterns")
		var egc: Array = exported.get("glow_color", [])
		_expect(egc.size() >= 3 and is_equal_approx(float(egc[0]), 1.2) and is_equal_approx(float(egc[2]), 2.5), "export_recipe preserves glow_color")

		# attachments 挂载与 reset 清理
		ctrl.apply_skin({
			"schema_version": 1,
			"id": "tmp_attach",
			"kind": "custom",
			"attachments": [{"name": "MiniWing", "scene": "res://assets/sof_ships/tristan/hull.glb", "position": [0, 50, 0], "scale": [0.5, 0.5, 0.5]}],
		})
		_expect(ctrl.get_attachment_count() == 1, "attachment mounted (got %d)" % ctrl.get_attachment_count())
		ctrl.reset_to_default()
		_expect(ctrl.get_attachment_count() == 0, "reset_to_default clears attachments")

		# 自包含 DCC Kit 目录热加载校验（在 user:// 原地生成极简临时 Kit，测完立即清理）
		var tmp_kit := ProjectSettings.globalize_path("user://_verify_sof_kit")
		var tmp_tex := tmp_kit.path_join("textures")
		DirAccess.make_dir_recursive_absolute(tmp_tex)
		var f_meta := FileAccess.open(tmp_kit.path_join("skin.meta.json"), FileAccess.WRITE)
		if f_meta != null:
			f_meta.store_string(JSON.stringify({"schema_version": 1, "id": "verify_kit", "kind": "custom", "pbr_mode": "full_pbr"}))
			f_meta.close()
		var tiny_im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		tiny_im.fill(Color(0.5, 0.5, 0.5, 1.0))
		tiny_im.save_png(tmp_tex.path_join("albedo.png"))
		tiny_im.save_png(tmp_tex.path_join("rmpg_a_glow.png"))
		tiny_im.save_png(tmp_tex.path_join("ao.png"))
		var kres := ctrl.apply_skin_from_kit_dir(tmp_kit)
		_expect(bool(kres.get("ok", false)), "apply_skin_from_kit_dir ok (%s)" % str(kres))
		_expect((kres.get("textures_loaded", []) as Array).size() >= 3, "kit loaded >= 3 textures (%s)" % str(kres.get("textures_loaded", [])))
		DirAccess.remove_absolute(tmp_tex.path_join("albedo.png"))
		DirAccess.remove_absolute(tmp_tex.path_join("rmpg_a_glow.png"))
		DirAccess.remove_absolute(tmp_tex.path_join("ao.png"))
		DirAccess.remove_absolute(tmp_tex)
		DirAccess.remove_absolute(tmp_kit.path_join("skin.meta.json"))
		DirAccess.remove_absolute(tmp_kit)
		ab.queue_free()
		await get_tree().process_frame
		_expect(EveSofShip.instantiated_count() == 0, "SOF live instance count returns to 0 after free (got %d)" % EveSofShip.instantiated_count())

	# 4. EveShipModel 向后兼容
	var via_sof := EveShipModel.instantiate(&"abaddon", true, true)
	var via_legacy := EveShipModel.instantiate(&"abaddon", true, false)
	_expect(via_sof != null and via_sof.has_meta(&"sof_canonical_axes"), "EveShipModel prefer_sof=true -> SOF")
	_expect(via_legacy != null and not via_legacy.has_meta(&"sof_canonical_axes"), "EveShipModel prefer_sof=false -> legacy")
	if via_sof != null: via_sof.queue_free()
	if via_legacy != null: via_legacy.queue_free()

	# 5. PaperDoll 规则与排序验证
	_expect(EvePdRules.order_rank("skin") < EvePdRules.order_rank("head"), "skin < head")
	_expect(EvePdRules.order_rank("skintone") < EvePdRules.order_rank("makeup", "eyes"), "skintone < makeup/eyes")
	_expect(EvePdRules.order_rank("makeup", "eyes") < EvePdRules.order_rank("makeup", "eyelashes"), "eyes < eyelashes")
	_expect(EvePdRules.order_rank("topinner") < EvePdRules.order_rank("topouter"), "topinner < topouter")
	_expect(EvePdRules.order_rank("topouter") < EvePdRules.order_rank("outer"), "topouter < outer")

	var gen_f := EvePdCatalog.get_part("female", "head/head_generic")
	var gmaps: Dictionary = gen_f.get("maps", {})
	_expect((gmaps.get("mask", {}) as Dictionary).has("body"), "head_generic has body mask map")
	_expect((gmaps.get("mask", {}) as Dictionary).has("head"), "head_generic has head mask map")

	var presets := EvePdCatalog.list_presets()
	_expect(presets.size() >= 3, "at least 3 character presets (got %d)" % presets.size())

	# 6. PaperDoll 角色实例重建（女 + 男 + 自定义）
	var ch := EvePdCharacter.new()
	add_child(ch)
	for pid in ["amarrfemaleclothing", "civiremaleclothing", "custom_aura_female"]:
		var dna := EvePdCatalog.load_preset(pid)
		_expect(not dna.is_empty(), "load preset " + pid)
		ch.gender = String(dna["gender"])
		ch._modifiers.clear()
		for m in dna["modifiers"]:
			ch._modifiers.append((m as Dictionary).duplicate(true))
		if dna.has("skin_tone"):
			ch.set_skin_tone(dna["skin_tone"], false)
		await ch.rebuild()
		var min_mods := 5 if pid == "custom_aura_female" else 8
		_expect(ch.get_active_modifiers().size() >= min_mods, "%s active modifiers >= %d (got %d)" % [pid, min_mods, ch.get_active_modifiers().size()])
		_expect(ch.get_atlases().size() == 4, "%s baked 4 atlases" % pid)
		_expect(ch._skeleton != null and ch._skeleton.get_bone_count() >= 100, "%s master skeleton bound" % pid)
	# 验证 bodysuitau 遮蔽 torso_nude
	var has_torso_nude := false
	for am in ch.get_active_modifiers():
		if String(am["respath"]).begins_with("topinner/"):
			has_torso_nude = true
	_expect(not has_torso_nude, "bodysuitau occludes topinner/torso_nude")
	# 7. 动态布料与发丝物理验证（EvePdCloth）
	var aura_cloth := ch.get_cloth_stats()
	var aura_names := ",".join(aura_cloth["meshes"] as Array)
	_expect(aura_names.find("bodysuitau") < 0, "bodysuitau is NOT simulated as cloth")
	_expect(aura_names.find("hair_bob_02") >= 0, "hair_bob_02 registered as cloth (%s)" % aura_names)

	# 长袍 + 长发预设
	var robe_dna := EvePdCatalog.load_preset("custom_amarr_robe")
	_expect(not robe_dna.is_empty(), "load custom_amarr_robe preset")
	ch.gender = String(robe_dna["gender"])
	ch._modifiers.clear()
	for m in robe_dna["modifiers"]:
		ch._modifiers.append((m as Dictionary).duplicate(true))
	ch.set_skin_tone(robe_dna["skin_tone"], false)
	await ch.rebuild()
	var rc := ch.get_cloth_stats()
	var rnames := ",".join(rc["meshes"] as Array)
	_expect(int(rc["mesh_count"]) >= 2, "robe preset has >= 2 cloth meshes (%s)" % rnames)
	_expect(int(rc["active_particles"]) >= 200, "robe preset has >= 200 active particles (got %d)" % int(rc["active_particles"]))
	_expect(int(rc["collider_count"]) >= 10, "skeleton capsule colliders built (got %d)" % int(rc["collider_count"]))
	_expect(rnames.find("robef01:robe") >= 0, "robef01 classified as robe (%s)" % rnames)
	_expect(rnames.find("hair_long_01:hair_long") >= 0, "hair_long_01 classified as hair_long (%s)" % rnames)
	_expect(rnames.find("pantsaf01") < 0, "pantsaf01 skipped from cloth")

	# 强侧风步进 40 帧：验证产生真实位移、无 NaN、且严格满足 max_distance 约束
	ch.set_wind(Vector3(3.8, 0.0, 0.6), 0.6)
	for _f in range(40):
		ch.step_cloth_manual(1.0 / 60.0)
	var rc_wind := ch.get_cloth_stats()
	var max_d := float(rc_wind["max_disp_m"])
	_expect(max_d > 0.03 and max_d <= 0.25, "robe+hair wind displacement in (0.03, 0.25] m (got %.4f)" % max_d)
	var all_finite := true
	for entry in ch._cloth.get_mesh_entries():
		for p in entry.pos:
			if not (p as Vector3).is_finite():
				all_finite = false
				break
	_expect(all_finite, "all cloth particle positions finite after strong wind")

	# 骨骼驱动摆动 + 瞬间传送重置检验（直接旋转大腿骨骼驱动布料，不依赖预览木偶脚手架）
	var sk := ch.get_skeleton()
	var l_hip := sk.find_bone("LeftUpLeg") if is_instance_valid(sk) else -1
	var r_hip := sk.find_bone("RightUpLeg") if is_instance_valid(sk) else -1
	for fi in range(15):
		var sw := sin(float(fi) * 0.32) * 0.42
		if l_hip >= 0:
			sk.set_bone_pose_rotation(l_hip, Quaternion(Vector3.RIGHT, -sw))
		if r_hip >= 0:
			sk.set_bone_pose_rotation(r_hip, Quaternion(Vector3.RIGHT, sw))
		ch.step_cloth_manual(1.0 / 60.0)
	var walk_d := float(ch.get_cloth_stats()["max_disp_m"])
	_expect(walk_d > 0.005 and walk_d <= 0.25, "skeleton motion cloth displacement valid (got %.4f)" % walk_d)
	ch.position = Vector3(10.0, 0.0, 0.0)
	ch.step_cloth_manual(1.0 / 60.0)
	var tp_d := float(ch.get_cloth_stats()["max_disp_m"])
	_expect(is_equal_approx(tp_d, 0.0), "teleport guard resets cloth displacement to 0 (got %.4f)" % tp_d)
	if is_instance_valid(sk):
		sk.reset_bone_poses()
	ch.position = Vector3.ZERO

	# 关闭开关与 ragdoll 占位盒过滤检验
	ch.set_cloth_enabled(false)
	_expect(not bool(ch.get_cloth_stats()["enabled"]), "set_cloth_enabled(false) toggles off")
	var has_ragdoll_mesh := false
	for c in ch._skeleton.get_children():
		if c is MeshInstance3D and String(c.get_meta(&"pd_part", "")).begins_with("dependants/ragdoll/"):
			has_ragdoll_mesh = true
	_expect(not has_ragdoll_mesh, "dependants/ragdoll dummy cubes skipped from rendering")
	ch.queue_free()
