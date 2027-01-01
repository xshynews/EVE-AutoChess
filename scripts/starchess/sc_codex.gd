extends "res://scripts/starchess/sc_surface.gd"

## With CODEX preloaded, use codex_button.pressed.connect(CODEX.open_overlay.bind(self))
enum Tab { COMMANDERS, TACTICS, SUPPORTS, SHIPS }

const SCENE_PATH := "res://scenes/starchess/sc_codex.tscn"
const LOBBY_PATH := "res://scenes/starchess/sc_lobby.tscn"
const KITS := preload("res://scripts/starchess/sc_commander_kits.gd")
const TACTICS := preload("res://scripts/data/sc_tactical_cards.gd")
const KEYWORDS := preload("res://scripts/starchess/sc_keyword_engine.gd")
const SUPPORT := preload("res://scripts/data/sc_support_table.gd")
const EFFECTS := preload("res://scripts/starchess/sc_support_effects.gd")
const EFFECT_TABLE := preload("res://scripts/data/sc_effect_card_table.gd")
const CATALOG := preload("res://scripts/starchess/sc_match_catalog.gd")
const ADAPTER := preload("res://scripts/starchess/sc_ship_adapter.gd")
const SYSTEMS := preload("res://scripts/starchess/sc_match_systems.gd")
const DESIGNS := preload("res://scripts/data/sc_ship_design_table.gd")
const SkillMeta := preload("res://scripts/starchess/sc_skill_meta.gd")
const SHOP := preload("res://scripts/starchess/sc_shop_card.gd")
const HARDWARE := preload("res://scripts/starchess/sc_hardware_icons.gd")
const SURFACE := preload("res://scripts/starchess/sc_surface.gd")
const RANK_CREST := preload("res://scripts/starchess/sc_rank_crest.gd")
const SKILL_PREVIEW := preload("res://scripts/ui/eve_skill_preview_overlay.gd")

# Localized names also serve as the data keys for filtering and accessibility.
const TABS: Array[String] = ["指挥官", "效应牌 / 策略牌", "支援牌", "舰船"]
const TAB_ICONS: Array[StringName] = [&"protocol", &"hand", &"support", &"fleet"]
const CATEGORY_ICONS: Array[StringName] = [&"all", &"energy", &"hand", &"power", &"protocol"]
const CATEGORIES := ["全部", "核心", "策略牌", "效应牌", "指挥官"]
const GRADES := ["全部", "铜", "银", "金"]
const MUTED: Color = DIM
const BORDER: Color = STEEL
const TITLE: Color = TEXT
const DIVIDER: Color = EDGE
const SELECTED: Color = ACCENT
const METALS: Array[Color] = [SELECTED, Color("e6ab83"), Color("c3d5e4"), AMBER]
const CRESTS := {"caldari": 0, "gallente": 1, "amarr": 2, "minmatar": 3}
const BODY := Color("cedde8")
const GAP := 16


class Entry:
	var row: Dictionary
	var title: String
	var tag: String
	var meta: String
	var tint: Color
	var group: String
	var tier: int
	var sections: Dictionary[String, String] = {}
	var extra: Dictionary[String, String] = {}
	var search_text: String

	func _init(data: Dictionary, category: String, accent: Color) -> void:
		row = data
		title = str(data.name)
		group = category
		tag = category
		tint = accent

	func index_text() -> void:
		var parts := PackedStringArray([row.id, title, tag, meta, group])
		for section: Dictionary in [sections, extra]:
			for key: String in section:
				parts.append(key)
				parts.append(str(section[key]))
		search_text = " ".join(parts).to_lower()


var _tab: int = Tab.COMMANDERS
var _group: String = "全部"
var _tier: int = 0
var _entries: Array[Entry] = []
var _matches: Array[Entry] = []
var _frame: Control
var _main: VBoxContainer
var _tabs: Array[Button] = []
var _filters: HBoxContainer
var _search: LineEdit
var _results: Label
var _scroll: ScrollContainer
var _grid: GridContainer
var _empty: Label
var _shade: ColorRect
var _detail: PanelContainer
var _preview: Control = null
var _return_focus: Control


static func open_overlay(parent: Node) -> Control:
	var screen := (load(SCENE_PATH) as PackedScene).instantiate() as Control
	screen.set_meta(&"embedded", true)
	parent.add_child(screen)
	return screen


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	focus_behavior_recursive = FOCUS_BEHAVIOR_ENABLED
	if has_meta(&"embedded"):
		_suspend_host()
	else:
		FONT.load_from_settings()
	_build_screen()
	resized.connect(_layout)
	_select_tab(Tab.COMMANDERS)
	_tabs[0].grab_focus()


func _suspend_host() -> void:
	var host: Node = get_parent()
	var prior: Control = get_viewport().gui_get_focus_owner()
	# The lobby enters battle automatically when its pick clock reaches zero.
	var suspend: bool = host.scene_file_path == LOBBY_PATH and host.is_processing()
	if suspend:
		host.set_process(false)
	var focus_policy := FOCUS_BEHAVIOR_INHERITED
	if host is Control:
		focus_policy = host.focus_behavior_recursive
		host.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	tree_exiting.connect(func() -> void:
		if is_instance_valid(host):
			if suspend:
				host.set_process(true)
			if host is Control:
				host.focus_behavior_recursive = focus_policy
		if is_instance_valid(prior) and prior.is_visible_in_tree():
			prior.grab_focus()
	)


func _input(event: InputEvent) -> void:
	if is_instance_valid(_preview):
		return
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel") or (
			event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		_back()


func _back() -> void:
	if is_instance_valid(_preview):
		return
	if _shade.visible:
		_shade.hide()
		_clear(_shade)
		_detail = null
		_restore_grid_focus()
	elif has_meta(&"embedded"):
		queue_free()
	else:
		get_tree().change_scene_to_file(LOBBY_PATH)


func _restore_grid_focus() -> void:
	_preview = null
	_main.focus_behavior_recursive = FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		# A partially visible tile must not snap into view when the overlay closes.
		_scroll.follow_focus = false
		_return_focus.grab_focus()
		_scroll.follow_focus = true
	_return_focus = null


# Keep the full effect text searchable even when only the title and tags are shown.
func _load_entries() -> void:
	_entries.clear()
	match _tab:
		Tab.COMMANDERS:
			for commander: Dictionary in KITS.playable_commanders():
				_entries.append(_commander(commander))
		Tab.TACTICS:
			_load_tactics()
		Tab.SUPPORTS:
			for source: Dictionary in SUPPORT.all():
				var catalog: Dictionary = CATALOG.SUPPORTS.get(source.id, {})
				if not _eligible(source) or not _eligible(catalog):
					continue
				var card: Dictionary = EFFECTS.definition(source.id)
				if not _eligible(card):
					continue
				var entry := Entry.new(card, card.grade, METALS[card.quality])
				entry.tag = "%s  /  %s" % [card.grade, card.rank]
				entry.sections["支援效果"] = card.desc
				_entries.append(entry)
		Tab.SHIPS:
			for ship: Dictionary in ADAPTER.all_cards():
				_entries.append(_ship(ship))
			_entries.append(_ship(SYSTEMS.new_motherhive()))
	for entry: Entry in _entries:
		entry.index_text()


static func _eligible(card: Dictionary) -> bool:
	# definition() stamps its own status, so check the exports separately too.
	if not card.get("playable", false) or card.get("quality", 0) not in [1, 2, 3]:
		return false
	var effect: Dictionary = card.get("effect", {})
	var kind := str(effect.get("kind", ""))
	var prose := str(card.get("desc", "")).strip_edges()
	var status := str(card.get("status", "")) + str(card.get("rank", ""))
	return not kind.is_empty() and not prose.is_empty() and (
			"未处理" not in status + str(card.name) + prose + kind)


static func _empire_tint(row: Dictionary) -> Color:
	var metal: Color = SHOP.METALS[row.empire][1]
	return metal.lerp(Color.WHITE, .18)


static func _commander(c: Dictionary) -> Entry:
	var entry := Entry.new(c, c.empire_cn, _empire_tint(c))
	entry.meta = c.bias
	entry.sections[""] = c.desc
	var skill: Dictionary = c.skill
	var secret: Dictionary = c.secret
	var exclusive: Dictionary = c.exclusive
	var mode := "被动 / 主动" if c.id in [KITS.MERCHANT, KITS.MOTHERHIVE] else "主动"
	var skill_name := str(skill.name)
	if skill.has("card_name"):
		skill_name += " / " + str(skill.card_name)
	entry.sections["%s   ·   %s" % [mode, skill_name]] = skill.desc
	entry.sections["秘技   ·   %s" % secret.name] = secret.desc
	entry.sections["秘藏牌   ·   %s" % secret.card_name] = secret.card_desc
	entry.sections["Lv.%d 科技升级   ·   %s" % [exclusive.level, exclusive.name]] = exclusive.desc
	_add_branches(entry, secret)
	_add_branches(entry, exclusive)
	for card: Dictionary in TACTICS.all():
		if _owner_id(card) == c.id:
			entry.extra["专属牌   ·   %s" % card.name] = card.desc
	return entry


static func _add_branches(entry: Entry, ability: Dictionary) -> void:
	for branch: Dictionary in ability.get("branches", []):
		entry.extra[branch.name] = str(branch.desc).replace("\n", "")


static func _owner_id(card: Dictionary) -> String:
	match card.id:
		"small_invest", "invest_genius": return KITS.MERCHANT
		"copy_ship": return KITS.MIMIC
	return ""


func _load_tactics() -> void:
	# make_tactic adds live rules (e.g. temporary levels) but omits some table IDs.
	var ids: Dictionary = TACTICS.CARDS.duplicate()
	var tokens: Dictionary = KEYWORDS.TOKENS
	ids.merge(tokens)
	for id: String in ids:
		var card: Dictionary = KEYWORDS.make_tactic(id)
		if card.is_empty():
			card = TACTICS.find(id)
		var owner_id := _owner_id(card)
		var owner: Dictionary = KITS.find(owner_id) if not owner_id.is_empty() else {}
		_entries.append(_tactic(card, owner))

	# Materialize both hand cards in a detached preview, never touching a match seat.
	for c: Dictionary in KITS.playable_commanders():
		var state: Dictionary = KITS.new_state(c.id)
		state.round = 1
		state.cards = 1
		var hand: Array = []
		KITS.sync_hand(state, hand, true)
		for card: Dictionary in hand:
			var entry := _tactic(card, c)
			var secret: Dictionary = c.secret
			if card.id == secret.card_id:
				entry.sections["获得条件   ·   %s" % secret.name] = secret.desc
				_add_branches(entry, secret)
			else:
				entry.extra["主动技能   ·   %s" % c.skill.name] = c.skill.desc
			_entries.append(entry)

	# 网站效应牌库（effects.html 同步快照）：全部收录进图鉴「效应牌」分类。
	for def: Dictionary in EFFECT_TABLE.CARDS:
		_entries.append(_effect(def))


static func _effect(def: Dictionary) -> Entry:
	var spec: Dictionary = def.get("spec", {})
	var mode: String = "ally_ship" if str(spec.get("target_mode", "none")) == "ally_ship" else "none"
	var row := {
		"id": str(def.id),
		"name": str(def.name),
		"tier": int(def.tier),
		"cost": int(def.get("buy_cost", 0)),
		"desc": str(def.get("text", "")),
		"type_cn": str(def.get("type", "通用")),
		"card_kind": "tactic",
		"category": "effect",
		"subclass": str(def.get("type", "通用")),
		"target_mode": mode,
		"is_effect_card": true,
	}
	var entry := Entry.new(row, "效应牌", ACCENT.lerp(Color("b9d8ea"), .3))
	entry.tag = "效应牌  /  %s" % str(def.get("type", "通用"))
	var channels: PackedStringArray = []
	for ch: String in def.get("sources", []):
		channels.append(ch)
	entry.meta = "%d 阶  ·  商店价 %d 星币  ·  打出 0 能量\n渠道：%s" % [clampi(int(def.tier), 1, 6), int(def.get("buy_cost", 0)), ("、".join(channels) if not channels.is_empty() else "未标注")]
	entry.sections["效果"] = str(def.get("text", ""))
	return entry


static func _tactic(card: Dictionary, owner: Dictionary) -> Entry:
	var category := "效应牌"
	var accent: Color = SELECTED
	if not owner.is_empty():
		category = "指挥官"
		accent = _empire_tint(owner)
	elif card.category == "strategy":
		category = "策略牌"
		accent = Color("85d0bb")
	elif card.category == "core":
		category = "核心"
		accent = AMBER
	var entry := Entry.new(card, category, accent)
	entry.tag = "%s  /  %s" % [category, card.get("subclass", "效应牌")]
	if not owner.is_empty():
		entry.tag = "%s  /  %s" % [owner.name, card.commander_tag]
	var target := "指定友舰" if card.target_mode == "ally_ship" else "无需指定目标"
	var cost := "%d 能量" % card.cost
	if card.id == "manual_copy":
		cost = "初始 " + cost
	entry.meta = "%s    ·    %s" % [cost, target]
	entry.sections["效果"] = card.desc
	return entry


static func _ship(ship: Dictionary) -> Entry:
	var entry := Entry.new(ship, ship.faction_cn, _empire_tint(ship))
	entry.tier = int(ship.tier)
	if SYSTEMS.is_motherhive(ship):
		# Keep the inherited faction and tier, but show the nest's own ability and portrait.
		entry.tag = "%s  /  %d 阶" % [entry.group, entry.tier]
		entry.meta = "指挥官专属"
		entry.sections[ship.trigger] = ship.effect
		return entry
	var design: Dictionary = SkillMeta.design(SHOP.hull_key(ship))
	entry.tag = "%s  /  %d 阶%s" % [entry.group, entry.tier, design.tier_name]
	var words := PackedStringArray(design.keywords)
	var resonance := str(design.res_kw)
	if not resonance.is_empty() and not words.has(resonance):
		words.append(resonance)
	words.insert(0, str(ship.role))
	words.insert(0, str(design.tier_name))
	entry.meta = " · ".join(words)
	entry.sections["基础   ·   %s" % design.skill_name] = design.skill_text
	var upgrade := str(design.upgrade_text).strip_edges()
	# These summaries disagree with the T2 triggers used by both the shop and keyword engine.
	if design.id in ["bantam", "talwar"]:
		upgrade = ""
	# 如果调参改写了 T2 变化文案，就把它当完整文本用，不再追加原表的旧 t2_kw 造成文字残留。
	if not SkillMeta.has_override(str(design.get("id", "")), "upgradeText"):
		for kw: String in design.t2_kw:
			var effect := str(design.t2_kw[kw]).strip_edges()
			if not upgrade.contains(effect):
				var prefix := "【%s】" % kw
				upgrade += "\n" + prefix + effect.trim_prefix(prefix)
	var t2_name := str(design.t2_name).strip_edges()
	var label := "改装" if design.break_type == "REFIT" else "T2   ·   " + t2_name
	entry.sections[label] = upgrade.strip_edges()
	for kw: String in design.kw_effects:
		entry.extra["关键词   ·   " + kw] = design.kw_effects[kw]
	if design.res_effect != "":
		entry.extra["共鸣   ·   " + resonance] = design.res_effect
	for level: int in [10, 40, 100]:
		var prose := str(design.get("skill_lv%d" % level, "")).strip_edges()
		if not prose.is_empty():
			entry.extra["Lv.%d" % level] = prose
	return entry


func _build_screen() -> void:
	_frame = Control.new()
	add_child(_frame)
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 18)
	_frame.add_child(_main)
	_main.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_main.offset_top = 36
	_main.offset_bottom = -32

	var bar := _row(_main, 12)
	bar.accessibility_name = "星舰万象棋 / 图鉴"
	bar.add_spacer(false)
	var tabs := ButtonGroup.new()
	for i: int in TABS.size():
		var tab_button := _button(bar, TABS[i], _select_tab.bind(i), TAB_ICONS[i])
		tab_button.toggle_mode = true
		tab_button.button_group = tabs
		tab_button.custom_minimum_size = Vector2(128, 56)
		_tabs.append(tab_button)
	bar.add_spacer(false)
	_button(bar, "返回   Esc", _back, &"back_menu")
	_rule(_main, DIVIDER)

	var toolbar := _row(_main, 14)
	_search = LineEdit.new()
	_search.name = "Search"
	_search.accessibility_name = "搜索名称、关键词或效果"
	_search.draw.connect(_draw_search)
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(322, 46)
	FONT.fs(_search, 17)
	_search.add_theme_stylebox_override("normal", _box(Color("091422"), BORDER, 12))
	_search.add_theme_stylebox_override("focus", _box(Color.TRANSPARENT, SELECTED))
	_search.add_theme_color_override("font_color", TITLE)
	_search.add_theme_color_override("caret_color", SELECTED)
	_search.text_changed.connect(_on_search)
	toolbar.add_child(_search)
	_filters = _row(toolbar, 6)
	toolbar.add_spacer(false)
	_results = _label(toolbar, "", 17, BODY)

	_scroll = _reader(_main)
	_grid = GridContainer.new()
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	_scroll.add_child(_grid)
	_empty = _label(_main, "", 21, MUTED)
	_empty.accessibility_name = "没有符合条件的条目，请更换关键词或筛选条件。"
	_empty.draw.connect(_draw_empty)
	_empty.horizontal_alignment = CENTER
	_empty.size_flags_vertical = SIZE_EXPAND_FILL

	_shade = ColorRect.new()
	_shade.color = Color("01050be8")
	_shade.mouse_filter = MOUSE_FILTER_STOP
	_shade.mouse_force_pass_scroll_events = false
	_shade.gui_input.connect(_shade_input)
	_shade.hide()
	add_child(_shade)
	_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _layout() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var factor := minf(1.0, minf(size.x / 1440.0, size.y / 820.0))
	_frame.scale = Vector2.ONE * factor
	_frame.size = Vector2(minf(2160.0, size.x / factor * .935), size.y / factor).floor()
	_frame.position.x = roundf((size.x - _frame.size.x * factor) * .5)
	var columns := 4
	match _tab:
		Tab.SHIPS:
			columns = clampi(floori(_frame.size.x / 310.0), 4, 6)
		Tab.TACTICS, Tab.SUPPORTS:
			columns = clampi(floori(_frame.size.x / 360.0), 3, 5)
	if _grid.columns != columns:
		_grid.columns = columns
	_fit_short_row()
	if _detail != null:
		_detail.scale = _frame.scale
		_detail.size = Vector2(1100, 600) if _tab == Tab.COMMANDERS else Vector2(960, 380)
		_detail.position = ((size - _detail.size * factor) * .5).round()
	queue_redraw()


func _draw() -> void:
	backdrop()
	draw_rect(Rect2(Vector2.ZERO, size), Color("030913ce"))
	var left := _frame.position.x
	var width := size.x - left * 2.0
	vernier_scale(self, Vector2(left, 9), Vector2.RIGHT, width, 10, 5, BORDER, .32)
	holo_light_pipe(self, Rect2(left, 9, 90, 3), SELECTED)


func _select_tab(index: int) -> void:
	_tab = index
	_tabs[index].button_pressed = true
	_group = "全部"
	_tier = 0
	# Reset without emitting text_changed and rebuilding the previous tab's tiles.
	_search.text = ""
	_clear(_filters)
	match index:
		Tab.TACTICS:
			_chips(CATEGORIES)
		Tab.SUPPORTS:
			_chips(GRADES)
		Tab.SHIPS:
			var factions: Array = FACTIONS.duplicate()
			factions.push_front("全部")
			_chips(factions)
			_filters.add_spacer(false).custom_minimum_size.x = 12.
			_chips(["全阶", "1 阶", "2 阶", "3 阶", "4 阶", "5 阶"], true)
	_load_entries()
	_filter()


func _chips(options: Array, tiers: bool = false) -> void:
	var group := ButtonGroup.new()
	for i: int in options.size():
		var option := str(options[i])
		var glyph := &"all"
		if tiers and i > 0:
			glyph = &"number"
		elif _tab == Tab.TACTICS:
			glyph = CATEGORY_ICONS[i]
		elif _tab == Tab.SUPPORTS and i > 0:
			glyph = &"grade"
		elif _tab == Tab.SHIPS and i > 0:
			glyph = &"faction"
		var chip := _button(_filters, option, _choose.bind(option, i if tiers else -1), glyph, i)
		chip.toggle_mode = true
		chip.button_group = group
		chip.button_pressed = i == 0


func _choose(option: String, tier: int) -> void:
	if tier >= 0:
		_tier = tier
	else:
		_group = option
	_filter()


func _on_search(_query: String) -> void:
	_filter()


func _filter() -> void:
	var query := _search.text.strip_edges().to_lower()
	_matches.clear()
	for entry: Entry in _entries:
		if _group != "全部" and _group != entry.group:
			continue
		if _tier > 0 and _tier != entry.tier:
			continue
		if query.is_empty() or entry.search_text.contains(query):
			_matches.append(entry)
	_results.text = "%d / %d" % [_matches.size(), _entries.size()]
	_populate_grid()


func _populate_grid() -> void:
	_clear(_grid)
	_empty.visible = _matches.is_empty()
	_scroll.visible = not _empty.visible
	_scroll.scroll_vertical = 0
	for entry: Entry in _matches:
		_tile(entry)
	_layout()


func _fit_short_row() -> void:
	# Resize only the spacers, keeping the focused tile alive across column changes.
	if _matches.is_empty():
		return
	var slots := maxi(_matches.size(), _grid.columns)
	while _grid.get_child_count() > slots:
		var spacer := _grid.get_child(-1)
		_grid.remove_child(spacer)
		spacer.queue_free()
	while _grid.get_child_count() < slots:
		var filler := Control.new()
		filler.size_flags_horizontal = SIZE_EXPAND_FILL
		_grid.add_child(filler)


func _tile(entry: Entry) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _box(Color("0a1521f5"), Color(entry.tint, .4)))

	var pad := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(pad)
	if _tab == Tab.SHIPS or _tab == Tab.COMMANDERS:
		var commander := _tab == Tab.COMMANDERS
		var body := _column(pad, 4)
		_art(body, entry, Vector2(0, 210 if commander else 148))
		_tile_line(body, entry.title, 24 if commander else 20, TITLE, true)
		_tile_line(body, entry.meta, 14 if commander else 13, entry.tint if commander else MUTED)
	else:
		var row := _row(pad, 12)
		_art(row, entry, Vector2(68, 68))
		var heading := _column(row, 1)
		heading.size_flags_vertical = SIZE_SHRINK_CENTER
		_tile_line(heading, entry.tag, 12, entry.tint)
		_tile_line(heading, entry.title, 19, TITLE, true)
		if not entry.meta.is_empty():
			_tile_line(heading, entry.meta, 13, MUTED)

	# A real button keeps the complete face clickable and keyboard accessible.
	var hit := Button.new()
	hit.accessibility_name = entry.title
	hit.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var highlight := _box(Color(entry.tint, .055), entry.tint)
	for state: String in ["hover", "pressed", "focus"]:
		hit.add_theme_stylebox_override(state, highlight)
	hit.pressed.connect(_focus_entry.bind(entry, hit))
	hit.draw.connect(_draw_trim.bind(hit, entry.tint))
	panel.add_child(hit)
	_grid.add_child(panel)


static func _tile_line(parent: Control, value: String, px: int, ink: Color, bold: bool = false) -> void:
	var line := _label(parent, value, px, ink)
	line.clip_text = true
	line.max_lines_visible = 1
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if bold:
		FONT.heavy_on(line)


static func _draw_trim(hit: Button, ink: Color) -> void:
	var rect := Rect2(Vector2.ZERO, hit.size).grow(-1)
	if hit.is_hovered() or hit.has_focus():
		eve_selection_line(hit, rect, 1.0, ink)
		holo_brackets(hit, rect, ink, 14, false)
	else:
		holo_light_pipe(hit, Rect2(18, 0, 48, 2), ink)


func _sections(parent: VBoxContainer, entry: Entry) -> void:
	for group: Dictionary in [entry.sections, entry.extra]:
		for key: String in group:
			var block := _column(parent, 3)
			if not key.is_empty():
				var ink: Color = AMBER if key.contains("科技升级") else entry.tint
				FONT.heavy_on(_label(block, key, 16, ink, true))
			_label(block, str(group[key]), 18, BODY, true)


func _art(parent: Control, entry: Entry, extent: Vector2) -> void:
	var art := SURFACE.new()
	art.custom_minimum_size = extent
	art.size_flags_vertical = SIZE_SHRINK_CENTER
	art.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.draw.connect(_draw_art.bind(art, entry))
	parent.add_child(art)


func _draw_art(art: SURFACE, entry: Entry) -> void:
	var rect := Rect2(Vector2.ZERO, art.size).grow(-2)
	var center := rect.get_center()
	var span := minf(rect.size.x, rect.size.y)
	var ink := entry.tint
	art.draw_rect(rect, Color(ink, .045))
	if span > 68:
		eve_dot_matrix(art, rect, .12, ink, 12)
	holo_brackets(art, rect, Color(ink, .85), 10, false)
	match _tab:
		Tab.COMMANDERS:
			art.avatar(center, KITS.pick_index(entry.row.id), span, ink)
			art.emblem(rect.position + Vector2(24, 24), CRESTS[entry.row.empire], ink)
			if rect.size.x > span + 96:
				vernier_scale(art, Vector2(rect.end.x - 16, 18), Vector2.DOWN,
						rect.size.y - 32, 8, 4, ink, .65)
		Tab.SHIPS:
			art.portrait(SHOP.hull_key(entry.row), rect.grow(-4))
			art.emblem(rect.position + Vector2(24, 24), CRESTS[entry.row.empire], ink, .85)
			RANK_CREST.draw_centered(art, Vector2(rect.end.x - 24, rect.position.y + 24),
					34., clampi(entry.tier, 1, 5), 5, true, false, 1.)
		_:
			var source: Texture2D = HARDWARE.support_texture(entry.row) if _tab == Tab.SUPPORTS \
					else HARDWARE.tactic_texture(entry.row)
			var texture := HARDWARE.display_texture(source)
			if texture != null:
				var extent := texture.get_size()
				var icon_size := 68.0 if span <= 68 else span * .88
				extent *= icon_size / maxf(extent.x, extent.y)
				art.draw_texture_rect(texture, Rect2((center - extent * .5).round(), extent), false)


func _focus_entry(entry: Entry, hit: Button) -> void:
	if is_instance_valid(_preview) or _detail != null:
		return
	_return_focus = hit
	_main.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED
	if _tab == Tab.SHIPS and not SYSTEMS.is_motherhive(entry.row):
		_preview = SKILL_PREVIEW.new()
		_preview.name = "SkillPreview"
		_preview.tree_exiting.connect(_restore_grid_focus, CONNECT_ONE_SHOT)
		# The 3D viewport must track the native screen, independent of _frame.scale.
		add_child(_preview)
		_preview.open(str(SHOP.hull_key(entry.row)))
		return

	_detail = PanelContainer.new()
	_detail.mouse_filter = MOUSE_FILTER_STOP
	_detail.add_theme_stylebox_override("panel", _box(Color("09131f"), entry.tint, 24))
	_detail.draw.connect(func() -> void:
		holo_brackets(_detail, Rect2(Vector2.ZERO, _detail.size).grow(-7), entry.tint, 16)
	)
	_shade.add_child(_detail)
	var split := _row(_detail, 26)
	_art(split, entry, Vector2(420, 420) if _tab == Tab.COMMANDERS else Vector2(320, 300))
	var content := _column(split, 8)
	var header := _row(content, 10)
	header.accessibility_name = "图鉴 / " + TABS[_tab]
	var section_icon := TextureRect.new()
	section_icon.texture = UI_ICONS.t2_texture(TAB_ICONS[_tab])
	section_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	section_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	section_icon.custom_minimum_size = Vector2(28, 28)
	header.add_child(section_icon)
	_label(header, entry.tag, 15, entry.tint)
	header.add_spacer(false)
	var close := _button(header, "返回   Esc", _back, &"back_menu")
	FONT.heavy_on(_label(content, entry.title, 28, TITLE, true))
	if not entry.meta.is_empty():
		_label(content, entry.meta, 16, MUTED, true)
	_rule(content, Color(entry.tint, .5))
	var reader := _reader(content)
	_sections(_column(reader, 14), entry)
	_detail.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	_shade.show()
	_layout()
	close.grab_focus()


func _shade_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_shade.accept_event()
		_back()


static func _clear(parent: Node) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


static func _reader(parent: Control) -> ScrollContainer:
	var reader := ScrollContainer.new()
	reader.size_flags_horizontal = SIZE_EXPAND_FILL
	reader.size_flags_vertical = SIZE_EXPAND_FILL
	reader.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	reader.follow_focus = true
	parent.add_child(reader)
	return reader


static func _column(parent: Control, spacing: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", spacing)
	parent.add_child(column)
	return column


static func _row(parent: Control, spacing: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", spacing)
	parent.add_child(row)
	return row


static func _rule(parent: Control, ink: Color) -> void:
	var rule := ColorRect.new()
	rule.color = ink
	rule.custom_minimum_size.y = 1
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(rule)


static func _box(fill: Color, stroke: Color, padding: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = stroke
	box.set_border_width_all(1)
	box.set_content_margin_all(padding)
	return box


static func _label(parent: Control, value: String, px: int, ink: Color,
		multiline: bool = false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_color_override("font_color", ink)
	label.add_theme_constant_override("line_spacing", 3)
	FONT.fs(label, px)
	if multiline:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _draw_search() -> void:
	if _search.text.is_empty() and not _search.has_focus():
		var p := Vector2(24., roundf(_search.size.y * .5) - 2.)
		_search.draw_arc(p, 7., 0., TAU, 32, MUTED, 2., true)
		_search.draw_line(p + Vector2(5, 5), p + Vector2(11, 11), MUTED, 2., true)


func _draw_empty() -> void:
	UI_ICONS.draw_t3(_empty, Rect2((_empty.size * .5).round() - Vector2(16, 16), Vector2(32, 32)), &"empty_slot", MUTED)


static func _draw_control(control: Button, glyph: StringName, index: int) -> void:
	var p := (control.size * .5).round()
	var ink := TITLE if control.is_hovered() or control.button_pressed else BODY
	if control.disabled:
		ink = BORDER
	match glyph:
		&"all":
			UI_ICONS.draw_icon(control, "pool", p, 28., ink)
		&"grade":
			for j in index:
				solid_diamond(control, p + Vector2((j - (index - 1) * .5) * 12., 0.), 5., METALS[index])
		_:
			_action_icon(control, p, glyph, ink, 32. if control.size.y >= 50. else 28.)


static func _button(parent: Control, caption: String, action: Callable, glyph: StringName, index := 0) -> Button:
	var control := Button.new()
	control.accessibility_name = caption
	if glyph == &"number":
		control.text = str(index)
	elif glyph == &"faction":
		var mark := SURFACE.new()
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		control.add_child(mark)
		mark.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mark.draw.connect(func() -> void:
			mark.emblem((mark.size * .5).round(), index - 1, TITLE, .86)
		)
	else:
		control.draw.connect(_draw_control.bind(control, glyph, index))
	control.custom_minimum_size = Vector2(64, 42)
	control.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	FONT.fs(control, 16)
	control.add_theme_color_override("font_color", BODY)
	control.add_theme_color_override("font_hover_color", TITLE)
	control.add_theme_color_override("font_pressed_color", TITLE)
	control.add_theme_color_override("font_disabled_color", BORDER)
	var idle := _box(Color("0c1927df"), DIVIDER, 8)
	var selected := _box(Color("1a3a50"), SELECTED, 8)
	selected.border_width_bottom = 3
	control.add_theme_stylebox_override("normal", idle)
	control.add_theme_stylebox_override("disabled", idle)
	control.add_theme_stylebox_override("hover", _box(Color("172c40"), BORDER, 8))
	control.add_theme_stylebox_override("pressed", selected)
	control.add_theme_stylebox_override("hover_pressed", selected)
	control.add_theme_stylebox_override("focus", _box(Color.TRANSPARENT, Color(SELECTED, .7)))
	control.pressed.connect(action)
	parent.add_child(control)
	return control
