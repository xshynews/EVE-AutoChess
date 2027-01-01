extends Node
## 导出联机抢头彩服务器所需的最小拍品目录（舰船按品阶 / 头彩效应牌池）。
## 跑法：godot --headless --path . res://tools/export_online_auction_catalog.tscn

const MATCH := preload("res://scripts/starchess/sc_match_systems.gd")
const EFFECT_TABLE := preload("res://scripts/data/sc_effect_card_table.gd")


func _ready() -> void:
	var m = MATCH.new()
	var tiers := {}
	for t in range(1, 6):
		tiers[str(t)] = []
	for id in m._cards:
		var c: Dictionary = m._cards[id]
		var tier := int(c.get("tier", 0))
		if tier < 1 or tier > 5:
			continue
		tiers[str(tier)].append({
			"id": str(c.get("id", id)),
			"ship_key": str(c.get("ship_key", c.get("id", id))),
			"name": str(c.get("name", "")),
			"tier": tier,
			"faction_cn": str(c.get("faction_cn", "")),
			"cost": int(c.get("cost", tier)),
		})
	var effects: Array = []
	for c: Dictionary in EFFECT_TABLE.auction_pool():
		effects.append({
			"id": str(c.get("id", "")),
			"name": str(c.get("name", "")),
			"tier": int(c.get("tier", 6)),
			"type": str(c.get("type", "通用")),
		})
	var out := {"tiers": tiers, "effects": effects}
	var path := "F:/evezzq/星舰万象棋设计台/auction_catalog.json"
	if OS.has_environment("AUCTION_CATALOG_OUT"):
		path = OS.get_environment("AUCTION_CATALOG_OUT")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("cannot write " + path)
		get_tree().quit(1)
		return
	f.store_string(JSON.stringify(out))
	f.close()
	var total := 0
	for t in range(1, 6):
		total += (tiers[str(t)] as Array).size()
	print("CATALOG ships=%d effects=%d -> %s" % [total, effects.size(), path])
	get_tree().quit(0)
