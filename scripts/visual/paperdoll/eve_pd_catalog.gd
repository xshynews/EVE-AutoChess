extends RefCounted
class_name EvePdCatalog

## PaperDoll 公共资源、部件索引、预设与自定义穿搭加载器。
## 支持 `res://assets/paperdoll/` 与 `user://custom_characters/`。

const ROOT_DIR := "res://assets/paperdoll/"
const CATALOG_PATH := "res://assets/paperdoll/_shared/catalog.json"
const PRESETS_DIR := "res://assets/paperdoll/presets/"
const USER_CHARS_DIR := "user://custom_characters/"

static var _loaded := false
static var _catalog: Dictionary = {}
static var _part_cache: Dictionary = {} # "gender:respath" -> Dictionary
static var _tex_cache: Dictionary = {} # path -> Texture2D


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_catalog = _read_json(CATALOG_PATH)


static func reload() -> void:
	_loaded = false
	_catalog.clear()
	_part_cache.clear()
	ensure_loaded()


static func _read_json(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


static func catalog() -> Dictionary:
	ensure_loaded()
	return _catalog


static func load_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var r: Resource = load(path)
		if r is Texture2D:
			tex = r as Texture2D
	elif FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null:
			tex = ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex


static func get_shared_texture(name: String) -> Texture2D:
	ensure_loaded()
	var texs: Dictionary = _catalog.get("textures", {})
	return load_texture(String(texs.get(name, "")))


static func get_pattern_texture(pattern_id: String) -> Texture2D:
	if pattern_id.is_empty():
		return null
	ensure_loaded()
	var pats: Dictionary = _catalog.get("patterns", {})
	var k := pattern_id.to_lower()
	if pats.has(k):
		return load_texture(String(pats[k]))
	return null


static func get_skeleton_scene(gender: String) -> PackedScene:
	ensure_loaded()
	var skels: Dictionary = _catalog.get("skeletons", {})
	var p := String(skels.get(gender.to_lower(), ""))
	if p.is_empty() or not ResourceLoader.exists(p):
		return null
	return load(p) as PackedScene


static func has_part(gender: String, respath: String) -> bool:
	ensure_loaded()
	var parts: Dictionary = _catalog.get("parts", {})
	return parts.has("%s:%s" % [gender.to_lower(), respath.to_lower()])


static func get_part(gender: String, respath: String) -> Dictionary:
	ensure_loaded()
	var key := "%s:%s" % [gender.to_lower(), respath.to_lower()]
	if _part_cache.has(key):
		return _part_cache[key]
	var parts: Dictionary = _catalog.get("parts", {})
	if not parts.has(key):
		_part_cache[key] = {}
		return {}
	var p := String((parts[key] as Dictionary).get("path", ""))
	var d := _read_json(p)
	_part_cache[key] = d
	return d


static func list_parts(gender: String = "", category: String = "") -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	var parts: Dictionary = _catalog.get("parts", {})
	var g := gender.to_lower()
	var c := category.to_lower()
	for k in parts.keys():
		var e: Dictionary = parts[k]
		if not g.is_empty() and String(e.get("gender", "")) != g:
			continue
		if not c.is_empty() and String(e.get("category", "")) != c:
			continue
		out.append(e)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a.get("respath", "")) < String(b.get("respath", "")))
	return out


static func list_presets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	_scan_preset_dir(PRESETS_DIR, seen, out)
	_scan_preset_dir(USER_CHARS_DIR, seen, out)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a.get("id", "")) < String(b.get("id", "")))
	return out


static func _scan_preset_dir(dir_path: String, seen: Dictionary, out: Array[Dictionary]) -> void:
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
		var id := String(d.get("id", fn.get_basename()))
		if seen.has(id):
			continue
		seen[id] = true
		out.append({
			"id": id,
			"name": String(d.get("name", id)),
			"gender": String(d.get("gender", "female")),
			"path": full,
		})
	da.list_dir_end()


static func load_preset(id_or_path: String) -> Dictionary:
	if id_or_path.ends_with(".json"):
		return _read_json(id_or_path)
	for e in list_presets():
		if String(e.get("id", "")) == id_or_path:
			return _read_json(String(e.get("path", "")))
	return {}


static func save_custom_character(dna: Dictionary, filename: String = "") -> String:
	DirAccess.make_dir_recursive_absolute(USER_CHARS_DIR)
	var id := String(dna.get("id", "custom_char"))
	var fn := filename if not filename.is_empty() else (id + ".json")
	if not fn.ends_with(".json"):
		fn += ".json"
	var full := USER_CHARS_DIR + fn
	var f := FileAccess.open(full, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(dna, "  "))
	f.close()
	return full
