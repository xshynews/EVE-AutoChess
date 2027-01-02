extends RefCounted

## Shared emphasis matcher for card prose, inspector copy and support drafts.
## Keywords and effect terms are drawn bold + bright; numbers stay highlighted so
## the two classes never fight over the same glyphs.

const NUMERIC := "[+−-]?[0-9]+(?:[.×][0-9]+)*%?"
const KEYWORDS := [
	"入场", "预备", "合流", "接敌", "殉爆", "突击", "共振", "谐波", "特性", "复生",
	"战胜", "战败", "撤退", "释放", "击毁", "瞬消", "科技升级", "复制手操",
]
const EFFECT_TERMS := [
	"临时等级", "科技等级", "攻击速度", "射击周期", "射速周期", "对盾伤害", "对甲伤害",
	"对甲", "对盾", "护盾穿透", "护盾值", "装甲值", "结构值", "最大生命值", "生命值上限",
	"生命值", "生命恢复", "护盾", "装甲", "结构", "生命", "电容量", "电容", "能量上限",
	"能量", "等级", "品阶", "星币", "手牌", "场上", "舰队", "伤害加成", "伤害减免",
	"伤害", "攻速", "射速", "航速", "射程", "冷却", "瘫痪", "抑盾", "沉默", "眩晕",
	"治疗", "维修", "恢复", "回复", "复活", "免疫", "无敌", "触发", "召唤", "复制",
	"升级", "出售", "购买", "折扣", "免费", "锁定", "刷新", "回合", "临时", "基础",
	"额外", "周围", "近战", "远程", "装备", "舰船", "无人机", "支援牌", "效应牌",
	"策略牌", "核心牌", "T2", "护盾回复", "装甲修复", "能量回复",
	"自身", "最近", "随机", "相邻", "敌方", "友方", "全体", "存活", "阵亡", "击杀",
	"上阵", "登场", "消耗", "返还", "永久",
]

static var _terms: RegEx
static var _source_text := ""
static var _combined: RegEx
static var _numeric_only: RegEx


static func terms_source() -> String:
	if not _source_text.is_empty():
		return _source_text
	var words: Array = KEYWORDS.duplicate()
	words.append_array(EFFECT_TERMS)
	words.sort_custom(func(a: String, b: String) -> bool:
		if a.length() != b.length():
			return a.length() > b.length()
		return a < b)
	var escaped: Array = []
	for word in words:
		var clean := String(word).strip_edges()
		if not clean.is_empty():
			escaped.append(clean)
	_source_text = "【[^】]+】|" + "|".join(escaped)
	return _source_text


static func terms() -> RegEx:
	if _terms == null:
		_terms = RegEx.create_from_string(terms_source())
	return _terms


static func combined() -> RegEx:
	if _combined == null:
		_combined = RegEx.create_from_string(terms_source() + "|" + NUMERIC)
	return _combined


static func plain_numeric() -> RegEx:
	if _numeric_only == null:
		_numeric_only = RegEx.create_from_string("^" + NUMERIC + "$")
	return _numeric_only


static func is_numeric(token: String) -> bool:
	return plain_numeric().search(token) != null


static func is_emphasis(token: String) -> bool:
	var hit := terms().search(token)
	return hit != null and hit.get_start() == 0 and hit.get_end() == token.length()
