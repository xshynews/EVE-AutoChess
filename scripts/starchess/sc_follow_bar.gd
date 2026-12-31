extends RefCounted

## 星舰万象棋 · 局内「关注栏」基础逻辑（不依赖节点，可无头测试）
##
## [口径] 最多 3 个；从左到右「新的在左、旧的往右」；满 3 个再关注顶掉最右（最旧）；
##        再点已关注 = 取消并左移补位；不跨局；使用构成开局 / 中途切构成时按构成 follows 重建。
## [印量] 舰船显示 `{pool[id]}/{PRINT_COUNTS[tier]}`（sc_match_systems.gd）；
##        效应牌 / 支援牌没有卡池印量 → 只显示头像，不显示数字（display_text 返回 ""）。
## [WHY] 不写 class_name / autoload；调用方 preload 本路径。

const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
const MatchSystems := preload("res://scripts/starchess/sc_match_systems.gd")

const MAX_ITEMS := 3

var _entries: Array = []


func clear() -> void:
	_entries.clear()


func entries() -> Array:
	return _entries.duplicate(true)


func size() -> int:
	return _entries.size()


func has_id(raw_id: String) -> bool:
	var id := raw_id.strip_edges()
	for e in _entries:
		if str((e as Dictionary).get("id", "")) == id:
			return true
	return false


func index_of(raw_id: String) -> int:
	var id := raw_id.strip_edges()
	for i in _entries.size():
		if str((_entries[i] as Dictionary).get("id", "")) == id:
			return i
	return -1


## 按构成 follows（已按左→右保存的顺序）重建关注栏；最多 3、去重。
func load_from_follows(follows: Array) -> void:
	_entries.clear()
	for raw in follows:
		if _entries.size() >= MAX_ITEMS:
			break
		var id := str(raw).strip_edges()
		if id.is_empty() or has_id(id):
			continue
		var kind := Schema.kind_of_id(id)
		if kind.is_empty() or not Schema.is_valid_follow_id(id):
			continue
		_entries.append({"kind": kind, "id": id})


## 关注一张牌：排到最左；已满 3 则顶掉最右。返回 {ok, dropped, entry}
func follow(kind: String, raw_id: String) -> Dictionary:
	var id := raw_id.strip_edges()
	var real_kind := Schema.kind_of_id(id)
	if real_kind.is_empty() or not Schema.is_valid_follow_id(id):
		return {"ok": false, "reason": "invalid_card", "dropped": ""}
	if not kind.is_empty() and kind != real_kind:
		return {"ok": false, "reason": "kind_mismatch", "dropped": ""}
	var idx := index_of(id)
	if idx >= 0:
		_entries.remove_at(idx)
	_entries.push_front({"kind": real_kind, "id": id})
	var dropped := ""
	if _entries.size() > MAX_ITEMS:
		var last: Dictionary = _entries[_entries.size() - 1]
		dropped = str(last.get("id", ""))
		_entries.resize(MAX_ITEMS)
	return {"ok": true, "dropped": dropped, "entry": {"kind": real_kind, "id": id}}


## 点同一张已关注牌 = 取消；未关注 = 关注（排最左，满 3 顶最右）。
## 返回 {followed: bool, dropped: String, reason?: String}
func toggle(kind: String, raw_id: String) -> Dictionary:
	var id := raw_id.strip_edges()
	var idx := index_of(id)
	if idx >= 0:
		_entries.remove_at(idx)
		return {"followed": false, "dropped": ""}
	var res := follow(kind, id)
	if not bool(res.get("ok", false)):
		return {"followed": false, "dropped": "", "reason": str(res.get("reason", ""))}
	return {"followed": true, "dropped": str(res.get("dropped", ""))}



## 舰船 → "剩余印量/总印量"；效应牌 / 支援牌 → ""（不显示数字）。
func display_text(kind: String, raw_id: String, match_systems: Variant = null) -> String:
	if kind != Schema.KIND_SHIP:
		return ""
	var id := raw_id.strip_edges()
	var tier := Schema.ship_tier(id)
	if tier <= 0:
		return ""
	var total := int(MatchSystems.PRINT_COUNTS.get(tier, 0))
	if total <= 0:
		return ""
	var left := 0
	if match_systems != null and match_systems.get("pool") != null:
		var pool: Dictionary = match_systems.pool
		left = int(pool.get(id, 0))
	return "%d/%d" % [left, total]
