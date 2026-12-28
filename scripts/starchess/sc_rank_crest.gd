extends RefCounted

const _BLADES_6 := [
	"M32,53 L26.5,41 L32,31 L37.5,41 Z",
	"M24,44 L11,34 L17,30 L27.5,38 Z",
	"M40,44 L53,34 L47,30 L36.5,38 Z",
	"M25.5,34 L4.5,19 L14,17 L28.5,27 Z",
	"M38.5,34 L59.5,19 L50,17 L35.5,27 Z",
	"M32,5 L41,17 L32,27 L23,17 Z",
]
const _BLADES_5 := [
	"M32,52 L26,39 L32,29 L38,39 Z",
	"M24.5,40 L8,26 L16,24 L27.5,33 Z",
	"M39.5,40 L56,26 L48,24 L36.5,33 Z",
	"M27,28 L14,13 L21.5,13 L30,22 Z",
	"M37,28 L50,13 L42.5,13 L34,22 Z",
]
# Indexed by rank. Each step keeps the silhouette symmetric.
const _ACTIVE_6 := [[], [0], [0, 5], [0, 3, 4], [1, 2, 3, 4], [0, 1, 2, 3, 4], [0, 1, 2, 3, 4, 5]]
const _ACTIVE_5 := [[], [0], [1, 2], [0, 1, 2], [1, 2, 3, 4], [0, 1, 2, 3, 4]]

const _GOLD := {"a": "#fff0c2", "b": "#e0b35e", "c": "#6e4c14",
		"glow": Color("#f0c86e"), "core": "#fffbef", "rim": "#fae19c"}
const _CHAMP := {"a": "#f0d9a8", "b": "#c49a52", "c": "#543e1b",
		"glow": Color("#d8b46e"), "core": "#fff5dc", "rim": "#ebd29b"}
const _CYAN := {"a": "#d6f5ff", "b": "#58bde0", "c": "#164d66",
		"glow": Color("#72d8fa"), "core": "#f0fbff", "rim": "#a8e6ff"}
const _STEEL := {"a": "#cfe2f0", "b": "#6c98b5", "c": "#213c4f",
		"glow": Color("#68b5d6"), "core": "#eef7fc", "rim": "#9ec4db"}
const _ROSE := {"a": "#ffe0ea", "b": "#ff668c", "c": "#821c42",
		"glow": Color("#ff668c"), "core": "#fff5f8", "rim": "#ffb4ca"}
const _ORANGE := {"a": "#ffe1bf", "b": "#ff8c33", "c": "#823607",
		"glow": Color("#ff8c33"), "core": "#fff6e8", "rim": "#ffc48c"}
const _CRIMSON := {"a": "#ffcec8", "b": "#e84a55", "c": "#701724",
		"glow": Color("#e84a55"), "core": "#fff0ec", "rim": "#ff9c98"}

static var _cache: Dictionary[Vector4i, ImageTexture] = {}


static func _palette(rank: int, max_rank: int, enemy: bool) -> Dictionary:
	if enemy:
		return _ROSE if rank >= max_rank else (_ORANGE if rank >= 4 else _CRIMSON)
	if rank >= max_rank:
		return _GOLD
	if rank == max_rank - 1:
		return _CHAMP
	return _CYAN if rank >= 3 else _STEEL


static func accent_color(rank: int, max_rank: int = 6, enemy: bool = false) -> Color:
	return _palette(rank, max_rank, enemy).glow


static func _svg(rank: int, max_rank: int, slots: bool, enemy: bool) -> String:
	var blades: Array = _BLADES_5 if max_rank == 5 else _BLADES_6
	var active: Array = _ACTIVE_5[rank] if max_rank == 5 else _ACTIVE_6[rank]
	var is_max := rank >= max_rank
	var p := _palette(rank, max_rank, enemy)
	var glow: Color = p.glow
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
	<defs>
		<linearGradient id="metal" x1="0" y1="0" x2="0" y2="1">
			<stop offset="0" stop-color="%s"/>
			<stop offset="0.48" stop-color="%s"/>
			<stop offset="1" stop-color="%s"/>
		</linearGradient>
		<radialGradient id="halo">
			<stop offset="0" stop-color="#%s" stop-opacity="%s"/>
			<stop offset="1" stop-color="#%s" stop-opacity="0"/>
		</radialGradient>
	</defs>
	<circle cx="32" cy="32" r="29" fill="url(#halo)"/>
	<g stroke-linejoin="round">""" % [p.a, p.b, p.c, glow.to_html(false),
			"0.40" if is_max else "0.20", glow.to_html(false)]
	var groove_fill := "#c38078" if enemy else "#78a5c3"
	var groove_edge := "#e39a87" if enemy else "#82afcd"
	for i in blades.size():
		if i in active:
			svg += '<path d="%s" fill="url(#metal)" stroke="%s" stroke-width="1"/>' % [blades[i], p.rim]
		elif slots:
			svg += '<path d="%s" fill="%s" fill-opacity="0.09" stroke="%s" stroke-opacity="0.30"/>' % [
					blades[i], groove_fill, groove_edge]
	if is_max:
		svg += '<path d="M12,12 A28,28 0 0,1 52,12 M18,52 L32,59 L46,52" fill="none" stroke="%s" stroke-width="1.3"/>' % p.rim
	if 5 in active or (max_rank == 5 and is_max):
		svg += '<polygon points="32,10 36.5,17 32,22.5 27.5,17" fill="%s"/>' % p.core
	svg += '<polygon points="32,26 36.5,31.5 32,37 27.5,31.5" fill="#071019" stroke="%s"/>' % p.rim
	svg += '<polygon points="32,29 34.3,31.5 32,34 29.7,31.5" fill="%s"/></g></svg>' % p.core
	return svg


static func texture(rank: int, max_rank: int = 6, slots: bool = true, enemy: bool = false, bake_px: int = 64) -> ImageTexture:
	max_rank = 5 if max_rank == 5 else 6
	rank = clampi(rank, 1, max_rank)
	var bucket_px := 64 if bake_px <= 64 else 128
	# Pack both flags into one component to avoid allocating an Array on cache hits.
	var key := Vector4i(rank, max_rank, int(slots) | (int(enemy) << 1), bucket_px)
	if _cache.has(key):
		return _cache[key]
	var img := Image.new()
	if img.load_svg_from_string(_svg(rank, max_rank, slots, enemy), 2.0 * bucket_px / 64.0) != OK:
		push_error("Could not bake rank crest %s" % key)
		_cache[key] = null
		return null
	img.resize(bucket_px, bucket_px, Image.INTERPOLATE_LANCZOS)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func draw(canvas: CanvasItem, rect: Rect2, rank: int, max_rank: int = 6, slots: bool = true, enemy: bool = false, alpha: float = 1.0) -> void:
	if not is_instance_valid(canvas) or alpha <= 0.0 or not rect.has_area():
		return
	var pixels := (rect.size * canvas.get_screen_transform().get_scale()).abs()
	var tex := texture(rank, max_rank, slots, enemy, 64 if maxf(pixels.x, pixels.y) <= 36.0 else 128)
	if tex != null:
		rect.position = Vector2(roundf(rect.position.x), roundf(rect.position.y))
		canvas.draw_texture_rect(tex, rect, false, Color(1, 1, 1, clampf(alpha, 0., 1.)))


static func draw_centered(canvas: CanvasItem, center: Vector2, size_px: float, rank: int, max_rank: int = 6, slots: bool = true, enemy: bool = false, alpha: float = 1.0) -> void:
	var size := Vector2.ONE * roundf(size_px)
	draw(canvas, Rect2(center - size * .5, size), rank, max_rank, slots, enemy, alpha)
