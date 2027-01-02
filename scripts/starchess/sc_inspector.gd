extends "res://scripts/starchess/sc_surface.gd"

const SURFACE := preload("res://scripts/starchess/sc_surface.gd")
const HUD := preload("res://scripts/starchess/sc_instruments.gd")
const META := preload("res://scripts/starchess/sc_card_meta_view.gd")
const CARD := preload("res://scripts/starchess/sc_shop_card.gd")
const EMPHASIS := preload("res://scripts/starchess/sc_text_emphasis.gd")
const RAIL := preload("res://scripts/starchess/sc_tactical_rail_ui.gd")
const KEYWORDS := preload("res://scripts/starchess/sc_keyword_engine.gd")
const LEVEL := preload("res://scripts/ui/eve_level_badge.gd")
const STATUS := preload("res://scripts/ui/eve_status_icons.gd")
const STATUS_LABELS: Dictionary[String, String] = {
	"stun": "瘫痪", "jam": "干扰", "suppression": "压制", "dry": "缺电", "drain": "抽电",
	"shred": "盾抗降低", "recovery_down": "恢复降低", "layer_recovery_down": "维修降低",
	"shield_down": "回盾降低", "crit_down": "要害削弱", "crit_rate_down": "要害率降低", "untargetable": "不可选中",
	"immune": "免疫", "ew_immune": "电战免疫", "barrier": "屏障", "guard": "守护", "invulnerable": "无敌",
	"repair": "维修", "charge": "充能", "link": "链接", "armor_boost": "对甲增伤",
	"power": "增伤", "speed": "攻速", "drone": "无人机", "field": "力场",
	"evolution": "进化", "extra": "追加",
}

const HARDWARE := preload("res://scripts/starchess/sc_hardware_icons.gd")
const RULES := preload("res://scripts/data/eve_skill_rules.gd")
const INSET_X := 48.0
const TRAVEL := Vector2(-12.0, 0.0)
const LAYERS := [&"shield", &"armor"]
const GAUGE_TONES := [Color("74b4d4"), Color("b6c6d6"), Color("d6b87c")]
const ROMAN := ["I", "II", "III", "IV", "V"]

const DOSSIER_GLIDE_SEC := 0.15
const DOSSIER_HAIR_SEC := 0.18
const DOSSIER_FADE_OUT_SEC := 0.11
const INSPECT_BOOT_SEC := 0.18
const INSPECT_RETARGET_SEC := 0.15

var selected := -1
var recall: Button
var hovered: CARD
var dossier := Dossier.new()
var _outgoing := Dossier.new()
var _preview_motion: Tween
var _game: Variant
var _rail: RAIL
var _action_target := -1
var _action_stamp := 0
var _action_snapshot: Dictionary = {}
var preview_delta: Dictionary:
	get:
		return dossier.preview_delta
var _ship: EveShip
var _pinned: Dossier
var _hand_ref: Dictionary = {}
var _combat_pressed_card: CARD
var _scrim := ColorRect.new()
var _aux := SURFACE.new()
var _aux_text := Label.new()
var _aux_stats: Array[Dictionary] = []
var _unit_hud: Node
var _prior_occluders: Callable


# All four sources use the same typography, measurements and input targets.
# Only the pinned page owns the mouse. Previews leave the source card or rail in focus.
class Dossier extends Control:
	const SC_ICONS := preload("res://scripts/starchess/sc_icons.gd")
	const CORE_W := 340.
	const CORE_H := 324.
	const WING_W := 328.
	const FOCUS_WING_W := 472.
	const FOCUS_ZOOM := 1.5
	const NEST_ART := "res://assets/ships/drone_nest.png"
	static var _nest_texture: Texture2D
	const GAP_X := 10.
	const GAP_Y := 6.
	const PAD_X := 22.
	const INNER_W := CORE_W - PAD_X * 2.
	const STAT_INSET := 16.
	const SAFE_MARGIN := 20.
	const BLEED_X := 120.
	const FEATHER_Y := 26.
	const PARA_GAP := 4.
	const JOINER := "\u2060"
	const COMPOUNDS := ("对[盾甲](?:伤害|攻击)|(?:护盾|装甲)(?:伤害|值)?|盾伤|甲伤|伤害|回盾|修甲|"
			+ "回充|压制|抑盾|弹幕|瘫痪|攻速|生命|电容|等级|敌舰|友舰|无人机")
	const RANK_X := 99.
	const SLOT_H := 66.
	const MODULE_SIZE := 60.
	const MATRIX_ROW_H := 24.
	const MATRIX_HEAD_H := 44.
	const GAIN_GUTTER := 16.
	const TAG_H := 24.
	const TAG_LABEL_W := 46.
	const OPEN_SEC := .22
	const MILESTONES := [10, 40, 100]
	const PREVIEW_LABELS := {"hp": "生命", "shield": "护盾", "armor": "装甲", "atk": "攻击",
			"atk_armor": "对甲", "repair": "维修", "recovery_pct": "恢复", "cap_max": "电容上限",
			"cap_init": "初始电容", "cycle": "周期", "speed": "航速"}
	const PREVIEW_ICONS := {"hp": &"alive", "shield": &"shield", "armor": &"armor",
			"atk": &"damage", "atk_armor": &"dmg_armor", "repair": &"repair", "recovery": &"repair",
			"cap_max": &"cap_max", "cap_init": &"cap_init", "cycle": &"cooldown", "speed": &"move_speed"}
	const EFFECT_ICONS := {
		"攻击": &"damage", "装甲": &"armor", "护盾": &"shield", "射速周期": &"cooldown", "航速": &"move_speed",
		"攻击速度": &"atk_speed", "护盾穿透": &"penetration", "要害率": &"crit", "要害伤害": &"crit_dmg",
		"盾伤": &"dmg_shield", "对盾伤害": &"dmg_shield", "盾伤吸血": &"shield_lifesteal",
		"对盾伤害吸血": &"shield_lifesteal", "甲伤": &"dmg_armor", "对甲伤害": &"dmg_armor",
		"甲伤吸血": &"armor_lifesteal", "对甲伤害吸血": &"armor_lifesteal", "吸血": &"lifesteal",
		"生命": &"alive", "攻速": &"atk_speed", "抗性": &"resist", "维修": &"repair",
	}
	# Compound readings only. Each component is a canonical T3 key.
	const PAIRED_ICONS := {
		&"structure": [&"armor", &"hull"], &"attacks": [&"dmg_shield", &"dmg_armor"],
		&"cap_max": [&"capacitor", &"arrow_up"], &"cap_init": [&"capacitor", &"ready_pip"],
		&"cap_regen": [&"capacitor", &"clock"], &"penetration": [&"shield", &"damage"],
		&"shield_lifesteal": [&"dmg_shield", &"lifesteal"], &"armor_lifesteal": [&"dmg_armor", &"lifesteal"],
	}
	# Keep the keys and units used by _effect_lines intact for authored skill copy.
	const METRIC_ICONS := {
		"链接": &"ally", "无人机": &"ally", "连击": &"atk_speed", "弹幕": &"damage", "齐射": &"damage",
		"弹射上限": &"target", "段数": &"dot", "范围": &"range", "距离": &"range",
		"引导": &"clock", "瘫痪": &"warning", "持续": &"clock", "回盾抑制": &"shield",
		"减疗持续": &"repair", "延迟": &"clock", "判定": &"clock", "冷却": &"cooldown",
		"抽电": &"capacitor", "回电": &"capacitor", "修复": &"repair", "临时护盾": &"shield",
		"临时装甲": &"armor", "单次盾伤": &"dmg_shield", "攻速": &"atk_speed", "减伤": &"resist",
		"回复": &"repair", "分担": &"resist", "减疗": &"repair", "盾伤系数": &"dmg_shield",
		"甲伤系数": &"dmg_armor", "点燃": &"dot", "印记": &"target", "甲伤提升": &"dmg_armor",
		"装甲系数": &"armor", "额外护盾": &"shield", "基础值": &"damage", "倍率": &"skill",
	}
	const LOCKED := Color("829bb1")
	const ICE := Color("83dcf6")
	const INK_PRIMARY := Color("eef5fa")
	const INK_BODY := Color("cadbe5")
	const INK_LABEL := Color("a0bac8")
	const INK_CHAMPAGNE := Color("f0d6a1")
	const INK_HOSTILE := Color("d45b66")
	const ETCH_DARK := Color(0.008, 0.018, 0.032, 0.88)

	# Local page coordinates. The two columns share one reading ramp until
	# the shorter one ends. Blend to the remaining silhouette only once.
	const VEIL := """
shader_type canvas_item;
render_mode unshaded;
uniform vec2 column;
uniform vec2 upper;
uniform vec2 feather;
uniform bool right_anchored;

float reading(float x, float width) {
	float inward = right_anchored ? x : width - x;
	// Keep the ink on obsidian. Only the outboard 120 px fade into space.
	float density = mix(0.93, 0.95, clamp(inward / width, 0.0, 1.0));
	return density * smoothstep(-feather.x, 0.0, inward);
}

void fragment() {
	vec2 span = vec2(upper.x + feather.x, max(upper.y, column.y) + 2.0 * feather.y);
	vec2 p = UV * span - vec2(right_anchored ? feather.x : 0.0, feather.y);
	float core = 1.0 - smoothstep(0.0, feather.y, p.y - column.y);
	float wing = 1.0 - smoothstep(0.0, feather.y, p.y - upper.y);
	float full = reading(p.x, upper.x);
	float tail;
	if (core > wing) {
		tail = reading(p.x, column.x);
		if (right_anchored) {
			tail *= 1.0 - smoothstep(0.0, feather.x, p.x - column.x);
		}
	} else {
		tail = full * smoothstep(-feather.x, 0.0, p.x - column.x);
	}
	float coverage = full * min(core, wing) + tail * abs(core - wing);
	COLOR.a *= coverage * smoothstep(-feather.y, 0.0, p.y);
}
"""

	# Light the actual cutout. Sample one screen pixel towards the source so
	# the same bevel reads on a 512 px hull and on a mipmapped module.
	const GRAZE := """
shader_type canvas_item;
render_mode unshaded;
void fragment() {
	vec2 light = 0.72 * dFdx(UV) - 0.82 * dFdy(UV);
	float exposure = smoothstep(-0.45, 0.78, UV.x - UV.y);
	float edge = max(0.0, COLOR.a - texture(TEXTURE, UV + light).a);
	vec3 ice = vec3(0.64, 0.86, 1.0);
	vec3 steel = COLOR.rgb;
	vec3 lift = steel * (1.0 - steel) * (0.47 + 0.82 * exposure * ice);
	COLOR.rgb = steel + lift + ice * edge * (0.30 + 0.60 * exposure);
}
"""

	const FACTION_RAIL := {
		"caldari": CARD.METALS["caldari"][1],
		"gallente": CARD.METALS["gallente"][1],
		"amarr": CARD.METALS["amarr"][1],
		"minmatar": CARD.METALS["minmatar"][1],
	}

	static var _f_display: FontVariation
	static var _f_header: FontVariation
	static var _f_num: FontVariation
	static var _f_para: FontVariation
	static var _orphan := RegEx.create_from_string(r"^\p{Han}?[\p{P}\s]*$")
	static var _terms: RegEx
	static func _term_regex() -> RegEx:
		if _terms == null:
			var words: String = EMPHASIS.terms_source()
			_terms = RegEx.create_from_string(
					r"([+×-]?\d+(?:[.+/×-]\d+)*%?)(?: *(?:的?(?:" + words
					+ r")|格/秒|[秒格层级枚架发次轮点艘名]))?|" + words)
		return _terms

	var key: StringName = &""
	var _hull_key: StringName = &""
	var boot_t := 1.0
	static var _veil_shader: Shader
	static var _metal: ShaderMaterial
	static var _light: GradientTexture2D
	var _backdrop := ColorRect.new()
	var _veil := ShaderMaterial.new()
	var _spine_end := Vector2.ZERO
	var _host: SURFACE
	var _wing_width := WING_W
	var _live: EveShip
	var _dock_right := false
	var _source: CARD
	var _target_id := -1
	var _battle: Variant
	var _last_place := Vector2.INF
	var _last_layout := 0
	var _placement := Vector3.ZERO
	var _expand_right: Button
	var _expand_down: Button
	var deploy: Button
	var recall: Button
	var _wing: Control
	var _drawer: Control
	var _wing_ink: Control
	var _drawer_ink: Control
	var _hull_art: Control
	var _module_art: Control
	var _wing_matrix: Control
	var _drawer_matrix: Control
	var _right_tween: Tween
	var _down_tween: Tween
	var _right_open := false
	var _down_open := false
	var _right_t := 0.
	var _down_t := 0.
	var _wing_h := 0.
	var _drawer_h := 0.
	var _skill_h := 0.
	var _bay_h := 0.
	var _bay_extra := 0.
	var _slot_pitch := SLOT_H
	var _matrix_h := 0.
	var _matrix_cols := 2
	var _hover_slot := -1
	var _matrix_pointer := Vector2.INF
	var _stage_gap := 0.
	var _level := 1
	var _permanent := 1
	var _temp := 0
	var _upgrade := ""
	var _tier := 1
	var _empire := ""
	var _ship_name := ""
	var _motherhive := false
	var _unsellable := false
	var _items: Array[Dictionary] = []
	var _hardware: Array[Texture2D] = []
	var _fit_rows: Array[Dictionary] = []
	var _fit_totals: Array[Dictionary] = []
	var _fit_tags: Array[String] = []
	var _fit_stamp := 0
	var _summary_tag := ""
	var _summary: Array[String] = []
	var _short_effect := ""
	var _stat_nums: Array[String] = ["", "", ""]
	var _stat_bars: Array[float] = [0., 0., 0.]
	var _flash: Array[float] = [0., 0., 0.]
	var _cap_init := 0
	var _cap_max := 0
	var _cycle := 0.
	var _speed := 0.
	var _range := 0
	var _skill_title := ""
	var _layer_readout := ""
	var _metrics: Dictionary = {}
	var _skill_paras: Array[TextParagraph] = []
	var _skill_desc_y := 115.
	var _skill_desc_h := 0.
	var _stages: Array[Dictionary] = []
	var _active_stage := 0
	var _stage_progress := 0.
	var _next_hint := ""
	var _status := ""
	var _status_row: Array = []
	var _status_effects := {}
	var _bonus_copy := ""
	var _merge_gain := 0
	var preview_delta: Dictionary = {}
	var _preview_lines: Array[String] = []
	var _preview_paras: Array[TextParagraph] = []
	var _preview_h := 0.

	var offset_x := 0.0:
		set(value):
			offset_x = value
			# Always measure from the dock. Incremental subpixel moves would
			# leave a fractional drift when a reveal finishes at high FPS.
			layout()

	static func _ensure_fonts() -> void:
		if _f_display != null:
			return
		_f_display = FontVariation.new()
		_f_display.base_font = SURFACE.BOLD
		_f_display.variation_transform = Transform2D(Vector2(0.94, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
		_f_display.spacing_glyph = 2
		_f_display.opentype_features = {"tnum": 1}

		_f_header = FontVariation.new()
		_f_header.base_font = SURFACE.BOLD
		_f_header.variation_transform = Transform2D(Vector2(0.96, 0.0), Vector2(0.0, 1.0), Vector2.ZERO)
		_f_header.spacing_glyph = 1
		_f_header.opentype_features = {"tnum": 1}
		_f_header.fallbacks = CARD.hull_font().fallbacks

		_f_num = FontVariation.new()
		_f_num.base_font = SURFACE.BOLD
		_f_num.opentype_features = {"tnum": 1, "kern": 0}
		_f_num.spacing_glyph = 1

		_f_para = FontVariation.new()
		_f_para.base_font = SURFACE.REGULAR
		_f_para.variation_embolden = 0.025
		_f_para.spacing_glyph = 0
		_f_para.spacing_top = 1
		_f_para.spacing_bottom = 1
		_f_para.opentype_features = {"tnum": 1}
		for font: FontVariation in [_f_display, _f_num, _f_para]:
			font.fallbacks = _f_header.fallbacks

	static func rail_accent(empire: String) -> Color:
		var c: Variant = FACTION_RAIL.get(empire, FACTION_RAIL["caldari"])
		return c as Color

	static func _fit_size(font: Font, s: String, px: int, width: float) -> int:
		var fs := SURFACE.FONT.s(px)
		var measured := font.get_string_size(s, SURFACE.LEFT, -1, fs).x
		if width > 0.0 and measured > width:
			fs = maxi(1, floori(float(fs) * width / measured))
			while fs > 1 and font.get_string_size(s, SURFACE.LEFT, -1, fs).x > width:
				fs -= 1
		return fs

	static func etch_str(canvas: CanvasItem, font: Font, x: float, cy: float, width: float,
			s: String, px: int, ink: Color, align := SURFACE.LEFT) -> void:
		if ink.a <= 0.01 or s.is_empty():
			return
		var fs := _fit_size(font, s, px, width)
		var baseline := cy + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
		var at := Vector2(roundf(x), roundf(baseline))
		var etch := Color(ETCH_DARK, ETCH_DARK.a * ink.a)
		canvas.draw_string_outline(font, at + Vector2(0.0, 1.0), s, align, width, fs, 1, etch)
		canvas.draw_string(font, at, s, align, width, fs, ink)

	# WORD JOINER has zero advance. Record the figure ranges in the shaped
	# string so the extra code points never offset the accent or tint the noun.
	static func _bind_terms(copy: String, figures: Array[Vector2i]) -> String:
		var text := ""
		var cursor := 0
		for term in _term_regex().search_all(copy):
			text += copy.substr(cursor, term.get_start() - cursor)
			var token := term.get_string()
			var number := term.get_string(1)
			if number.is_empty():
				# Keywords and effect terms are fully emphasized.
				figures.append(Vector2i(text.length(), text.length() + token.length() * 2 - 1))
			else:
				figures.append(Vector2i(text.length(), text.length() + number.length() * 2 - 1))
			text += JOINER.join(token.split(""))
			cursor = term.get_end()
		return text + copy.substr(cursor)

	static func build_paragraphs(raw: String, font: Font, px: int, max_w: float,
			highlight := false, single_line := false) -> Array[TextParagraph]:
		var out: Array[TextParagraph] = []
		var cleaned := raw.strip_edges()
		if cleaned.is_empty():
			return out
		var parts := cleaned.split("\n", false)
		var fs := SURFACE.FONT.s(px)
		if single_line:
			# Keep authored clauses on the same type scale, even at 130%.
			for part in parts:
				fs = mini(fs, _fit_size(font, part, px, max_w))
		for raw_part in parts:
			var seg := raw_part.strip_edges()
			if seg.is_empty():
				continue
			var figures: Array[Vector2i] = []
			if not single_line or highlight:
				seg = _bind_terms(seg, figures)
			var tp := TextParagraph.new()
			tp.width = max_w
			tp.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
			tp.add_string(seg, font, fs)
			# Bring a word back onto a stranded final line without widening the
			# column, changing the copy, or adding another line to the wing.
			var lines := tp.get_line_count()
			if lines > 1 and _orphan.search(seg.substr(tp.get_line_range(lines - 1).x)):
				for step in range(1, 4):
					tp.width = max_w - fs * step
					if tp.get_line_count() != lines:
						tp.width = max_w
						break
					if not _orphan.search(seg.substr(tp.get_line_range(lines - 1).x)):
						break
			if highlight:
				_mark_figures(tp, figures)
			out.append(tp)
		return out

	static func _mark_figures(tp: TextParagraph, figures: Array[Vector2i]) -> void:
		var server := TextServerManager.get_primary_interface()
		var accents: Array[Vector4] = []
		var y := 0.
		for i in tp.get_line_count():
			var bounds := tp.get_line_range(i)
			for number in figures:
				var start := maxi(bounds.x, number.x)
				var end := mini(bounds.y, number.y)
				if start < end:
					for part in server.shaped_text_get_selection(tp.get_line_rid(i), start, end):
						accents.append(Vector4(i, y + tp.get_line_ascent(i), part.x, part.y))
			y += tp.get_line_size(i).y
		tp.set_meta(&"accents", accents)

	static func measure_paragraphs(paras: Array[TextParagraph]) -> float:
		if paras.is_empty():
			return 0.0
		var total := 0.0
		for i in paras.size():
			total += ceilf(paras[i].get_size().y)
			if i > 0:
				total += PARA_GAP
		return total

	static func draw_paragraphs(canvas: CanvasItem, paras: Array[TextParagraph],
			x: float, y: float, ink: Color, accent := Color("ffe3a2")) -> void:
		if paras.is_empty() or ink.a <= 0.01:
			return
		var rid := canvas.get_canvas_item()
		var etch := Color(ETCH_DARK, 0.84 * ink.a)
		var cur_y := y
		for tp in paras:
			var at := Vector2(roundf(x), roundf(cur_y))
			tp.draw_outline(rid, at + Vector2(0.0, 1.0), 1, etch)
			tp.draw(rid, at, ink)
			if tp.has_meta(&"accents"):
				var server := TextServerManager.get_primary_interface()
				for mark: Vector4 in tp.get_meta(&"accents"):
					# Double-strike widens the accents so keywords read as bold,
					# not just brighter, even inside shaped paragraphs.
					var clip := maxf(0., mark.z - 1.2)
					var width := mark.w + 2.4
					server.shaped_text_draw(tp.get_line_rid(int(mark.x)), rid,
							at + Vector2(-0.35, mark.y), clip, width, accent)
					server.shaped_text_draw(tp.get_line_rid(int(mark.x)), rid,
							at + Vector2(0.35, mark.y), clip, width, accent)
			cur_y += ceilf(tp.get_size().y) + PARA_GAP


	func _init() -> void:
		name = "CardDossier"
		auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		mouse_filter = MOUSE_FILTER_IGNORE
		texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		z_index = 14
		hide()
		if not _veil_shader:
			_veil_shader = Shader.new()
			_veil_shader.code = VEIL
		_veil.shader = _veil_shader
		_veil.set_shader_parameter("feather", Vector2(BLEED_X, FEATHER_Y))
		_backdrop.name = "Backdrop"
		_backdrop.color = Color("03060a")
		_backdrop.material = _veil
		_backdrop.mouse_filter = MOUSE_FILTER_IGNORE
		_backdrop.show_behind_parent = true
		add_child(_backdrop)
		if not _metal:
			_metal = ShaderMaterial.new()
			_metal.shader = Shader.new()
			_metal.shader.code = GRAZE
			_light = GradientTexture2D.new()
			_light.gradient = Gradient.new()
			_light.gradient.colors = PackedColorArray([Color.WHITE, Color(1., 1., 1., 0.)])
			_light.fill = GradientTexture2D.FILL_RADIAL
			_light.fill_from = Vector2(.5, .5)
			_light.fill_to = Vector2(.5, 0.)
		_hull_art = _content(self, _draw_hull)
		_hull_art.material = _metal
		_wing = _clip("SkillWing")
		_drawer = _clip("EquipmentDrawer")
		_wing_ink = _content(_wing, _draw_wing)
		_drawer_ink = _content(_drawer, _draw_drawer)
		_module_art = _content(_drawer_ink, _draw_modules)
		_module_art.material = _metal
		_wing_matrix = _content(_wing_ink, _draw_matrix.bind(true))
		_drawer_matrix = _content(_drawer_ink, _draw_matrix.bind(false))
		# The clips already own pointer input on pinned ships. Leave card
		# previews and the transparent feather entirely click-through.
		_wing.gui_input.connect(_matrix_input.bind(_wing_matrix))
		_drawer.gui_input.connect(_matrix_input.bind(_drawer_matrix))
		_wing.mouse_exited.connect(_wing_matrix.queue_redraw)
		_drawer.mouse_exited.connect(_drawer_matrix.queue_redraw)
		_drawer.mouse_exited.connect(_focus_slot.bind(-1))
		_expand_right = _trigger(self, "ExpandRight", "技能与进化", toggle_right_expanded)
		_expand_down = _trigger(self, "ExpandDown", "搭载装备", toggle_down_expanded)
		deploy = _trigger(self, "Deploy", "上阵", Callable())
		deploy.hide()
		recall = _trigger(_drawer, "Recall", "撤回手牌", Callable())
		recall.hide()

	func _clip(id: String) -> Control:
		var clip := Control.new()
		clip.name = id
		clip.clip_contents = true
		clip.mouse_filter = MOUSE_FILTER_STOP
		add_child(clip)
		return clip

	func _content(clip: Control, paint: Callable) -> Control:
		# Reveal the full-size art without stretching the text or hardware.
		var ink := Control.new()
		ink.mouse_filter = MOUSE_FILTER_IGNORE
		ink.draw.connect(paint)
		clip.add_child(ink)
		return ink

	func _trigger(parent: Control, id: String, label: String, press: Callable) -> Button:
		var btn := Button.new()
		btn.name = id
		btn.accessibility_name = label
		btn.set_meta(&"hover_label", label)
		btn.focus_mode = FOCUS_NONE
		btn.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		btn.flat = true
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			btn.add_theme_stylebox_override(state, empty)
		if press.is_valid():
			btn.pressed.connect(press)
		btn.draw.connect(_draw_trigger.bind(btn))
		parent.add_child(btn)
		return btn

	func set_boot(v: float) -> void:
		boot_t = clampf(v, 0., 1.)
		queue_redraw()

	func _collapse() -> void:
		_focus_slot(-1)
		_matrix_pointer = Vector2.INF
		if _right_tween:
			_right_tween.kill()
		if _down_tween:
			_down_tween.kill()
		# Clicked pages start with skills visible. Passive previews stay compact.
		_right_open = _host != null
		_down_open = false
		_right_t = float(_right_open)
		_down_t = 0.

	func set_right_expanded(open: bool) -> void:
		if open == _right_open:
			return
		_right_open = open
		_expand_right.queue_redraw()
		if _right_tween:
			_right_tween.kill()
		_right_tween = _animate(_right_t, open, _reveal_right)

	func toggle_right_expanded() -> void:
		set_right_expanded(not _right_open)

	func is_right_expanded() -> bool:
		return _right_open

	func set_down_expanded(open: bool) -> void:
		if open == _down_open:
			return
		_down_open = open
		_expand_down.queue_redraw()
		if _down_tween:
			_down_tween.kill()
		_down_tween = _animate(_down_t, open, _reveal_down)

	func toggle_down_expanded() -> void:
		set_down_expanded(not _down_open)

	func is_down_expanded() -> bool:
		return _down_open

	func _animate(start: float, open: bool, apply: Callable) -> Tween:
		if not is_visible_in_tree():
			apply.call(float(open))
			return null
		var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_method(apply, start, float(open), OPEN_SEC)
		return tween

	func _reveal_right(t: float) -> void:
		# Below a 0.004 px gap change Control can keep a stale global transform.
		# Finish the last fraction of a pixel together for the clip, dock and spine.
		_right_t = 1. if GAP_X * (1. - t) < .004 else t
		layout()

	func _reveal_down(t: float) -> void:
		_down_t = t
		_wing_ink.queue_redraw()
		layout()

	func get_right_toggle_global_rect() -> Rect2:
		return _expand_right.get_global_rect() if is_visible_in_tree() else Rect2()

	func get_down_toggle_global_rect() -> Rect2:
		return _expand_down.get_global_rect() if is_visible_in_tree() else Rect2()

	func get_occluder_rects() -> Array[Rect2]:
		var rects: Array[Rect2] = []
		for panel: Control in [self, _wing, _drawer]:
			if panel.is_visible_in_tree() and panel.size.x > 0. and panel.size.y > 0.:
				rects.append(panel.get_global_rect())
		return rects

	func display(card: CARD, bonus: String) -> void:
		_collapse()
		_show_card(card, bonus, {})

	func _show_card(card: CARD, bonus: String, projection: Dictionary) -> void:
		_live = null
		if _source != card:
			_last_place = Vector2.INF
		_source = card
		_target_id = -1
		_display_data(card.ship, bonus, projection)

	func _show_target(unit: Dictionary, projection: Dictionary, ship_id: int) -> void:
		_collapse()
		_live = null
		_source = null
		_target_id = ship_id
		_display_data(unit, "", projection)

	func display_live(ship: EveShip, can_recall: bool) -> void:
		if not _live or _live.id != ship.id:
			_collapse()
		_live = ship
		_source = null
		_target_id = ship.id
		recall.visible = can_recall and ship.team == 0
		# Combat may replace a body or grant levels while the panel is pinned.
		# Overlay live values on a shallow copy, never on the seat's card.
		var unit: Dictionary = ship.get_meta(&"sc_card_ref", {}).duplicate()
		unit.get_or_add("id", str(ship.ship_key))
		unit.get_or_add("name", ship.ship_name)
		unit.get_or_add("t2", ship.get_meta(&"sc_t2", false))
		unit.level = ship.get_meta(&"sc_perm_level", unit.get("level", 1))
		if ship.has_meta(LEVEL.META):
			unit.temp_level = maxi(0, int(ship.get_meta(LEVEL.META)) - int(unit.level))
		_display_data(unit, "", {})

	func _display_data(unit: Dictionary, bonus: String, projection: Dictionary) -> void:
		_ensure_fonts()
		var data := CARD.with_hull_stats(unit)
		key = StringName(META.canonical_id(str(data.id)))
		var row := META.ship(str(key))
		_motherhive = CARD.SYSTEMS.is_motherhive(data) or data.get("name", "") == "无人机母巢"
		# Keep the nest portrait independent of the hull used for combat stats.
		_hull_key = &"drone_nest" if _motherhive else StringName(CARD.hull_key(data))
		if _motherhive:
			key = &"drone_nest"
			row = {"skill_name":"母巢协议", "skill_text":"母巢不攻击。每 3 回合可升级协议。装甲协议解锁装备。"}
		var mounted := CARD.ADAPTER.mounted(data)
		var stats := META.telemetry(data, mounted)
		_level = stats.level
		_permanent = maxi(1, int(data.get("level", 1)))
		_temp = _level - _permanent
		_upgrade = "REFIT" if META.refitted(data) else ("T2" if data.get("t2", false) else "")
		_empire = str(data.get("empire", "caldari"))
		_ship_name = META.title(data)
		_tier = clampi(int(data.get("tier", 1)), 1, 5)
		_unsellable = _motherhive or data.get("unsellable", false) or data.get("summon", false)
		accessibility_name = _ship_name
		_items = META.loadout(data)
		_fit_stamp = hash(data.get("equips", []))
		_hardware.clear()
		for item in _items:
			_hardware.append(HARDWARE.display_texture(HARDWARE.equip_texture(item)))
		_build_fittings(data)
		var protocol := META.protocols(data)
		var listener: bool = not protocol.listener.is_empty() and (
				protocol.effect.is_empty() or row.get("face_listener", false))
		_summary_tag = "共振" if listener else str(protocol.tag)
		_short_effect = str(protocol.listener if listener else protocol.effect).trim_suffix("。")
		if _short_effect.contains("\n") or _f_para.get_string_size(_short_effect, SURFACE.LEFT,
				-1, SURFACE.FONT.s(14)).x > INNER_W - 25.:
			_short_effect = ""
		_summary.clear()
		if row.has("captions"):
			_summary = META.captions(data)
		elif not protocol.effect.is_empty():
			_summary.append(protocol.effect)
		if _summary_tag.is_empty():
			_summary_tag = "战术"
		_cap_init = stats.cap_init
		_cap_max = 0 if _motherhive else stats.cap_max
		_speed = _live.speed_cells if _live and mounted.is_empty() else stats.speed
		_cycle = _live.weapon_cycle if _live else stats.cycle
		_range = _live.range_cells if _live else int(data.get("range", 1))
		_flash = [0., 0., 0.]
		_status = ""
		_status_row.clear()
		_status_effects.clear()
		if _live:
			update_live(0., {})
		else:
			var attack := "%s / %s" % [String.num(stats.atk, 1), String.num(stats.atk_armor, 1)]
			var structure: int = stats.armor + stats.hull
			_stat_nums = [attack, str(stats.shield), str(structure)]
			var peak := maxf(stats.atk, stats.atk_armor)
			var hp_scale := maxf(850., maxf(stats.shield, structure) * 1.12)
			_stat_bars = [peak / maxf(125., peak * 1.12), stats.shield / hp_scale, structure / hp_scale]
		_build_skill(row, data)
		_update_progress()
		_expand_right.accessibility_description = _skill_title + "\n" + _next_hint
		_bonus_copy = bonus.strip_edges()
		_merge_gain = _source._merge_gain() if _source and _source.merge and projection.is_empty() else 0
		if not _live:
			recall.hide()
		mouse_filter = MOUSE_FILTER_STOP if _host else MOUSE_FILTER_IGNORE
		deploy.visible = _host != null and _source != null and _source.in_hand and not _battle.fighting
		if deploy.visible:
			deploy.accessibility_name = "合流" if _source.merge else "上阵"
			deploy.set_meta(&"hover_label", deploy.accessibility_name)
			deploy.tooltip_text = deploy.accessibility_name
			deploy.queue_redraw()
		preview_delta = projection.duplicate(true)
		show()
		_reflow()

	static var _salvo := RegEx.create_from_string(r"(?<!叠加)(\d+|一|两)(枚|架|次|轮|发)")
	static var _seconds := RegEx.create_from_string(r"(\d+(?:\.\d+)?)\s*秒(内|后|延迟)?")
	static var _distance := RegEx.create_from_string(r"(\d+|一|两)\s*格")
	static var _ratio := RegEx.create_from_string(r"\d+(?:\.\d+)?%")
	static var _strike := RegEx.create_from_string(r"造成(?:\d+次)?(\d+(?:\.\d+)?%)护盾伤害")
	static var _figures := RegEx.create_from_string(r"[-+]?\d+(?:[.+/]\d+)*%?[秒格枚架发次层点艘名]?")
	static var _rank_damage := RegEx.create_from_string(
			r"提升[至到](?:造成|每秒)?(\d+(?:\+\d+)?%)(?:的?(?:对?[盾甲]|护盾|装甲)(?:伤害|攻击力?))?$")

	static func _pct(value: float) -> String:
		return String.num(value * 100., 2).trim_suffix(".0") + "%"

	# The strip and the description share the base rank. Do not mix the
	# weapon's cycle or reach into an area, stun or duration measurement.
	func _skill_metrics(rule: Dictionary, copy: String) -> Dictionary:
		var fields := {}
		var salvo := _salvo.search(copy)
		if rule.has("links"):
			fields["链接"] = "×%d" % rule.links
		elif rule.has("drones"):
			fields["无人机"] = "×%d" % rule.drones
		elif rule.has("rounds"):
			fields["连击"] = "×%d" % rule.rounds
		elif salvo:
			var label: String = {"枚": "弹幕", "架": "无人机", "次": "连击", "轮": "齐射", "发": "弹幕"}[salvo.get_string(2)]
			if rule.has("window"):
				label = "弹射上限"
			fields[label] = "×" + salvo.get_string(1).replace("一", "1").replace("两", "2")
		elif RULES.SALVOS.has(key) and rule.has("shield") and not rule.has("second"):
			fields["弹幕"] = "×%d" % RULES.SALVOS[key][0].size()
		elif rule.has("ticks"):
			fields["段数"] = "×%d" % rule.ticks
		if int(rule.get("cast_count", 1)) > 1:
			fields["连发"] = "×%d" % int(rule.cast_count)
		if rule.has("radius"):
			fields["范围"] = "%d格" % rule.radius
		elif rule.get("reach", 0) > 0:
			fields["距离"] = "%d格" % rule.reach
		elif rule.get("pick") == "all":
			fields["范围"] = "全场"
		else:
			var distance := _distance.search(copy)
			if distance:
				fields["范围"] = distance.get_string(1).replace("一", "1").replace("两", "2") + "格"
		if rule.has("channel"):
			fields["引导"] = _stat_text(rule.channel * .001, "秒")
		if rule.has("stun"):
			fields["瘫痪"] = _stat_text(rule.stun, "秒")
		if rule.has("duration"):
			var timer := "持续"
			if rule.has("shield_down"):
				timer = "回盾抑制"
			elif rule.has("recovery_down"):
				timer = "减疗持续"
			fields[timer] = _stat_text(rule.duration, "秒")
		elif not rule.has("stun") or rule.has("window"):
			var seconds := _seconds.search(copy)
			if seconds:
				var suffix := seconds.get_string(2)
				var title := "延迟" if suffix in ["后", "延迟"] else ("判定" if rule.has("window") else "持续")
				fields[title] = seconds.get_string(1) + "秒"
		if rule.has("cooldown"):
			fields["冷却"] = _stat_text(rule.cooldown, "秒")
		if rule.has("drain"):
			fields["抽电"] = str(rule.drain)
		if rule.has("capacitor"):
			fields["回电"] = "%d/秒" % rule.capacitor
		if rule.has("repair"):
			fields["修复"] = str(rule.repair)
		if rule.has("bonus"):
			fields["临时护盾" if rule.has("shield") else "临时装甲"] = "+" + str(rule.bonus)
		# A per-hit percentage in the copy is not the cast's combined budget.
		var strike := _strike.search(copy)
		if strike and fields.size() < 4:
			fields["单次盾伤"] = strike.get_string(1)
		var ratios := {"speed": "攻速", "reduction": "减伤", "restore": "回复", "absorb": "分担",
				"recovery_down": "减疗", "shield": "盾伤系数", "armor": "甲伤系数",
				"burn": "点燃", "mark": "印记", "boost": "甲伤提升"}
		if rule.has("boost"):
			ratios.restore = "装甲系数"
		elif copy.contains("额外护盾"):
			ratios.restore = "额外护盾"
		for stat: String in ratios:
			if rule.has(stat) and fields.size() < 4 and not (stat == "shield" and strike):
				fields[ratios[stat]] = _pct(rule[stat])
		if fields.size() < 4 and rule.has("flat") and not strike:
			fields["基础值"] = str(rule.flat)
		if rule.is_empty():
			var ratio := _ratio.search(copy)
			if ratio:
				fields["倍率"] = ratio.get_string()
		return fields

	static func _stat_text(value: float, unit: String) -> String:
		return _pct(value) if unit == "%" else String.num(value, 2).trim_suffix(".0") + unit

	static func _change(label: String, before: float, after: float, unit: String) -> String:
		return "%s  %s → %s" % [label, _stat_text(before, unit), _stat_text(after, unit)]

	# Short names for mechanics whose first clause exceeds the headline
	# column. Counts come from the same evolution as the body text.
	const RANK_HEADINGS := {
		"emp_every": "第{emp_every}次攻击发射 EMP", "burst_every": "下次齐射 {missiles} 枚",
		"precision": "每 {precision_every} 击触发精准射击", "mark_speed": "连续射击命中附加标记",
		"followup": "施放后追加一次强化攻击", "stack_bonus": "本回合每次临时装甲 +{stack_bonus}",
		"behind": "穿透至目标身后 {behind} 格", "beam_every": "毁灭光束贯穿全场",
		"spread_drain": "扩散至一名相邻敌舰", "detonate": "电容耗尽时引爆核心",
		"spread": "点燃目标阵亡时爆炸", "stun_immune": "范围内己方全体免疫瘫痪",
		"links": "修复装甲最低的 {links} 艘友舰",
	}

	# Consume the effect clause before composing the explanation. Keep the
	# full formula if the flat component also changed, and combine matching
	# damage and repair amounts instead of printing the coefficient twice.
	static func _rank_effect(first: String, rest: PackedStringArray, previous: Dictionary,
			changes: Dictionary) -> String:
		if changes.has("restore") and first.contains("护盾值"):
			return _change("护盾回复", previous.restore, changes.restore, "%")
		if changes.has("restore") and first.contains("最大总血量"):
			return "回复最大生命的 " + _pct(changes.restore)
		var damage := _rank_damage.search(first)
		if damage and (changes.has("shield") or changes.has("armor") or changes.has("flat") or changes.has("boost")):
			var amount := damage.get_string(1)
			var layer := "shield" if changes.has("shield") else "armor"
			var label := "盾伤" if layer == "shield" else "甲伤"
			var next := _figures.search(rest[0]) if not rest.is_empty() else null
			if next and next.get_string() == amount:
				var paired := {"护盾值": "回盾", "临时装甲": "临时装甲", "装甲值": "修甲"}
				for stat: String in paired:
					if rest[0].contains(stat):
						rest.remove_at(0)
						return "%s与%s  %s" % [label, paired[stat], amount]
			if first.begins_with("正面") or first.begins_with("集火") or first.begins_with("主炮"):
				label = first.left(2) + label
			elif first.contains("每秒"):
				label = "每秒" + label
			if not changes.has("flat") and changes.has(layer) and previous.has(layer):
				return _change(label + "系数", previous[layer], changes[layer], "%")
			return label + "  " + amount
		if changes.has("bonus") and first.contains("临时"):
			if changes.has("restore"):
				return "临时装甲  %d+%s 甲伤" % [changes.bonus, _pct(changes.restore)]
			var label := "临时护盾" if previous.has("shield") else "临时装甲"
			return _change(label, previous.bonus, changes.bonus, "")
		if changes.has("stun") and previous.has("stun") and first.contains("时间"):
			return _change("瘫痪", previous.stun, changes.stun, "秒")
		if changes.has("rounds") and previous.has("rounds"):
			return _change("连击", previous.rounds, changes.rounds, "次")
		if changes.has("drones"):
			return _change("无人机", previous.get("drones", 1), changes.drones, "架")
		if changes.has("speed") and previous.has("speed"):
			return _change("基础攻速", previous.speed, changes.speed, "%")
		if changes.has("duration") and first.begins_with("持续时间"):
			return _change("持续", previous.duration, changes.duration, "秒")
		if changes.has("nearest") and first.contains("干扰"):
			return "干扰最近的 %d 艘敌舰" % changes.nearest
		if changes.has("path_ratio"):
			return ("沿途伤害  " if first.contains("突进") else "沿途盾伤  ") + _pct(changes.path_ratio)
		if changes.has("absorb"):
			return _change("伤害分担", previous.absorb, changes.absorb, "%")
		if changes.has("burn"):
			return "点燃每秒造成 %s 甲伤" % _pct(changes.burn)
		if changes.has("heal") and first.contains("回复") and changes.heal is Array:
			return "修甲  %d+%s 甲伤" % [changes.heal[0], _pct(changes.heal[1])]
		if changes.has("servant_armor"):
			return "无人机额外装甲  %s 甲伤" % _pct(changes.servant_armor)
		if changes.has("servant_damage"):
			return "无人机攻击  %s 甲伤" % _pct(changes.servant_damage)
		if changes.has("step"):
			return "每命中一舰盾伤 +" + _pct(changes.step)
		if changes.has("extend_ms"):
			return "击毁后射线延长 " + _stat_text(changes.extend_ms * .001, "秒")
		if changes.has("fleet_wide") and first.contains("免疫"):
			return "全队免疫电子战与瘫痪"
		if changes.has("decay") and changes.has("min_damage"):
			return "击毁后穿透，衰减 " + _pct(changes.decay)
		for feature: String in RANK_HEADINGS:
			if changes.has(feature):
				return RANK_HEADINGS[feature].format(changes)
		return first

	static func _rank_lines(previous: Dictionary, changes: Dictionary, copy: String) -> Array[String]:
		if previous.get("first") == 795 and previous.get("ticks") == 2 and changes.has("shield"):
			return ["每次盾伤提升至 %d+%s" % [changes.flat, _pct(changes.shield)], "连续造成 2 次伤害"]
		if changes.has("repair_flat"):
			return ["每次回盾 %d+%s" % [changes.repair_flat, _pct(changes.restore)], "齐射盾伤 %d+%s" % [changes.flat, _pct(changes.shield)]]
		if changes.has("stage2"):
			return ["10 层甲伤 %d+%s" % [changes.flat, _pct(changes.armor)], "20 层甲伤 %d+%s" % [changes.stage2[0], _pct(changes.stage2[1])]]
		# These upgrades express a trigger and its result inside one clause.
		if changes.has("speed") and previous.has("shield_down"):
			return ["攻速  +" + _pct(changes.speed), "施放后持续 %d 秒" % previous.duration]
		if changes.has("armor_plate"):
			return ["全场投射 · 装甲板 +" + _pct(changes.armor_plate), "施放后按自身装甲值计算"]
		if changes.has("perm_divisor"):
			return ["无人机继承  1/%d 等级" % changes.perm_divisor, "只计永久等级，向下取整后转为临时等级"]
		if changes.has("below_half") or changes.has("below_third"):
			var hit: Array = changes.get("below_half", changes.get("below_third"))
			return ["盾伤 %d + 甲伤 %s" % [hit[0], _pct(hit[1])], copy.get_slice("，", 0) + "生效"]
		if changes.has_all(["flat", "armor", "repair"]):
			return ["盾伤 %d + 甲伤 %s" % [changes.flat, _pct(changes.armor)], "回盾提升至 %d 点" % changes.repair]
		if changes.has("revenge_guard"):
			return ["阵亡后满血复生", "复仇形态下" + copy.get_slice("：", 1).trim_suffix("）")]
		if changes.has("counter"):
			return ["击退后减伤 " + _pct(changes.reduction), "突击当前目标，对范围内敌舰造成 %s 甲伤。减伤与瘫痪均持续 %s。" % [
					_pct(changes.counter), _stat_text(changes.stun, "秒")]]
		if changes.has("revive_stun"):
			return ["复生后盾甲与结构全满", copy.get_slice("，", 1)]
		if changes.has("opening"):
			return ["战场支配 · 全场轰击", "开战时造成 %d+%s 盾伤，支配持续至回合结束" % [
					changes.opening[0], _pct(changes.opening[1])]]
		if changes.has("final_stage"):
			return ["达到 %d 层追加进化" % changes.final_stage, copy.get_slice("：", 1).trim_suffix("。")]
		if changes.has("full_stacks"):
			return ["冲击时临时装甲直接满层", "额外修复自身 %d 点装甲" % changes.heal]
		if changes.has("full_count"):
			return ["回满最近 %d 艘友舰电容" % changes.full_count, "切换形态时立即生效"]
		if changes.has("capacitor"):
			return ["修甲  %d+%s 甲伤" % [changes.flat, _pct(changes.armor)], "切换形态时触发，每秒回电 %d 点" % changes.capacitor]
		if changes.has("missing_heal"):
			return ["回复已损生命的 " + _pct(changes.missing_heal), "施放时立即生效"]
		if changes.has("reduction") and copy.begins_with("技能持续期间"):
			return ["减伤  " + _pct(changes.reduction), "技能持续期间生效"]
		if changes.has("stun_every") and copy.begins_with("每第"):
			return ["沿线敌舰瘫痪 " + _stat_text(changes.stun, "秒"), "每施放 %d 次触发" % changes.stun_every]
		if changes.has("expand_every"):
			return ["爆炸范围扩大一格", "每引爆 %d 次延迟引信触发" % changes.expand_every]
		if changes.has("speed_per_cast"):
			return ["攻速  +" + _pct(changes.speed_per_cast), "每次技能爆发后叠加"]
		if changes.has("barrier"):
			return ["护盾  %d+%s 甲伤" % [changes.barrier[0], _pct(changes.barrier[1])], "持续 " + _stat_text(changes.duration, "秒")]
		if changes.has("radius") and copy.contains("点燃") and not changes.has("spread"):
			return ["范围点燃", "射击时波及目标周围 %d 格内的所有敌舰" % changes.radius]
		if changes.has("armor_repair") and not previous.has("armor_repair"):
			return ["每秒回盾 %d · 修甲 %d" % [previous.repair, changes.armor_repair], "作用于 %d 格内的友舰" % changes.radius]
		if changes.has("explosion"):
			return ["全场爆炸", "引导结束时造成 %d+%s 盾伤" % [changes.explosion[0], _pct(changes.explosion[1])]]
		if changes.has("track"):
			return ["覆盖射击追踪目标", "发射前目标移出范围时跟随移动，到位后造成 %d+%s 甲伤，瘫痪 1 格内敌舰 %s。" % [
					previous.secondary[0], _pct(previous.secondary[1]), _stat_text(changes.stun, "秒")]]
		if changes.has("link_speed"):
			return ["友舰提速 · 敌舰减速", "链路生效期间，双方攻速分别增减 " + _pct(changes.link_speed)]
		if changes.has("reignite"):
			return ["灰烬复燃", "施放时已有灰烬区，下次弹幕在该区域造成 %d+%s 盾伤并瘫痪敌舰 %s。" % [
					previous.flat, _pct(previous.shield), _stat_text(changes.reignite, "秒")]]

		# With ordinary catalog prose, promote one whole clause and move
		# a leading condition below it. No residual text means no second line.
		var clauses := copy.strip_edges().trim_suffix("。").replace("。\n", "，").replace("；", "，").split("，", false)
		if clauses.is_empty():
			return ["", ""]
		var first := clauses[0]
		clauses.remove_at(0)
		var condition := ""
		if not clauses.is_empty() and (first.ends_with("时") or first.ends_with("后") \
				or first.ends_with("期间") or first.begins_with("若") or first.begins_with("每发射")):
			condition = first
			first = clauses[0].trim_prefix("将").trim_prefix("则")
			clauses.remove_at(0)
		var focus := _rank_effect(first, clauses, previous, changes)
		var remaining := PackedStringArray()
		for clause in clauses:
			var part := clause.strip_edges().trim_prefix("并且").trim_prefix("并").trim_prefix("且")
			if part not in [first, focus, condition] and not remaining.has(part):
				remaining.append(part)
		var detail := "，".join(remaining)
		if not condition.is_empty():
			detail = condition + ("生效" if detail.is_empty() else "，" + detail)
		return [focus, detail]

	# Long descriptions need an explicit break between effects, especially
	# when a comma separates a trigger from its result. Keep values at base rank.
	const EFFECT_LINES := {
		"condor": "震爆弹造成 {flat}+{shield} 盾伤\n敌舰要害伤害降低 {crit_down}，持续 {duration} 秒",
		"corax": "导弹造成 {flat} 盾伤 + {armor} 甲伤\n自身回复 {repair} 点护盾",
		"moa": "裂解导弹造成 {shield} 盾伤\n回收残骸，为距目标最近的友舰回盾\n回复量为对盾攻击的 {shield}，持续 {duration} 秒",
		"caracal": "锁定 {reach} 格内最远的敌舰\n导弹造成 {flat}+{shield} 盾伤\n自身回盾 {repair} + 对盾伤害的 {restore}",
		"osprey": "谐波造成 {flat}+{shield} 盾伤\n敌舰瘫痪 {stun} 秒\n临时护盾 +{bonus}，持续 {duration} 秒",
		"drake": "干扰最近的敌舰，使其瘫痪 {stun} 秒\n瘫痪期间每 {interval} 秒造成 {flat}+{shield} 盾伤",
		"ferox": "弹向 {reach} 格内最远敌舰，每击 {flat}+{shield} 盾伤\n{window} 秒内命中同一目标 {threshold} 次，或无其他目标\n使该目标瘫痪 {stun} 秒",
		"burst": "每次普攻为护盾最低的友舰回盾\n回复 {repair_flat}+{restore} 对盾伤害\n支援齐射造成 {flat}+{shield} 盾伤",
		"slasher": "炸弹对 {radius} 格内敌舰造成 {ticks} 次 {flat}+{shield} 盾伤",
		"stabber": "每层超载提升 {speed} 基础攻速，持续 {duration} 秒\n攻速已达上限时改为增加 {overflow} 攻击力\n最多叠加 {stacks} 次",
		"talwar": "进入防御形态，减伤 {reduction}，持续 {duration} 秒\n每秒对身前敌舰造成 {flat} 点盾伤",
		"scythe": "将最远的敌舰拉至身边\n造成 {flat}+{shield} 盾伤\n友军优先攻击该目标",
		"raven": "引燃敌舰，造成 {flat}+{shield} 盾伤并等量回盾\n灰烬区每秒灼烧 {burn} 护盾，至自身阵亡\n自身每秒提升 {growth} 盾伤并回盾 {restore}",
		"rokh": "EMP 导弹轰击密集区，造成 {flat}+{shield} 盾伤\n敌舰回盾降低 {shield_down}，持续 {duration} 秒\n每击回盾 {restore}，{duration} 秒内每秒回复盾伤的 {regen}",
		"punisher": "向当前方向连续射击 {hits} 次\n每击造成 {flat}+{armor} 甲伤\n技能击杀后，下次施放额外射击 {hits} 次",
		"inquisitor": "在最远敌舰旁召唤无人机，继承自身100%对甲伤害\n每击造成 {flat}+{servant_damage} 对甲伤害\n满编后攻速 +{speed}，持续 {duration} 秒，不叠加",
		"maelstrom": "引导 {channel} 秒，每 {interval} 秒随机引爆一艘敌舰\n命中造成 {flat}+{shield} 盾伤\n恢复降低 {recovery_down}，持续 {duration} 秒，不叠加",
		"incursus": "向最近的敌舰突进 {reach} 格\n对目标造成 {flat}+{armor} 甲伤\n对沿途其他敌舰造成 {secondary} 甲伤",
		"tristan": "发射一架同级无人机，持续 {duration} 秒\n每架分担自身所受伤害的 {absorb}",
		"navitas": "强化舰艏，冲向最近的敌舰\n造成 {flat}+{armor} 甲伤\n临时装甲 +{bonus}，持续 {duration} 秒",
		"algos": "向没有派驻后勤无人机的最高等级友舰派驻无人机（每次释放共 {cast_count} 次）\n每次为友舰修甲 {flat}+{armor} 自身甲伤，并对敌舰造成等量甲伤\n友军均已有无人机时，改为延长最早派驻的无人机 5 秒",
		"catalyst": "向周围 {radius} 格发射延迟引信\n{first} 秒后引爆，造成 {flat}+{armor} 甲伤",
		"omen": "超载护盾 {duration} 秒，减伤 {reduction}\n每秒对 {radius} 格内敌舰造成 {flat}+{armor} 甲伤\n每次参与击杀，临时装甲 +{assist}",
		"executioner": "射击造成 {flat}+{armor} 甲伤\n点燃目标，每秒造成 {burn} 甲伤，持续 {time}",
		"maller": "朝敌舰最密集处发射射线，持续 {time}\n沿途每 {interval} 秒造成 {flat}+{armor} 甲伤",
		"augoror": "切换至后勤形态\n立即为友军修甲 {flat}+{armor} 自身甲伤\n友军每秒回复 {capacitor} 点电容，持续 {time}",
		"abaddon": "标记并突击最远敌舰，期间不可选中\n沿途造成 {flat}+{shield} 盾伤\n消耗标记，追加目标总生命 {mark} 的甲伤",
		"prophecy": "普攻叠一层，达 {first_rank} 层和 {last_rank} 层时进化\n{radius} 格内有敌舰时移至敌人较少处\n{first_rank} 层甲伤 {flat}+{armor}\n{last_rank} 层甲伤 {stage2_hit}",
		"thorax": "对 {reach} 格内敌舰连续射击 {rounds} 次\n{time}内每击造成 {flat}+{armor} 甲伤\n范围内每艘敌舰提供 30% 命中（上限 75%），落空无伤害",
		"vexor": "派出 {drones} 架无人机随机攻击，持续 {time}（每次释放共 {cast_count} 次）\n每架每秒造成 {flat}+{armor} 甲伤\n多架集火同一目标时伤害降至 {focus}",
		"exequror": "链接装甲最低的 {links} 艘友舰，持续 {time}\n每秒修甲 {flat}+{armor} 甲伤，触线受等量伤害\n伤害可叠加，离开后持续 {linger} 秒",
		"brutix": "集火最近敌舰，造成 {flat}+{armor} 甲伤\n{second} 秒后对同一目标覆盖射击\n对目标 {radius} 格内敌舰造成 {secondary} 甲伤",
		"myrmidon": "防护力场覆盖周围 {radius} 格，持续 {duration} 秒\n自身及范围内友舰免疫电子战\n临时装甲 +{bonus}",
		"dominix": "无人机临时等级为己方最高等级的一半\n突入敌舰密集区，造成 {flat}+{armor} 甲伤\n{radius} 格内敌舰瘫痪 {stun} 秒",
		"megathron": "主炮锁定 {reach} 格内最近的敌舰\n造成 {flat}+{armor} 甲伤\n敌舰护盾与装甲回复降低 {recovery_down}",
		"hyperion": "自身对甲伤害提升 {boost}\n获得 {bonus}+{restore} 甲伤的临时装甲\n持续 {duration} 秒",
	}

	func _effect_lines(base: Dictionary, copy: String) -> String:
		if not EFFECT_LINES.has(key):
			return copy.trim_suffix("。").replace("。", "\n").replace("；", "\n").replace("，", "\n")
		var values := base.duplicate()
		for stat: String in base:
			match stat:
				"stun":
					values[stat] = _stat_text(base[stat], "")
				"interval", "channel", "first", "second":
					values[stat] = _stat_text(base[stat] * .001, "")
				"secondary":
					values[stat] = "%d+%s" % [base.secondary[0], _pct(base.secondary[1])]
				"evolution":
					values.first_rank = base.evolution[0]
					values.last_rank = base.evolution[1]
				"shred":
					values.shred = roundi(base.shred * 100.)
				"shield", "armor", "crit_down", "shield_down", "recovery_down", "restore", "regen", \
						"growth", "speed", "overflow", "reduction", "burn", "absorb", "mark", "focus", "boost", \
						"servant_damage", "servant_armor":
					values[stat] = _pct(base[stat])
		if base.has("stage2"): values.stage2_hit = "%d+%s" % [base.stage2[0], _pct(base.stage2[1])]
		values.hit = _metrics.get("单次盾伤", "")
		values.hits = str(_metrics.get("连击", "")).trim_prefix("×")
		values.time = _metrics.get("持续", "")
		return EFFECT_LINES[key].format(values)

	func _build_skill(row: Dictionary, data: Dictionary = {}) -> void:
		var copy := str(row.get("skill_text", ""))
		var base := RULES.for_level(str(key), 1)
		var replacement := META.t2_skill(data) if not data.is_empty() else ""
		if not replacement.is_empty():
			# T2 replaces only the base hull's skill copy; the upgrade route stays.
			_skill_title = META.skill_name(data).replace("I型", "一型")
			copy = replacement
			_metrics = _skill_metrics({}, copy)
		else:
			_skill_title = str(row.get("skill_name", "战术模块")).replace("I型", "一型")
			_metrics = _skill_metrics(base, copy)
			copy = _effect_lines(base, copy)
		_layer_readout = ""
		if _live:
			_layer_readout = "对盾 %.1f    对甲 %.1f\n护盾 %d    装甲 %d    结构 %d" % [
				_live.dmg_shield, _live.dmg_armor, ceili(_live.max_hp.shield),
				ceili(_live.max_hp.armor), ceili(_live.max_hp.hull)]
		var focused := _host != null
		_skill_desc_y = (163. if _live else 115.) + (8. if focused else 0.)
		_skill_paras = build_paragraphs(copy, _f_para, 19 if focused else 14,
				_wing_width - PAD_X * 2., true, not focused)
		_skill_desc_h = measure_paragraphs(_skill_paras)
		_stages.clear()
		var top := _skill_desc_y + _skill_desc_h + 22.
		var ranks: Dictionary = RULES.EVOLUTIONS.get(key, {})
		var previous := base.duplicate()
		for i in mini(MILESTONES.size(), row.get("stages", []).size()):
			var threshold: int = MILESTONES[i]
			var changes: Dictionary = ranks.get(threshold, {})
			var lines := _rank_lines(previous, changes, row.stages[i])
			var paras := build_paragraphs(lines[0], _f_header, 18 if focused else 14,
					_wing_width - RANK_X - PAD_X, false, not focused)
			if paras.is_empty():
				continue
			var head_h := measure_paragraphs(paras)
			paras.append_array(build_paragraphs(lines[1], _f_para, 17 if focused else 13, _wing_width - 60., true))
			var h := measure_paragraphs(paras)
			var row_h := maxf(54., h + (32. if focused else 24.))
			_stages.append({"threshold": threshold, "paras": paras, "h": h, "head_h": head_h,
					"y": top + floorf((row_h - h) * .5), "top": top, "row_h": row_h})
			previous.merge(changes, true)
			top += row_h
		_skill_h = maxf(CORE_H, top + 9.)

	func _update_progress() -> void:
		_active_stage = 0
		var origin := 1
		for threshold: int in MILESTONES:
			if _level < threshold:
				_next_hint = "距离 %s 阶进化还需 %d 级" % [ROMAN[_active_stage], threshold - _level]
				_stage_progress = float(_level - origin) / float(threshold - origin)
				return
			_active_stage += 1
			origin = threshold
		_stage_progress = 1.0
		_next_hint = "已解锁全部进化"

	## Signed values use game units. A *_pct field uses percentage points.
	## A before/after pair may instead supply absolute telemetry snapshots.
	func set_preview_delta(delta_dict: Dictionary) -> void:
		if preview_delta == delta_dict:
			return
		preview_delta = delta_dict.duplicate(true)
		_reflow()

	func clear_preview_delta() -> void:
		set_preview_delta({})

	static func _signed(value: float) -> String:
		var sign_text := "+" if value > 0.0 else ""
		return sign_text + String.num(value, 4).trim_suffix(".0")

	# Compare the complete fit with the bare hull once. Caps, fixed fire
	# rates and rounding can make the net gain differ from a sum of items.
	static func _fitting_changes(before: Dictionary, after: Dictionary, interval: float) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		var split: bool = after.atk - before.atk != after.atk_armor - before.atk_armor
		var labels := {"atk": &"dmg_shield" if split else &"damage", "atk_armor": &"dmg_armor",
				"shield": &"shield", "armor": &"armor", "cap_max": &"cap_max",
				"cap_init": &"cap_init", "speed": &"move_speed"}
		for stat: String in labels:
			if stat == "atk_armor" and not split:
				continue
			var start := float(before[stat])
			var finish := float(after[stat])
			var change := finish - start
			if not is_zero_approx(change):
				out.append({"label": labels[stat], "before": String.num(start, 4).trim_suffix(".0"),
						"after": String.num(finish, 4).trim_suffix(".0"),
						"delta": _signed(change)})
		if before.cycle > 0. and after.cycle > 0. and not is_equal_approx(before.cycle, after.cycle):
			var initial_rate: float = interval / before.cycle
			var final_rate: float = interval / after.cycle
			out.append({"label": &"atk_speed", "before": _pct(initial_rate), "after": _pct(final_rate),
					"delta": _signed(snappedf((final_rate - initial_rate) * 100., .01)) + "%"})
		return out

	static func _fitting_lines(entries: Array[String]) -> Array[String]:
		var lines: Array[String] = []
		var line := ""
		var width := WING_W - PAD_X * 2. - TAG_LABEL_W
		for entry in entries:
			var next := entry if line.is_empty() else line + "   ·   " + entry
			if not line.is_empty() and _f_num.get_string_size(next, SURFACE.LEFT, -1, SURFACE.FONT.s(13)).x > width:
				lines.append(line)
				line = entry
			else:
				line = next
		if not line.is_empty():
			lines.append(line)
		return lines

	func _fitting_snapshot(card: Dictionary, mods: Array) -> Dictionary:
		var values := META.telemetry(card, mods)
		# Pinned gauges use battle-scaled HP and round up. Isolated bodies
		# exclude auras, on-hit boosts and damage taken by the live ship.
		if _live:
			var bodies := CARD.SYSTEMS.build_board_fleet([card], _live.team)
			if not bodies.is_empty():
				var body := bodies[0]
				values.shield = ceili(body.max_hp.shield)
				values.armor = ceili(body.max_hp.armor)
				values.cycle = body.weapon_cycle
		return values

	# A mixed module's short icon caption sometimes names its permanent
	# stat. In the passive strip keep only the independent mechanic.
	const TRIGGER_TAGS := {
		"crit_per_hit": "受击叠暴击", "disable_per_cap": "耗电变形", "mark_sec": "标记殉爆",
		"speed_per_shield": "普攻附加盾伤", "start_hp_loss": "开战扣血", "speed_step": "回电提速",
		"debuff_immune": "免疫减益", "redirect": "伤害转移", "break_stun": "破盾眩晕",
		"low_hp_mult": "残血吸血翻倍",
	}
	const FIT_ONLY := ["shield_flat", "armor_flat", "shield_dmg_flat", "armor_dmg_flat",
			"shield_dmg_pct", "armor_dmg_pct", "hp_pct", "atk_speed", "cap_delta", "cap_init",
			"move_speed", "damage", "fixed_speed", "battle_start_shield"]
	const FIT_MODIFIERS := {"crit_rate": &"crit", "recovery": &"repair", "lifesteal": &"lifesteal",
			"shield_lifesteal": &"shield_lifesteal", "armor_lifesteal": &"armor_lifesteal",
			"penetration": &"penetration", "cap_regen": &"cap_regen"}

	# Only convert effects made entirely of signed stats. Keep conditional
	# clauses, trigger timing and authored equipment descriptions together.
	static var _stat_clause := RegEx.create_from_string(r"^([^+−-]+?)\s*([+−-]\d+(?:\.\d+)?%?)$")

	static func stat_effects(copy: String) -> Array[Dictionary]:
		var readings: Array[Dictionary] = []
		for clause in copy.strip_edges().trim_suffix("。").split("，", false):
			var hit := _stat_clause.search(clause.strip_edges())
			if not hit or not EFFECT_ICONS.has(hit.get_string(1)):
				return []
			readings.append({"icon": EFFECT_ICONS[hit.get_string(1)], "value": hit.get_string(2)})
		return readings

	static func draw_stat_effects(canvas: CanvasItem, x: float, cy: float, width: float,
			readings: Array[Dictionary]) -> void:
		if readings.is_empty():
			return
		_ensure_fonts()
		var stride := width / readings.size()
		for stat in readings:
			_reading(canvas, x, cy, stride - 4., stat.icon, stat.value)
			x += stride

	static func _passive_tag(effect: Dictionary, caption: String) -> String:
		if effect.has("forge_cost") or effect.has("speed_and_damage_per_level"):
			return ""
		for trigger: String in TRIGGER_TAGS:
			if effect.has(trigger):
				return TRIGGER_TAGS[trigger]
		for stat: String in effect:
			if stat not in FIT_ONLY and not FIT_MODIFIERS.has(stat):
				return caption
		return ""

	func _build_fittings(data: Dictionary) -> void:
		_fit_rows.clear()
		_fit_totals.clear()
		_fit_tags.clear()
		if _items.is_empty():
			return
		var prefix := data.duplicate()
		prefix.equips = []
		var bare := _fitting_snapshot(prefix, [])
		var mounted := []
		var sums := {}
		var tags: Array[String] = []
		var barrier := 0
		for slot in data.get("equips", []):
			if _fit_rows.size() >= _items.size():
				break
			if META.equipment(slot).is_empty():
				continue
			prefix.equips.append(slot)
			var mods := CARD.ADAPTER.mounted(prefix)
			var item := _items[_fit_rows.size()]
			var summary := str(item.get("summary", ""))
			# Keep the compact catalog line for ordinary Tier V fittings.
			if slot is Dictionary and str(slot.get("summary", "")).is_empty() and not META.custom_equipment_copy(item):
				var compact: Dictionary = META.EQUIPMENT.get(item.get("id", ""), item)
				summary = str(compact.get("summary", summary)).trim_suffix("。")
			var enabled := mods.size() > mounted.size()
			var readings := stat_effects(summary)
			if enabled:
				var effect: Dictionary = mods.back()
				for stat: String in FIT_MODIFIERS:
					if effect.has(stat):
						sums[stat] = sums.get(stat, 0.) + effect[stat]
				barrier += _level * int(effect.get("battle_start_shield", 0))
				var passive := _passive_tag(effect, summary if readings.is_empty() else "")
				if META.is_sage_guard(item):
					passive = HARDWARE.short_equip_tag(item)
				if not passive.is_empty() and not tags.has(passive):
					tags.append(passive)
				mounted = mods
			_fit_rows.append({"summary": summary, "enabled": enabled, "readings": readings})
		if mounted.is_empty():
			return
		var fitted := _fitting_snapshot(prefix, mounted)
		_fit_totals = _fitting_changes(bare, fitted, float(data.get("atk_interval", 1.)))
		for stat: String in sums:
			var value := str(int(sums[stat])) if stat == "cap_regen" else _pct(sums[stat])
			_fit_totals.append({"label": FIT_MODIFIERS[stat], "delta": "+" + value})
		if barrier > 0:
			tags.push_front("开战屏障 +%d" % barrier)
		_fit_tags = _fitting_lines(tags)

	func _compose_preview() -> void:
		_preview_lines.clear()
		_preview_paras.clear()
		# Auction bonuses arrive as "module    stat signed-percent".
		if not _bonus_copy.is_empty():
			var bonus_stats := stat_effects(_bonus_copy.get_slice("    ", 1))
			if not bonus_stats.is_empty():
				_preview_lines.append(_bonus_copy)
				for stat in bonus_stats:
					_preview_chip(stat.icon, stat.value)
		if _merge_gain > 0:
			_preview_lines.append("合流 +%d" % _merge_gain)
			_preview_chip(&"merge", "+%d" % _merge_gain)
		var before: Dictionary = preview_delta.get("before", {})
		var after: Dictionary = preview_delta.get("after", {})
		var start := int(preview_delta.get("from_level", before.get("level", _level)))
		var finish := int(preview_delta.get("to_level", after.get("level",
				start + int(preview_delta.get("level_delta", 0)))))
		if start != finish:
			var levels := "Lv.%d  →  Lv.%d" % [start, finish]
			_preview_chip(&"level", "%d → %d" % [start, finish])
			var unlocks := PackedStringArray()
			for i in MILESTONES.size():
				if start < MILESTONES[i] and finish >= MILESTONES[i]:
					unlocks.append(ROMAN[i])
					_preview_chip(&"t2_evo", str(i + 1))
			if not unlocks.is_empty():
				levels += "  ·  解锁 %s 阶技能" % "、".join(unlocks)
			_preview_lines.append(levels)
		var values: Dictionary = {}
		for stat: String in PREVIEW_LABELS:
			if after.has(stat) and before.has(stat):
				values[stat] = float(after[stat]) - float(before[stat])
			if preview_delta.has(stat) or preview_delta.has(stat + "_delta"):
				values[stat] = float(preview_delta.get(stat, preview_delta.get(stat + "_delta")))
			if not stat.ends_with("_pct") and preview_delta.has(stat + "_pct"):
				values[stat + "_pct"] = float(preview_delta[stat + "_pct"])
		if values.has("atk_armor") and is_equal_approx(float(values.get("atk", 0.)), float(values.atk_armor)):
			values.erase("atk_armor")
		# Level scaling changes both layers. Show their sum once in the strip,
		# preserving the full snapshots and any explicit fitting adjustments.
		if start != finish and values.has_all(["hp", "shield", "armor"]) \
				and is_equal_approx(values.hp, values.shield + values.armor + float(after.get("hull",0)) - float(before.get("hull",0))) \
				and not (preview_delta.has("shield") or preview_delta.has("armor") \
						or preview_delta.has("shield_delta") or preview_delta.has("armor_delta")):
			values.erase("shield")
			values.erase("armor")
		for stat: String in values:
			var amount := float(values[stat])
			if is_zero_approx(amount):
				continue
			var base := stat.trim_suffix("_pct")
			var title := str(PREVIEW_LABELS.get(stat, PREVIEW_LABELS.get(base, "")))
			var id: StringName = PREVIEW_ICONS[base]
			if stat == "atk" and values.has("atk_armor"):
				title = "对盾"
				id = &"dmg_shield"
			var value := _signed(amount) + ("%" if stat.ends_with("_pct") else "")
			_preview_lines.append(title + " " + value)
			_preview_chip(id, value)
		if preview_delta.get("evolution", false):
			_preview_lines.append(str(preview_delta.get("detail", "进化")))
			_preview_chip(&"t2_evo", "")
		elif preview_delta.get("equipment_effect", false):
			var effect := str(preview_delta.get("detail", "")).strip_edges()
			if not effect.is_empty():
				_preview_lines.append(effect)
				var readings := stat_effects(effect)
				if readings.is_empty():
					_preview_paras.append_array(build_paragraphs(effect, _f_para, 13, INNER_W - 24.))
				for stat in readings:
					_preview_chip(stat.icon, stat.value)
		_accessible_readings()

	func _accessible_readings() -> void:
		var lines := PackedStringArray([_summary_tag, _layer_readout, _status])
		if not _bonus_copy.is_empty() and not _preview_lines.has(_bonus_copy):
			lines.append(_bonus_copy)
		lines.append_array(PackedStringArray(_preview_lines))
		accessibility_description = "\n".join(lines).strip_edges()

	# Shape a whole icon/value pair on the same line. The spoken labels never
	# enter the paragraphs, and the measured rows still drive page placement.
	func _preview_chip(id: StringName, value: String) -> void:
		var width := INNER_W - 24.
		var inset := _stat_width(id) + 4.
		var fs := _fit_size(_f_num, value, 13, width - inset)
		var span := inset + ceilf(_f_num.get_string_size(value, SURFACE.LEFT, -1, fs).x)
		var row: TextParagraph = null if _preview_paras.is_empty() else _preview_paras.back()
		if row == null or row.get_size().x + 12. + span > width:
			row = TextParagraph.new()
			row.width = width
			row.break_flags = TextServer.BREAK_MANDATORY
			row.set_meta(&"icons", [])
			_preview_paras.append(row)
		var icons: Array = row.get_meta(&"icons")
		var gap := 0. if icons.is_empty() else 12.
		icons.append({"id": id, "x": 0. if icons.is_empty() else row.get_size().x + gap})
		row.add_object(icons.size(), Vector2(inset + gap, 18.))
		if not value.is_empty():
			row.add_string(value, _f_num, fs)

	func _draw_preview() -> void:
		var x := PAD_X + 10.
		var y := 111.
		draw_paragraphs(self, _preview_paras, x, y, ICE)
		for row in _preview_paras:
			var h := ceilf(row.get_size().y)
			for icon in row.get_meta(&"icons", []):
				_stat_icons(self, x + icon.x, y + h * .5, icon.id, ICE)
			y += h + PARA_GAP

	func update_live(delta: float, effects: Dictionary) -> void:
		var dirty := false
		var labels := PackedStringArray()
		var row := STATUS.queue(effects)
		var states := {}
		for effect: String in row:
			var label: String = STATUS_LABELS.get(effect, effect)
			var stacks := int(effects.get(effect, {}).get("stacks", 0))
			labels.append(label + ("×%d" % stacks if stacks > 1 else ""))
			if not effect.begins_with("+"):
				states[effect] = {"stacks": stacks, "fraction": effects[effect].get("fraction", 1.)}
		var status := "  ·  ".join(labels)
		if status != _status:
			_status = status
			_accessible_readings()
			dirty = true
		if row != _status_row or states != _status_effects:
			_status_row = row
			_status_effects = states
			dirty = true
		for i in 3:
			# Prep bodies have no running skill controller yet.
			var value := _live.skill_cap if _live.skill_cap_max > 0. else float(_cap_init)
			var total := _live.skill_cap_max if _live.skill_cap_max > 0. else float(_cap_max)
			if i < 2:
				value = _live.hp[LAYERS[i]]
				total = _live.max_hp[LAYERS[i]]
				if i == 1:
					value += _live.hp.get(&"hull", 0.)
					total += _live.max_hp.get(&"hull", 0.)
			var numbers := "%d / %d" % [maxi(0, ceili(value)), maxi(0, ceili(total))]
			var fraction := clampf(value / maxf(1., total), 0., 1.)
			if numbers != _stat_nums[i] or not is_equal_approx(fraction, _stat_bars[i]):
				_stat_nums[i] = numbers
				_stat_bars[i] = fraction
				_flash[i] = 1. if delta > 0. else 0.
				dirty = true
			if _flash[i] > 0.:
				_flash[i] = move_toward(_flash[i], 0., delta / .18)
				dirty = true
		if dirty:
			queue_redraw()
			if _right_t > 0.:
				_wing_ink.queue_redraw()

	# Use the compact width so readings fit both the drawer and either wing.
	func _gain_columns() -> int:
		if _fit_totals.size() < 3 or _fit_totals.size() == 4:
			return 2
		var cell := floorf((WING_W - PAD_X * 2. - GAIN_GUTTER * 2.) / 3.)
		for stat in _fit_totals:
			var gain := _f_num.get_string_size(stat.delta, SURFACE.LEFT, -1, 16).x
			if gain > cell - _stat_width(stat.label) - 4.:
				return 2
		return 3

	func _reflow() -> void:
		_ensure_fonts()
		_compose_preview()
		_preview_h = 0. if _preview_paras.is_empty() else measure_paragraphs(_preview_paras) + 14.
		var core_bottom := CORE_H + _preview_h
		size = Vector2(CORE_W, core_bottom + (46. if deploy.visible else 0.))
		deploy.position = Vector2(PAD_X, core_bottom)
		deploy.size = Vector2(INNER_W, 34.)
		_expand_right.position = Vector2(PAD_X, core_bottom - 76.)
		_expand_right.size = Vector2(INNER_W, 34.)
		_expand_down.position = Vector2(PAD_X, core_bottom - 39.)
		_expand_down.size = Vector2(INNER_W, 29.)
		for btn in [_expand_right, _expand_down]:
			btn.queue_redraw()
		recall.size = Vector2(106., 28.)
		_bay_h = SLOT_H * 3. + (84. if recall.visible else 48.)
		_matrix_cols = _gain_columns()
		_matrix_h = MATRIX_HEAD_H + MATRIX_ROW_H * ceilf(float(_fit_totals.size()) / _matrix_cols) + 12.
		if not _fit_tags.is_empty():
			_matrix_h += 12. + TAG_H * _fit_tags.size()
		elif _fit_totals.is_empty():
			_matrix_h += MATRIX_ROW_H
		var full_h := maxf(_skill_h + _matrix_h, size.y + GAP_Y + _bay_h)
		_bay_extra = full_h - size.y - GAP_Y - _bay_h
		_wing_ink.size = Vector2(_wing_width, full_h)
		_drawer_ink.size = Vector2(CORE_W, _bay_h + maxf(_matrix_h, _bay_extra))
		_drawer_matrix.position = Vector2(0., SLOT_H * 3. + 40.)
		_drawer_matrix.size = Vector2(CORE_W, _matrix_h)
		# Give spare height to the milestone spine first. The strip keeps its
		# pitch and hit boxes when it transfers from the shorter drawer.
		var spare := full_h - _skill_h - _matrix_h
		_stage_gap = minf(16., floorf(spare / 5.))
		_wing_matrix.position = Vector2(0., _skill_h + floorf(spare * .6))
		_wing_matrix.size = Vector2(_wing_width, _matrix_h)
		_hull_art.size = size
		_module_art.size = Vector2(CORE_W, SLOT_H * 3. + _bay_extra)
		_hull_art.queue_redraw()
		_module_art.queue_redraw()
		_drawer_matrix.queue_redraw()
		_wing_matrix.queue_redraw()
		_wing_ink.queue_redraw()
		_drawer_ink.queue_redraw()
		layout()
		queue_redraw()

	func _bounds() -> Rect2:
		var parent := (_host.get_parent() if _host else get_parent()) as SURFACE
		if parent:
			return parent.sky_bounds()
		return get_viewport_rect() if is_inside_tree() else Rect2(Vector2.ZERO, SURFACE.BASE)

	func _target_box(inv: Transform2D) -> Rect2:
		if is_instance_valid(_source) and _source.is_inside_tree():
			var xf := inv * _source.get_global_transform_with_canvas()
			var slot := Rect2(Vector2.ZERO, _source.size if _source.auction else CARD.FACE)
			var face := xf * _source._face_transform() * slot.grow(30.)
			return face.merge(xf * slot)
		if _target_id < 0 or not _battle:
			return Rect2()
		var visual := _battle.arena.get_ship_visual(_target_id) as EveShipVisual
		if not visual or not visual.is_visible_in_tree():
			return Rect2()
		var camera: Camera3D = _battle.arena.camera
		var rect := visual.hud_screen_bounds(camera).grow(9.)
		var hull := visual.hull_world_aabb()
		if hull.has_volume():
			for i in 8:
				var point := hull.get_endpoint(i)
				if not camera.is_position_behind(point):
					rect = rect.expand(camera.unproject_position(point))
		var hud = _battle.arena.unit_hud
		var bar: Rect2 = hud.rows.get(_target_id, {}).get("bar_rect", Rect2())
		if bar.has_area():
			rect = rect.merge(hud.get_global_transform_with_canvas() * bar)
		return inv * rect

	# Place the complete painted page, including the directional feather. The
	# target is a hard exclusion. Other HUD rectangles rank otherwise valid docks.
	func _place_page(safe: Rect2, extent: Vector2) -> Vector3:
		if _host:
			var padded := extent + Vector2(2. * PAD_X, 2. * FEATHER_Y)
			var scale_fit := minf(FOCUS_ZOOM, minf(safe.size.x / padded.x, safe.size.y / padded.y))
			var origin := (safe.get_center() - extent * scale_fit * .5).round()
			return Vector3(origin.x, origin.y, scale_fit)
		var canvas := get_parent() as Control
		var inv := canvas.get_global_transform_with_canvas().affine_inverse()
		var target := _target_box(inv)
		var exclusion := target.grow(26.)
		var obstacles: Array[Rect2] = []
		var source_rect := Rect2()
		if _battle and _battle.has_method("_inspector_obstacles"):
			for rect: Rect2 in _battle._inspector_obstacles():
				obstacles.append((inv * rect).grow(6.))
			var rail := _battle._tactical_rail as RAIL
			if rail._bound_unit_idx >= 0:
				source_rect = rail._popup().grow(16.)
			elif rail._hits.has(rail._hot):
				var hit: Control = rail._hits[rail._hot]
				source_rect = (inv * hit.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, hit.size)).grow(26.)
		var stamp := hash([target, safe, extent, source_rect, obstacles, _source, _target_id])
		if stamp == _last_layout and _placement.z > 0.:
			return _placement
		_last_layout = stamp
		_dock_right = target.get_center().x >= safe.get_center().x if is_instance_valid(_source) else target.get_center().x < safe.get_center().x
		var pad := Vector2(BLEED_X if _dock_right else 8., FEATHER_Y)
		var paint := extent + Vector2(BLEED_X + 8., FEATHER_Y * 2.)
		var best := INF
		var answer := Vector3.ZERO
		var max_zoom := minf(1., minf(safe.size.x / paint.x, safe.size.y / paint.y))
		var available := maxf(maxf(exclusion.position.x - safe.position.x, safe.end.x - exclusion.end.x) / paint.x,
				maxf(exclusion.position.y - safe.position.y, safe.end.y - exclusion.end.y) / paint.y)
		for zoom: float in [max_zoom, minf(max_zoom, .85), minf(max_zoom, available - .002)]:
			if zoom <= 0.:
				continue
			var span := paint * zoom
			var low := safe.position
			var high := safe.end - span
			var mid := target.get_center() - (extent * .5 + pad) * zoom
			var side := Vector2(exclusion.end.x, mid.y)
			var other := Vector2(exclusion.position.x - span.x, mid.y)
			var above := Vector2(mid.x, exclusion.position.y - span.y)
			var below := Vector2(mid.x, exclusion.end.y)
			var candidates: Array[Vector2] = []
			if _last_place.is_finite():
				candidates.append(_last_place)
			if is_instance_valid(_source) and not _source.auction:
				candidates.append(above if _source.in_hand else below)
			if not _source:
				candidates.append(Vector2(high.x if _dock_right else low.x, 106.))
			if target.get_center().x < safe.get_center().x:
				candidates.append_array([side, other, below, above])
			else:
				candidates.append_array([other, side, below, above])
			for edge: float in [low.x, high.x, 340., 1500. - span.x, source_rect.end.x, source_rect.position.x - span.x]:
				candidates.append(Vector2(edge, mid.y))
				candidates.append(Vector2(edge, above.y))
				candidates.append(Vector2(edge, below.y))
			for edge: float in [low.y, high.y, source_rect.end.y, source_rect.position.y - span.y]:
				candidates.append(Vector2(side.x, edge))
				candidates.append(Vector2(other.x, edge))
			for i in candidates.size():
				var at := candidates[i].clamp(low, high)
				var box := Rect2(at, span)
				if exclusion.intersects(box) or source_rect.intersects(box):
					continue
				var cost := float(i) * 50. + (1. - zoom) * 85000.
				for obstacle in obstacles:
					if box.intersects(obstacle):
						cost += box.intersection(obstacle).get_area()
				if cost < best:
					best = cost
					answer = Vector3(at.x, at.y, zoom)
			if best < 12000. or zoom < max_zoom:
				if answer.z > 0.:
					break
		if answer.z > 0.:
			_last_place = Vector2(answer.x, answer.y)
			answer.x += pad.x * answer.z
			answer.y += pad.y * answer.z
		_placement = answer
		return answer


	func layout() -> void:
		if not visible or not get_parent():
			return
		var bounds := _bounds()
		# Width, clip and right docking share one eased value. Reversing
		# direction mid-flight never pushes the outer edge off the screen.
		var travel := (_wing_width + GAP_X) * _right_t
		# Transfer the same measured matrix between the two ink clips. Both
		# heights follow the reveal, including a reversal halfway through.
		# Fade the matrix before moving Recall through its old text region.
		var transfer := smoothstep(.22, 1., _right_t)
		_drawer_h = _bay_h + lerpf(_matrix_h, _bay_extra, transfer)
		var pitch := SLOT_H + _bay_extra * transfer / 3.
		if not is_equal_approx(_slot_pitch, pitch):
			_slot_pitch = pitch
			_drawer_ink.queue_redraw()
			_module_art.queue_redraw()
		_wing_h = lerpf(_skill_h, _wing_ink.size.y, _down_t)
		_wing_matrix.modulate.a = smoothstep(.15, .85, _down_t) * smoothstep(.35, 1., _right_t)
		_drawer_matrix.modulate.a = 1. - smoothstep(0., .22, _right_t)
		recall.position = Vector2(PAD_X, _drawer_h - 41.)
		_wing.position = Vector2(CORE_W + GAP_X * _right_t, 0.)
		_wing.size = Vector2(_wing_width * _right_t, _wing_h)
		_wing.visible = _right_t > 0.
		_wing.modulate.a = smoothstep(0., .65, _right_t)
		_drawer.position = Vector2(0., size.y + GAP_Y)
		_drawer.size = Vector2(CORE_W, _drawer_h * _down_t)
		_drawer.visible = _down_t > 0.
		_drawer.modulate.a = smoothstep(0., .65, _down_t)
		recall.disabled = not _down_open or _down_t < .95
		var extent := Vector2(CORE_W + travel, _drawer.get_rect().end.y if _drawer.visible else size.y)
		if _wing.visible:
			extent.y = maxf(extent.y, _wing_h)
		var safe := bounds.grow_individual(-INSET_X, -SAFE_MARGIN, -INSET_X, -SAFE_MARGIN)
		var placement := _place_page(safe, extent)
		var zoom := placement.z
		_layout_veil(extent.x, _drawer.get_rect().end.y if _drawer.visible else size.y)
		if zoom <= 0.:
			position = Vector2(-10000., -10000.)
			return
		var at := Vector2(placement.x, placement.y)
		if _host:
			position = Vector2.ZERO
			_host.size = size
			_host.scale = Vector2.ONE * zoom
			_host._home = at
			_host.position = at + TRAVEL * (1. - _host.reveal)
		else:
			scale = Vector2.ONE * zoom
			position = at + Vector2(offset_x, 0.)

	# Only the backdrop bleeds. Keep the input clips and HUD masks at their
	# measured bounds, including when reversing a reveal mid-animation.
	func _layout_veil(width: float, bottom: float) -> void:
		var blend := smoothstep(0., .35, _down_t)
		var unified_wing_h := lerpf(_wing_h, maxf(_wing_h, bottom), blend)
		var upper_h := lerpf(bottom, maxf(size.y, unified_wing_h), _wing.modulate.a)
		var core_h := lerpf(bottom, maxf(bottom, upper_h), blend)
		_backdrop.position = Vector2(-BLEED_X if _dock_right else 0., -FEATHER_Y)
		_backdrop.size = Vector2(width + BLEED_X, maxf(bottom, upper_h) + 2. * FEATHER_Y)
		_veil.set_shader_parameter("column", Vector2(CORE_W, core_h))
		_veil.set_shader_parameter("upper", Vector2(width, upper_h))
		_veil.set_shader_parameter("right_anchored", _dock_right)
		_spine_end = Vector2(width - 1., upper_h) if _dock_right else Vector2(1., core_h)
		queue_redraw()

	func _wash(canvas: CanvasItem, r: Rect2, ink: Color, end: Color) -> void:
		var a := r.position
		var b := r.end
		canvas.draw_polygon(PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]),
				PackedColorArray([end, ink, ink, end] if _dock_right else [ink, end, end, ink]))

	func _spine() -> void:
		var tone := ICE.lerp(rail_accent(_empire), .32)
		var start := Vector2(_spine_end.x, 0.)
		var fade := Vector2(0., 32.)
		var points := PackedVector2Array([start, start + fade, _spine_end - fade, _spine_end])
		var clear := Color(tone, 0.)
		for width: float in [10., 5., 2.]:
			var lit := Color(tone, .045 if width == 10. else (.12 if width == 5. else .92))
			draw_polyline_colors(points, PackedColorArray([clear, lit, lit, clear]), width, true)
		if _right_t > .02:
			var alpha := (.20 if _dock_right else .22) * _wing.modulate.a
			draw_rect(Rect2(_wing.position.x, 0., 1., _wing_h), Color(ICE, alpha))

	func _rule(canvas: Control, y: float, width: float) -> void:
		var x := canvas.size.x - PAD_X - width if _dock_right else PAD_X
		_wash(canvas, Rect2(x, y, width, 1.), Color(ICE, .18), Color(ICE, .02))

	static func _icon(canvas: CanvasItem, x: float, cy: float, id: StringName, ink: Color, side := 18.) -> void:
		SC_ICONS.draw_t3(canvas, Rect2(roundf(x), roundf(cy - side * .5), side, side), id, ink)

	static func _stat_width(id: StringName) -> float:
		return 38. if PAIRED_ICONS.has(id) else 18.

	static func _stat_icons(canvas: CanvasItem, x: float, cy: float, id: StringName, ink: Color) -> float:
		if PAIRED_ICONS.has(id):
			_icon(canvas, x, cy, PAIRED_ICONS[id][0], ink)
			_icon(canvas, x + 20., cy, PAIRED_ICONS[id][1], ink)
		else:
			_icon(canvas, x, cy, id, ink)
		return _stat_width(id)

	static func _reading(canvas: CanvasItem, x: float, cy: float, width: float, id: StringName,
			value: String, ink := INK_BODY) -> void:
		var inset := _stat_icons(canvas, x, cy, id, ink) + 4.
		etch_str(canvas, _f_num, x + inset, cy, width - inset, value, 13, ink)

	func _draw() -> void:
		_spine()
		_draw_identity()
		if _preview_h > 0.:
			_rule(self, 102., INNER_W * boot_t)
			_wash(self, Rect2(PAD_X, 106., INNER_W, _preview_h - 4.), Color(ICE, .16), Color(ICE, 0.))
			_draw_preview()
		else:
			_wash(self, Rect2(PAD_X, 124., (_portrait_box().position.x - PAD_X) * boot_t, 1.),
					Color(ICE, .18), Color(ICE, .02))
		_draw_gauges()
		var lines: Array[String] = _summary
		var cy := 224. + _preview_h
		if not _short_effect.is_empty():
			lines = [_short_effect]
		elif lines.size() == 2 and _f_para.get_string_size("，".join(lines), SURFACE.LEFT, -1,
				SURFACE.FONT.s(14)).x <= INNER_W - 25.:
			lines = ["，".join(lines)]
		if lines.size() > 1 or not _status.is_empty():
			cy -= 10.
		if not lines.is_empty():
			_icon(self, PAD_X, cy, &"skill", ICE)
		if not _status.is_empty():
			etch_str(self, _f_para, PAD_X + 25., cy, INNER_W - 25., "，".join(lines), 14, INK_BODY)
			STATUS.draw_row(self, Vector2(PAD_X + 25., cy + 11.), _status_row, _status_effects)
			return
		for line in lines:
			etch_str(self, _f_para, PAD_X + 25., cy, INNER_W - 25., line, 14, INK_BODY)
			cy += 20.

	# The same displaced pool of cold light sits behind both cutouts.
	func _key_light(canvas: Control, box: Rect2) -> void:
		# Anchor the light inside the bay so it never tints the top feather.
		var span := box.size * .8
		var origin := box.position + Vector2(box.size.x - span.x, 0.)
		canvas.draw_texture_rect(_light, Rect2(origin, span), false, Color(ICE, .36))

	func _draw_identity() -> void:
		var box := _portrait_box()
		var name_w := box.position.x - PAD_X - 4.
		var dy := 0. if _preview_h > 0. else 9.
		draw_rect(Rect2(PAD_X, 13. + dy, name_w, 23.), Color("6ad9f21a"))
		draw_rect(Rect2(PAD_X, 13. + dy, 2., 23.), ICE)
		_reading(self, PAD_X + 7., 24. + dy, 56., &"level", str(_permanent), ICE)
		if _temp > 0:
			_reading(self, PAD_X + 68., 24. + dy, 76., &"temp_level", "(+%d)" % _temp, INK_CHAMPAGNE)
		etch_str(self, _f_display, PAD_X, 58. + dy, name_w, _ship_name, 26, INK_PRIMARY)
		var cy := 87. + dy * 1.5
		if _motherhive:
			SC_ICONS.draw_t2(self, Rect2(PAD_X, cy - 12., 24., 24.), &"hive")
		else:
			SURFACE.TIER.draw_centered(self, Vector2(PAD_X + 11., cy), 22., _tier, rail_accent(_empire))
		if _live:
			var enemy := _live.team != 0
			_icon(self, PAD_X + 32., cy, &"enemy" if enemy else &"ally", INK_HOSTILE if enemy else ICE)
		if not _upgrade.is_empty():
			_icon(self, PAD_X + 60., cy, &"merge" if _upgrade == "REFIT" else &"t2_evo", INK_CHAMPAGNE)
		if _unsellable:
			_icon(self, PAD_X + 88., cy, &"unsellable", INK_CHAMPAGNE)
		var center := box.get_center().round()
		var tone := ICE.lerp(rail_accent(_empire), .3)
		_key_light(self, box)
		var radius := floorf(box.size.y * .42)
		for i in 4:
			var angle := i * PI * .5
			draw_arc(center, radius, angle + .16, angle + 1.41, 24, Color(tone, .24), 1., true)
			var axis := Vector2.from_angle(angle)
			var p := center + axis * radius
			draw_line(p - axis * 4., p + axis * 5., Color(tone, .8))
			for side: int in [-1, 1]:
				var offset := axis.orthogonal() * side * 5.
				draw_line(p + offset, p + offset + axis * 2., Color(tone, .55))
		for side: int in [-1, 1]:
			var anchor := center + Vector2(side * (box.size.x * .5 - 4.), 0.)
			draw_line(anchor, center + Vector2(side * (radius + 9.), 0.), Color(tone, .42))
			draw_rect(Rect2(anchor.x - 1., center.y - 1., 2., 3.), tone)

	func _portrait_box() -> Rect2:
		return Rect2(176., 5., 156., 96. if _preview_h > 0. else 130.)

	func _draw_hull() -> void:
		var tex := EveShipArt.portrait(_hull_key)
		if tex:
			EveShipArt.draw_portrait(_hull_art, _portrait_box(), tex, Color.WHITE, EveShipArt.used_rect(_hull_key))
		elif _motherhive and FileAccess.file_exists(NEST_ART):
			# A freshly added PNG may precede its first editor import.
			if not _nest_texture:
				var image := Image.load_from_file(NEST_ART)
				if image and not image.is_empty():
					_nest_texture = ImageTexture.create_from_image(image)
			EveShipArt.draw_portrait(_hull_art, _portrait_box(), _nest_texture)

	func _draw_gauges() -> void:
		var labels := [&"shield", &"structure", &"capacitor"] if _live else [&"attacks", &"shield", &"structure"]
		var usable := INNER_W - STAT_INSET
		var bar_w := 142. if _live else 175.
		for value in _stat_nums:
			var measured := _f_num.get_string_size(value, SURFACE.LEFT, -1, SURFACE.FONT.s(14)).x
			bar_w = minf(bar_w, usable - 88. - measured)
		for i in 3:
			var cy := 122. + _preview_h + i * 28. if _preview_h > 0. else 146. + i * 22.
			var color: Color = GAUGE_TONES[i if _live else (i + 2) % 3]
			_stat_icons(self, PAD_X, cy, labels[i], color)
			var track := Rect2(PAD_X + 74., cy - 1., maxf(24., floorf(bar_w)), 3.)
			draw_rect(track, Color(color, .18))
			track.size.x = roundf(track.size.x * _stat_bars[i])
			if track.size.x > 0.:
				draw_rect(track, color.lerp(INK_PRIMARY, _flash[i] * .5))
			etch_str(self, _f_num, PAD_X + 114., cy, usable - 114., _stat_nums[i], 14, INK_PRIMARY, SURFACE.RIGHT)

	func _draw_trigger(btn: Button) -> void:
		var w := btn.size.x
		var h := btn.size.y
		var open := _right_open if btn == _expand_right else _down_open
		var hot := btn.is_hovered() or btn.button_pressed
		var tone := ICE if btn != recall else INK_CHAMPAGNE
		if btn == deploy:
			btn.draw_rect(Rect2(Vector2.ZERO, btn.size), Color(ICE, .24 if hot else .12))
			btn.draw_rect(Rect2(0., 0., 2., h), ICE)
			if _source and _source.merge:
				_icon(btn, w * .5 - 11., h * .5, &"merge", INK_CHAMPAGNE, 22.)
			else:
				SC_ICONS.draw_t2(btn, Rect2(w * .5 - 13., h * .5 - 13., 26., 26.), &"deploy", INK_PRIMARY)
			return
		if btn == recall:
			var tint := Color(tone, .24 if hot else .13)
			var clear := Color(tone, 0.)
			btn.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0.), btn.size, Vector2(0., h)]),
					PackedColorArray([tint, clear, clear, tint]))
			btn.draw_rect(Rect2(0., 0., 2., h), tone)
			SC_ICONS.draw_t2(btn, Rect2(12., h * .5 - 12., 24., 24.), &"hand", INK_PRIMARY if hot else tone)
			_icon(btn, 42., h * .5, &"arrow_up", tone)
			return
		var cy := h * .5
		var bright := hot or open
		var channel := Color("02070d", .85 if hot else .63)
		if btn == _expand_right:
			# The primary latch seats into the right edge of the optical rail.
			btn.draw_colored_polygon(PackedVector2Array([Vector2(0., 4.), Vector2(104., 4.),
					Vector2(109., 9.), Vector2(w - 52., 9.), Vector2(w - 43., 0.),
					Vector2(w, 0.), Vector2(w, h), Vector2(w - 43., h), Vector2(w - 52., h - 9.),
					Vector2(109., h - 9.), Vector2(104., h - 4.), Vector2(0., h - 4.)]), channel)
			_wash(btn, Rect2(w - 40., 1., 40., h - 2.), Color(ICE, .22 if bright else .1), Color(ICE, .02))
			btn.draw_rect(Rect2(w - 2., 0., 2., h), ICE if bright else LOCKED)
			_icon(btn, 12., cy, &"skill", ICE if bright else INK_PRIMARY, 22.)
			for i in MILESTONES.size():
				_icon(btn, 134. + i * 30., cy, &"t2_evo", ICE if i < _active_stage else LOCKED, 16.)
			_chevron(btn, Vector2(w - 19., cy), Vector2.LEFT if open else Vector2.RIGHT, ICE, true)
		else:
			# The bay releases downwards from a short, warm nickel detent.
			tone = INK_CHAMPAGNE if bright else INK_LABEL
			btn.draw_colored_polygon(PackedVector2Array([Vector2(0., 1.), Vector2(31., 1.),
					Vector2(31., h - 7.), Vector2(25., h - 1.), Vector2(6., h - 1.), Vector2(0., h - 7.)]), channel)
			btn.draw_rect(Rect2(7., h - 3., 17., 2.), tone)
			_chevron(btn, Vector2(15., cy - 1.), Vector2.UP if open else Vector2.DOWN, tone, false)
			_icon(btn, 41., cy, &"equip_slot", tone, 20.)
			btn.draw_rect(Rect2(72., cy, w - 144., 1.), Color(tone, .28))
			etch_str(btn, _f_num, 236., cy, 54., "%02d/03" % _items.size(), 13, tone, SURFACE.RIGHT)

	static func _chevron(canvas: Control, center: Vector2, axis: Vector2, tone: Color, twin: bool) -> void:
		var side := axis.orthogonal() * 5.
		for i in (2 if twin else 1):
			var p := center - axis * (6. * i)
			canvas.draw_polyline(PackedVector2Array([p - axis * 2. + side, p + axis * 3., p - axis * 2. - side]),
					Color(tone, 1. if i == 0 else .46), 1.6, true)

	func _draw_wing() -> void:
		var canvas := _wing_ink
		var col_w := _wing_width - PAD_X * 2.
		var extra := _wing_width - WING_W
		_icon(canvas, PAD_X, 25., &"skill", INK_CHAMPAGNE, 22.)
		_reading(canvas, 56., 25., 100. + extra * .33, &"capacitor", "%d / %d" % [_cap_init, _cap_max], ICE)
		_reading(canvas, 168. + extra * .5, 25., 55., &"range", str(_range))
		_reading(canvas, 232. + extra, 25., 74., &"cooldown", String.num(_cycle, 2))
		if _live:
			var stride := (col_w + 8.) / 3.
			var cell := stride - 8.
			_reading(canvas, PAD_X, 120., cell, &"dmg_shield", String.num(_live.dmg_shield, 1))
			_reading(canvas, PAD_X + stride, 120., cell, &"dmg_armor", String.num(_live.dmg_armor, 1))
			var dps := (_live.dmg_shield + _live.dmg_armor) / maxf(.05, _live.weapon_cycle)
			_reading(canvas, PAD_X + 2. * stride, 120., cell, &"dps", String.num(dps, 2))
			_reading(canvas, PAD_X, 144., cell, &"shield", str(ceili(_live.max_hp.shield)))
			_reading(canvas, PAD_X + stride, 144., cell, &"armor", str(ceili(_live.max_hp.armor)))
			_reading(canvas, PAD_X + 2. * stride, 144., cell, &"hull", str(ceili(_live.max_hp.hull)))
		if not _metrics.is_empty():
			_draw_metrics(canvas, col_w)
		draw_paragraphs(canvas, _skill_paras, PAD_X, _skill_desc_y, INK_BODY)
		if _stages.is_empty():
			return
		var start: float = _stages.front().top - 8.
		for i in _stages.size():
			var row := _stages[i]
			var lit := i < _active_stage
			var active := i == _active_stage - 1
			var y: float = row.y + roundf(i * _stage_gap * _down_t)
			var cy: float = y + row.head_h * .5
			var progress := 1. if lit else (_stage_progress if i == _active_stage else 0.)
			_draw_scale(canvas, start, cy, progress)
			start = cy
			if active:
				_wash(canvas, Rect2(35., y - 3., _wing_width - 48., row.head_h + 6.), Color(ICE, .16), Color(ICE, .035))
			_draw_gate(canvas, cy, lit, active)
			_reading(canvas, 38., cy, RANK_X - 44., &"level", str(row.threshold), ICE if lit else LOCKED)
			var color := INK_CHAMPAGNE if active else (INK_PRIMARY if lit else INK_BODY)
			var paras: Array[TextParagraph] = row.paras
			draw_paragraphs(canvas, [paras[0]], RANK_X, y, color)
			if paras.size() > 1:
				draw_paragraphs(canvas, paras.slice(1), 38., y + row.head_h + PARA_GAP,
						INK_BODY if active else INK_LABEL, INK_CHAMPAGNE if lit else INK_PRIMARY)

	func _draw_metrics(canvas: Control, width: float) -> void:
		var stride := width / _metrics.size()
		var x := PAD_X
		_rule(canvas, 51., width)
		for label: String in _metrics:
			var tone := INK_CHAMPAGNE if label in ["瘫痪", "回盾抑制", "抽电"] else ICE
			if x > PAD_X:
				canvas.draw_rect(Rect2(roundf(x), 70., 1., 16.), Color(INK_LABEL, .3))
			var value := str(_metrics[label]).trim_suffix("/秒").trim_suffix("秒").trim_suffix("格")
			_icon(canvas, x + stride * .5 - 9., 67., METRIC_ICONS[label], tone)
			if value == "全场":
				_icon(canvas, x + stride * .5 - 9., 89., &"target", tone)
			else:
				etch_str(canvas, _f_num, x + 2., 89., stride - 4., value, 18, tone, SURFACE.CENTER)
			x += stride

	# The lit length tracks progress to the next unlock.
	func _draw_scale(canvas: Control, top: float, bottom: float, progress: float) -> void:
		var extent := bottom - top
		canvas.draw_rect(Rect2(18., top, 5., extent), Color("02060a", .92))
		canvas.draw_rect(Rect2(20., top, 1., extent), Color(LOCKED, .44))
		if progress > 0.:
			canvas.draw_rect(Rect2(20., top, 1., extent * progress), ICE)
		if extent < 30.:
			return
		if progress > 0. and progress < 1.:
			var y := clampf(roundf(top + extent * progress), top + 10., bottom - 10.)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(21., y), Vector2(27., y - 3.),
					Vector2(27., y + 3.)]), INK_CHAMPAGNE)

	func _draw_gate(canvas: Control, cy: float, lit: bool, active: bool) -> void:
		var at := Vector2(20., cy)
		var tone := ICE if lit else LOCKED
		if lit:
			canvas.draw_texture_rect(_light, Rect2(at - Vector2(17., 17.), Vector2(34., 34.)),
					false, Color(tone, .54 if active else .24))
		var prism := PackedVector2Array([at + Vector2(-6., 0.), at + Vector2(0., -8.),
				at + Vector2(6., 0.), at + Vector2(0., 8.)])
		canvas.draw_colored_polygon(prism, INK_PRIMARY if lit else Color("344655"))
		canvas.draw_colored_polygon(PackedVector2Array([prism[0], prism[1], prism[3]]),
				tone if lit else Color("101a26"))
		if not lit:
			canvas.draw_rect(Rect2(17., cy - 1., 6., 2.), ETCH_DARK)
		for side: int in [-1, 1]:
			var edge := at + Vector2(9. * side, 0.)
			var lip := Vector2(4. * side, 0.)
			var arm := Vector2(0., 5.)
			canvas.draw_polyline(PackedVector2Array([edge - arm - lip, edge - arm, edge + arm, edge + arm - lip]),
					INK_CHAMPAGNE if active else Color(tone, .7 if lit else .4), 2. if active else 1.)

	func _slot_tone(i: int) -> Color:
		if i >= _items.size() or not _fit_rows[i].enabled:
			return LOCKED
		return CARD.ROLE_INK[_items[i].role]

	func _draw_drawer() -> void:
		var canvas := _drawer_ink
		# Feed the three keyed sockets from the bay latch above.
		var terminal := _slot_pitch * 2.5
		canvas.draw_rect(Rect2(9., 0., 5., terminal), ETCH_DARK)
		canvas.draw_rect(Rect2(11., 0., 1., terminal), Color(LOCKED, .52))
		if not _items.is_empty():
			canvas.draw_rect(Rect2(11., 0., 1., _slot_pitch * (_items.size() - .5)), Color(ICE, .94))
		for i in 3:
			var cy := roundf(_slot_pitch * (i + .5))
			var tone := _slot_tone(i)
			var occupied := i < _items.size()
			var contact := Color(tone, .96 if occupied else .32)
			canvas.draw_rect(Rect2(11., cy, 15., 1.), contact)
			canvas.draw_rect(Rect2(9., cy - 2., 5., 5.), contact)
			var plate := Rect2(25., cy - 27., 55., 54.)
			var p := plate.position
			var q := plate.end
			canvas.draw_colored_polygon(PackedVector2Array([p, Vector2(q.x - 8., p.y),
					Vector2(q.x, p.y + 8.), q, Vector2(p.x + 8., q.y), Vector2(p.x, q.y - 8.)]),
					Color("0c161e", .78 if occupied else .35))
			if occupied:
				_key_light(canvas, plate)
				if i == _hover_slot:
					canvas.draw_rect(Rect2(p.x, p.y, 15., 1.), contact)
					canvas.draw_rect(Rect2(p.x, p.y, 1., 10.), contact)
					canvas.draw_rect(Rect2(q.x - 15., q.y, 15., 1.), contact)
					canvas.draw_rect(Rect2(q.x - 1., q.y - 9., 1., 9.), contact)
			if not occupied:
				_icon(canvas, plate.get_center().x - 10., cy, &"empty_slot", LOCKED, 20.)
				continue
			var item := _items[i]
			var ty := cy - 12.
			if _fit_rows[i].enabled:
				_icon(canvas, 92., ty, &"equip_slot", tone)
			else:
				_icon(canvas, 92., ty, &"warning", INK_CHAMPAGNE)
			for j in clampi(int(item.quality), 1, 5):
				SURFACE.solid_diamond(canvas, Vector2(121. + j * 9., ty), 3., tone)
			if item.get("unsellable", false):
				_icon(canvas, 176., ty, &"unsellable", INK_CHAMPAGNE)
			if META.is_sage_guard(item):
				etch_str(canvas, _f_para, 198., ty, 92., item.name, 13, tone)
			if item.get("no_remove", false) or item.get("noRemove", false):
				SC_ICONS.draw_t2(canvas, Rect2(294., ty - 12., 24., 24.), &"lock", INK_LABEL)
			elif i == _hover_slot and recall.visible:
				_icon(canvas, 298., ty, &"arrow_up", INK_CHAMPAGNE, 20.)
			if _fit_rows[i].readings.is_empty():
				etch_str(canvas, _f_para, 92., cy + 12., 226., _fit_rows[i].summary, 13, INK_BODY)
			else:
				draw_stat_effects(canvas, 92., cy + 12., 226., _fit_rows[i].readings)
		_rule(canvas, _slot_pitch * 3. + 7., INNER_W)
		var row_y := _slot_pitch * 3. + 25.
		_reading(canvas, PAD_X, row_y, 130., &"move_speed", String.num(_speed, 2))
		_reading(canvas, 188., row_y, 130., &"cooldown", String.num(_cycle, 2))

	func _draw_modules() -> void:
		for i in _hardware.size():
			var center := Vector2(52., roundf(_slot_pitch * (i + .5)))
			var span := Vector2.ONE * MODULE_SIZE
			_module_art.draw_texture_rect(_hardware[i], Rect2(center - span * .5, span), false)

	func _focus_slot(slot: int) -> void:
		if slot != _hover_slot:
			_hover_slot = slot
			_drawer_ink.queue_redraw()

	func _matrix_input(event: InputEvent, canvas: Control) -> void:
		if not _live:
			return
		if recall.visible and canvas == _drawer_matrix and event is InputEventMouseButton and event.pressed \
				and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			var slots_hit := Rect2(PAD_X, 0., INNER_W, _slot_pitch * _items.size())
			if slots_hit.has_point(event.position):
				var slot := floori(event.position.y / _slot_pitch)
				if slot >= 0 and slot < _items.size() and is_instance_valid(_host):
					_host._unmount_slot(slot)
					_drawer.accept_event()
					return
		if not event is InputEventMouseMotion:
			return
		# GUI motion already uses clip-local coordinates, including UI scaling.
		if canvas == _drawer_matrix:
			var slots := Rect2(PAD_X, 0., INNER_W, _slot_pitch * _items.size())
			_focus_slot(floori(event.position.y / _slot_pitch) if slots.has_point(event.position) else -1)
		if canvas.modulate.a > 0.:
			_matrix_pointer = event.position - canvas.position
			canvas.queue_redraw()

	func _draw_matrix(in_wing: bool) -> void:
		var canvas := _wing_matrix if in_wing else _drawer_matrix
		var width := canvas.size.x - PAD_X * 2.
		var rows := ceili(float(_fit_totals.size()) / _matrix_cols)
		var header_y := 20.
		_rule(canvas, 37., width)
		canvas.draw_rect(Rect2(PAD_X, header_y - 9., 2., 17.), INK_CHAMPAGNE)
		_icon(canvas, PAD_X + 10., header_y, &"equip_slot", INK_CHAMPAGNE)
		_icon(canvas, PAD_X + 31., header_y, &"plus", INK_CHAMPAGNE)
		var y := MATRIX_HEAD_H + MATRIX_ROW_H * .5
		if rows == 0 and _fit_tags.is_empty():
			_icon(canvas, PAD_X, y, &"empty_slot" if _items.is_empty() else &"used", INK_LABEL)
			return

		# Keep signed gains in place. Only the hovered stat borrows the
		# empty half of the header for its original and fitted readings.
		var clip := _wing if in_wing else _drawer
		var hovered := _live != null and get_viewport().gui_get_hovered_control() == clip
		var stride := (width + GAIN_GUTTER) / _matrix_cols
		for i in _fit_totals.size():
			var stat := _fit_totals[i]
			var col := i % _matrix_cols
			var x := PAD_X + roundf(col * stride)
			var cy := y + floorf(float(i) / _matrix_cols) * MATRIX_ROW_H
			var hit := Rect2(x, cy - MATRIX_ROW_H * .5, floorf(stride) - GAIN_GUTTER, MATRIX_ROW_H)
			var hot := hovered and stat.has("before") and hit.has_point(_matrix_pointer)
			if col > 0:
				canvas.draw_rect(Rect2(x - GAIN_GUTTER * .5, cy - 8., 1., 16.), Color(INK_LABEL, .3))
			if hot:
				var pair := "%s → %s" % [stat.before, stat.after]
				_reading(canvas, PAD_X + 66., header_y, width - 66., stat.label, pair, INK_BODY)
			var label_w := _stat_icons(canvas, x, cy, stat.label, INK_PRIMARY if hot else INK_LABEL)
			etch_str(canvas, _f_num, x + label_w + 4., cy, hit.size.x - label_w - 4., stat.delta, 16,
					INK_CHAMPAGNE if hot else ICE, SURFACE.RIGHT)
		if _fit_tags.is_empty():
			return
		y += rows * MATRIX_ROW_H
		if rows > 0:
			_rule(canvas, y - 6., width)
			y += 12.
		_icon(canvas, PAD_X, y, &"skill", INK_CHAMPAGNE)
		for line in _fit_tags:
			etch_str(canvas, _f_num, PAD_X + TAG_LABEL_W, y, width - TAG_LABEL_W, line, 13, INK_BODY)
			y += TAG_H


func _exit_tree() -> void:
	if is_instance_valid(_aux):
		_aux.queue_free()
	if RenderingServer.frame_pre_draw.is_connected(_track_targets):
		RenderingServer.frame_pre_draw.disconnect(_track_targets)
	if _preview_motion:
		_preview_motion.kill()
	if is_instance_valid(_unit_hud) and _unit_hud.get("ui_occluders") == _with_expansions:
		_unit_hud.set("ui_occluders", _prior_occluders)
	for page in [dossier, _outgoing]:
		if is_instance_valid(page) and not page.get_parent():
			page.free()


func setup(game: Variant) -> void:
	_game = game
	_rail = game.get("_tactical_rail") as RAIL
	_aux.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	_aux.hide()
	_aux.z_index = 5
	get_parent().add_child(_aux)
	_aux_text.mouse_filter = MOUSE_FILTER_IGNORE
	_aux_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aux_text.add_theme_font_override("font", REGULAR)
	_aux_text.add_theme_font_size_override("font_size", 15)
	_aux_text.add_theme_color_override("font_color", HOLO_ICE)
	_aux.mount(_aux_text, Rect2(16, 14, 308, 0))
	_aux.draw.connect(func():
		_aux.draw_rect(Rect2(Vector2.ZERO, _aux.size), Color("050e18", .97))
		holo_brackets(_aux, Rect2(Vector2.ZERO, _aux.size), ACCENT)
		if not _aux_stats.is_empty():
			Dossier.draw_stat_effects(_aux, 16., _aux.size.y * .5, 308., _aux_stats))
	RenderingServer.frame_pre_draw.connect(_track_targets)
	if game.has_method("_collect_ui_occluders"):
		_unit_hud = game.arena.unit_hud
		_prior_occluders = _unit_hud.get("ui_occluders")
		_unit_hud.set("ui_occluders", _with_expansions)
	z_index = 14
	_scrim.name = "InspectorScrim"
	_scrim.color = Color("060a10", .84)
	_scrim.mouse_filter = MOUSE_FILTER_STOP
	_scrim.mouse_force_pass_scroll_events = false
	_scrim.gui_input.connect(_backdrop_input)
	add_child(_scrim)
	_pinned = Dossier.new()
	_pinned.z_index = 0
	_pinned._host = self
	_pinned._wing_width = Dossier.FOCUS_WING_W
	_pinned._battle = game
	add_child(_pinned)
	_pinned.deploy.pressed.connect(_deploy_hand)
	# HandCard emits card_pressed only after ruling out a drag. Route that
	# click through the dossier while leaving sales and drag releases alone.
	var deck := game.get("_deck") as Control
	if deck:
		var play := Callable(deck, &"_play")
		for card: CARD in deck.get("hand"):
			if card.card_pressed.is_connected(play):
				card.card_pressed.disconnect(play)
				card.card_pressed.connect(_hand_clicked.bind(card))
			card.gui_input.connect(_combat_hand_input.bind(card))
	recall = _pinned.recall
	recall.pressed.connect(_recall)
	get_parent().resized.connect(_pinned.layout)
	for page: Dossier in [dossier, _outgoing]:
		page._battle = game
		page.mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
		get_parent().add_child(page)
		get_parent().resized.connect(page.layout)
	hide()


func _active() -> Dossier:
	if _focused_page():
		return _pinned
	return dossier


func set_right_expanded(open: bool) -> void:
	_active().set_right_expanded(open)


func toggle_right_expanded() -> void:
	_active().toggle_right_expanded()


func is_right_expanded() -> bool:
	return _active().is_right_expanded()


func set_down_expanded(open: bool) -> void:
	_active().set_down_expanded(open)


func toggle_down_expanded() -> void:
	_active().toggle_down_expanded()


func is_down_expanded() -> bool:
	return _active().is_down_expanded()


func get_right_toggle_global_rect() -> Rect2:
	return _active().get_right_toggle_global_rect()


func get_down_toggle_global_rect() -> Rect2:
	return _active().get_down_toggle_global_rect()


func get_occluder_rects() -> Array[Rect2]:
	return _active().get_occluder_rects()


func _with_expansions() -> Array[Rect2]:
	# The battle already masks each core. Add just the revealed extensions
	# so health bars in the unused corner of the L stay visible.
	var areas: Array[Rect2] = []
	if _prior_occluders.is_valid():
		areas.assign(_prior_occluders.call())
	for page: Dossier in [_pinned, dossier, _outgoing]:
		if not is_instance_valid(page) or not is_instance_valid(page._wing) or not is_instance_valid(page._drawer):
			continue
		if page.is_visible_in_tree() and (page._wing.visible or page._drawer.visible):
			for rect: Rect2 in page.get_occluder_rects().slice(1):
				areas.append(rect.grow(4.))
	return areas


func set_preview_delta(delta_dict: Dictionary) -> void:
	dossier.set_preview_delta(delta_dict)


func clear_preview_delta() -> void:
	dossier.clear_preview_delta()


static func _readings(unit: Dictionary) -> Dictionary:
	var data := CARD.with_hull_stats(unit)
	var mounted := CARD.ADAPTER.mounted(data)
	var values := META.telemetry(data, mounted)
	values.hp = int(values.shield) + int(values.armor) + int(values.get("hull", 0))
	values.repair = 0.
	values.recovery_pct = 0.
	for item: Dictionary in mounted:
		values.recovery_pct += float(item.get("recovery", 0.)) * 100.
	# The fleet adapter owns both per-cycle repairs and their level scaling.
	if data.get("logistics", false):
		var fleet := CARD.ADAPTER.build_fleet([data], 0)
		if not fleet.is_empty():
			values.repair = fleet[0].logistics_repair + fleet[0].logistics_repair_secondary
	return values


func _preview_seat() -> Dictionary:
	# Do not invoke the live seat's draw / grant callbacks. Even a deep
	# duplicate of a Callable retains its original match and bound inventory.
	var live: Dictionary = _game._seats[0]
	var seat := live.duplicate()
	for key: String in ["draw_ship_fn", "grant_equip_fn", "_live", "_keyword_rng", "units"]:
		seat.erase(key)
	seat = seat.duplicate(true)
	seat.units = _game._units.duplicate(true)
	seat.events = []
	return seat


func _isolated_match() -> RefCounted:
	# Support rewards may reserve prints. Keep both the ledger and the RNG
	# local to this preview, using the rules of the current battle.
	var live := _game.get("_match") as RefCounted
	if live == null:
		return null
	var rules := live.get_script() as Script
	return rules.new() as RefCounted


func _merge_preview(card: CARD) -> Dictionary:
	if not card.merge or card.auction or not _game or _game.fighting or _game._seats.is_empty():
		return {}
	var units: Array = _game._units
	for i in units.size():
		if units[i].id != card.ship.id:
			continue
		var seat := _preview_seat()
		if seat.get("deploy_locked", false):
			return {}
		var unit: Dictionary = seat.units[i]
		var incoming := card.ship.duplicate(true)
		# Random recipients cannot be promised by hovering a hand card.
		for support: Dictionary in seat.get("supports", []):
			var effect: Dictionary = support.get("effect", {})
			if effect.get("kind") == "keyword" and effect.has("random_count"):
				effect.random_count = 0
			# A replayed entry may select random recipients.
			effect.erase("replay_round")
		var rng := RandomNumberGenerator.new()
		rng.seed = 0
		var systems := _isolated_match()
		if systems == null or not systems.call("merge_units", seat, unit, incoming, rng):
			return {}
		KEYWORDS.on_merge(seat, i, rng, incoming)
		if incoming.has("module"):
			unit.atk += int(incoming.get("module_power", 0))
		var result := {"action": "场上舰船合流", "before": _readings(units[i]), "after": _readings(unit)}
		if unit.get("tech_upgraded", false) and not units[i].get("tech_upgraded", false):
			result.detail = "T2  " + META.title(unit) if unit.get("t2", false) else "舾装突破"
			result.evolution = true
		return result
	return {}


func _armed_preview(idx: int, choice: Dictionary) -> Dictionary:
	var seat := _preview_seat()
	var slot: int = choice.slot
	var mounting: bool = choice.mounting
	var item: Dictionary = choice.item
	var unit: Dictionary = seat.units[idx]
	var action := str(item.get("name", ""))
	if mounting:
		if _game.get("_match") and not _game._match.can_equip(unit, item).ok:
			return {}
		unit.get_or_add("equips", []).append(item)
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = 0
		if item.get("category", "") == "support_token":
			# Random level ranges and draft rewards have no exact projection.
			var effect: Dictionary = item.get("effect", {})
			if item.id == "target_ship":
				if not effect.has("level") and not effect.has("match_nearest_faction_level"):
					return {}
			elif item.id not in ["steal", "core", "core_adv", "ship_upgrade", "ship_upgrade_adv",
					"accel_upgrade", "uprising", "cap_mgmt", "cap_mgmt_adv"]:
				return {}
			var systems := _isolated_match()
			if systems == null:
				return {}
			var outcome: Dictionary = systems.call("use_tactic", seat, slot, idx, rng)
			if not outcome.ok:
				return {}
		else:
			if item.id not in ["core", "core_adv", "ship_upgrade", "ship_upgrade_adv", "accel_upgrade",
					"uprising", "cap_mgmt", "cap_mgmt_adv"]:
				return {}
			if not KEYWORDS.play_tactical_card(seat, slot, idx, rng):
				return {}
	var before := _readings(_game._units[idx])
	var after := _readings(unit)
	var projection := {"action": action, "before": before, "after": after}
	if before == after:
		if not mounting:
			return {}
		# A triggered effect is a description, never an unconditional HP gain.
		projection.detail = str(META.equipment(item).get("summary", ""))
		projection.equipment_effect = true
	return projection


func _action_choice() -> Dictionary:
	if hovered or not is_instance_valid(_rail) or not _rail.is_visible_in_tree() or _game.fighting or _rail._rack_dragging:
		return {}
	if _game._seats.is_empty():
		return {}
	var slot := _rail._selected
	var mounting := _rail._mode == RAIL.Mode.MOUNTING
	var branch := -1
	if _rail._mode not in [RAIL.Mode.TACTIC, RAIL.Mode.MOUNTING]:
		if _rail._bound_unit_idx < 0 and (selected < 0 or _ship == null or _ship.team != 0):
			return {}
		var key := _rail._hot
		if _rail._mode == RAIL.Mode.FORGING and (key.begins_with("Branch") or key == "Mount"):
			mounting = true
			if key.begins_with("Branch"):
				branch = _rail._preview_index()
		elif key.begins_with("armory") or key.begins_with("tactics"):
			mounting = key.begins_with("armory")
			slot = key.trim_prefix("armory" if mounting else "tactics").to_int()
		else:
			return {}
	var source := "armory" if mounting else "tactics"
	var inventory: Array = _game._seats[0].get(source, [])
	var displayed := _rail._records(source)
	if slot < 0 or slot >= inventory.size() or slot >= displayed.size() or inventory[slot].id != displayed[slot].id:
		return {}
	var item: Dictionary = _rail._branches[branch] if branch >= 0 else inventory[slot]
	return {"slot":slot, "mounting":mounting, "item":item}


func _armed_target() -> int:
	if _rail._bound_unit_idx >= 0:
		var branch := _rail._preview_index()
		if branch < 0 or _rail._bound_blocked.has(_rail._branches[branch].id):
			return -1
		return _rail._bound_unit_idx if _rail._bound_unit_idx < _game._units.size() else -1
	var key := _rail._hot
	var cursor := get_viewport().gui_get_hovered_control()
	if key.is_empty() and _rail._focus.begins_with("Unit") and cursor == null:
		key = _rail._focus
	var field := _game.get("_field") as Control
	var point_id := -1
	if field != null and cursor == field:
		point_id = int(field.get("_pointed"))
	if point_id < 0 and not key.begins_with("Unit"):
		point_id = selected
		if point_id < 0:
			return -1
	var units: Array = _game._units
	for i in _rail._units.size():
		var idx := _rail._unit_index(i)
		if idx < 0 or idx >= units.size() or units[idx].id != _rail._units[i].id:
			continue
		if key != "Unit%d" % i:
			if point_id < 0:
				continue
			if not is_instance_valid(field) or not field.get("allies") is Array:
				continue
			var allies: Array = field.get("allies")
			if idx >= allies.size() or not is_instance_valid(allies[idx]) or allies[idx].id != point_id:
				continue
		return idx if _rail._blocked(i).is_empty() else -1
	return -1


func _sync_action_preview() -> void:
	var choice := _action_choice()
	var idx := -1 if choice.is_empty() else _armed_target()
	if idx < 0:
		if _action_target >= 0:
			clear_preview()
		return
	# Rebuild only on an actual target, action or formation change.
	var stamp := hash([_rail._mode, choice.slot, choice.item.id, _game._units[idx]])
	if idx == _action_target and stamp == _action_stamp and is_same(_action_snapshot, _rail._snapshot):
		return
	var projection := _armed_preview(idx, choice)
	if _action_target >= 0 or dossier.visible or _outgoing.visible:
		clear_preview()
	_action_stamp = stamp
	_action_snapshot = _rail._snapshot
	_action_target = idx
	if projection.is_empty():
		return
	dossier.modulate.a = 1.
	dossier.offset_x = 0.
	dossier.set_boot(1.)
	if idx < _game._field.allies.size():
		dossier._show_target(_game._units[idx], projection, _game._field.allies[idx].id)


func preview(card: CARD, bonus := "") -> void:
	if _focused_page():
		return
	if card.in_hand:
		# The deck still needs this identity for hover lift and combat reveal.
		if hovered != card or dossier.visible or _outgoing.visible or _aux.visible:
			clear_preview()
		hovered = card
		return
	_aux.hide()
	if card.ship.is_empty():
		clear_preview()
		return
	if str(card.ship.get("card_kind", "ship")) != "ship":
		clear_preview()
		hovered = card
		# Tooltip metadata includes prices, category labels and input instructions.
		_aux_text.text = str(card.ship.get("desc", "")).strip_edges()
		if _aux_text.text.is_empty():
			return
		_aux_stats = Dossier.stat_effects(_aux_text.text)
		_aux_text.visible = _aux_stats.is_empty()
		_aux_text.size = Vector2(308, 0)
		var height := _aux_text.get_combined_minimum_size().y if _aux_stats.is_empty() else 22.
		_aux.size = Vector2(340, height + 28.)
		_aux.show()
		_aux.queue_redraw()
		_place_aux()
		return
	if _action_target >= 0:
		clear_preview()
	var projection := _merge_preview(card)
	# Refresh bonuses and levels in place under a stationary cursor.
	if dossier.visible and hovered == card and dossier.key == StringName(META.canonical_id(str(card.ship.get("id", "")))):
		dossier._show_card(card, bonus, projection)
		return
	hovered = card
	_begin_preview_motion()
	if dossier.visible and (
			not _outgoing.visible or dossier.modulate.a >= _outgoing.modulate.a):
		var old := dossier
		dossier = _outgoing
		_outgoing = old
	if _outgoing.visible:
		_outgoing.hide()
	dossier._collapse()
	dossier.offset_x = 0.0
	dossier._show_card(card, bonus, projection)
	dossier.modulate.a = 0.0
	dossier.offset_x = 10.0 if dossier._dock_right else -10.0
	dossier.set_boot(0.0)
	_preview_motion.tween_property(dossier, "offset_x", 0.0, DOSSIER_GLIDE_SEC)
	_preview_motion.tween_property(dossier, "modulate:a", 1.0, DOSSIER_GLIDE_SEC)
	_preview_motion.tween_method(dossier.set_boot, 0.0, 1.0, DOSSIER_HAIR_SEC).set_trans(Tween.TRANS_LINEAR)


func _begin_preview_motion() -> void:
	if _preview_motion:
		_preview_motion.kill()
	_preview_motion = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _fade_page(sheet: Dossier, delay: float, duration: float) -> void:
	var fade_dur := maxf(0.01, duration)
	_preview_motion.tween_property(sheet, "modulate:a", 0.0, fade_dur).set_delay(delay)
	_preview_motion.tween_callback(func() -> void:
		sheet.hide()
		sheet._collapse()
	).set_delay(delay + fade_dur)


func clear_preview(card: CARD = null) -> void:
	if not card or hovered == card:
		_aux.hide()
	if card:
		if not hovered or card != hovered:
			return
		hovered = null
		dossier.clear_preview_delta()
		if dossier.visible or _outgoing.visible:
			_begin_preview_motion()
			# Bridge narrow gaps between adjacent shop cards.
			if dossier.visible:
				_fade_page(dossier, 0.048, DOSSIER_FADE_OUT_SEC)
			if _outgoing.visible:
				_fade_page(_outgoing, 0.048, DOSSIER_FADE_OUT_SEC)
		return
	_action_target = -1
	_action_snapshot = {}
	hovered = null
	if _preview_motion:
		_preview_motion.kill()
	dossier.hide()
	_outgoing.hide()
	dossier._collapse()
	_outgoing._collapse()
	clear_preview_delta()
	_outgoing.clear_preview_delta()


func _focused_page() -> bool:
	return selected >= 0 or not _hand_ref.is_empty()


func _combat_hand_input(event: InputEvent, card: CARD) -> void:
	# Read-only combat cards never emit card_pressed.
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var began_here := _combat_pressed_card == card
	_combat_pressed_card = null
	if not _game.fighting or not card._has_point(event.position) or HUD.modal_blocks_input(_game, self):
		return
	if event.pressed:
		_combat_pressed_card = card
	elif began_here and not event.canceled:
		_hand_clicked(card.index, card)


func _hand_clicked(index: int, card: CARD) -> void:
	if _focused_page() or _game._desk or card.ship.is_empty() or index != card.index:
		return
	if card.ship.get("card_kind", "ship") != "ship":
		_game._deck._play(index)
		return
	clear_preview()
	_hand_ref = card.ship
	_pinned._collapse()
	_pinned._show_card(card, "", _merge_preview(card))
	EveUiAudio.play("window.detail")
	_open_focus(true)


func _deploy_hand() -> void:
	if _hand_ref.is_empty() or _game.fighting or _game._desk:
		return
	# Slots can be recycled while the page is open. Only play the original print.
	var index: int = _game._ref_index(_game.hand_cards(), _hand_ref)
	dismiss()
	if index >= 0:
		_game._deck._play(index)


func _open_focus(fresh: bool) -> void:
	move_to_front()
	get_viewport().gui_release_focus()
	slide(true, TRAVEL, 0., INSPECT_BOOT_SEC if fresh else INSPECT_RETARGET_SEC, fresh)
	_fit_scrim()


func _fit_scrim() -> void:
	# The host follows the page's scale, slide and expansion.
	var bounds := sky_bounds().grow(TRAVEL.length())
	_scrim.position = bounds.position
	_scrim.size = bounds.size


func _backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_scrim.accept_event()
		dismiss()
		EveUiAudio.play("window.close")


func inspect(ship: EveShip) -> void:
	clear_preview()
	if not ship or not ship.alive:
		if _focused_page():
			EveUiAudio.play("window.close")
		dismiss()
		return
	var fresh := selected < 0
	_hand_ref = {}
	if selected != ship.id:
		EveUiAudio.play("window.detail" if fresh else "fleet.select")
		if fresh:
			_pinned._collapse()
	selected = ship.id
	_ship = ship
	_game.arena.unit_hud.locked_id = selected
	_pinned.display_live(ship, not _game.fighting)
	_open_focus(fresh)


func dismiss() -> void:
	if not _focused_page():
		return
	_hand_ref = {}
	selected = -1
	_game.arena.unit_hud.locked_id = -1
	slide(false, TRAVEL, 0., .16)


func _recall() -> void:
	if selected < 0 or _game.fighting or _ship.team != 0:
		return
	var index: int = _game._field.allies.find(_ship)
	if index >= 0:
		_game.recall(index)
		dismiss()


func _unmount_slot(slot: int) -> void:
	if selected < 0 or _game.fighting or _ship.team != 0:
		return
	var index: int = _game._field.allies.find(_ship)
	if index >= 0:
		_game._unmount(index, slot)


func _input(event: InputEvent) -> void:
	# A new press anywhere invalidates a card press whose release was lost.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_combat_pressed_card = null
	if not (event is InputEventKey or event.is_action_pressed("ui_cancel")):
		return
	if HUD.modal_blocks_input(_game, self):
		return
	if _focused_page():
		if event.is_action_pressed("ui_cancel"):
			dismiss()
			EveUiAudio.play("window.close")
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.keycode == KEY_S:
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and not event.alt_pressed \
			and not event.is_command_or_control_pressed() and (hovered or _focused_page() or _action_target >= 0):
		if _active().is_visible_in_tree() and event.keycode in [KEY_TAB, KEY_E, KEY_F]:
			if event.keycode == KEY_F:
				toggle_down_expanded()
			else:
				toggle_right_expanded()
			get_viewport().set_input_as_handled()
			return


func _place_aux() -> void:
	if not is_instance_valid(hovered):
		_aux.hide()
		return
	var inv: Transform2D = get_parent().get_global_transform_with_canvas().affine_inverse()
	var xf := inv * hovered.get_global_transform_with_canvas()
	var face := Rect2(Vector2.ZERO, CARD.FACE)
	var target: Rect2 = (xf * hovered._face_transform() * face.grow(30.)).merge(xf * face).grow(14.)
	var x := clampf(target.get_center().x - _aux.size.x * .5, 340., 1490. - _aux.size.x)
	_aux.position = Vector2(x, target.position.y - _aux.size.y)
	if _aux.position.y < 20.:
		x = target.end.x if target.get_center().x < 960. else target.position.x - _aux.size.x
		_aux.position = Vector2(x, clampf(430., 20., 1060. - _aux.size.y))


func _track_targets() -> void:
	if not is_inside_tree():
		return
	if _aux.visible:
		_place_aux()
	if dossier.visible:
		dossier.layout()
	if visible:
		_pinned.layout()
		_fit_scrim()


func _process(delta: float) -> void:
	if not _hand_ref.is_empty():
		var source := _pinned._source
		if (_game.fighting and _pinned.deploy.visible) or not is_instance_valid(source) \
				or not source.is_visible_in_tree() or not is_same(source.ship, _hand_ref):
			dismiss()
		return
	if selected < 0:
		_sync_action_preview()
		return
	# Moving or merging a prep hull replaces its simulator body, keeping its id.
	var visual := _game.arena.get_ship_visual(selected) as EveShipVisual
	if not visual or not visual.ship.alive:
		dismiss()
		return
	_ship = visual.ship
	var can_recall: bool = _ship.team == 0 and not _game.fighting
	var card: Dictionary = _ship.get_meta(&"sc_card_ref", {})
	if _pinned._live != _ship or recall.visible != can_recall \
			or hash(card.get("equips", [])) != _pinned._fit_stamp \
			or int(_ship.get_meta(LEVEL.META, _pinned._level)) != _pinned._level:
		_pinned.display_live(_ship, can_recall)
	_game.arena.unit_hud.locked_id = selected
	var row: Dictionary = _game.arena.unit_hud.rows.get(selected, {})
	_pinned.update_live(delta, row.get("effects", {}))
