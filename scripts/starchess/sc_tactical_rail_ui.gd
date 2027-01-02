extends "res://scripts/starchess/sc_surface.gd"

const EMPHASIS := preload("res://scripts/starchess/sc_text_emphasis.gd")
const EFFECT_INK := Color("ffe3a2")

## Passive view on Surface's 1920 × 1080 canvas. Indices refer to the snapshot,
## even on subsequent pages. The match owns all inventory and spending decisions.
signal support_picked(offer_index: int)
signal support_refreshed()
signal support_minimized_toggled(minimized: bool)
signal support_draft_opened(quality: int)
signal tactic_activated(tactic_index: int, target_unit_index: int)
signal forging_opened()
signal equip_forged(armory_index: int, target_equip_id: String)
signal equip_mounted(armory_index: int, target_unit_index: int)
signal unit_equip_removed(unit_index: int, slot_index: int)
signal bound_forge_requested(index: int, branch: String, unit: int)
signal bound_forge_closed()
signal armory_pressed(index: int)
signal armory_clicked(index: int)
signal armory_dragged(point: Vector2, released: bool, origin: Vector2)
signal armory_cancelled()

const SC_ICONS := preload("res://scripts/starchess/sc_icons.gd")
const HUD := preload("res://scripts/starchess/sc_instruments.gd")
const SHIP_CARD := preload("res://scripts/starchess/sc_shop_card.gd")
## 本脚本自己取缩放助手，不依赖 sc_surface.gd 的未提交改动（热更干净打包时也能编译）。
const UI_SCALE_MOBILE := preload("res://scripts/ui/eve_ui_scale.gd")
const OPTICS: Shader = preload("res://scripts/starchess/sc_tactical_card_surface.gdshader")
const EQUIPMENT = preload("res://scripts/data/sc_equip_table.gd")
const SUPPORT = preload("res://scripts/data/sc_support_table.gd")
const HARDWARE = preload("res://scripts/starchess/sc_hardware_icons.gd")
const RAIL: Rect2 = Rect2(28, 118, 276, 122)
const PILL: Rect2 = Rect2(316, 22, 188, 36)
const THEATER: Rect2 = Rect2(468, 202, 984, 408)
# Center directional forging modal above the unified bottom hand.
const FORGE: Rect2 = Rect2(738, 256, 444, 460)
const COMPACT_FORGE: Rect2 = Rect2(738, 420, 444, 326)
const _BRANCH_BODY: Rect2 = Rect2(24, 390, 396, 58)
const _COMPACT_BODY: Rect2 = Rect2(24, 280, 396, 44)
const _OFFER_BODY: Rect2 = Rect2(26, 224, 244, 102)
const _OFFER_FOOT: Rect2 = Rect2(26, 340, 244, 20)
const COMPACT: Rect2 = Rect2(316, 438, 444, 292)
const FLEET: Rect2 = Rect2(316, 260, 444, 470)
const _FITTING_ART: Rect2 = Rect2(7, 6, 34, 34)
const _FITTING_TAG: Rect2 = Rect2(45, 12, 40, 22)
const ARMORY_BAY := Rect2(32, 442, 264, 48)
const ICE_STEEL: Color = Color("68b5d6")
const ICE_WHITE: Color = Color("eef5fa")
const GLASS_DARK: Color = Color("070c14")
const HAIRLINE: Color = Color(0.78, 0.86, 0.93, 0.16)
const HAIRLINE_MID: Color = Color(0.80, 0.88, 0.95, 0.26)
const INK: Color = Color("c4d5e2")
const TRIM: Dictionary = {1: Color("b88a64"), 2: Color("9cb4c8"), 3: Color("d4b472"),
		4: Color("b4a5cf"), 5: Color("d38089")}
const SLOTS: Dictionary = {"supports": 5, "tactics": 3, "armory": 3}

# Only abbreviate catalog text. Custom snapshots keep their own description,
# and the native tooltip always retains the full mechanics of a shortened card.
const _BRIEFS: Dictionary[String, String] = {
	"sp_auto_646001": "获得相位切割光束。30%伤害绕盾直击装甲，移速+60%，免疫减速。",
	"sp_auto_646010": "获得结构殉爆核心。阵亡时绕盾直击周围1格敌舰，造成其最大装甲25%的伤害。",
	"sp_auto_646012": "获得压制火控系统。15%伤害绕盾直击装甲，每普攻同一目标4次使其眩晕1秒。",
	"sp_auto_671003": "即得3能量。回合结束时每持有7能量，利息+1能量。",
	"sp_auto_632014": "最多叠加10层。开战后，后两排舰船每次普攻，攻速+5%，对甲伤害+5。",
	"sp_my2hehw2g4mn": "打出科技升级舰船时，要害率+22%，对盾、对甲吸能+11%。每舰限1次。",
	"sp_auto_681026": "获得1张移除牌。移除科技进度0/1/2/3的舰船，获得3/6/9/12能量。",
	"sp_auto_623003": "指挥官生命-10，全舰开战临时等级+2。每胜1场，生命+1，临时等级再+1。",
	"sp_auto_633018": "舰船升至30级，随机获得2艘同势力舰船。已达30级的再升1次触发。",
	"sp_auto_681008": "开战时双方最高级舰船比拼。我方胜则完美复生1次，败则变舱3秒并获30%生命护盾。",
	"sp_auto_634012": "获得3张置换牌。移除1艘1-2阶舰船，随机换取高2阶舰船，上阵等级+10。",
	"sp_auto_681003": "获得1件普通装备。5回合内对其他指挥官累计造成20点伤害，获得10能量。",
	"sp_auto_681002": "获得2艘神秘舰，手动刷新时随机变为指挥官对应品阶或更高。每回合15%自毁得3能量。",
	"sp_auto_671020": "随机获得1件基础装备。指挥官接下来4回合不升级，再得1个珍品宝箱。",
	"sp_auto_636312": "3×3阵内加达里双攻+30。阵内每击败1敌永久+10，每5次扩1格，最大6×6。",
	"sp_auto_671011": "指挥官升级时获得1张赌运气。随机花费1-5能量，指定1艘舰船升5-20级。",
	"sp_auto_635024": "获得1张召唤牌。指定1艘舰船，召唤轨道可购品阶内的同势力舰船至满员。",
	"sp_auto_681030": "获得1张空手道。移除1艘舰船的装备槽，开战时获得等同真实等级的临时等级。",
	"sp_auto_671009": "获得1张或穷或富，打出得基础装备和火山求金。获胜累积奖励，失败销毁并获2能量。",
	"sp_auto_671006": "开战时若有至少4艘1-3阶舰船，4-5阶舰船伤害+30%，攻速+60%。",
	"sp_auto_636101": "皇权不再分配等级。回合开始时每30级随机触发1次预备或入场，上限100次。",
	"sp_auto_636103": "皇权不再分配等级。每秒对随机1敌造成6次皇权等级×1的盾伤，每击败1舰皇权成长1%。",
	"sp_auto_638003": "获得3张支援牌。下场战斗全舰临时等级+20，对敌方指挥官伤害-10。",
	"sp_auto_636516": "先知图腾每5秒眩晕最远的1名敌人2秒。其间目标阵亡，召唤1只同级熊灵。",
	"sp_auto_636117": "随机获得1件艾玛专属装备。己方舰船每装备1件艾玛专属，预备额外触发1次。",
	"sp_auto_636201": "获得1张核心，仅可将非米玛塔尔舰船随机变为其他同阶非米玛塔尔舰船，等级+7。",
	"sp_auto_636213": "获得1张飓风级，效果提供的临时等级+3。科技升级后，敌方殉爆也会触发飓风级效果。",
	"sp_auto_636217": "最后1艘米玛塔尔舰受致命伤时无敌，攻速+50%，持续1秒。每次己方殉爆延长0.25秒。",
	"sp_auto_636412": "获弥尔米顿级。盖伦特每施法6次夺取最低级敌舰，永久获其30%生命上限。",
	"sp_auto_636505": "开战时，图腾周围1格的友军获得10%生命上限和20%攻速，可叠加。",
	"sp_auto_636224": "获得1艘米玛塔尔舰船爆发级。备战时场上总等级达100/200/400级，各再得1张。",
	"sp_auto_636317": "开战时加达里舰船仅生命上限+100%，生命恢复及护盾效果+20%。",
	"sp_auto_636306": "获得1张狞獾级，施法前额外释放1次无畏之獾。生命每过70%或30%时回满电容。",
	"sp_auto_636307": "获得1张毒蝎级。己方施法时，其周围1格内的其他加达里舰船获得10点电容。",
	"sp_auto_636310": "获得1张狞獾级，与友军共享要害率。要害率达100%时，友军盾伤可触发要害。",
	"sp_auto_636219": "开战时随机4艘米玛塔尔舰船获得临时等级，等于选取后累计使用的核心数。",
	"sp_auto_636305": "前两排加达里舰船生命低于50%时，每秒恢复5%生命，攻速+50%。",
	"sp_auto_636318": "获得1张加达里联合旗帜。造成伤害的40%转为治疗，均分给所有加达里舰船。",
	"sp_auto_636404": "盖伦特舰船施法时召唤1个同等级的无人机，最多同时存在3个。",
	"sp_auto_636301": "己方4艘加达里舰船阵亡后召唤鹏鲲级，等级为阵亡加达里舰船总等级的一半。",
	"sp_auto_636220": "战斗中复生的舰船攻速+200%，要害率+100%，伤害减免+70%，持续1.5秒。",
	"sp_auto_636417": "回合开始时获得1艘盖伦特舰船。上场战斗获胜，再得1张场上盖伦特舰船的同名牌。",
	"sp_auto_636418": "开战时穹顶吸收范围内舰船的护盾，以此保护区域内的友军免受伤害。",
	"sp_auto_636211": "米玛塔尔舰船殉爆时，全体友军临时等级+1。每触发一次，临时等级额外+1。",
	"sp_auto_636204": "每投4张核心（高级核心算2张），先得5艘米玛塔尔舰，再得庇护，之后随机得牌或8能量。",
	"sp_auto_636118": "获得1张启示级。开战时周围1格友军变为圣殿骑士。普攻治疗最弱骑士，技能指挥全体骑士冲锋。",
	"sp_auto_636114": "获得1张天授，回合开始再得1张瞬消天授。指定1艘舰船，最多偷取皇权20级。",
	"sp_auto_636602": "战斗中入场的召唤物存活8秒后变为召唤者，保留等级，无卡牌效果。每战最多5次。",
	"sp_auto_636604": "获得1张布鲁提克斯级。施法时召出2个化身攻击1次，每次战斗胜利化身永久+1。",
	"sp_auto_637004": "获检察官级与特里斯坦级。同场召同级蔚蓝神兽，合计100级再召同级猩红神兽。",
	"sp_auto_637018": "各得1张托勒克斯级和死亡漩涡级。备战开始时若两舰同场，可二选一统治方案，所选方案会强化。",
	"sp_auto_636108": "艾玛皇权每分配1级，额外分配1点双攻、攻速或初始电容，属性每场战斗随机。",
	"sp_auto_638005": "开战时己方舰船偷取敌方同名舰船33%的等级，每舰仅生效一次。双方同有则失效。",
	"sp_auto_638009": "第一排突击舰不再突击，生命上限+30%，双抗+10。后三排突击舰要害率+20%，要害效果+40%。",
	"sp_auto_671013": "即得2张4-5阶兑换券。上阵至少5艘4-5阶舰船时，这些舰船临时等级+20。",
	"sp_auto_635012": "仅剩1舰时随机召唤1艘满装5阶舰，无卡牌效果。等级为回合数×10，最低80级。",
	"sp_auto_634037": "开战时科技升级舰船甲伤、盾伤各+50。全舰科技升级后，额外获得20%对甲及对盾吸能。",
	"sp_auto_671019": "获得5能量。率先升至5级得2张5阶舰船兑换券，6级得1件支援装备，否则得留级证明。",
	"sp_auto_633020": "获得1件基础装备。开战时，装备至少2件的舰船伤害及减伤均提升15%。",
	"sp_auto_633014": "开战时若有至少6艘同势力舰船，该势力舰船甲伤、盾伤各+50，攻速+50%。",
	"sp_auto_681016": "指定阵位召唤裂隙。战前吞舰获双倍永久等级，开战召唤1艘品阶不低于轨道等级的满装舰。",
	"sp_auto_615001": "获得1张大明星。随机上阵1艘场外5阶舰，等级为指挥官等级×7。科技进度为1，每2回合+1。",
}


static func _offer_text(card: Dictionary) -> String:
	var id: String = str(card.get("id", ""))
	var desc: String = str(card.get("desc", ""))
	if _BRIEFS.has(id) and SUPPORT.find(id).get("desc") == desc:
		return _BRIEFS[id]
	return desc


static func _category(card: Dictionary) -> String:
	var archetype: String = str(card.get("archetype", "")).trim_prefix("sup_")
	var effect: Dictionary = card.get("effect", {})
	if archetype.is_empty() and effect.has("temp_level") and effect.has("initial_vouchers"):
		return "成长"
	match archetype if not archetype.is_empty() else str(effect.get("kind", "")):
		"interest", "shop_discount", "income", "economy", "spend", "auto_refresh":
			return "经济"
		"combat", "basic_attack", "commander_guard", "battle_start", "play_t2":
			return "战斗"
		"level", "ship_level", "commander_level", "prep_total_level", "reinforce", "sell_board":
			return "成长"
		"rule", "royalty", "fleet_attacks", "faction_level", "buy_capacity":
			return "规则"
	var desc: String = str(card.get("desc", ""))
	if "攻速" in desc or "伤害" in desc or "战斗" in desc or "护盾" in desc:
		return "战斗"
	if "能量" in desc or "购买" in desc:
		return "经济"
	if "等级" in desc or "升级" in desc or "经验" in desc or "艘" in desc:
		return "成长"
	return "规则"


static func _grade(card: Dictionary) -> int:
	if card.get("id") == "uprising":
		return 5
	match card.get("category"):
		"core": return 2
		"strategy": return 3
	var q: int = int(card.get("quality", card.get("tier", 1)))
	return q if TRIM.has(q) else 1


class Trigger extends Button:
	var hardware: TextureRect

	func _get_tooltip(_at_position: Vector2) -> String:
		# Only a shortened draft card needs a native full-text inspector.
		return tooltip_text if String(name).begins_with("Offer") else ""

	func _make_custom_tooltip(description: String) -> Object:
		return Readout.make_tip(description) if String(name).begins_with("Offer") else null

	func _init() -> void:
		var empty: StyleBoxEmpty = StyleBoxEmpty.new()
		for state: String in ["normal", "hover", "focus", "pressed", "disabled"]:
			add_theme_stylebox_override(state, empty)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND

	func set_hardware(source: Texture2D, at: Vector2, px: int) -> void:
		if hardware == null:
			hardware = TextureRect.new()
			hardware.name = "Hardware"
			hardware.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hardware.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			hardware.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			hardware.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			# The offer remains a single accessible button with no public subcontrols.
			add_child(hardware, false, INTERNAL_MODE_BACK if String(name).begins_with("Offer") else INTERNAL_MODE_DISABLED)
		hardware.position = at
		hardware.size = Vector2.ONE * px
		hardware.texture = HARDWARE.display_texture(source)
		queue_redraw()

	func _draw() -> void:
		var offer := String(name).begins_with("Offer")
		if hardware == null or not hardware.visible or not (offer or String(name).begins_with("Branch")):
			return
		# Compress the reflected underside into a soft, fading deck reflection.
		var art := hardware.get_rect()
		var tex := hardware.texture
		var source := tex.get_size()
		var deck_y := art.end.y - 8.
		var depth := 23 if offer else 12
		var step_y := (.64 if offer else .42) / depth
		for i in depth:
			var src := Rect2(0, source.y * (.88 - i * step_y), source.x, source.y * step_y)
			var dst := Rect2(art.position.x, deck_y + i, art.size.x, 1)
			draw_texture_rect_region(tex, dst, src, Color(.70, .86, 1., (.44 if offer else .28) * (1. - float(i) / depth)))


enum Mode { IDLE, FORGING, TACTIC, MOUNTING, FITTINGS }
var _mode: Mode = Mode.IDLE
var _selected: int = -1
var _minimized: bool = false
var _combat_locked: bool = false
var _game: Node
var _shop: Control
var _snapshot: Dictionary = {}
var _draft: Dictionary = {}
var _offers: Array = []
## 手机端支援牌三选一：先点选卡牌（只高亮，不立刻结算），再点卡牌下方的「确定选择」按钮。
## [WHY] 手机触摸容易误触，旧版按下卡牌就立刻 support_picked；且玩家会误以为支援牌能拖拽。
## [NOTE] 桌面端保持原行为（点卡即选），本变量仅在 _mobile_draft() 时使用。
var _draft_selected := -1
var _branches: Array = []
var _bound_unit_idx := -1
var _bound_name := ""
var _bound_blocked := {}
var _guard := Control.new()
var _rack_idx := -1
var _rack_origin := Vector2.INF
var _rack_dragging := false
var _suppress_click := false
var _proxy := TextureRect.new()
var _units: Array = []
var _pages: Dictionary = {"supports":0, "tactics":0, "armory":0, "fleet":0}
var _chassis: Control = Control.new()
var _veil := GradientTexture2D.new()
var _hits: Dictionary[String, Trigger] = {}
var _plates: Dictionary[String, ColorRect] = {}
var _actions: Dictionary[String, Callable] = {}
var _used: Dictionary = {}
var _hot: String = ""
var _focus: String = ""
var _sequence: String = ""
var _arrivals: Dictionary[String, float] = {}
var _sign_age := 1.
var _first_reward := -1
var _elapsed: float = 0.0
var _step: int = 4
var boot_phase: float = 1.0
static var _title_font: FontVariation
var _typeset: Dictionary = {}


func _init() -> void:
	super()
	size = BASE
	setup_tips()
	if not _title_font:
		_title_font = FontVariation.new()
		_title_font.base_font = BOLD
		_title_font.fallbacks = [REGULAR]
		_title_font.variation_transform = Transform2D(Vector2(.93, 0), Vector2.DOWN, Vector2.ZERO)
		_title_font.spacing_glyph = 1
		_title_font.opentype_features = {"tnum": 1}
	_veil.width = 256
	_veil.height = 256
	_veil.fill = GradientTexture2D.FILL_SQUARE
	_veil.fill_from = Vector2(.5, .5)
	_veil.fill_to = Vector2(1., .5)
	_veil.gradient = Gradient.new()
	_veil.gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	_veil.gradient.offsets = PackedFloat32Array([0., .81, 1.])
	_veil.gradient.colors = PackedColorArray([Color(GLASS_DARK, .84), Color(GLASS_DARK, .68), Color(GLASS_DARK, 0.)])
	# Keep native long-form tooltips on the same feathered backing as the popouts.
	var tip := StyleBoxTexture.new()
	tip.texture = _veil
	tip.set_expand_margin_all(26.)
	for side in [SIDE_TOP, SIDE_LEFT, SIDE_BOTTOM, SIDE_RIGHT]:
		tip.set_texture_margin(side, 44.)
		tip.set_content_margin(side, 14.)
	theme.set_stylebox("panel", "TooltipPanel", tip)
	_chassis.mouse_filter = MOUSE_FILTER_IGNORE
	_chassis.show_behind_parent = true
	_chassis.draw.connect(_draw_chassis)
	mount(_chassis, Rect2(Vector2.ZERO, BASE))
	_guard.mouse_filter = MOUSE_FILTER_STOP
	_guard.mouse_force_pass_scroll_events = false
	_guard.hide()
	mount(_guard, THEATER)
	_proxy.mouse_filter = MOUSE_FILTER_IGNORE
	_proxy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_proxy.z_index = 12
	_proxy.hide()
	mount(_proxy, Rect2(0, 0, 52, 52))


func _ready() -> void:
	_game = get_parent().owner
	get_window().focus_exited.connect(cancel_rack_drag)
	get_viewport().size_changed.connect(_chassis.queue_redraw)
	_shop = get_node_or_null("../CommandDeck/Shop")
	if _shop:
		_shop.visibility_changed.connect(_layout)
	_layout()


func _shop_up() -> bool:
	return _shop.is_visible_in_tree() if is_instance_valid(_shop) else bool(_snapshot.get("shop_open", false))


func _expanded() -> bool:
	return not _combat_locked and _offers.size() == 3 and not _minimized and _mode == Mode.IDLE


## 是否走手机触控版支援牌选择流程（PC 保持点卡即选）。
func _mobile_draft() -> bool:
	return UI_SCALE_MOBILE.is_mobile()


## 手机端：点选一张支援牌，只更新高亮与确认按钮，不立即发 support_picked。
func _select_support_offer(index: int) -> void:
	if _combat_locked or not _mobile_draft() or index < 0 or index >= _offers.size():
		return
	_draft_selected = index
	_audio_select()
	_layout()
	for i in 3:
		_set_heat("Offer%d" % i)
	queue_redraw()


## 手机端：确认指定下标的那张支援牌（每张卡下方各有一枚确定按钮，直接点哪张就选哪张）。
func _confirm_support_offer(index: int) -> void:
	if _combat_locked or not _mobile_draft() or index < 0 or index >= _offers.size():
		return
	_draft_selected = -1
	support_picked.emit(index)
	# 结算后立刻刷新按钮状态（若还有排队的三选一则保持新一张待选）。
	_layout()


## 选卡反馈音（不改变结算；环境音效宿主不在时静默跳过）。
func _audio_select() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var node := tree.root.get_node_or_null("EveUiAudio")
	if node != null and node.has_method("play"):
		node.call("play", "ui.click")


func _popup() -> Rect2:
	if _mode == Mode.IDLE:
		return _support_tip_rect()
	if _mode == Mode.FORGING:
		return COMPACT_FORGE if _shop_up() else FORGE
	return COMPACT if _shop_up() else FLEET


func get_occluder_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if not is_visible_in_tree():
		return rects
	var xf: Transform2D = get_global_transform_with_canvas()
	for key: String in _hits:
		if key.begins_with("supports") or key.begins_with("armory") or key in ["Royalty", "Pagesupports", "Pagearmory"]:
			rects.append(xf * _rect(key))
	if _expanded():
		rects.append(xf * THEATER.grow_individual(24, 18, 24, 108 if _mobile_draft() else 44))
	elif _hits.has("Restore"):
		rects.append(xf * PILL)
	if _mode != Mode.IDLE:
		rects.append(xf * _popup())
	for tip: Rect2 in [_support_tip_rect(), _fitting_tip_rect()]:
		if tip.has_area():
			rects.append(xf * tip)
	return rects


func sync_state(snapshot: Dictionary) -> void:
	if _snapshot == snapshot:
		return
	var next: Dictionary = snapshot.duplicate(true)
	var draft: Dictionary = next.get("pending_draft", {}) if next.get("pending_draft") is Dictionary else {}
	var offers: Array = draft.get("offers", [])
	if offers != _offers:
		_draft_selected = -1
	var new_draft: bool = offers.size() == 3 and (_offers.is_empty() or draft.get("level") != _draft.get("level"))
	var queued := int(draft.get("queued_count", 0)) > int(_draft.get("queued_count", 0))
	_minimized = next.get("support_minimized", draft.get("minimized", _minimized))
	if (new_draft or queued) and not _combat_locked:
		_minimized = false
	if offers.size() == 3 and not _minimized and (new_draft or queued):
		_clear_binding()
		_mode = Mode.IDLE
		_selected = -1
	# Replay the visual reveal on refresh without repeating the opening cue.
	if _sequence == "draft" and offers.size() == 3 and offers != _offers:
		if new_draft:
			_sequence = ""
		else:
			_elapsed = 0.
			_advance(0.)
	# Never translate an armed index to another card after a remote inventory edit.
	var source: String = "tactics" if _mode == Mode.TACTIC else "armory"
	if _selected >= 0 and next.get(source, []) != _snapshot.get(source, []):
		_clear_binding()
		_mode = Mode.IDLE
		_selected = -1
	_typeset.clear()
	_snapshot = next
	_draft = draft
	_offers = offers
	_units = next.get("deployed_units", [])
	_layout()


func _records(key: String) -> Array:
	return _snapshot.get(key, [])


func set_combat_locked(locked: bool) -> void:
	if _combat_locked == locked:
		return
	_combat_locked = locked
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED if locked else MOUSE_BEHAVIOR_INHERITED
	focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if locked else FOCUS_BEHAVIOR_INHERITED
	if locked:
		cancel_rack_drag()
		_clear_binding()
		_mode = Mode.IDLE
		_selected = -1
	_layout()


static func _support_tip(card: Dictionary) -> String:
	var tip: String = card.name + "\n" + card.get("desc", "")
	var telemetry: Dictionary = card.get("telemetry", {})
	var counter: String = telemetry.get("counter_text", telemetry.get("label", ""))
	return tip if counter.is_empty() else tip + "\n" + counter


func update_support_telemetry(card_id: String, telemetry: Dictionary) -> void:
	# Combat ticks only change the readout. Leave inventory, focus and reveals intact.
	var cards: Array = _records("supports")
	for i in cards.size():
		var card: Dictionary = cards[i]
		if card.get("id") != card_id:
			continue
		if card.get("telemetry") != telemetry:
			card.telemetry = telemetry.duplicate(true)
			var key: String = "supports%d" % i
			if _hits.has(key):
				_hits[key].tooltip_text = _support_tip(card)
				if _hot == key:
					queue_redraw()
		return


func _royalty() -> int:
	var value: Variant = _snapshot.get("amarr_royalty", 0)
	return int(value.get("level", 0)) if value is Dictionary else int(value)


func _show_mode(mode: Mode, index: int = -1) -> void:
	_clear_binding()
	if _mode == mode and _selected == index:
		mode = Mode.IDLE
		index = -1
	_mode = mode
	_selected = index
	_pages.fleet = 0
	_layout()


func _toggle_draft() -> void:
	_minimized = _expanded()
	_clear_binding()
	_mode = Mode.IDLE
	_selected = -1
	_layout()
	support_minimized_toggled.emit(_minimized)


func cancel_rack_drag() -> void:
	if _rack_idx < 0:
		return
	_rack_idx = -1
	_suppress_click = false
	_rack_dragging = false
	_proxy.hide()
	armory_cancelled.emit()


func _input(event: InputEvent) -> void:
	if (event is InputEventKey or event.is_action_pressed("ui_cancel") or event is InputEventMouseButton) \
			and HUD.modal_blocks_input(_game, self):
		cancel_rack_drag()
		return
	if is_visible_in_tree() and _expanded():
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_toggle_draft()
		elif event is InputEventKey and event.keycode == KEY_S:
			get_viewport().set_input_as_handled()
		return
	if _rack_idx >= 0:
		if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
			cancel_rack_drag()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if _rack_dragging or event.position.distance_to(_rack_origin) > 7.:
				if not _rack_dragging:
					queue_redraw()
				_rack_dragging = true
				_suppress_click = true
				_proxy.position = get_global_transform_with_canvas().affine_inverse() * event.position - Vector2(26, 64)
				_proxy.show()
				armory_dragged.emit(event.position, false, _rack_origin)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_rack_idx = -1
			if _rack_dragging:
				_rack_dragging = false
				_proxy.hide()
				queue_redraw()
				armory_dragged.emit(event.position, true, _rack_origin)
				# Suppress only the synthetic click from this release.
				set_deferred("_suppress_click", false)
			# Let the original Button receive its release and clear its pressed state.
			return
	if _mode == Mode.IDLE or not is_visible_in_tree():
		return
	if (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE) or (
			event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		get_viewport().set_input_as_handled()
		_show_mode(Mode.IDLE)


func _select_tactic(i: int) -> void:
	var c: Dictionary = _records("tactics")[i]
	if c.get("target_mode", "none") in ["none", "global"]:
		_show_mode(Mode.IDLE)
		tactic_activated.emit(i, -1)
	else:
		_show_mode(Mode.TACTIC, i)


func _clear_binding() -> void:
	if _bound_unit_idx < 0:
		return
	_bound_unit_idx = -1
	_bound_name = ""
	_bound_blocked = {}
	bound_forge_closed.emit()


func open_bound_forge(idx: int, target: int, ship_name: String, blocked: Dictionary) -> bool:
	var rack := _records("armory")
	if _combat_locked or idx < 0 or idx >= rack.size() or target < 0:
		return false
	_branches = EQUIPMENT.forge_options(rack[idx].id)
	if _branches.is_empty():
		return false
	_bound_unit_idx = target
	_bound_name = ship_name
	_bound_blocked = blocked
	_selected = idx
	_mode = Mode.FORGING
	_sequence = ""
	_layout()
	return true


func open_forge_for(armory_index: int) -> bool:
	var items := _records("armory")
	if armory_index < 0 or armory_index >= items.size():
		return false
	_select_equip(armory_index)
	return _mode == Mode.FORGING


func _select_equip(i: int) -> void:
	var item: Dictionary = _records("armory")[i]
	_branches = EQUIPMENT.forge_options(item.get("id",""))
	_show_mode(Mode.FORGING if not _branches.is_empty() else Mode.MOUNTING, i)


func _forge(id: String) -> void:
	if _combat_locked:
		return
	if _bound_unit_idx >= 0:
		if not _bound_blocked.has(id):
			bound_forge_requested.emit(_selected, id, _bound_unit_idx)
		return
	var idx: int = _selected
	_show_mode(Mode.IDLE)
	equip_forged.emit(idx, id)


func _unit_index(i: int) -> int:
	return int(_units[i].get("unit_index", _units[i].get("index", i)))


func _blocked(i: int) -> String:
	var unit: Dictionary = _units[i]
	var equipped: Array = unit.get("equips", [])
	if _mode == Mode.MOUNTING:
		var item: Dictionary = _records("armory")[_selected]
		if unit.get("no_equipment",false):
			return "不可挂载"
		# Match snapshots use the hull ID drone_nest for the Motherhive.
		var hive: bool = unit.get("id") in ["motherhive", "drone_nest"]
		if item.get("id") == "stasis_web" and not hive:
			return "仅无人机母巢可穿戴"
		if item.get("id") == "damage_split_link" and hive:
			return "请选择其他舰船"
		match item.get("restrict",""):
			"仅加达里", "仅三分":
				if unit.get("faction_cn",unit.get("faction","加达里")) != "加达里":
					return "仅限加达里"
			"仅1-3阶":
				if int(unit.get("tier",1)) > 3:
					return "仅限1-3阶"
			"仅远程":
				if unit.get("range",unit.get("range_cells",2)) <= 1:
					return "仅限远程"
		if equipped.size() >= int(unit.get("equip_cap", 3)):
			return "挂载位已满"
		for other: Dictionary in equipped:
			if item.get("unique", false) and other.get("id") == item.get("id"):
				return "已挂载同名唯一装备"
	elif _mode == Mode.TACTIC:
		var fx: Dictionary = _records("tactics")[_selected].get("effect", {})
		var faction: String = unit.get("faction_cn", unit.get("faction", ""))
		if fx.has("faction") and faction != "" and faction != fx.faction:
			return "仅限%s舰船" % fx.faction
		if fx.has("tiers") and unit.has("tier") and not unit.tier in fx.tiers:
			return "舰船品阶不符"
	return ""


func try_apply_armed_to_unit(unit_idx: int) -> bool:
	if _mode not in [Mode.TACTIC, Mode.MOUNTING] or unit_idx < 0 or not is_visible_in_tree():
		return false
	for i in _units.size():
		if _unit_index(i) != unit_idx or not _blocked(i).is_empty():
			continue
		var idx: int = _selected
		var tactic: bool = _mode == Mode.TACTIC
		_show_mode(Mode.IDLE)
		if tactic:
			tactic_activated.emit(idx, unit_idx)
		else:
			equip_mounted.emit(idx, unit_idx)
		return true
	return false


# Reconcile native hit targets by name so an unrelated round update doesn't
# interrupt a press, keyboard focus or an in-flight acquisition.
func _slot(key: String, rect: Rect2, caption: String, action: Callable = Callable(), tip: String = "",
		metal: Color = Color.TRANSPARENT, reticle: Vector2 = Vector2(-1, -1), compact: bool = false,
		grade: int = 1) -> void:
	_used[key] = true
	if not _hits.has(key):
		var button: Trigger = Trigger.new()
		button.name = key
		button.pressed.connect(_activate.bind(key))
		button.mouse_entered.connect(_enter.bind(key))
		button.mouse_exited.connect(_leave.bind(key))
		button.focus_entered.connect(_focused.bind(key))
		button.focus_exited.connect(_focused.bind(""))
		button.gui_input.connect(_motion.bind(key))
		_hits[key] = button
		mount(button, rect)
	var b: Trigger = _hits[key]
	b.position = rect.position
	b.size = rect.size
	b.disabled = not action.is_valid()
	b.focus_mode = Control.FOCUS_NONE if b.disabled else Control.FOCUS_ALL
	b.mouse_default_cursor_shape = CURSOR_ARROW if b.disabled else CURSOR_POINTING_HAND
	if (rect.size.x < 64.0 or rect.size.y < 44.0) and not b.has_node("TouchPad"):
		TOUCH.pad_hit(b, 6.0)
		var pad := b.get_node_or_null("TouchPad") as Control
		if pad and key.begins_with("armory"):
			# The pad forwards clicks, but a rack drag also needs the original press.
			pad.gui_input.connect(func(event: InputEvent) -> void:
				_motion(event.xformed_by(pad.get_transform()), key))
	b.accessibility_name = caption
	if not (key.begins_with("Offer") or key.begins_with("supports") \
			or key.begins_with("armory") or key.begins_with("Remove")):
		var hover_name := caption.get_slice("\n", 0).strip_edges()
		if not hover_name.is_empty():
			b.set_meta(&"hover_label", hover_name)
	var card_tip := key.begins_with("Offer") or key.begins_with("supports") \
			or key.begins_with("armory") or key.begins_with("Remove")
	b.tooltip_text = tip if card_tip else ""
	b.accessibility_description = "" if card_tip else tip
	_actions[key] = action
	if metal.a == 0.:
		return
	var mat: ShaderMaterial
	if not _plates.has(key):
		var glass: ColorRect = ColorRect.new()
		glass.name = key + "Plate"
		glass.mouse_filter = MOUSE_FILTER_IGNORE
		mat = ShaderMaterial.new()
		mat.shader = OPTICS
		mat.set_shader_parameter("pointer_uv", Vector2(.5, .5))
		glass.material = mat
		_plates[key] = glass
		_chassis.add_child(glass)
	var face: ColorRect = _plates[key]
	face.position = rect.position
	face.size = rect.size
	mat = face.material
	mat.set_shader_parameter("plate_size", rect.size)
	mat.set_shader_parameter("accent", metal)
	mat.set_shader_parameter("compact_strip", compact)
	mat.set_shader_parameter("rail_strip", compact)
	mat.set_shader_parameter("draft_offer", key.begins_with("Offer"))
	mat.set_shader_parameter("reticle_center", reticle)
	mat.set_shader_parameter("tier_grade", grade)
	mat.set_shader_parameter("glass_alpha", .055 if key.begins_with("Offer") else (.045 if compact else .018))
	_set_heat(key)


# Adjacent pads share the gap equally, without changing the drawn slot rects.
func _fit_touch_pads() -> void:
	var hits := _hits.values()
	for hit: Trigger in hits:
		var pad := hit.get_node_or_null("TouchPad") as Control
		if not pad:
			continue
		var rect := hit.get_rect()
		var padded := rect.grow(6.0)
		var start := padded.position
		var end := padded.end
		# Leave the fleet entry above the support row (ends at y=114) clear.
		if String(hit.name).begins_with("supports"):
			start.y = maxf(start.y, 114.0)
		for other: Trigger in hits:
			if other == hit:
				continue
			var neighbor := other.get_rect()
			if not padded.intersects(neighbor.grow(6.0)):
				continue
			if rect.end.x <= neighbor.position.x:
				end.x = minf(end.x, (rect.end.x + neighbor.position.x) * .5)
			elif neighbor.end.x <= rect.position.x:
				start.x = maxf(start.x, (rect.position.x + neighbor.end.x) * .5)
			elif rect.end.y <= neighbor.position.y:
				end.y = minf(end.y, (rect.end.y + neighbor.position.y) * .5)
			elif neighbor.end.y <= rect.position.y:
				start.y = maxf(start.y, (rect.position.y + neighbor.end.y) * .5)
		pad.position = start - rect.position
		pad.size = end - start


func _activate(key: String) -> void:
	if _step < 3 and (key.begins_with("Offer") or key.begins_with("ConfirmSupport") or key == "Refresh"):
		return
	if key.begins_with("armory") and _suppress_click:
		return
	if _combat_locked or not _actions.has(key) or not _actions[key].is_valid():
		return
	if key.begins_with("ConfirmSupport"):
		var ci := key.trim_prefix("ConfirmSupport").to_int()
		if ci < 0 or ci >= _offers.size():
			return
	if _step < 4 and key.begins_with("Branch"):
		return
	_actions[key].call()


func _lit(key: String) -> bool:
	if key.begins_with("Offer") and _mobile_draft():
		return (key == "Offer%d" % _draft_selected) if _draft_selected >= 0 else (key == _hot or key == _focus)
	if key.begins_with("Offer") and _hot.begins_with("Offer"):
		return key == _hot
	return key == _hot or key == _focus or (
			_mode == Mode.TACTIC and key == "tactics%d" % _selected) or (
			_mode in [Mode.FORGING, Mode.MOUNTING] and key == "armory%d" % _selected)


func _set_heat(key: String) -> void:
	if _plates.has(key):
		_plates[key].material.set_shader_parameter("hover", float(_lit(key)))
	queue_redraw()


func _enter(key: String) -> void:
	_hot = key
	if _focus.begins_with("Offer") and _focus != key:
		_set_heat(_focus)
	_set_heat(key)


func _leave(key: String) -> void:
	if _hot == key:
		_hot = ""
		if _focus.begins_with("Offer") and _focus != key:
			_set_heat(_focus)
	_set_heat(key)


func _focused(key: String) -> void:
	var prev: String = _focus
	_focus = key
	_set_heat(prev)
	_set_heat(key)


func _motion(event: InputEvent, key: String) -> void:
	if key.begins_with("armory") and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_rack_idx = key.trim_prefix("armory").to_int()
		_rack_origin = _hits[key].get_global_transform_with_canvas() * event.position
		_rack_dragging = false
		_suppress_click = false
		_proxy.texture = _hits[key].hardware.texture
		armory_pressed.emit(_rack_idx)
	if event is InputEventMouseMotion and _plates.has(key):
		var plate: ColorRect = _plates[key]
		plate.material.set_shader_parameter("pointer_uv", event.position / plate.size)


func _rect(key: String) -> Rect2:
	return _hits[key].get_rect()


func _turn(key: String, pages: int) -> void:
	_pages[key] = (_pages[key] + 1) % pages
	if key in ["tactics", "armory"]:
		_show_mode(Mode.IDLE)
	else:
		_layout()


func _page_indices(key: String, count: int, limit: int, x: float, y: float) -> Array:
	var pages: int = maxi(1, ceili(float(count) / limit))
	_pages[key] = mini(_pages[key], pages - 1)
	var first: int = _pages[key] * limit
	if pages > 1:
		_slot("Page" + key, Rect2(x,y,65,26), "下一页", _turn.bind(key, pages))
	return range(first, mini(count, first + limit))


func _layout_inventory() -> void:
	var supports := _records("supports")
	for i: int in _page_indices("supports", supports.size(), SLOTS.supports, RAIL.end.x - 65., RAIL.position.y + 40.):
		var c: Dictionary = supports[i]
		var id := "supports%d" % i
		var at := RAIL.position + Vector2(4 + (i % SLOTS.supports) * 54, 0)
		_slot(id, Rect2(at, Vector2(48, 38)), c.name, Callable(), _support_tip(c))
		var button: Trigger = _hits[id]
		button.mouse_behavior_recursive = MOUSE_BEHAVIOR_ENABLED if _combat_locked else MOUSE_BEHAVIOR_INHERITED
		var uid: String = c.get("id", c.name)
		if button.get_meta("card_id", "") != uid:
			button.set_meta("card_id", uid)
			_arrivals[id] = 0.
	if not _combat_locked:
		var items := _records("armory")
		for i: int in _page_indices("armory", items.size(), SLOTS.armory, ARMORY_BAY.end.x-65, ARMORY_BAY.position.y + 11.):
			var item: Dictionary = items[i]
			var key := "armory%d" % i
			var rect := Rect2(ARMORY_BAY.position + Vector2(54 * (i % SLOTS.armory), 0), Vector2(48, 48))
			_slot(key, rect, item.name, armory_clicked.emit.bind(i), item.name + "\n" + str(item.get("desc","")))
			_hits[key].set_hardware(HARDWARE.equip_texture(item), Vector2(4, 4), 40)
	if _royalty() > 0:
		_slot("Royalty", Rect2(32, 187, 264, 40), "艾玛皇权", Callable(), str(_royalty()))


func _layout() -> void:
	_used.clear()
	if not _expanded():
		_layout_inventory()
	var sequence: String = ""
	if _offers.size() == 3:
		if _expanded():
			sequence = "draft"
			var models := HARDWARE.draft_textures(_offers)
			_slot("Refresh", Rect2(THEATER.end.x - 250, THEATER.position.y, 148, 31), "本局刷新",
					support_refreshed.emit if _draft.get("refresh_left", 1) > 0 else Callable())
			_slot("Minimize", Rect2(THEATER.end.x - 94, THEATER.position.y, 80, 31), "暂收", _toggle_draft)
			for i in 3:
				var card: Dictionary = _offers[i]
				var exact: String = card.name + "\n" + card.desc if _offer_text(card) != card.desc else ""
				var at := THEATER.position + Vector2(14 + 332 * i, 38)
				var offer_action: Callable = _select_support_offer.bind(i) if _mobile_draft() else support_picked.emit.bind(i)
				_slot("Offer%d" % i, Rect2(at, Vector2(292, 368)), card.name + "  " + card.desc,
						offer_action, exact, TRIM[_grade(card)], Vector2(152, 82), false, _grade(card))
				_hits["Offer%d" % i].set_hardware(models[i], Vector2(98, 28), 108)
				if _mobile_draft() and _draft_selected == i:
					_hits["Offer%d" % i].accessibility_description = "已选中；点下方确定选择结算"
			if _mobile_draft():
				# 手机端：三张卡各自下方都放一枚「确定选择」，直接确认对应那张卡；
				# 点卡本身只高亮不结算，避免手指一碰就误选。
				for ci in 3:
					var confirm_rect := Rect2(THEATER.position.x + 14.0 + 332.0 * ci,
							THEATER.end.y + 16.0, 292.0, 80.0)
					_slot("ConfirmSupport%d" % ci, confirm_rect, "确定选择",
							_confirm_support_offer.bind(ci), "确定选择：%s" % str(_offers[ci].get("name", "")))
					_hits["ConfirmSupport%d" % ci].accessibility_description = "确定选择第 %d 张支援牌：%s" % [ci + 1, str(_offers[ci].get("name", ""))]
		else:
			_slot("Restore", PILL, "展开支援牌", Callable() if _combat_locked else _toggle_draft,
					"展开支援牌\n查看三张支援牌。" if _shop_up() else "")
	if _mode != Mode.IDLE:
		var popup: Rect2 = _popup()
		_slot("Cancel", Rect2(popup.end.x-45, popup.position.y+3, 32, 28), "取消", _show_mode.bind(Mode.IDLE))
		if _mode == Mode.FORGING:
			sequence = "forge%d" % _selected
			_layout_forge(popup)
		else:
			_layout_fleet(popup)
	for key: String in _hits.keys():
		if not _used.has(key):
			var old: Trigger = _hits[key]
			old.hide()
			remove_child(old)
			old.queue_free()
			_hits.erase(key)
			_actions.erase(key)
			_arrivals.erase(key)
			if _plates.has(key):
				_plates[key].hide()
				_plates[key].queue_free()
				_plates.erase(key)
			if _focus == key:
				_focus = ""
			if _hot == key:
				_hot = ""
	if TOUCH.enabled():
		_fit_touch_pads()
	# Only draft buttons remain above the full-screen guard while choosing.
	z_index = 16 if sequence == "draft" else (4 if _mode == Mode.FORGING else 0)
	_guard.visible = sequence == "draft" or _mode != Mode.IDLE
	if sequence == "draft":
		_fit_draft_guard()
	elif _mode != Mode.IDLE:
		var area := _popup()
		_guard.position = area.position
		_guard.size = area.size
	if _sequence != sequence:
		_sequence = sequence
		_elapsed = .25 if _bound_unit_idx >= 0 else 0.
		_step = -1
		_advance(0.)
		if sequence == "draft":
			cancel_rack_drag()
			if is_inside_tree():
				move_to_front()
				_hits["Offer0"].grab_focus()
			support_draft_opened.emit(_draft.get("quality", _grade(_offers[0])))
		elif _mode == Mode.FORGING:
			forging_opened.emit()
	for key: String in _hits:
		_reveal_hardware(key)
	_chassis.queue_redraw()
	queue_redraw()


func _layout_forge(popup: Rect2) -> void:
	var compact: bool = _shop_up()
	var base: Dictionary = _records("armory")[_selected]
	var strip := Rect2(popup.position + Vector2(12, 0 if compact else 8), Vector2(378, 46 if compact else 58))
	if _bound_unit_idx < 0:
		_slot("Mount", strip, "直接挂载 " + base.name, _show_mode.bind(Mode.MOUNTING, _selected))
		_hits.Mount.set_hardware(HARDWARE.equip_texture(base), Vector2(0, 0 if compact else 6), 46)
	var tile_size := Vector2(204, 110 if compact else 144)
	var origin := popup.position + Vector2(12, 50 if compact else 78)
	var pitch := Vector2(216, 116 if compact else 156)
	var aim := Vector2(106, 35 if compact else 44)
	for i in mini(4, _branches.size()):
		var card: Dictionary = _branches[i]
		var at := origin + Vector2(i % 2, floori(i / 2.)) * pitch
		var key: String = "Branch%d" % i
		var blocked := _bound_blocked.has(card.id)
		var caption := "锻造 " + str(card.name) + "  " + str(card.desc)
		if _bound_unit_idx >= 0:
			caption += " · " + _bound_name
		_slot(key, Rect2(at, tile_size), caption, Callable() if blocked else _forge.bind(str(card.id)),
				str(_bound_blocked.get(card.id, "")), TRIM[_grade(card)], aim, false, _grade(card))
		_hits[key].modulate = Color(.46, .51, .55, .63) if blocked else Color.WHITE
		_hits[key].set_hardware(HARDWARE.equip_texture(card), aim - Vector2(32, 32), 64)


func _branch_body() -> Rect2:
	return _COMPACT_BODY if _shop_up() else _BRANCH_BODY


func _preview_index() -> int:
	for key: String in [_hot, _focus]:
		if key.begins_with("Branch") and _hits.has(key):
			return key.trim_prefix("Branch").to_int()
	return -1


func _fleet_row(popup: Rect2, i: int) -> Rect2:
	var compact: bool = _shop_up()
	var y: float = popup.position.y + 42 + (i % (4 if compact else 7)) * (54 if compact else 56)
	return Rect2(popup.position.x + 12, y, popup.size.x - 24, 50)


static func _fitting_slot(row: Rect2, j: int) -> Rect2:
	# Reserve the action's footprint so the three icon columns never move on hover.
	return Rect2(row.end.x - (3-j)*88, row.position.y+2, 88, 46)


func _layout_fleet(popup: Rect2) -> void:
	var limit: int = 4 if _shop_up() else 7
	var indices: Array = _page_indices("fleet", _units.size(), limit, popup.end.x-120, popup.position.y+4)
	for i: int in indices:
		var u: Dictionary = _units[i]
		var row: Rect2 = _fleet_row(popup, i)
		if _mode != Mode.FITTINGS:
			var reason: String = _blocked(i)
			var ship_name := str(u.get("t2_name", "")) if u.get("t2", false) else ""
			if ship_name.is_empty():
				ship_name = str(u.name)
			_slot("Unit%d" % i, row, ship_name,
					try_apply_armed_to_unit.bind(_unit_index(i)) if reason.is_empty() else Callable(),
					ship_name if reason.is_empty() else ship_name + "\n" + reason)
			continue
		var gear: Array = u.get("equips", [])
		for j in mini(gear.size(), 3):
			var part: Dictionary = gear[j]
			var locked: bool = part.get("no_remove", part.get("noRemove", false))
			var action: Callable = Callable() if locked else unit_equip_removed.emit.bind(_unit_index(i), j)
			var key: String = "Remove%d_%d" % [i, j]
			var label: String = "禁拆" if locked else "拆解"
			_slot(key, _fitting_slot(row, j), label + " " + part.name, action,
					part.name + "\n" + part.get("desc", ""))
			_hits[key].set_hardware(HARDWARE.equip_texture(part), _FITTING_ART.position, int(_FITTING_ART.size.x))


func _reveal_hardware(key: String) -> void:
	var button: Trigger = _hits[key]
	var arriving: bool = _arrivals.has(key)
	var step: int = _latch(_arrivals[key]) if arriving else 4
	# Inventory arrivals and modal reveals run on independent 30 Hz clocks.
	if _plates.has(key):
		var modal := key.begins_with("Offer") or key.begins_with("Branch")
		_plates[key].material.set_shader_parameter("boot_phase", boot_phase if modal else _phase_for(step))
	if button.hardware == null:
		return
	var ready_to_show: bool = step >= 2
	if key.begins_with("Offer"):
		ready_to_show = _step >= 1
	elif key == "Mount" or key.begins_with("Branch"):
		ready_to_show = _step >= 3
	if button.hardware.visible != ready_to_show:
		button.hardware.visible = ready_to_show
		button.queue_redraw()


# F0–1 stamp, F2–4 frozen for exactly 50 ms, then latch every two frames.
static func _latch(seconds: float) -> int:
	var frame: int = floori(seconds * 60. + .0001)
	if frame < 5:
		return -3 if frame < 2 else -2
	return mini(4, floori((frame - 5) / 2.0))


static func _phase_for(step: int) -> float:
	return (.08 if step == -3 else .22) if step < 0 else .32 + .17 * step


func confirm_support(tactics_before: int) -> void:
	_draft_selected = -1
	_sign_age = 0.
	_first_reward = tactics_before
	var count := _records("tactics").size()
	if count > tactics_before:
		# Vouchers live in the tactical rack. Show their actual page even when
		# a previously full rack would have left them off screen.
		_pages.tactics = floori(float(count - 1) / SLOTS.tactics)
		_layout()
	queue_redraw()


func _fit_draft_guard() -> void:
	var bounds := sky_bounds() if is_inside_tree() else Rect2(Vector2.ZERO, BASE)
	if _guard.get_rect() != bounds:
		_guard.position = bounds.position
		_guard.size = bounds.size
		_chassis.queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _expanded():
		_fit_draft_guard()
	if _sign_age < 1.:
		_sign_age = minf(1., _sign_age + delta / .68)
		queue_redraw()
	if _step < 4:
		_advance(delta)
	# Each arriving rail item keeps its own clock across unrelated state changes.
	if _arrivals.is_empty():
		return
	for key: String in _arrivals.keys():
		var before: int = _latch(_arrivals[key])
		_arrivals[key] += delta
		var after: int = _latch(_arrivals[key])
		if after != before:
			_reveal_hardware(key)
			if after == 4:
				_arrivals.erase(key)
			queue_redraw()


func _advance(delta: float) -> void:
	_elapsed += delta
	var step: int = 4 if _sequence.is_empty() else _latch(_elapsed)
	if step == _step:
		return
	_step = step
	boot_phase = _phase_for(step)
	for key: String in _plates:
		if key.begins_with("Offer") or key.begins_with("Branch"):
			_reveal_hardware(key)
	if _hits.has("Mount"):
		_reveal_hardware("Mount")
	queue_redraw()


# Keep signed decimals, ranges and their unit together, and avoid stranded
# punctuation at the left edge. Use actual glyph advances at the active scale.
# One measured token survives both the initial wrap and the short-tail rebalance.
# Preserve the original spaces and the separately coloured numeric run.
const _AMOUNT := r"[+\-]?\d+(?:[.×*~/\-]\d+)*"
const _TARGET := r"的?(?:对[甲盾]伤害|伤害加成|伤害减免|攻击速度|攻速|要害率|最大生命值?|生命值?上限|生命值|舰船|支援牌|核心牌?|技能|[\p{Han}]{2,4}?(?=[和及与且时后，。；：、]|$)|[\p{Han}]{2,4})"
static var _tokens: RegEx
static var _number: RegEx = RegEx.create_from_string("^" + _AMOUNT + r"(?:\h*%)?")
static var _counter_amount := RegEx.create_from_string("×?" + _AMOUNT + "%?")


static func _token_regex() -> RegEx:
	if _tokens == null:
		_tokens = RegEx.create_from_string(
				_AMOUNT + r"(?:\h*[点%级格秒次艘张](?:\h*" + _TARGET + r")?|\h*(?:能量|[阶层个件]))?|【[^】]+】|"
				+ "对甲伤害|对盾伤害|生命值|生命恢复|恢复|无敌|不可选中|每次普攻|你每有|这些|上阵|"
				+ "舰船|普攻|攻速|获得|能量|等级|上限|伤害|装甲|护盾|攻击|装备|提升|所有|每次|当你|场上|"
				+ "对甲|对盾|每有|穿戴者|基础|临时|回合|额外|周围|近战|远程|至少|"
				+ EMPHASIS.terms_source() + "|[A-Za-z]+|.")
	return _tokens


func _title(x: float, cy: float, width: float, value: String, px: int, ink: Color,
		align: HorizontalAlignment = LEFT) -> void:
	var face := _title_font
	var fs: int = mini(px+2,FONT.s(px))
	while fs > 10 and face.get_string_size(value,LEFT,-1,fs).x > width:
		fs -= 1
	var pos: Vector2 = Vector2(x,roundf(cy+(face.get_ascent(fs)-face.get_descent(fs))*.5))
	draw_string_outline(face,pos+Vector2.DOWN,value,align,width,fs,1,ETCH_INK)
	draw_string(face,pos,value,align,width,fs,ink)


func _wrap(value: String, width: float, fs: int) -> Array:
	# Each token stores a numeric run, keyword flag, regular run, and total advance.
	var tokens: Array[Dictionary] = []
	var total: float = 0.
	for m: RegExMatch in _token_regex().search_all(value):
		var s: String = m.get_string()
		var num: RegExMatch = _number.search(s)
		var digits: String = num.get_string() if num else ""
		var text: String = s.substr(digits.length())
		var keyword: bool = digits.is_empty() and EMPHASIS.is_emphasis(s)
		var advance: float = _figures.get_string_size(digits,LEFT,-1,fs).x + 4. if num else 0.
		var font: Font = _figures if keyword else REGULAR
		var span: float = advance + font.get_string_size(text,LEFT,-1,fs).x
		total += span
		if s in ["。","，","；","：","）","、","！"] and not tokens.is_empty():
			tokens.back().text += s
			tokens.back().span += span
		else:
			tokens.append({"digits":digits,"text":text,"advance":advance,"span":span,"kw":keyword})
	var rows: Array = []
	var row: Dictionary = {"parts":[],"width":0.}
	for part: Dictionary in tokens:
		if row.width + part.span > width and not row.parts.is_empty():
			rows.append(row)
			row = {"parts":[],"width":0.}
		row.parts.append(part)
		row.width += part.span
	if not row.parts.is_empty():
		rows.append(row)
	# Redistribute short tails without changing the line count or the text.
	for i in range(rows.size()-1,0,-1):
		var prev: Dictionary = rows[i-1]
		var curr: Dictionary = rows[i]
		while prev.parts.size() > 1:
			var token: Dictionary = prev.parts.back()
			if token.text.right(1) in ["。", "，", "；", "："]:
				break
			if curr.width + token.span > width or prev.width - token.span < total/rows.size() - fs*.6:
				break
			if curr.width + token.span > prev.width:
				break
			curr.parts.push_front(prev.parts.pop_back())
			curr.width += token.span
			prev.width -= token.span
	return rows


func _composition(value: String, extent: Vector2, px: int, max_lines: int = 0) -> Dictionary:
	var fs: int = mini(px+2, FONT.s(px))
	var key: Array = [value, extent, fs, max_lines]
	if not _typeset.has(key):
		var rows: Array = _wrap(value, extent.x, fs)
		while fs > 10 and (rows.size() * (fs+4) > extent.y or (max_lines > 0 and rows.size() > max_lines)):
			fs -= 1
			rows = _wrap(value, extent.x, fs)
		_typeset[key] = {"rows":rows, "size":fs}
	return _typeset[key]


func _copy(r: Rect2, value: String, px: int, tint: Color, centered: bool = false,
		max_lines: int = 0) -> void:
	var layout: Dictionary = _composition(value, r.size, px, max_lines)
	var fs: int = layout.size
	var rows: Array = layout.rows
	var pitch: float = minf(fs + (12. if max_lines == 3 else 7.), floorf(r.size.y / maxi(1, rows.size())))
	# Every offer starts on the same baseline, including one-line effects
	# and the smaller type used for the longest three-line descriptions.
	var draft := max_lines == 3
	var y: float = r.position.y + 20. if draft else r.get_center().y - (rows.size()-1)*pitch*.5
	for row: Dictionary in rows:
		var x: float = r.position.x
		if centered:
			x += (r.size.x - row.width) * .5
		var base: float = roundf(y + 6.) if draft else roundf(y + (REGULAR.get_ascent(fs)-REGULAR.get_descent(fs)) * .5)
		var p: Vector2 = Vector2(roundf(x),base)
		for part: Dictionary in row.parts:
			if not part.digits.is_empty():
				if max_lines == 3:
					draw_string_outline(_figures, p + Vector2(2, 1), part.digits, LEFT, -1, fs, 1, ETCH_INK)
				draw_string(_figures,p+Vector2(2,0),part.digits,LEFT,-1,fs,tint)
			if not part.text.is_empty():
				var keyword: bool = bool(part.get("kw", false))
				var font: Font = _figures if keyword else REGULAR
				var ink: Color = EFFECT_INK if keyword else INK
				if max_lines == 3 or keyword:
					draw_string_outline(font, p + Vector2(part.advance, 1), part.text, LEFT, -1, fs,
							1, ETCH_INK if max_lines == 3 else Color(ETCH_INK, .7))
				draw_string(font,p+Vector2(part.advance,0),part.text,LEFT,-1,fs,ink)
			p.x += part.span
		y += pitch


# The only closed outlines outside the shader are the small, diagonally cut latches.
func _blade(r: Rect2, metal: Color, hot: bool, cut: float = 8.) -> void:
	var x := r.position.x + .5
	var y := r.position.y + .5
	var end_x := r.end.x - .5
	var end_y := r.end.y - .5
	var path := PackedVector2Array([Vector2(x, y), Vector2(end_x-cut, y), Vector2(end_x, y+cut),
			Vector2(end_x, end_y), Vector2(x+cut, end_y), Vector2(x, end_y-cut)])
	draw_colored_polygon(path, Color(metal, .19 if hot else .065))
	path.append(path[0])
	draw_polyline(path, Color(metal, .86 if hot else .36), 1., true)
	draw_line(Vector2(x+.5, y), Vector2(x+.5, end_y-cut), metal, 2.)


static func _wash(canvas: CanvasItem, r: Rect2, ink: Color) -> void:
	var clear := Color(ink, 0.)
	canvas.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end,
			Vector2(r.position.x, r.end.y)]), PackedColorArray([ink, clear, clear, ink]))


func _draw_chassis() -> void:
	# The edges of the veil feather out past the controls without capturing input.
	if _mode != Mode.IDLE:
		var top := 418. if _shop_up() else 108.
		var space := Rect2(0., top, BASE.x, 754. - top)
		_chassis.draw_texture_rect(_veil, _popup().grow(48.).intersection(space), false)
	elif _expanded():
		_chassis.draw_rect(_guard.get_rect(), Color("060a10", .90))
		_chassis.draw_texture_rect(_veil, THEATER.grow_individual(116, 60, 116, 156 if _mobile_draft() else 80),
				false, Color(Color.WHITE, .97))


func _draw() -> void:
	if _expanded():
		_draw_draft()
		return
	if not _records("supports").is_empty():
		_draw_bays()
	if _royalty() > 0:
		_draw_royalty()
	if not _combat_locked and not _records("armory").is_empty():
		_draw_armory()
	if _hits.has("Restore"):
		_blade(PILL, STEEL if _combat_locked else ICE_STEEL, _lit("Restore") and not _combat_locked)
		var ink := STEEL if _combat_locked else (ICE_WHITE if _lit("Restore") else INK)
		SC_ICONS.draw_t2(self, Rect2(PILL.position + Vector2(40, 4), Vector2(28, 28)), &"support", ink)
		txt(PILL.position.x + 76, PILL.get_center().y, 46, "×%d" % _offers.size(), 14, ink, true)
		SC_ICONS.draw_t3(self, Rect2(PILL.position + Vector2(126, 8), Vector2(20, 20)), &"arrow_up", ink)
	if _mode != Mode.IDLE:
		_draw_popup()
	if _hot.begins_with("armory") or _hot.begins_with("supports"):
		_draw_tip(_support_tip_rect())
	elif _hot.begins_with("Remove"):
		_draw_tip(_fitting_tip_rect())


func _draw_armory() -> void:
	var items := _records("armory")
	_draw_pager("armory")
	var first: int = _pages.armory * SLOTS.armory
	for i in range(first, mini(items.size(), first + SLOTS.armory)):
		var key := "armory%d" % i
		var rect := _rect(key)
		var item: Dictionary = items[i]
		var tone: Color = TRIM[_grade(item)]
		draw_rect(rect, Color(GLASS_DARK, .78))
		draw_rect(rect, ICE_WHITE if _lit(key) else tone, false, 1.)
		if item.get("no_remove", item.get("noRemove", false)):
			SC_ICONS.draw_t2(self, Rect2(rect.end - Vector2(14, 14), Vector2(16, 16)), &"lock", TRIM[3])


func _draw_pager(key: String) -> void:
	var id := "Page" + key
	if not _hits.has(id):
		return
	var r := _rect(id)
	var ink := ICE_WHITE if _lit(id) else ICE_STEEL
	if key == "armory" or key == "supports":
		SC_ICONS.draw_t3(self, Rect2(r.get_center() - Vector2(10, 10), Vector2(20, 20)), &"arrow_down", ink)
		return
	var limit: int = (4 if _shop_up() else 7) if key == "fleet" else SLOTS[key]
	var count: int = _units.size() if key == "fleet" else _records(key).size()
	var label := "%d/%d" % [_pages[key]+1, ceili(float(count) / limit)]
	_title(r.position.x, r.get_center().y, r.size.x - 20, label, 12, ink, RIGHT)
	SC_ICONS.draw_t3(self, Rect2(r.end.x - 16, r.get_center().y - 8, 16, 16), &"arrow_down", ink)


func _draw_bays() -> void:
	var key := "supports"
	var list: Array = _records(key)
	_draw_pager(key)
	var first: int = _pages[key] * SLOTS[key]
	for i in range(first, mini(list.size(), first + SLOTS[key])):
		var id := key + str(i)
		if _arrivals.has(id) and _latch(_arrivals[id]) < 2:
			continue
		var card: Dictionary = list[i]
		var r := _rect(id)
		var hot := _lit(id)
		var q := _grade(card)
		draw_rect(r, Color(GLASS_DARK, .74))
		if _sign_age < 1. and i == list.size() - 1:
			var pulse := sin(PI * _sign_age)
			_wash(self, r, Color(ICE_STEEL, .30 * pulse))
			var width := r.size.x * smoothstep(.08, .66, _sign_age)
			draw_rect(Rect2(r.position.x, r.end.y - 1., width, 1.), Color(ICE_WHITE, pulse))
		var metal: Color = TRIM[q]
		_wash(self, r, Color(metal, .14 if hot else .06))
		draw_rect(Rect2(r.position + Vector2(0, 3), Vector2(2, r.size.y - 6)), metal)
		var model := HARDWARE.display_texture(HARDWARE.support_texture(card))
		draw_texture_rect(model, Rect2(r.get_center() - Vector2(13, 13), Vector2(26, 26)), false,
				Color.WHITE if hot else Color(ICE_WHITE, .86))


func _draw_royalty() -> void:
	var level := _royalty()
	SC_ICONS.draw_t3(self, Rect2(34, 190, 20, 20), &"level", TRIM[3])
	txt(64, 200, 94, str(level), 13, ICE_WHITE, true)
	var filled: int = (level-1) % 30 + 1 if level > 0 else 0
	for i in 30:
		var x := roundf(32. + i * 266. / 30.)
		var end_x := roundf(32. + (i+1) * 266. / 30.)
		draw_rect(Rect2(x, 218, end_x-x-2, 3), ICE_STEEL if i < filled else HAIRLINE)


# The full telemetry string stays available to the button. Its drawn footer
# only admits numeric runs, even for labels supplied by custom snapshots.
static func _counter_lines(tip: String) -> PackedStringArray:
	return tip.get_slice("\n", 2).split(" · ", false)


func _draw_counter(x: float, cy: float, width: float, metric: String) -> void:
	var value := _counter_amount.search(metric)
	var medium := Rect2(x, cy - 12, 24, 24)
	var small := Rect2(x + 2, cy - 10, 20, 20)
	if "回合" in metric:
		SC_ICONS.draw_t2(self, medium, &"round", ICE_STEEL)
	elif "能量" in metric or "利息" in metric or "折扣" in metric:
		SC_ICONS.draw_t2(self, medium, &"coin", TRIM[3])
	elif "获胜" in metric or "连胜" in metric:
		SC_ICONS.draw_t2(self, medium, &"victory", ICE_STEEL)
	elif "失利" in metric or "败场" in metric:
		SC_ICONS.draw_t2(self, medium, &"defeat", RED)
	elif "平局" in metric:
		SC_ICONS.draw_t2(self, medium, &"draw", ICE_STEEL)
	elif "舰队" in metric or "舰船" in metric or "艘" in metric or "同势力" in metric:
		SC_ICONS.draw_t2(self, medium, &"fleet", ICE_STEEL)
	elif "张" in metric or "战术" in metric:
		SC_ICONS.draw_t2(self, medium, &"hand", ICE_STEEL)
	else:
		var icon_id := &"dot" if value else &"ready_pip"
		if "护盾" in metric: icon_id = &"shield"
		elif "装备" in metric: icon_id = &"equip_slot"
		elif "攻速" in metric: icon_id = &"atk_speed"
		elif "电容" in metric: icon_id = &"capacitor"
		elif "伤害" in metric or "双攻" in metric: icon_id = &"damage"
		elif "临时" in metric: icon_id = &"temp_level"
		elif "级" in metric or "皇权" in metric: icon_id = &"level"
		elif "刷新" in metric: icon_id = &"refresh_pip"
		elif "领取" in metric or "完成" in metric: icon_id = &"check"
		elif "选择" in metric: icon_id = &"target"
		elif "减伤" in metric: icon_id = &"resist"
		elif "生命" in metric or "复生" in metric: icon_id = &"alive"
		SC_ICONS.draw_t3(self, small, icon_id, ICE_STEEL)
	if value:
		_title(x + 28, cy, width - 28, value.get_string(), 13, ICE_WHITE)


func _tip_height(width: float) -> float:
	var tip: String = _hits[_hot].tooltip_text
	var desc: String = tip.get_slice("\n", 1)
	var layout: Dictionary = _composition(desc, Vector2(width-28, 560), 14)
	var footer: float = 26. * _counter_lines(tip).size()
	return 50. + maxi(1, layout.rows.size()) * (layout.size+7) + footer


func _support_tip_rect() -> Rect2:
	if _hot.begins_with("armory") and _hits.has(_hot) and not _rack_dragging:
		return Rect2(340, 442, 334, _tip_height(334.))
	if not _hot.begins_with("supports") or not _hits.has(_hot):
		return Rect2()
	var width: float = 334.
	var h: float = _tip_height(width)
	var y: float = 160.
	if _shop_up() and _mode == Mode.IDLE:
		y = 430.
	elif _mode != Mode.IDLE:
		var top: float = 424. if _shop_up() else _popup().position.y
		if h > top - 126.:
			width = 670.
			h = _tip_height(width)
		y = minf(y, top-h-8.)
	return Rect2(340, y, width, h)


func _fitting_tip_rect() -> Rect2:
	if not _hot.begins_with("Remove") or not _hits.has(_hot):
		return Rect2()
	var h: float = _tip_height(334.)
	var y: float = clampf(_rect(_hot).position.y, _popup().position.y, _popup().end.y-h)
	return Rect2(_popup().end.x+40, y, 334, h)


func _draw_tip(r: Rect2) -> void:
	if not r.has_area():
		return
	var tip: String = _hits[_hot].tooltip_text
	draw_texture_rect(_veil, r.grow(28.), false)
	draw_rect(Rect2(r.position, Vector2(2, r.size.y)), ICE_STEEL)
	_title(r.position.x+14, r.position.y+18, r.size.x-28, tip.get_slice("\n", 0), 15, ICE_WHITE)
	draw_rect(Rect2(r.position+Vector2(14, 36), Vector2(r.size.x-28, 1)), HAIRLINE)
	var body: Rect2 = Rect2(r.position+Vector2(14, 41), r.size-Vector2(28, 50))
	var counters := _counter_lines(tip)
	if not counters.is_empty():
		body.size.y -= 26. * counters.size()
		draw_rect(Rect2(body.position.x, body.end.y+5, body.size.x, 1), HAIRLINE)
		for i in counters.size():
			_draw_counter(body.position.x, body.end.y+19+i*26, body.size.x, counters[i])
	_copy(body, tip.get_slice("\n", 1), 14, ICE_STEEL)


func _down_button(key: String) -> void:
	var r := _rect(key)
	var hot := _lit(key)
	_blade(r, ICE_STEEL, hot)
	SC_ICONS.draw_t3(self, Rect2(r.get_center() - Vector2(10, 10), Vector2(20, 20)),
			&"arrow_down", ICE_WHITE if hot else INK)


func _draw_draft() -> void:
	var cy := THEATER.position.y + 15.
	SC_ICONS.draw_t2(self, Rect2(THEATER.position.x + 14, cy - 14, 28, 28), &"support", ICE_WHITE)
	var queued: int = _draft.get("queued_count", 1)
	if queued > 1:
		txt(THEATER.position.x + 52, cy, 56, "×%d" % queued, 14, ICE_STEEL, true)
	var start_x := THEATER.position.x + (114 if queued > 1 else 56)
	draw_texture_rect(_ruler, Rect2(start_x, cy, _rect("Refresh").position.x - 18. - start_x, 1), false, HAIRLINE_MID)
	var left: int = _draft.get("refresh_left", 1)
	var refresh := _rect("Refresh")
	var hot := _lit("Refresh") and left > 0
	var ink := STEEL if left <= 0 else (ICE_WHITE if hot else INK)
	_blade(refresh, ICE_STEEL if left > 0 else STEEL, hot)
	SC_ICONS.draw_t2(self, Rect2(refresh.position.x + 34, cy - 13, 26, 26), &"reroll", ink)
	txt(refresh.position.x + 70, cy, 60, "%d/1" % left, 14, ink, true)
	_down_button("Minimize")
	for i in 3:
		var key := "Offer%d" % i
		draw_set_transform(_rect(key).position)
		_draw_offer(_offers[i], _lit(key))
		draw_set_transform(Vector2.ZERO)
	if _mobile_draft():
		# 手机端：每张卡下方各一枚确认按钮；选中态或悬停时高亮该卡对应的按钮。
		for ci in 3:
			var ck := "ConfirmSupport%d" % ci
			if not _hits.has(ck):
				continue
			var cr := _rect(ck)
			var sel: bool = _draft_selected == ci
			var hotc: bool = sel or _lit(ck)
			_blade(cr, ICE_STEEL, hotc)
			if sel or hotc:
				draw_rect(Rect2(cr.position + Vector2(3., 3.), cr.size - Vector2(6., 6.)),
						Color(ICE_STEEL, .30 if hotc else .18))
			_title(cr.position.x, cr.position.y + cr.size.y * .5, cr.size.x, "确定选择", 22,
					ICE_WHITE if (sel or hotc) else INK, CENTER)
			SC_ICONS.draw_t3(self, Rect2(cr.position.x + 20., cr.position.y + cr.size.y * .5 - 12., 24., 24.),
					&"check", ICE_WHITE if (sel or hotc) else INK)


static func _offer_body(_card: Dictionary) -> Rect2:
	return _OFFER_BODY


enum Telemetry { YIELD, CADENCE, FORMATION, PHASE }
static var _yield_terms := RegEx.create_from_string("存款|利息|能量|刷新|经济|折扣|income|interest|economy")
static var _phase_terms := RegEx.create_from_string("护盾|装甲|共振|谐波|电子|防御|减伤|伤害减免|治疗|shield|armor")
static var _fire_terms := RegEx.create_from_string("射击|攻速|攻击速度|伤害|炮|激光|导弹|普攻|双攻|武器|basic_attack")
static var _fleet_terms := RegEx.create_from_string("群星|舰船|全体|友军|升级|等级|编队|援军|成长|fleet|level")


static func _telemetry(card: Dictionary) -> Telemetry:
	# A named system takes precedence over incidental targets in the effect.
	var identity := str(card.get("name", "")) + str(card.get("tags", ""))
	for text: String in [identity, str(card.get("desc", "")), str(card.get("archetype", ""))]:
		if _yield_terms.search(text):
			return Telemetry.YIELD
		if _phase_terms.search(text):
			return Telemetry.PHASE
		if _fire_terms.search(text):
			return Telemetry.CADENCE
		if _fleet_terms.search(text):
			return Telemetry.FORMATION
	match _category(card):
		"经济": return Telemetry.YIELD
		"成长": return Telemetry.FORMATION
		"战斗": return Telemetry.CADENCE
	return Telemetry.PHASE


# These instruments are painted on the parent, behind the original hardware
# texture and its reflection. All coordinates stay inside the 292 x 148 bay.
func _draw_yield(ink: Color) -> void:
	var curve := PackedVector2Array()
	draw_line(Vector2(32, 124), Vector2(263, 124), Color(ink, .26))
	for i in 13:
		var x := 35. + 18. * i
		var h := roundf(9. * pow(1.19, i))
		var top := 124. - h
		var a := float(i) / 12.
		draw_rect(Rect2(x, top, 12, h), Color(ink, .07 + a * .09))
		draw_rect(Rect2(x, top, 12, 1), Color(ink, .42 + a * .22))
		draw_rect(Rect2(x, top + 1, 2, h - 1), Color(ink, .16))
		var point := Vector2(x + 6., top - 9.)
		curve.append(point)
		if i % 3 == 0:
			draw_rect(Rect2(point - Vector2(2, 2), Vector2(4, 4)), Color(ink, .76))
			draw_line(Vector2(x + 6., 124), Vector2(x + 6., 128), Color(ink, .47))
	draw_polyline(curve, Color(ink, .54), 1.15, true)


func _draw_cadence(ink: Color) -> void:
	draw_line(Vector2(28, 85), Vector2(264, 85), Color(ink, .30))
	for burst in 4:
		var start := 33. + burst * 61.
		var width := 12. - burst * 1.65
		var end := start + width * 3.
		draw_polyline(PackedVector2Array([Vector2(start, 114), Vector2(start, 118),
				Vector2(end, 118), Vector2(end, 114)]), Color(ink, .40), 1.)
		for i in 4:
			var x := start + i * width
			var amp := (34. - i * 6.) * (1. if burst % 2 == 0 else .85)
			draw_line(Vector2(x, 85 - amp), Vector2(x, 95), Color(ink, .10), 4., true)
			var pulse := PackedVector2Array([Vector2(x - 3., 85), Vector2(x - 1., 81),
					Vector2(x, 85 - amp), Vector2(x + 1., 85 + amp * .47), Vector2(x + 4., 85)])
			draw_polyline(pulse, Color(ink, .72 - .09 * i), 1.0, true)
		draw_rect(Rect2(start - 2., 40., 4., 2.), Color(ink, .62))


func _draw_formation(ink: Color) -> void:
	var wing := PackedVector2Array([Vector2(48, 100), Vector2(86, 65), Vector2(232, 77)])
	draw_polyline(wing, Color(ink, .35), 1., true)
	draw_dashed_line(wing[0], wing[2], Color(ink, .29), 1., 5.)
	for p in wing:
		var tip := p + Vector2(0, -15)
		var keel := p + Vector2(0, 6)
		for side: float in [-1., 1.]:
			var flare := p + Vector2(11. * side, 10)
			var fin := p + Vector2(4. * side, 1)
			draw_colored_polygon(PackedVector2Array([tip, fin, flare, keel]),
					Color(ink, .58 if side < 0. else .28))
			draw_line(tip, fin, Color(ink, .75), 1., true)
			draw_line(p + Vector2(3. * side, 10), p + Vector2(3. * side, 24), Color(ink, .28))
		draw_line(tip + Vector2.UP * 5., tip + Vector2.UP * 15., Color(ink, .55))
		draw_polyline(PackedVector2Array([tip + Vector2(-4, -11), tip + Vector2(0, -15),
				tip + Vector2(4, -11)]), Color(ink, .72), 1., true)


func _draw_phase(ink: Color) -> void:
	var center := Vector2(149, 82)
	for ring in 3:
		var radius := 67. + 17. * ring
		for side: float in [0., PI]:
			var span := asin(47. / radius)
			draw_arc(center, radius - 4., side - span, side + span, 32, Color(ink, .22), 1., true)
			for i in 5:
				var start := side + span * (-1. + i * .4)
				var a := .62 if i == (ring + 1) else .24
				draw_arc(center, radius, start, start + span * .34, 8, Color(ink, a), 3., true)


func _draw_telemetry(domain: Telemetry, metal: Color, hot: bool) -> void:
	var ink := Color("81cce9").lerp(metal, .28).lerp(ICE_WHITE, .24 if hot else 0.)
	match domain:
		Telemetry.YIELD: _draw_yield(ink)
		Telemetry.CADENCE: _draw_cadence(ink)
		Telemetry.FORMATION: _draw_formation(ink)
		Telemetry.PHASE: _draw_phase(ink)


static var _condition := RegEx.create_from_string(
		r"^(?:[^。；：]{1,22}?(?:每次普攻|每次射击|每持有\d+能量)|[^。；：]{1,22}?(?:时|后))(?=，|获得|随机|额外|触发|召唤|每秒)")
static var _qualifier := RegEx.create_from_string(r"^(?:若|当|每|打出|指定|上阵|移除|消耗)[^，。；：]+，")
static var _initial_grant := RegEx.create_from_string(r"^(?:(?:随机)?获得|即得|最多叠加)[^，。：]{1,10}。")
static var _grant := RegEx.create_from_string(r"(?:获得|再得|增加|提升|减少|恢复|分配|额外|召唤|造成|奖励|上限)$")


static func _primary_gain(rows: Array) -> Dictionary:
	var best: Dictionary = {}
	var score := 0
	var prefix := ""
	for row: Dictionary in rows:
		for part: Dictionary in row.parts:
			var digits: String = part.digits
			if not digits.is_empty() and not part.text.begins_with("阶"):
				# Exclude tier ranges, ratios and progress counters, even in the result.
				var signed := digits.begins_with("+") or digits.begins_with("-")
				var value := digits.substr(1) if signed else digits
				if value.trim_suffix("%").is_valid_float():
					var weight := 4 if digits.begins_with("+") else (3 if digits.ends_with("%") else 0)
					if digits.begins_with("-"):
						weight = 1
					if _grant.search(prefix):
						weight = maxi(weight, 2)
					if weight > score:
						best = part
						score = weight
			prefix += digits + part.text
	return best


func _offer_layout(value: String) -> Dictionary:
	var fs := mini(18, FONT.s(16))
	var key := [value, _OFFER_BODY.size, fs, "draft"]
	if _typeset.has(key):
		return _typeset[key]
	var note := ""
	var effect := value.trim_suffix("。")
	# One-off grants and stack caps fit alongside the protocol grade.
	var grant := _initial_grant.search(effect)
	if grant:
		note = grant.get_string().trim_suffix("。")
		effect = effect.substr(grant.get_end())
	var trigger := ""
	var clause := _condition.search(effect)
	if clause:
		trigger = clause.get_string()
		effect = effect.substr(trigger.length()).trim_prefix("，")
	# Keep target filters on the same tier as the event, never in the gain.
	var filter := _qualifier.search(effect)
	if filter and (trigger.is_empty() or effect.begins_with("若")):
		trigger += ("，" if not trigger.is_empty() else "") + filter.get_string().trim_suffix("，")
		effect = effect.substr(filter.get_end())
	var conditions := _wrap(trigger, _OFFER_BODY.size.x, fs)
	var results := _wrap(effect, _OFFER_BODY.size.x, fs)
	while fs > 15 and conditions.size() + results.size() > 3:
		fs -= 1
		conditions = _wrap(trigger, _OFFER_BODY.size.x, fs)
		results = _wrap(effect, _OFFER_BODY.size.x, fs)
	var layout := {"note":note, "conditions":conditions, "results":results, "size":fs,
			"gain":_primary_gain(results)}
	_typeset[key] = layout
	return layout


func _draw_offer_copy(layout: Dictionary, gain: Color) -> void:
	var fs: int = layout.size
	var count: int = layout.conditions.size() + layout.results.size()
	if count == 0:
		return
	var pitch := minf(28., floorf((_OFFER_BODY.size.y - 8.) / count))
	var y := _OFFER_BODY.position.y + (24. if count <= 3 else 17.)
	for tier in 2:
		var ink := Color("9cb3c6") if tier == 0 else Color("d7e5ee")
		for row: Dictionary in (layout.conditions if tier == 0 else layout.results):
			var p := Vector2(_OFFER_BODY.position.x, roundf(y + 6.))
			for part: Dictionary in row.parts:
				if not part.digits.is_empty():
					var primary := is_same(part, layout.gain)
					var face: Font = _figures if primary else REGULAR
					var px := fs + 1 if primary and face.get_string_size(part.digits, LEFT, -1, fs + 1).x <= part.advance else fs
					draw_string(face, p, part.digits, CENTER, part.advance, px, gain if primary else ink)
				if not part.text.is_empty():
					draw_string(REGULAR, p + Vector2(part.advance, 0), part.text, LEFT, -1, fs, ink)
				p.x += part.span
			y += pitch
		y += 8.


func _draw_offer(card: Dictionary, hot: bool) -> void:
	if _step < 1:
		return
	var q := _grade(card)
	var metal: Color = TRIM[q]
	var label := metal.lerp(ICE_WHITE, .25)
	_draw_telemetry(_telemetry(card), metal, hot)
	SC_ICONS.draw_t2(self, Rect2(26, 152, 24, 24), &"protocol", label)
	txt(56, 164, 40, str(q), 13, label, true)
	var layout := _offer_layout(_offer_text(card))
	if not layout.note.is_empty():
		_title(138, 164, 132, layout.note, 12, Color("9cb3c6"), RIGHT)
	if _step < 2:
		return
	var title := Color("ffe3ab") if hot and q >= 3 else ICE_WHITE
	_title(26, 192, 244, card.name, 22, title)
	var rule := Color(label, .55 if hot else .38)
	if q == 1:
		draw_rect(Rect2(26, 212, 244, 1), rule)
	elif q == 2:
		draw_rect(Rect2(26, 212, 244, 1), rule)
		for x in [26, 248]:
			draw_rect(Rect2(x, 209, 22, 1), label)
	else:
		draw_polyline(PackedVector2Array([Vector2(26, 211), Vector2(137, 211), Vector2(141, 215),
				Vector2(155, 215), Vector2(159, 211), Vector2(270, 211)]), rule, 1., true)
	if _step < 3:
		return
	var gain := Color("ffecb4") if q >= 3 else Color("b0f3ff")
	_draw_offer_copy(layout, gain)
	if _step < 4 or not hot:
		return
	var foot := _OFFER_FOOT
	SC_ICONS.draw_t3(self, Rect2(foot.position, Vector2(20, 20)), &"check", ICE_WHITE)
	_wash(self, Rect2(56, foot.get_center().y, 212, 1), Color(label, .68))


func _draw_popup() -> void:
	var r := _popup()
	var cy := r.position.y + 17
	_down_button("Cancel")
	if _mode == Mode.FORGING:
		_draw_forging(r)
		return
	SC_ICONS.draw_t3(self, Rect2(r.position.x + 12, cy - 10, 20, 20),
			&"target" if _mode == Mode.TACTIC else &"equip_slot", ICE_WHITE)
	if _mode == Mode.TACTIC or _mode == Mode.MOUNTING:
		var tactic := _mode == Mode.TACTIC
		var card: Dictionary = _records("tactics" if tactic else "armory")[_selected]
		var tex := HARDWARE.tactic_texture(card) if tactic else HARDWARE.equip_texture(card)
		draw_texture_rect(HARDWARE.display_texture(tex), Rect2(r.position.x + 42, cy - 16, 32, 32), false)
	_draw_pager("fleet")
	_draw_fleet(r)


func _draw_forging(popup: Rect2) -> void:
	var compact := _shop_up()
	var strip := Rect2(popup.position + Vector2(12, 0 if compact else 8), Vector2(378, 46 if compact else 58))
	var cy := strip.get_center().y
	var base: Dictionary = _records("armory")[_selected]
	if _bound_unit_idx >= 0 or _step >= 3:
		var x := strip.position.x
		if _bound_unit_idx >= 0:
			draw_texture_rect(HARDWARE.display_texture(HARDWARE.equip_texture(base)),
					Rect2(x, cy - 21, 42, 42), false)
		SC_ICONS.draw_t3(self, Rect2(x + 54, cy - 10, 20, 20), &"merge", ICE_STEEL)
		_title(x + 82, cy, 124, base.name, 14, ICE_WHITE)
		SC_ICONS.draw_t2(self, Rect2(x + 212, cy - 12, 24, 24), &"coin", TRIM[3])
		txt(x + 240, cy, 28, "0", 13, ICE_WHITE, true)
		if _bound_unit_idx >= 0:
			SC_ICONS.draw_t3(self, Rect2(x + 274, cy - 10, 20, 20), &"target", ICE_WHITE)
			_draw_ship(_bound_unit_idx, Rect2(x + 298, cy - 19, 52, 38), ICE_WHITE)
			_title(x + 352, cy, 26, "%02d" % (_bound_unit_idx + 1), 12, ICE_WHITE)
		else:
			var hot := _lit("Mount")
			_blade(Rect2(strip.end.x - 102, cy - 15, 102, 30), ICE_STEEL, hot)
			SC_ICONS.draw_t3(self, Rect2(strip.end.x - 62, cy - 11, 22, 22), &"equip_slot", ICE_WHITE if hot else INK)
	var preview := _preview_index()
	for i in mini(4, _branches.size()):
		var key := "Branch%d" % i
		var tile := _rect(key)
		draw_set_transform(tile.position)
		_draw_branch(_branches[i], tile.size, i == preview)
		draw_set_transform(Vector2.ZERO)
	if _step < 4 or preview < 0:
		return
	# One shared formula, present only while a specific branch is inspected.
	var body := _branch_body()
	body.position += popup.position
	var wash := body.grow_individual(12, 0, 12, 0)
	_wash(self, wash, Color(ICE_STEEL, .11))
	draw_rect(Rect2(wash.position, Vector2(2, wash.size.y)), ICE_STEEL)
	_copy(body, _branches[preview].desc, 14, ICE_STEEL)


func _draw_branch(card: Dictionary, extent: Vector2, hot: bool) -> void:
	if _step < 1:
		return
	var q := _grade(card)
	var compact := extent.y < 130.
	var rule_y := extent.y - (42. if compact else 55.)
	var width := extent.x - 40.
	txt(extent.x-56, 21, 34, str(q), 12, TRIM[q], true, RIGHT)
	var locked: bool = card.get("no_remove", card.get("noRemove", false))
	if card.get("unique", false):
		txt(18, 21, 34, "×1", 12, TRIM[q], true)
	if locked:
		SC_ICONS.draw_t2(self, Rect2(extent.x - 42, 30, 24, 24), &"lock", TRIM[3])
	if _step < 2:
		return
	draw_rect(Rect2(24, rule_y, width, 1), ICE_STEEL if hot else HAIRLINE_MID)
	if _step >= 3:
		_title(24, rule_y + (11 if compact else 16), width, card.name, 14 if compact else 15, ICE_WHITE, CENTER)
	if _step >= 4:
		if _bound_blocked.has(card.id):
			SC_ICONS.draw_t3(self, Rect2(extent.x * .5 - 9, extent.y - (23 if compact else 26), 18, 18),
					&"warning", RED)
			return
		txt(24, extent.y - (15 if compact else 17), width, HARDWARE.short_equip_tag(card), 12,
				ICE_STEEL if hot else INK, false, CENTER)


# Both the bound forge and the fleet list use the same hull art as shop cards.
func _draw_ship(index: int, box: Rect2, ink: Color) -> void:
	var unit: Dictionary = _units[index] if index >= 0 and index < _units.size() else {}
	var hull := StringName(SHIP_CARD.hull_key(unit)) if unit.has("id") else &""
	if EveShipArt.has_portrait(hull):
		EveShipArt.draw_ship(self, box, hull, ink)
	else:
		SC_ICONS.draw_t2(self, Rect2(box.get_center() - Vector2(16, 16), Vector2(32, 32)), &"fleet", ink)
	if unit.get("t2", false):
		SC_ICONS.draw_t3(self, Rect2(box.end - Vector2(16, 16), Vector2(16, 16)), &"t2_evo", ICE_WHITE)


func _draw_fleet(r: Rect2) -> void:
	var fitting := _mode == Mode.FITTINGS
	var limit := 4 if _shop_up() else 7
	var first: int = _pages.fleet * limit
	_wash(self, Rect2(r.position.x+12, r.position.y+34, r.size.x-24, 1), HAIRLINE_MID)
	if _units.is_empty():
		SC_ICONS.draw_t3(self, Rect2(r.get_center() - Vector2(11, 11), Vector2(22, 22)), &"empty_slot", DIM)
	for i in range(first, mini(_units.size(), first+limit)):
		var u: Dictionary = _units[i]
		var row := _fleet_row(r, i)
		var cy := row.get_center().y
		var x := row.position.x
		var hot := _lit("Unit%d" % i)
		if fitting:
			hot = _hot.begins_with("Remove%d_" % i) or _focus.begins_with("Remove%d_" % i)
		var blocked := _blocked(i)
		var level := str(int(u.get("level", 1)))
		if u.get("temp_level", 0) > 0:
			level += "+%d" % int(u.temp_level)
		_blade(row, ICE_STEEL if hot else STEEL, hot and blocked.is_empty(), 10.)
		var ink := ICE_WHITE if blocked.is_empty() else DIM
		_draw_ship(i, Rect2(x + 8, cy - 19, 62, 38), ink)
		_title(x + 76, cy - 10, 68, "%02d" % (_unit_index(i) + 1), 12, ink)
		SC_ICONS.draw_t3(self, Rect2(x + 76, cy + 1, 16, 16), &"level", ICE_STEEL)
		_title(x + 94, cy + 9, 60, level, 12, ink)
		if fitting:
			for j in 3:
				var key := "Remove%d_%d" % [i, j]
				if not _hits.has(key):
					continue
				var locked := _hits[key].disabled
				if not locked and _hot != key:
					continue
				var tag := _fitting_slot(row, j).position + _FITTING_TAG.position
				var cx := tag.x + _FITTING_TAG.size.x * .5
				if locked:
					SC_ICONS.draw_t2(self, Rect2(cx - 12, cy - 12, 24, 24), &"lock", DIM)
				else:
					SC_ICONS.draw_t3(self, Rect2(cx - 10, cy - 10, 20, 20), &"arrow_down", ICE_WHITE)
		else:
			SC_ICONS.draw_t3(self, Rect2(row.end.x - 38, cy - 10, 20, 20),
					&"target" if blocked.is_empty() else &"warning",
					(ICE_WHITE if hot else ICE_STEEL) if blocked.is_empty() else TRIM[5])
