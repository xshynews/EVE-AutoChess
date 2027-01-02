extends RefCounted
class_name EveSofCatalog

## SOF / SKINR 公共材质库、图案库与 1P/自定义皮肤索引加载器。
## 同时扫描 `res://assets/sof_ships/` 与 `user://custom_skins/`。

const ROOT_DIR := "res://assets/sof_ships/"
const CATALOG_PATH := "res://assets/sof_ships/_shared/catalog.json"
const USER_SKINS_DIR := "user://custom_skins/"

const SHADER_PRESETS := {
	"quad": "res://scripts/visual/sof/ship_sof_quad.gdshader",
	"quad_detail": "res://scripts/visual/sof/ship_sof_quad_detail.gdshader",
	"quad_heat": "res://scripts/visual/sof/ship_sof_heat.gdshader",
	"quad_sails": "res://scripts/visual/sof/ship_sof_sails.gdshader",
	"quad_glass": "res://scripts/visual/sof/ship_sof_glass.gdshader",
	"quad_oil": "res://scripts/visual/sof/ship_sof_oil.gdshader",
	"iridescent": "res://scripts/visual/sof/templates/ship_skin_iridescent.gdshader",
	"pulse_flow": "res://scripts/visual/sof/templates/ship_skin_pulse_flow.gdshader",
	"galactic": "res://scripts/visual/sof/templates/ship_skin_galactic.gdshader",
	"hologram": "res://scripts/visual/sof/templates/ship_skin_hologram.gdshader",
}

static var _loaded := false
static var _catalog: Dictionary = {}
static var _ship_defs: Dictionary = {} # ship_id -> Dictionary or null
static var _tex_cache: Dictionary = {} # path -> Texture2D
static var _env_mip_cache: Dictionary = {} # Resource -> ImageTexture (512x256 with mipmaps)


## [WHY] 单机每回合都会遇到新对手舰船；贴图缓存若整局常驻，后期会累积到约 1GB 纹理显存
##       并在 Android/部分显卡上触发原生闪退。清空这里只丢弃缓存引用：已建好的舰船材质
##       仍持有各自贴图（引用计数不会释放），淘汰舰船释放后贴图才真正回收。
static func clear_texture_cache() -> void:
	_tex_cache.clear()
	_env_mip_cache.clear()


static func texture_cache_size() -> int:
	return _tex_cache.size()


## 将任意 2:1 等距柱状星云贴图转为带完整 mipmap 的 512×256 IBL 采样贴图（带缓存）。
## 解决工程原有背景 PNG `mipmaps/generate=false` 导致粗糙表面反射不模糊的问题。
static func to_mipmapped_env(src: Texture2D) -> Texture2D:
	if src == null:
		return null
	if _env_mip_cache.has(src):
		return _env_mip_cache[src] as Texture2D
	var img := src.get_image()
	if img == null or img.is_empty():
		return src
	var copy := img.duplicate() as Image
	if copy.is_compressed():
		copy.decompress()
	if copy.get_format() != Image.FORMAT_RGBA8 and copy.get_format() != Image.FORMAT_RGB8:
		copy.convert(Image.FORMAT_RGB8)
	if copy.get_width() > 512 or copy.get_height() > 256:
		copy.resize(512, 256, Image.INTERPOLATE_BILINEAR)
	copy.generate_mipmaps()
	var it := ImageTexture.create_from_image(copy)
	_env_mip_cache[src] = it
	return it


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_catalog = _read_json(CATALOG_PATH)


static func reload() -> void:
	_loaded = false
	_catalog.clear()
	_ship_defs.clear()
	ensure_loaded()


static func _read_json(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	var parsed: Variant = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}


static func resolve_path(path: String, base_dir: String = "") -> String:
	var p := path.strip_edges().replace("\\", "/")
	if p.is_empty():
		return ""
	if p.begins_with("res://") or p.begins_with("user://") or p.is_absolute_path():
		return p
	if not base_dir.is_empty():
		return base_dir.replace("\\", "/").path_join(p)
	return p


static func load_texture(path: String, uncached: bool = false, base_dir: String = "") -> Texture2D:
	var rp := resolve_path(path, base_dir)
	if rp.is_empty():
		return null
	if uncached:
		var disk := ProjectSettings.globalize_path(rp) if (rp.begins_with("res://") or rp.begins_with("user://")) else rp
		if FileAccess.file_exists(disk):
			var img_u := Image.load_from_file(disk)
			if img_u != null and not img_u.is_empty():
				img_u.generate_mipmaps()
				return ImageTexture.create_from_image(img_u)
		# [WHY] 导出包里 res:// 资源在 PCK 内，globalize_path 后的磁盘路径不存在；
		#       uncached 只用于绕过编辑器内的旧导入缓存，不能因此让导出版丢贴图。
		if rp.begins_with("res://") and ResourceLoader.exists(rp):
			return load(rp) as Texture2D
		return null
	if _tex_cache.has(rp):
		return _tex_cache[rp] as Texture2D
	var tex: Texture2D = null
	if rp.begins_with("res://") and ResourceLoader.exists(rp):
		var r: Resource = load(rp)
		if r is Texture2D:
			tex = r as Texture2D
	elif FileAccess.file_exists(rp):
		var img := Image.load_from_file(rp)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_tex_cache[rp] = tex
	return tex


static func load_shader(alias_or_path: String, uncached: bool = false, base_dir: String = "") -> Shader:
	var k := alias_or_path.strip_edges()
	if k.is_empty() or k == "standard":
		return null
	var rp := String(SHADER_PRESETS.get(k.to_lower(), ""))
	if rp.is_empty():
		rp = resolve_path(k, base_dir)
	if rp.is_empty():
		return null
	if not uncached and rp.begins_with("res://") and ResourceLoader.exists(rp):
		return load(rp) as Shader
	var disk := ProjectSettings.globalize_path(rp) if (rp.begins_with("res://") or rp.begins_with("user://")) else rp
	if FileAccess.file_exists(disk):
		var sh := Shader.new()
		sh.code = FileAccess.get_file_as_string(disk)
		return sh
	if ResourceLoader.exists(rp, "Shader"):
		return ResourceLoader.load(rp, "Shader", ResourceLoader.CACHE_MODE_IGNORE) as Shader
	return null


static func list_all_material_names(filter_text: String = "", skinr_only: bool = false) -> Array[String]:
	ensure_loaded()
	var q := filter_text.strip_edges().to_lower()
	var out: Array[String] = []
	if skinr_only:
		for item in list_skinr_materials():
			var nm := String((item as Dictionary).get("id", (item as Dictionary).get("name", "")))
			if not nm.is_empty() and (q.is_empty() or nm.to_lower().find(q) >= 0):
				out.append(nm)
	else:
		var mats: Dictionary = _catalog.get("materials", {})
		for k in mats.keys():
			var ks := String(k)
			if q.is_empty() or ks.to_lower().find(q) >= 0:
				out.append(ks)
	out.sort()
	return out


static func has_ship(ship_id: StringName) -> bool:
	var k := String(ship_id)
	if k.is_empty():
		return false
	return not get_ship_def(k).is_empty()


static func get_ship_def(ship_id: String) -> Dictionary:
	if _ship_defs.has(ship_id):
		var v: Variant = _ship_defs[ship_id]
		return v if v is Dictionary else {}
	var p := ROOT_DIR + ship_id + "/ship.json"
	var d := _read_json(p)
	_ship_defs[ship_id] = d
	return d


static func list_ships() -> Array[String]:
	ensure_loaded()
	var out: Array[String] = []
	var ships: Dictionary = _catalog.get("ships", {})
	for k in ships.keys():
		var ks := String(k)
		if has_ship(StringName(ks)):
			out.append(ks)
	out.sort()
	return out


static func get_material(ref_name: String) -> Dictionary:
	ensure_loaded()
	var mats: Dictionary = _catalog.get("materials", {})
	var k := ref_name.to_lower()
	if mats.has(k):
		return mats[k]
	return {}


static func list_skinr_materials() -> Array:
	ensure_loaded()
	return _catalog.get("skinr_materials", [])


static func list_skinr_patterns() -> Array:
	ensure_loaded()
	return _catalog.get("skinr_patterns", [])


static func get_common_texture(name: String) -> Texture2D:
	ensure_loaded()
	var ct: Dictionary = _catalog.get("common_textures", {})
	var p := String(ct.get(name, ""))
	return load_texture(p) if not p.is_empty() else null


static func get_default_env_map() -> Texture2D:
	ensure_loaded()
	var p := String(_catalog.get("default_env_map", "res://assets/backgrounds/amarr-a03-nebula-4096.png"))
	return load_texture(p)


static func list_skins_for_ship(ship_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	var sdef := get_ship_def(ship_id)
	for entry in sdef.get("skins", []):
		if entry is Dictionary:
			var id := String(entry.get("id", ""))
			if not id.is_empty() and not seen.has(id):
				seen[id] = true
				out.append(entry)
	# 扫描 ships/<id>/skins/ 目录下手工放入的自定义 JSON
	var built_dir := ROOT_DIR + ship_id + "/skins/"
	_scan_skin_dir(built_dir, ship_id, seen, out)
	# 扫描 user://custom_skins/
	_scan_skin_dir(USER_SKINS_DIR, ship_id, seen, out)
	return out


static func _scan_skin_dir(dir_path: String, ship_id: String, seen: Dictionary, out: Array[Dictionary]) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	while true:
		var fn := da.get_next()
		if fn.is_empty():
			break
		if da.current_is_dir() or not fn.ends_with(".json"):
			continue
		var full := dir_path + fn
		var d := _read_json(full)
		var sid := String(d.get("id", fn.get_basename()))
		if seen.has(sid):
			continue
		var allowed: Array = d.get("ship_ids", [])
		if not allowed.is_empty() and not allowed.has(ship_id):
			continue
		seen[sid] = true
		out.append({"id": sid, "name": String(d.get("name", sid)), "kind": String(d.get("kind", "custom")), "path": full})
	da.list_dir_end()


static func load_skin_for_ship(ship_id: String, skin_id: String) -> Dictionary:
	if skin_id.is_empty() or skin_id == "default":
		return {}
	if skin_id.ends_with(".json"):
		var d := _read_json(skin_id)
		if not d.is_empty():
			d["_base_dir"] = skin_id.get_base_dir()
		return d
	for entry in list_skins_for_ship(ship_id):
		if String(entry.get("id", "")) == skin_id or str(entry.get("skin_id", "")) == skin_id:
			var fp := String(entry.get("path", ""))
			var d := _read_json(fp)
			if not d.is_empty():
				d["_base_dir"] = fp.get_base_dir()
			return d
	return {}


static func save_custom_skin(recipe: Dictionary, filename: String = "") -> String:
	DirAccess.make_dir_recursive_absolute(USER_SKINS_DIR)
	var id := String(recipe.get("id", "custom_skin"))
	var fn := filename if not filename.is_empty() else (id + ".json")
	if not fn.ends_with(".json"):
		fn += ".json"
	var full := USER_SKINS_DIR + fn
	var f := FileAccess.open(full, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(recipe, "  "))
	f.close()
	return full
