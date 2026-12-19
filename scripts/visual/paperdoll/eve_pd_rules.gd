extends RefCounted
class_name EvePdRules

## EVE PaperDoll 排序、冲突、遮蔽与 4 图集（Diffuse/Specular/Normal/Mask）合成步骤构建器。
## 忠实对照 PaperDollDefinitions.cpp 与 PaperDollFactory.cpp:414-722。

const ATLAS_UVS := {
	"body": [0.0, 0.0, 0.5, 1.0],
	"head": [0.5, 0.0, 1.0, 0.5],
	"hair": [0.5, 0.5, 0.75, 1.0],
	"accessories": [0.75, 0.5, 1.0, 1.0],
}

const DESIRED_ORDER := [
	"skin", "head", "dependants", "archetypes", "bodyshapes", "skintype", "skintone",
	"tattoo", "makeup", "scars", "beard", "bottominner", "topinner",
	"bottomunderweartucked", "bottomunderwear", "bottomtight", "topunderweartucked",
	"sockstucked", "bottommiddle", "topunderwear", "socks", "handsinner",
	"feettucked", "bottomoutertucked", "toptight", "topmiddle", "bottomouter",
	"feet", "accessories", "hands", "topouter", "hair", "outer",
]

const MAKEUP_GROUPS := [
	"implants", "eyes", "eyeshadow", "eyebrowbase", "eyebrows",
	"scarring", "freckles", "blush", "eyelashes", "augmentations",
]

const DEFAULT_NUDE_PARTS := [
	"head/head_generic",
	"bottominner/legs_nude",
	"feet/feet_nude",
	"hands/hands_nude",
	"dependants/sleeveslower/standard",
	"dependants/sleevesupper/standard",
	"topinner/torso_nude",
]

const MASKING_CATEGORIES := [
	"feet", "outer", "topinner", "topmiddle", "toptight", "topouter",
	"hands", "bottominner", "bottomouter", "dependants",
]

const CLEAN_MATERIAL_CATEGORIES := [
	"outer", "topouter", "feet", "bottomouter", "hands", "accessories",
]

const SKIN_OVERLAY_CATS := [
	"skintone", "skintype", "makeup", "tattoo", "scars", "bodyshapes", "facemodifiers", "archetypes",
]

const MID_GRAY := [0.5, 0.5, 0.5, 1.0]

# OpMode IDs (与 pd_composite.gdshader 一致)
const OP_CLEAR := 0
const OP_COPY := 1
const OP_SIMPLE := 2
const OP_COLORIZED := 3
const OP_COLORIZED_COPY := 4
const OP_PATTERN := 5
const OP_MASKED_NORMAL := 6
const OP_TWIST_NORMAL := 7
const OP_ALPHA_SUB := 8
const OP_ALPHA_ADD_MASK := 9
const OP_ALPHA_ADD_ZONES := 10
const OP_EXPAND_OPAQUE := 11


static func order_rank(category: String, group: String = "") -> int:
	var idx := DESIRED_ORDER.find(category.to_lower())
	if idx < 0:
		idx = 999
	var sub := 50
	if category.to_lower() == "makeup" and not group.is_empty():
		var gi := MAKEUP_GROUPS.find(group.to_lower())
		if gi >= 0:
			sub = gi
	return idx * 100 + sub


## 返回按 DesiredOrder 排序的已解析 modifier 列表：
## [{mod: Dictionary, part: Dictionary, category, group, respath, weight, tuck, colors, spec_colors, pattern, ...}]
static func resolve_active_modifiers(gender: String, raw_mods: Array, auto_fill_nude: bool = true) -> Array[Dictionary]:
	var g := gender.to_lower()
	var list: Array[Dictionary] = []
	var has_cat := {}

	for rm in raw_mods:
		if not (rm is Dictionary):
			continue
		var rp := String(rm.get("path", "")).to_lower().strip_edges()
		if rp.is_empty() or not EvePdCatalog.has_part(g, rp):
			continue
		var part := EvePdCatalog.get_part(g, rp)
		var cat := String(rm.get("category", part.get("category", rp.split("/")[0]))).to_lower()
		var grp := String(part.get("group", "")).to_lower()
		if cat in ["facemodifiers", "archetypes", "bodyshapes", "utilityshapes"]:
			continue
		list.append(_hydrate_modifier(rm, part, cat, grp))
		has_cat[cat] = true

	if auto_fill_nude:
		for np_v in DEFAULT_NUDE_PARTS:
			var np := String(np_v)
			var cat: String = np.split("/")[0]
			var already := false
			for it in list:
				if String(it["respath"]) == np:
					already = true
					break
				if cat != "dependants" and String(it["category"]) == cat:
					already = true
					break
				if cat == "dependants":
					var seg: String = np.split("/")[1]
					if String(it["respath"]).begins_with("dependants/" + seg):
						already = true
						break
			if not already and EvePdCatalog.has_part(g, np):
				var part := EvePdCatalog.get_part(g, np)
				list.append(_hydrate_modifier({"path": np, "weight": 1.0, "tuck": true}, part, cat, String(part.get("group", ""))))

	# 展开非捏脸 dependantModifiers（例如 head/amarr_amarr -> accessories/browbase/aa）
	var has_eyebrow_makeup := false
	var has_browbase := false
	var scan_i := 0
	while scan_i < list.size() and list.size() < 96:
		var it := list[scan_i]
		scan_i += 1
		var irp := String(it["respath"])
		if irp.begins_with("makeup/eyebrows/"):
			has_eyebrow_makeup = true
		elif irp.begins_with("accessories/browbase/"):
			has_browbase = true
		var pmeta: Dictionary = (it["part"] as Dictionary).get("metadata", {})
		for dep_v in pmeta.get("dependantModifiers", []):
			var raw_dep := String(dep_v).to_lower().strip_edges().trim_suffix("'")
			var d_parts := raw_dep.split("###")
			var drp := String(d_parts[0]).split("#")[0].strip_edges()
			if drp.is_empty():
				continue
			var dsegs := drp.split("/")
			var dcat := String(dsegs[0])
			if dcat in ["facemodifiers", "archetypes", "bodyshapes", "utilityshapes"]:
				continue
			if not EvePdCatalog.has_part(g, drp):
				continue
			var dweight := 1.0
			if d_parts.size() >= 2 and String(d_parts[1]).is_valid_float():
				dweight = clampf(float(d_parts[1]), 0.0, 2.0)
			var dup := false
			for ex in list:
				var erp := String(ex["respath"])
				if erp == drp:
					dup = true
					break
				if drp.begins_with("accessories/browbase/") and erp.begins_with("accessories/browbase/"):
					dup = true
					break
				if dcat == "dependants" and dsegs.size() >= 2 and erp.begins_with("dependants/" + String(dsegs[1])):
					dup = true
					break
			if not dup:
				var dpart := EvePdCatalog.get_part(g, drp)
				list.append(_hydrate_modifier({"path": drp, "weight": dweight, "tuck": true}, dpart, dcat, String(dpart.get("group", ""))))

	# 若自定义预设带眉毛贴图但未指定血统头（缺 browbase 眉毛网格），自动补齐首个已导出 browbase
	if has_eyebrow_makeup and not has_browbase:
		for ap in EvePdCatalog.list_parts(g, "accessories"):
			var arp := String((ap as Dictionary).get("respath", ""))
			if arp.begins_with("accessories/browbase/"):
				list.append(_hydrate_modifier({"path": arp, "weight": 1.0, "tuck": true}, ap as Dictionary, "accessories", "browbase"))
				break

	# 收集 occludesModifiers（来自外层服装 metadata.yaml）
	var occluded := {}
	for it in list:
		var part: Dictionary = it["part"]
		var meta: Dictionary = part.get("metadata", {})
		for occ in meta.get("occludesModifiers", []):
			var os := String(occ).to_lower().split("#")[0].strip_edges().trim_suffix("'")
			if not os.is_empty():
				occluded[os] = String(it["respath"])

	var filtered: Array[Dictionary] = []
	for it in list:
		var rp := String(it["respath"])
		var cat := String(it["category"])
		var grp := String(it["group"])
		var is_occ := false
		if occluded.has(rp) and String(occluded[rp]) != rp:
			is_occ = true
		elif occluded.has(cat) and String(occluded[cat]) != rp and cat != "head" and cat != "makeup":
			# 仅遮蔽比遮蔽者层级低的部件
			var occ_by := String(occluded[cat])
			var occ_cat := occ_by.split("/")[0]
			if order_rank(cat, grp) < order_rank(occ_cat):
				is_occ = true
		elif not grp.is_empty() and occluded.has(cat + "/" + grp) and String(occluded[cat + "/" + grp]) != rp:
			is_occ = true
		if not is_occ:
			filtered.append(it)

	filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := order_rank(String(a["category"]), String(a["group"]))
		var rb := order_rank(String(b["category"]), String(b["group"]))
		if ra != rb:
			return ra < rb
		return String(a["respath"]) < String(b["respath"]))
	return filtered


static func _hydrate_modifier(rm: Dictionary, part: Dictionary, cat: String, grp: String) -> Dictionary:
	var colors: Array = [MID_GRAY.duplicate(), MID_GRAY.duplicate(), MID_GRAY.duplicate()]
	var spec_colors: Array = [[1.0, 1.0, 1.0, 1.0], [1.0, 1.0, 1.0, 1.0], [1.0, 1.0, 1.0, 1.0]]
	var pattern := ""
	var pat_colors: Array = []
	var pat_xform := [0.0, 0.0, 1.0, 1.0]
	var pat_rot := 0.0

	var cvars: Dictionary = part.get("color_variations", {})
	var cv_name := String(rm.get("color_variation", "")).to_lower()
	var cv: Dictionary = {}
	if not cv_name.is_empty() and cvars.has(cv_name):
		cv = cvars[cv_name]
	elif cvars.has("default") and not rm.has("colors"):
		cv = cvars["default"]
	if not cv.is_empty():
		if cv.has("colors"):
			colors = _pad_colors(cv["colors"], 3, MID_GRAY)
		if cv.has("specular_colors"):
			spec_colors = _pad_colors(cv["specular_colors"], 3, [1.0, 1.0, 1.0, 1.0])
		if cv.has("pattern"):
			pattern = String(cv["pattern"])
		if cv.has("pattern_colors"):
			pat_colors = _pad_colors(cv["pattern_colors"], 5, MID_GRAY)
		if cv.has("pattern_transform"):
			pat_xform = cv["pattern_transform"]
		if cv.has("pattern_rotation"):
			pat_rot = float(cv["pattern_rotation"])

	if rm.has("colors"):
		colors = _pad_colors(rm["colors"], 3, MID_GRAY)
	if rm.has("specular_colors"):
		spec_colors = _pad_colors(rm["specular_colors"], 3, [1.0, 1.0, 1.0, 1.0])
	if rm.has("pattern"):
		pattern = String(rm["pattern"])
	if rm.has("pattern_colors"):
		pat_colors = _pad_colors(rm["pattern_colors"], 5, MID_GRAY)
	if rm.has("pattern_transform"):
		pat_xform = rm["pattern_transform"]
	if rm.has("pattern_rotation"):
		pat_rot = float(rm["pattern_rotation"])

	return {
		"mod": rm,
		"part": part,
		"respath": String(part.get("respath", "")),
		"category": cat,
		"group": grp,
		"colorize": bool(part.get("colorize", false)),
		"weight": clampf(float(rm.get("weight", 1.0)), 0.0, 2.0),
		"tuck": bool(rm.get("tuck", true)),
		"colors": colors,
		"spec_colors": spec_colors,
		"pattern": pattern,
		"pattern_colors": pat_colors,
		"pattern_transform": pat_xform,
		"pattern_rotation": pat_rot,
	}


static func _pad_colors(arr: Variant, n: int, fb: Array) -> Array:
	var out: Array = []
	if arr is Array:
		for i in range(mini((arr as Array).size(), n)):
			var c: Variant = (arr as Array)[i]
			if c is Array and (c as Array).size() >= 3:
				var cc := [float(c[0]), float(c[1]), float(c[2]), float(c[3]) if (c as Array).size() >= 4 else 1.0]
				out.append(cc)
	while out.size() < n:
		out.append(fb.duplicate())
	return out


static func category_to_part(category: String) -> String:
	var c := category.to_lower()
	if c in ["head", "makeup", "skintype", "skintone", "beard", "scars", "facemodifiers"]:
		return "head"
	if c == "hair":
		return "hair"
	if c == "accessories":
		return "accessories"
	return "body"


## 对照 UVCalculator::ApplyUVs（PaperDollTextureCompositor.cpp:640-725）：
## .black 内保存的 TransformUV0 可能是编辑器默认值（如 Eyelashes/DaShape 残留 [0,0,0.5,1]），
## 运行时统一按 modifier 类别 + area/mesh 名中的 *uv / stubble / c_hair_head 覆写到对应图集象限。
static func resolve_area_uv_rect(mod_item: Dictionary, mesh_name: String, area_name: String, fx_name: String, batch: String) -> Vector4:
	var uv_cat := category_to_part(String(mod_item.get("category", "")))
	var low_area := area_name.to_lower()
	var low_mesh := mesh_name.to_lower()
	var low_fx := fx_name.to_lower()
	var combined := low_area + " " + low_mesh
	if batch == "decal" and uv_cat == "hair" and combined.find("stubble") >= 0:
		uv_cat = "head"
	if low_fx.begins_with("c_hair_head"):
		uv_cat = "head"
	if batch in ["opaque", "decal", "transparent"]:
		for k_v in ["body", "head", "hair", "accessories"]:
			var k := String(k_v)
			if combined.find(k + "uv") >= 0:
				uv_cat = k
				break
	var r := _subrect_for(uv_cat, mod_item)
	return Vector4(float(r[0]), float(r[1]), float(r[2]), float(r[3]))


static func _subrect_for(body_part: String, mod_item: Dictionary = {}) -> Array:
	if body_part != "accessories":
		return ATLAS_UVS.get(body_part, [0.0, 0.0, 1.0, 1.0])
	var acce: Array = ATLAS_UVS["accessories"]
	var w := float(acce[2]) - float(acce[0])
	var h := float(acce[3]) - float(acce[1])
	var meta: Dictionary = (mod_item.get("part", {}) as Dictionary).get("metadata", {})
	var ul: Array = meta.get("ulUVs", [0.0, 0.0])
	var lr: Array = meta.get("lrUVs", [1.0, 1.0])
	if ul.size() >= 2 and lr.size() >= 2:
		return [
			float(acce[0]) + float(ul[0]) * w,
			float(acce[1]) + float(ul[1]) * h,
			float(acce[0]) + float(lr[0]) * w,
			float(acce[1]) + float(lr[1]) * h,
		]
	return acce


static func _map_entry(part: Dictionary, slot: String, body_part: String) -> Dictionary:
	var maps: Dictionary = part.get("maps", {})
	var sm: Dictionary = maps.get(slot, {})
	if sm.has(body_part):
		return sm[body_part]
	return {}


## 返回 {"diffuse": Array, "specular": Array, "normal": Array, "mask": Array}
static func build_all_composite_steps(gender: String, active_mods: Array[Dictionary], hair_darkness: float = 0.0) -> Dictionary:
	var gen_head := EvePdCatalog.get_part(gender, "head/head_generic")
	# 找出主头发色，按 hair_darkness 调整眉毛/胡须（可选）
	var hair_c0: Array = []
	for m in active_mods:
		if String(m["category"]) == "hair":
			hair_c0 = (m["colors"] as Array)[0]
			break

	var tex_mods: Array[Dictionary] = []
	for m in active_mods:
		if float(m["weight"]) > 0.0 and String(m["category"]) != "head":
			var mc := m.duplicate(false)
			if not hair_c0.is_empty() and (String(m["category"]) == "beard" or String(m["group"]) == "eyebrows"):
				var cols: Array = (m["colors"] as Array).duplicate(true)
				var c0: Array = cols[0]
				var is_default_gray := absf(float(c0[0]) - 0.5) < 0.01 and absf(float(c0[1]) - 0.5) < 0.01 and absf(float(c0[2]) - 0.5) < 0.01
				var mix_w := 0.85 if is_default_gray else (0.35 if hair_darkness > 0.001 else 0.0)
				if mix_w > 0.001:
					var fac := lerpf(1.0, 0.45, clampf(hair_darkness, 0.0, 1.0))
					for k in range(3):
						cols[0][k] = lerpf(float(cols[0][k]), float(hair_c0[k]) * fac, mix_w)
					mc["colors"] = cols
			tex_mods.append(mc)

	return {
		"diffuse": _build_map_steps("diffuse", gen_head, tex_mods),
		"specular": _build_map_steps("specular", gen_head, tex_mods),
		"normal": _build_map_steps("normal", gen_head, tex_mods),
		"mask": _build_map_steps("mask", gen_head, tex_mods),
	}


static func _build_map_steps(map_type: String, gen_head: Dictionary, tex_mods: Array[Dictionary]) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	var is_normal := map_type == "normal"
	var clear_col := [0.5, 0.5, 1.0, 0.0] if is_normal else ([1.0, 1.0, 1.0, 1.0] if map_type == "mask" else [0.0, 0.0, 0.0, 0.0])
	steps.append({"op": OP_CLEAR, "clear_color": clear_col})

	var gen_slot := "d" if map_type == "diffuse" else ("s" if map_type == "specular" else ("n" if map_type == "normal" else "mask"))
	for bp_v in ["body", "head", "hair", "accessories"]:
		var bp := String(bp_v)
		if bp == "body" or bp == "head":
			var base_tex := _map_entry(gen_head, gen_slot, bp)
			if not base_tex.is_empty():
				steps.append({
					"op": OP_COPY,
					"subrect": ATLAS_UVS[bp],
					"src": base_tex,
					"blit_as_normal": is_normal,
					"alpha_mult": 0.0 if is_normal else 1.0,
				})
		var add_alpha := (bp == "body")
		if map_type == "diffuse":
			_emit_diffuse(steps, tex_mods, bp, add_alpha)
		elif map_type == "specular":
			_emit_specular(steps, tex_mods, bp, add_alpha)
		elif map_type == "normal":
			_emit_normal(steps, tex_mods, bp, add_alpha)
		else:
			_emit_mask(steps, tex_mods, bp, add_alpha)
	return steps


static func _emit_diffuse(steps: Array[Dictionary], mods: Array[Dictionary], bp: String, add_alpha_in: bool) -> void:
	var add_alpha := add_alpha_in # loop-carried!
	for m in mods:
		var part: Dictionary = m["part"]
		var cat := String(m["category"])
		var grp := String(m["group"])
		var w := float(m["weight"])
		var sr := _subrect_for(bp, m)
		var map_l := _map_entry(part, "l", bp)
		var map_d := _map_entry(part, "d", bp)
		var map_o := _map_entry(part, "o", bp)
		var map_z := _map_entry(part, "z", bp)

		if bool(m["colorize"]) and not map_l.is_empty():
			var skip_alpha := false
			var alpha_test := false
			if cat in SKIN_OVERLAY_CATS and cat != "archetypes":
				if grp.find("implants") >= 0:
					skip_alpha = false; add_alpha = true
				elif grp.find("eyelashes") >= 0 or grp.find("eyebrows") >= 0:
					skip_alpha = false; add_alpha = true; alpha_test = true
				else:
					skip_alpha = true; add_alpha = true
			if cat == "hair" and bp == "head":
				skip_alpha = false; add_alpha = true
			var pat := String(m["pattern"])
			if pat.is_empty() or EvePdCatalog.get_pattern_texture(pat) == null:
				steps.append({
					"op": OP_COLORIZED_COPY if bp == "hair" else OP_COLORIZED,
					"subrect": sr,
					"src": map_l,
					"zone": map_z,
					"overlay": map_o,
					"colors": m["colors"],
					"strength": w,
					"add_alpha": add_alpha,
					"skip_alpha": skip_alpha,
					"use_alpha_test": alpha_test,
				})
			else:
				var pc: Array = m["pattern_colors"]
				if pc.size() < 5:
					pc = _pad_colors(pc, 5, MID_GRAY)
				steps.append({
					"op": OP_PATTERN,
					"subrect": sr,
					"src": map_l,
					"zone": map_z,
					"overlay": map_o,
					"pattern": pat,
					"pattern_colors": [pc[0], pc[1], pc[2]],
					"colors": [MID_GRAY, pc[3], pc[4]],
					"pattern_transform": m["pattern_transform"],
					"pattern_rotation": m["pattern_rotation"],
					"strength": w,
					"add_alpha": add_alpha,
					"skip_alpha": skip_alpha,
				})

		if not map_d.is_empty() and not (bool(m["colorize"]) and cat == "tattoo"):
			var skip_alpha := false
			if cat in SKIN_OVERLAY_CATS:
				if grp.find("eyelashes") >= 0:
					skip_alpha = false; add_alpha = false
				else:
					skip_alpha = true; add_alpha = true
			if cat == "hair" and bp == "head":
				skip_alpha = false; add_alpha = true
			if bp == "hair":
				steps.append({"op": OP_COPY, "subrect": sr, "src": map_d, "alpha_mult": 1.0})
			else:
				steps.append({
					"op": OP_SIMPLE,
					"subrect": sr,
					"src": map_d,
					"mask": map_d,
					"strength": w,
					"add_alpha": add_alpha,
					"skip_alpha": skip_alpha,
				})


static func _emit_specular(steps: Array[Dictionary], mods: Array[Dictionary], bp: String, _add_alpha: bool) -> void:
	for m in mods:
		var part: Dictionary = m["part"]
		var cat := String(m["category"])
		if cat == "tattoo":
			continue
		var map_s := _map_entry(part, "s", bp)
		if map_s.is_empty():
			continue
		var sr := _subrect_for(bp, m)
		var map_d := _map_entry(part, "d", bp)
		var map_l := _map_entry(part, "l", bp)
		var mask := map_d if not map_d.is_empty() else (map_l if not map_l.is_empty() else map_s)
		var meta: Dictionary = part.get("metadata", {})
		var use_skin := bool(meta.get("useSkin", false))
		var t_use := _map_entry(part, "sr", bp) if (use_skin and not _map_entry(part, "sr", bp).is_empty()) else map_s
		var w := float(m["weight"])

		var did_color := false
		if bool(m["colorize"]):
			did_color = not map_l.is_empty()
			if bp == "hair":
				steps.append({"op": OP_COPY, "subrect": sr, "src": t_use, "alpha_mult": 1.0})
				did_color = true
			if did_color:
				steps.append({
					"op": OP_COLORIZED,
					"subrect": sr,
					"src": map_s,
					"zone": _map_entry(part, "z", bp),
					"overlay": _map_entry(part, "o", bp),
					"mask": mask,
					"use_mask": true,
					"colors": m["spec_colors"],
					"strength": w,
					"add_alpha": true,
					"skip_alpha": true,
				})
		if not did_color:
			steps.append({
				"op": OP_SIMPLE,
				"subrect": sr,
				"src": t_use,
				"mask": mask,
				"strength": w,
				"add_alpha": true,
				"skip_alpha": true,
			})

		var map_z := _map_entry(part, "z", bp)
		steps.append({"op": OP_ALPHA_SUB, "subrect": sr, "src": mask})
		if bool(m["colorize"]) and not map_z.is_empty():
			var sc: Array = m["spec_colors"]
			var vals := [float(sc[0][3]), float(sc[1][3]), float(sc[2][3]), 1.0]
			steps.append({"op": OP_ALPHA_ADD_ZONES, "subrect": sr, "src": t_use, "mask": mask, "zone": map_z, "colors": [vals, MID_GRAY, MID_GRAY]})
		else:
			steps.append({"op": OP_ALPHA_ADD_MASK, "subrect": sr, "src": t_use, "mask": mask})


static func _emit_normal(steps: Array[Dictionary], mods: Array[Dictionary], bp: String, add_alpha_in: bool) -> void:
	var add_alpha := add_alpha_in
	for m in mods:
		var part: Dictionary = m["part"]
		var cat := String(m["category"])
		var w := float(m["weight"])
		var sr := _subrect_for(bp, m)
		var map_n := _map_entry(part, "n", bp)
		var map_d := _map_entry(part, "d", bp)
		var map_l := _map_entry(part, "l", bp)
		if not map_n.is_empty():
			var mask := map_d if not map_d.is_empty() else (map_l if not map_l.is_empty() else map_n)
			var skip_alpha := false
			if cat in SKIN_OVERLAY_CATS:
				skip_alpha = true; add_alpha = true
			elif cat == "hair" and bp == "head":
				skip_alpha = false; add_alpha = true
			if bp == "hair":
				steps.append({"op": OP_COPY, "subrect": sr, "src": map_n, "blit_as_normal": true, "alpha_mult": 1.0})
			else:
				steps.append({
					"op": OP_SIMPLE,
					"subrect": sr,
					"src": map_n,
					"mask": mask,
					"strength": w,
					"blit_as_normal": true,
					"add_alpha": add_alpha,
					"skip_alpha": skip_alpha,
				})
		var map_mn := _map_entry(part, "mn", bp)
		if not map_mn.is_empty():
			steps.append({"op": OP_MASKED_NORMAL, "subrect": sr, "src": map_mn, "strength": w})
		var map_tn := _map_entry(part, "tn", bp)
		if not map_tn.is_empty():
			steps.append({"op": OP_TWIST_NORMAL, "subrect": sr, "src": map_tn, "strength": w})
		if not map_d.is_empty() and not (cat in SKIN_OVERLAY_CATS):
			if cat in CLEAN_MATERIAL_CATEGORIES:
				steps.append({"op": OP_ALPHA_SUB, "subrect": sr, "src": map_d})
			var map_mm := _map_entry(part, "mm", bp)
			var mat_src := map_mm if not map_mm.is_empty() else map_d
			steps.append({"op": OP_ALPHA_SUB, "subrect": sr, "src": mat_src})
			steps.append({"op": OP_ALPHA_ADD_MASK, "subrect": sr, "src": mat_src, "mask": map_d})


static func _emit_mask(steps: Array[Dictionary], mods: Array[Dictionary], bp: String, add_alpha_in: bool) -> void:
	var add_alpha := add_alpha_in
	for m in mods:
		var part: Dictionary = m["part"]
		var map_m := _map_entry(part, "mask", bp)
		if map_m.is_empty():
			continue
		var cat := String(m["category"])
		var w := float(m["weight"])
		var sr := _subrect_for(bp, m)
		steps.append({"op": OP_SIMPLE, "subrect": sr, "src": map_m, "mask": map_m, "strength": w, "add_alpha": add_alpha, "skip_alpha": false})
		var skip_alpha := false
		if cat in SKIN_OVERLAY_CATS:
			skip_alpha = true; add_alpha = true
		if cat == "hair" and bp == "head":
			skip_alpha = false; add_alpha = true
		steps.append({"op": OP_SIMPLE, "subrect": sr, "src": map_m, "mask": map_m, "strength": w, "add_alpha": add_alpha, "skip_alpha": skip_alpha})
