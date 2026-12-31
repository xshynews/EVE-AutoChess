extends RefCounted

## 星舰万象棋 · 舰队构成搬运别名表（王者万象棋 → 我方 id）
##
## [WHY] 首期官方推荐由用户搬运王者阵容；王者名与我方名并不全同名（尤其 82 张改名支援牌、
##       个别英雄/棋手），所以集中放一张「名字 → id」解析表，搬运与导入校验都走这里。
## [SRC] 舰船映射来自 `星舰万象棋_52船王者原型对照表.csv`（2026-12-31）；
##       支援牌映射来自 sc_support_table.gd 的 ref_name 字段；效应牌按中文名；
##       棋手 / 赵云歧义已按用户 2026-12-31 确认定案（威洛普↔镜、赵云→渡鸦级 corax）。
## [NOTE] 不写 class_name / autoload，调用方 preload 本路径。

const Commanders := preload("res://scripts/starchess/sc_commanders.gd")
const CommanderKits := preload("res://scripts/starchess/sc_commander_kits.gd")
const SupportTable := preload("res://scripts/data/sc_support_table.gd")
const EffectTable := preload("res://scripts/data/sc_effect_card_table.gd")

## 王者英雄名 → 我方 ship id（一一对应，52 船里 50 个唯一名）
## [NOTE] 三分之地/河洛里表外英雄按「关键词能对上」复用现有舰船：
##        登场→入场、整备→预备、开团→接敌、牺牲→殉爆、古币→核心。
const SHIP_ALIAS := {
	"干将莫邪": "condor",
	"蔡文姬": "bantam",
	"孙尚香": "kestrel",
	"曜": "incursus",
	"蒙恬": "tristan",
	"老夫子": "navitas",
	"苏烈": "slasher",
	"李元芳": "burst",
	"沈梦溪": "rifter",
	"狂铁": "punisher",
	"米莱狄": "inquisitor",
	"马可波罗": "executioner",
	"大乔": "cormorant",
	"白起": "catalyst",
	"芈月": "algos",
	"盾山": "talwar",
	"百里守约": "thrasher",
	"亚连": "coercer",
	"姬小满": "dragoon",
	"貂蝉": "moa",
	"刘禅": "osprey",
	"嬴政": "thorax",
	"蒙犽": "vexor",
	"扁鹊": "exequror",
	"狄仁杰": "stabber",
	"程咬金": "rupture",
	"钟馗": "scythe",
	"亚瑟": "omen",
	"朵莉亚": "augoror",
	"安琪拉": "maller",
	"小乔": "drake",
	"甄姬": "ferox",
	"西施": "brutix",
	"庄周": "myrmidon",
	"李信": "cyclone",
	"上官婉儿": "hurricane",
	"艾琳": "prophecy",
	"雅典娜": "harbinger",
	"周瑜": "raven",
	"诸葛亮": "scorpion",
	"吕布": "rokh",
	"鲁班七号": "megathron",
	"鲁班大师": "dominix",
	"司空震": "typhoon",
	"武则天": "maelstrom",
	"花木兰": "tempest",
	"露娜": "abaddon",
	"莱西奥": "armageddon",
	"海诺": "apocalypse",
	"赵云": "corax",
	# 2026-12-31 二批（S1 官方入门 5 套补齐）：表外英雄按关键词能对上即复用现有舰船
	"曹操": "caracal",
	"百里玄策": "thrasher",
	"太乙真人": "cyclone",
}

## 王者的同名英雄对应了两艘我方舰船（需人工确认选哪艘）
## [NOTE] 2026-12-31 用户确认：赵云固定取 2 阶渡鸦级 corax（与王者赵云 2 阶一致），不再留歧义。
const SHIP_ALIAS_AMBIGUOUS := {}

## 王者棋手名 → 我方 commander_id
## [SRC] 2026-12-31 用户确认：威洛普↔镜、卡特兹↔常小娥、巴瑟普↔瑶妹、梅京↔白歌；
##       其余按「机制就近」兜底：香香 / 闹闹 / 小妲己 → 梅京（拿牌、合流计数类收益）。
const COMMANDER_ALIAS := {
	"常小娥": "cm_my17pywdf9cv",  # 卡特兹（艾玛 王之财富/封爵）
	"白歌": "cm_my4gd5tms55r",    # 梅京（合流计数→小额投资）
	"香香": "cm_my4gd5tms55r",    # 兜底：梅京
	"闹闹": "cm_my4gd5tms55r",    # 兜底：梅京
	"小妲己": "cm_my4gd5tms55r",  # 兜底：梅京（买牌计数类）
	"镜": "cm_my4m99mtb0oh",      # 威洛普（复制）
	"瑶妹": "cm_my1952uz0k3h",    # 巴瑟普（母巢/召唤养成）
	"姜导": "cm_my17pywdf9cv",    # 卡特兹（养单C：王之财富/封爵拉永久等级）
}

## 王者效果牌名 → 我方 effect id 的手工覆盖（表里同名查不到时再补这里）
const EFFECT_ALIAS := {}


## 解析一个王者英雄名 → 候选我方 ship id 列表（0/1/多个）。
static func resolve_ship_ids(vm_name: String) -> Array:
	var key := vm_name.strip_edges()
	if key.is_empty():
		return []
	if SHIP_ALIAS.has(key):
		return [str(SHIP_ALIAS[key])]
	if SHIP_ALIAS_AMBIGUOUS.has(key):
		return (SHIP_ALIAS_AMBIGUOUS[key] as Array).duplicate()
	return []


## 解析一个王者棋手名 → 候选 commander_id 列表（0/1/多个）。
static func resolve_commander_ids(vm_name: String) -> Array:
	var key := vm_name.strip_edges()
	if key.is_empty():
		return []
	if COMMANDER_ALIAS.has(key):
		return [str(COMMANDER_ALIAS[key])]
	# 先尝试与我方指挥官中文名直接同名匹配
	for row in Commanders.ROWS:
		if str(row.get("name", "")) == key:
			return [str(row.get("id", ""))]
	for row in CommanderKits.NAMED:
		if str(row.get("name", "")) == key:
			return [str(row.get("id", ""))]
	return []


## 解析王者天赋（= 我方支援牌）名 → 候选支援牌 id 列表。
## [SRC] 支援牌表的 ref_name 字段就是王者原名。
static func resolve_support_ids(vm_name: String) -> Array:
	var key := vm_name.strip_edges()
	if key.is_empty():
		return []
	var out: Array = []
	for id in SupportTable.CARDS.keys():
		var row: Dictionary = SupportTable.CARDS[id]
		if str(row.get("ref_name", "")).strip_edges() == key:
			out.append(str(row.get("id", id)))
	return out


## 解析王者效果牌名 → 候选效应牌 id 列表（按中文名，支持 EFFECT_ALIAS 覆盖）。
static func resolve_effect_ids(vm_name: String) -> Array:
	var key := vm_name.strip_edges()
	if key.is_empty():
		return []
	if EFFECT_ALIAS.has(key):
		return [str(EFFECT_ALIAS[key])]
	var out: Array = []
	for row in EffectTable.CARDS:
		if str(row.get("name", "")).strip_edges() == key:
			out.append(str(row.get("id", "")))
	return out


## 通用入口：kind ∈ ship / commander / support / effect。
static func resolve(kind: String, vm_name: String) -> Array:
	match kind:
		"ship": return resolve_ship_ids(vm_name)
		"commander": return resolve_commander_ids(vm_name)
		"support": return resolve_support_ids(vm_name)
		"effect": return resolve_effect_ids(vm_name)
	return []
