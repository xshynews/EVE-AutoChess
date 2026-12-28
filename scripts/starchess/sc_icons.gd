extends RefCounted

## High-precision New Eden aerospace monochrome SVG icon library (4x supersampled).
## Uniform 1.45px technical stroke weight, sharp geometric terminals, zero cartoon doodles.
const PATHS := {
	"energy": """
		<path fill="none" stroke="#fff" stroke-width="1.5" stroke-linejoin="miter" d="M7 3h10l3 3v12l-3 3H7l-3-3V6z"/>
		<path fill="#fff" d="M8 8h8v2.4H8z M8 13.6h8V16H8z"/>
	""",
	"upgrade": """
		<path fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="square" d="M6 15l6-5.5L18 15 M6 10.2L12 4.7l6 5.5 M12 19.5V10.5"/>
	""",
	"refresh": """
		<path fill="none" stroke="#fff" stroke-width="1.55" stroke-linecap="square" d="M18.5 12a6.5 6.5 0 1 1-1.9-4.6"/>
		<path fill="none" stroke="#fff" stroke-width="1.55" stroke-linecap="square" d="M17.5 4.2v3.6h-3.6"/>
	""",
	"lock": """
		<path fill="none" stroke="#fff" stroke-width="1.5" d="M8.5 10.5V7.8a3.5 3.5 0 0 1 7 0v2.7"/>
		<rect x="6" y="10.5" width="12" height="9" fill="none" stroke="#fff" stroke-width="1.5"/>
		<path fill="#fff" d="M11.2 13.5h1.6v3h-1.6z"/>
	""",
	"unlock": """
		<path fill="none" stroke="#fff" stroke-width="1.5" d="M8.5 10.5V7.8a3.5 3.5 0 0 1 6.7-1.4"/>
		<rect x="6" y="10.5" width="12" height="9" fill="none" stroke="#fff" stroke-width="1.5"/>
		<path fill="#fff" d="M11.2 13.5h1.6v3h-1.6z"/>
	""",
	"hand": """
		<rect x="5" y="6" width="10" height="13" fill="none" stroke="#fff" stroke-width="1.4"/>
		<path fill="none" stroke="#fff" stroke-width="1.4" d="M8.5 6V4h10.5v13h-4"/>
	""",
	"roster": """
		<path fill="none" stroke="#fff" stroke-width="1.5" stroke-linecap="square" d="M5 7h14 M5 12h10 M5 17h7"/>
		<path fill="#fff" d="M17.5 11.2h1.6v1.6h-1.6z M14.5 16.2h4.6v1.6h-4.6z"/>
	""",
	"telemetry": """
		<path fill="none" stroke="#fff" stroke-width="1.5" stroke-linecap="square" d="M3.5 13h3.6l2.4-6.5L13 17.5l2.5-6.5 1.8 2h3.2"/>
	""",
	"skip": """
		<path fill="none" stroke="#fff" stroke-width="1.55" stroke-linecap="square" d="M5.5 6.5L11.5 12l-6 5.5 M11.5 6.5L17.5 12l-6 5.5 M19 6.5v11"/>
	""",
	"back": """
		<path fill="none" stroke="#fff" stroke-width="1.55" stroke-linecap="square" d="M10.5 6.5L5 12l5.5 5.5 M5.5 12h13.5"/>
	""",
	"engage": """
		<path fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="square" d="M6 6.5L12.5 12 6 17.5 M12.5 6.5L19 12l-6.5 5.5"/>
	""",
	"pool": """
		<path fill="none" stroke="#fff" stroke-width="1.45" d="M4.5 8.5L12 4.5l7.5 4L12 12.5z M4.5 12.5L12 16.5l7.5-4 M4.5 16.2L12 20l7.5-3.8"/>
	""",
	"dividend": """
		<path fill="none" stroke="#fff" stroke-width="1.45" d="M12 4v16 M4 12h16 M7.5 7.5h9v9h-9z"/>
	""",
	"mod_mag": """
		<circle cx="12" cy="12" r="6.5" fill="none" stroke="#fff" stroke-width="1.4"/>
		<path fill="none" stroke="#fff" stroke-width="1.4" d="M12 3v4 M12 17v4 M3 12h4 M17 12h4"/>
		<circle cx="12" cy="12" r="1.8" fill="#fff"/>
	""",
	"mod_armor": """
		<path fill="none" stroke="#fff" stroke-width="1.45" d="M12 3.5l7 3.2v5.8c0 4-2.8 6.8-7 8-4.2-1.2-7-4-7-8V6.7z"/>
		<path fill="none" stroke="#fff" stroke-width="1.3" d="M8.5 11.5h7 M12 8v7"/>
	""",
	"mod_ballistic": """
		<path fill="none" stroke="#fff" stroke-width="1.45" d="M5 17L17 5 M12.5 5H17v4.5 M5 12l5 5"/>
		<path fill="none" stroke="#fff" stroke-width="1.3" d="M7 7h3 M14 14h3"/>
	""",
	"mod_shield": """
		<path fill="none" stroke="#fff" stroke-width="1.45" d="M12 4l6.8 3.6v8.8L12 20l-6.8-3.6V7.6z"/>
		<path fill="none" stroke="#fff" stroke-width="1.3" d="M12 7.5l3.8 2v5l-3.8 2-3.8-2v-5z"/>
	""",
	"mod_heat": """
		<path fill="none" stroke="#fff" stroke-width="1.45" d="M7 5v14 M12 5v14 M17 5v14 M4.5 9h15 M4.5 15h15"/>
	""",
	"mod_nano": """
		<path fill="none" stroke="#fff" stroke-width="1.45" d="M4.5 15.5L10 8.5l4.5 4.5L19.5 6.5 M15.5 6.5h4v4"/>
	""",
}

static var _cache := {}


static func icon(name: String) -> ImageTexture:
	if _cache.has(name):
		return _cache[name]
	var body: String = PATHS.get(name, PATHS["dividend"])
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">%s</svg>' % body
	var img := Image.new()
	img.load_svg_from_string(svg, 4.0)
	img.resize(48, 48, Image.INTERPOLATE_LANCZOS)
	var tex := ImageTexture.create_from_image(img)
	_cache[name] = tex
	return tex


static func draw_icon(canvas: CanvasItem, name: String, center: Vector2, size := 20., tint := Color.WHITE) -> void:
	var r := Rect2((center - Vector2.ONE * size * .5).round(), Vector2.ONE * roundf(size))
	canvas.draw_texture_rect(icon(name), r, false, tint)


# Row-major PNG cells. Keep the two caches separate from the legacy SVG cache.
const _T2_PATH := "res://assets/ui/sc_icons/t2_atlas.png"
const _T3_PATH := "res://assets/ui/sc_icons/t3_atlas.png"
const _T2_HUD_PATH := "res://assets/ui/sc_icons/t2_hud.png"
const _T3_HUD_PATH := "res://assets/ui/sc_icons/t3_hud.png"
const _COLUMNS := 8
const _T2_IDS: Array[StringName] = [
	&"energy", &"coin", &"fleet", &"ready", &"standby", &"overcap", &"power", &"upgrade",
	&"reroll", &"shop_open", &"shop_close", &"engage", &"speed_1x", &"speed_2x", &"skip", &"auction",
	&"round", &"phase_final", &"settings", &"back_menu", &"support", &"protocol", &"victory", &"defeat",
	&"draw", &"sell", &"lock", &"hand", &"deploy", &"awakened", &"unawakened", &"hive",
]
const _T3_IDS: Array[StringName] = [
	&"shield", &"armor", &"hull", &"capacitor", &"dmg_shield", &"dmg_armor", &"dps", &"atk_speed",
	&"range", &"move_speed", &"crit", &"crit_dmg", &"lifesteal", &"resist", &"repair", &"equip_slot",
	&"alive", &"damage", &"level", &"temp_level", &"merge", &"t2_evo", &"clock", &"warning",
	&"check", &"unsellable", &"ally", &"enemy", &"empty_slot", &"skill", &"target", &"cooldown",
	&"used", &"ready_pip", &"dot", &"arrow_up", &"arrow_down", &"plus", &"refresh_pip",
]

static var _t2: Dictionary[StringName, Texture2D] = {}
static var _t3: Dictionary[StringName, Texture2D] = {}
static var _t2_hud: Dictionary[StringName, Texture2D] = {}
static var _t3_hud: Dictionary[StringName, Texture2D] = {}


static func _load_cells(path: String, ids: Array[StringName], size: int, cache: Dictionary[StringName, Texture2D]) -> void:
	var sheet: Texture2D
	if ResourceLoader.exists(path, "Texture2D"):
		sheet = ResourceLoader.load(path, "Texture2D") as Texture2D
	# A fresh checkout can have the original PNG before the editor imports it.
	if sheet == null and FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image != null and not image.is_empty():
			image.fix_alpha_edges()
			sheet = ImageTexture.create_from_image(image)
	var rows := ceili(float(ids.size()) / _COLUMNS)
	if sheet == null or sheet.get_size() != Vector2(_COLUMNS, rows) * size:
		push_warning("Missing or invalid icon atlas: " + path)
		# Cache the failure too, so a missing atlas never causes per-frame I/O.
		for id in ids:
			cache[id] = null
		return
	for index in ids.size():
		var cell := AtlasTexture.new()
		cell.atlas = sheet
		var origin := Vector2(index % _COLUMNS, floori(float(index) / _COLUMNS)) * size
		cell.region = Rect2(origin, Vector2.ONE * size)
		cell.filter_clip = true
		cache[ids[index]] = cell


## Returns a shared atlas region, or null for an unknown ID or unavailable sheet.
static func t2_texture(id: StringName) -> Texture2D:
	if _t2.is_empty():
		_load_cells(_T2_PATH, _T2_IDS, 128, _t2)
	return _t2.get(id)


static func t3_texture(id: StringName) -> Texture2D:
	if _t3.is_empty():
		_load_cells(_T3_PATH, _T3_IDS, 64, _t3)
	return _t3.get(id)


# Use separately filtered tiles at HUD sizes. A linear canvas sampler otherwise
# skips most source pixels at 4:1 reduction. Keep full resolution for magnification.
static func _display_size(ci: CanvasItem, rect: Rect2) -> float:
	var pixels := (ci.get_screen_transform().get_scale() * rect.size).abs()
	return maxf(pixels.x, pixels.y)


static func draw_t2(ci: CanvasItem, rect: Rect2, id: StringName, tint: Color = Color.WHITE) -> void:
	var texture: Texture2D
	if _display_size(ci, rect) <= 40.0:
		if _t2_hud.is_empty():
			_load_cells(_T2_HUD_PATH, _T2_IDS, 36, _t2_hud)
		texture = _t2_hud.get(id)
	if texture == null:
		texture = t2_texture(id)
	if texture != null:
		ci.draw_texture_rect(texture, rect, false, tint)
	else:
		_draw_fallback(ci, rect, id, tint)


static func draw_t3(ci: CanvasItem, rect: Rect2, id: StringName, tint: Color = Color.WHITE) -> void:
	var texture: Texture2D
	if _display_size(ci, rect) <= 22.0:
		if _t3_hud.is_empty():
			_load_cells(_T3_HUD_PATH, _T3_IDS, 20, _t3_hud)
		texture = _t3_hud.get(id)
	if texture == null:
		texture = t3_texture(id)
	if texture != null:
		ci.draw_texture_rect(texture, rect, false, tint)
	else:
		_draw_fallback(ci, rect, id, tint)


static func _draw_fallback(ci: CanvasItem, rect: Rect2, id: StringName, tint: Color) -> void:
	var key := String(id)
	match id:
		&"reroll", &"refresh_pip", &"round", &"cooldown": key = "refresh"
		&"back_menu": key = "back"
		&"speed_1x", &"speed_2x", &"dps", &"move_speed": key = "engage"
		&"level", &"temp_level", &"deploy": key = "upgrade"
		&"capacitor", &"power": key = "energy"
		&"shield", &"dmg_shield", &"resist": key = "mod_shield"
		&"armor", &"dmg_armor", &"repair", &"support": key = "mod_armor"
		&"range", &"target", &"crit": key = "mod_mag"
		&"alive": key = "telemetry"
		&"fleet", &"hull": key = "pool"
	if PATHS.has(key):
		ci.draw_texture_rect(icon(key), rect, false, tint)
		return
	var center := rect.get_center()
	var radius := minf(rect.size.x, rect.size.y) * 0.38
	if radius <= 0.0:
		return
	var x := Vector2.RIGHT * radius
	var y := Vector2.DOWN * radius
	var width := maxf(1.0, radius * 0.28)
	match id:
		&"dot", &"ready_pip", &"coin":
			ci.draw_circle(center, radius * 0.8, tint, true, -1.0, true)
		&"ready", &"check", &"victory":
			ci.draw_polyline(PackedVector2Array([center - x, center - x * 0.3 + y * 0.7, center + x - y * 0.7]), tint, width, true)
		&"plus", &"ally":
			ci.draw_line(center - x, center + x, tint, width, true)
			ci.draw_line(center - y, center + y, tint, width, true)
		&"warning", &"overcap", &"defeat", &"enemy", &"used", &"unsellable":
			ci.draw_line(center - x - y, center + x + y, tint, width, true)
			ci.draw_line(center - x + y, center + x - y, tint, width, true)
		_:
			ci.draw_polyline(PackedVector2Array([center - y, center + x, center + y, center - x, center - y]), tint, width, true)
