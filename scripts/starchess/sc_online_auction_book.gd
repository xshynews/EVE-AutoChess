extends "res://scripts/core/eve_auction_system.gd"
## 联机抢头彩 · 客户端账本代理
## [WHY] 拍卖面板（eve_auction_panel.gd）只认识 EveAuctionSystem 这套字段/信号；
##   联机时最高价、奖池、分红都由服务器判定，本地账本只做「服务器状态的影子」：
##   - sync_view() 把 /match/state 下发的 auction 段灌进同一组字段并补发 bid_accepted / settled；
##   - bid() 先在本地乐观落价再通过 bid_requested 发出 /match/bid，以服务器下一拍为准；
##   - tick() 只做本地倒计时平滑，绝不自动结算（结算只等服务器 receipts）。

signal bid_requested(index: int, price: int)

var is_remote := true
var _srv_leaders: Array[int] = []
var _srv_prices: Array[int] = []
var _settled_emitted := false
var _initialized := false


func _init() -> void:
	seats = {}
	lots = []
	receipts = {}
	pool = 0
	remaining = 0.0
	round_no = 0
	stage = 1


func is_remote_mode() -> bool:
	return true


func sync_view(view: Dictionary, hydrator: Callable) -> void:
	round_no = int(view.get("round", round_no))
	stage = int(view.get("stage", stage))
	var rem_sec := maxf(0.0, float(view.get("remaining_ms", 0)) / 1000.0)
	var old_remaining := remaining
	pool = int(view.get("pool", pool))
	var view_seats: Variant = view.get("seats", {})
	var next_seats := {}
	if typeof(view_seats) == TYPE_DICTIONARY:
		for k in (view_seats as Dictionary):
			var sv: Variant = (view_seats as Dictionary)[k]
			if typeof(sv) == TYPE_DICTIONARY:
				next_seats[int(str(k))] = (sv as Dictionary).duplicate(true)
	seats = next_seats
	var lots_v: Array = (view.get("lots", []) as Array) if typeof(view.get("lots", [])) == TYPE_ARRAY else []
	if not _initialized or lots.size() != lots_v.size():
		lots = []
		_srv_leaders.clear()
		_srv_prices.clear()
		for lv in lots_v:
			var desc: Dictionary = lv as Dictionary if typeof(lv) == TYPE_DICTIONARY else {}
			var lot: Dictionary = {}
			if hydrator.is_valid():
				var h: Variant = hydrator.call(desc)
				if typeof(h) == TYPE_DICTIONARY:
					lot = h as Dictionary
			if lot.is_empty():
				lot = desc.duplicate(true)
			lot["kind"] = str(desc.get("kind", lot.get("kind", "ship")))
			lot["module"] = {}
			lot["price"] = int(desc.get("price", 0))
			lot["leader"] = int(desc.get("leader", -1))
			lot["previous_leader"] = int(desc.get("previous_leader", -1))
			lot["previous_price"] = int(desc.get("previous_price", 0))
			lot["tier"] = int(desc.get("tier", lot.get("tier", 1)))
			lot["faction"] = str(desc.get("faction", lot.get("faction", "")))
			lots.append(lot)
			_srv_leaders.append(int(lot["leader"]))
			_srv_prices.append(int(lot["price"]))
		_initialized = true
	else:
		for i in lots_v.size():
			var desc2: Dictionary = lots_v[i] as Dictionary if typeof(lots_v[i]) == TYPE_DICTIONARY else {}
			var lot2: Dictionary = lots[i]
			var new_price := int(desc2.get("price", lot2.get("price", 0)))
			var new_leader := int(desc2.get("leader", lot2.get("leader", -1)))
			lot2["previous_leader"] = int(desc2.get("previous_leader", lot2.get("previous_leader", -1)))
			lot2["previous_price"] = int(desc2.get("previous_price", lot2.get("previous_price", 0)))
			lot2["price"] = new_price
			lot2["leader"] = new_leader
			if i < _srv_leaders.size():
				var changed: bool = new_leader != _srv_leaders[i] or new_price != _srv_prices[i]
				var prev_leader: int = _srv_leaders[i]
				# 只有服务器把价顶高（正常加价）才补发一次出价事件；服务器回退乐观出价则静默纠正
				if changed and new_price > _srv_prices[i] and new_leader >= 0:
					var ext := maxf(0.0, rem_sec - old_remaining)
					_srv_leaders[i] = new_leader
					_srv_prices[i] = new_price
					bid_accepted.emit(i, new_leader, prev_leader, ext)
				else:
					_srv_leaders[i] = new_leader
					_srv_prices[i] = new_price
	remaining = rem_sec
	var receipts_v: Variant = view.get("receipts", null)
	if typeof(receipts_v) == TYPE_DICTIONARY and not (receipts_v as Dictionary).is_empty():
		var next_receipts := {}
		for k2 in (receipts_v as Dictionary):
			var rv: Variant = (receipts_v as Dictionary)[k2]
			if typeof(rv) == TYPE_DICTIONARY:
				next_receipts[int(str(k2))] = (rv as Dictionary).duplicate(true)
		receipts = next_receipts
		remaining = 0.0
		if not _settled_emitted:
			_settled_emitted = true
			settled.emit()


func bid(id: int, index: int, increment := 1) -> bool:
	if remaining <= 0.0 or not seats.has(id) or index < 0 or index >= lots.size():
		return false
	if not receipts.is_empty():
		return false
	var lot: Dictionary = lots[index]
	if holding(id) >= 0 or increment != 1:
		return false
	if int(lot.get("price", 0)) + increment > bid_limit(id):
		return false
	var old := int(lot.get("leader", -1))
	lot["previous_leader"] = old
	lot["previous_price"] = int(lot.get("price", 0))
	lot["leader"] = id
	lot["price"] = int(lot.get("price", 0)) + increment
	pool += increment
	if index < _srv_leaders.size():
		_srv_leaders[index] = id
		_srv_prices[index] = int(lot["price"])
	var ext := 0.0
	if remaining < GRACE:
		ext = GRACE - remaining
		remaining += ext
	bid_accepted.emit(index, id, old, ext)
	bid_requested.emit(index, int(lot["price"]))
	return true


func tick(delta: float) -> void:
	if not receipts.is_empty() or delta <= 0.0:
		return
	remaining = maxf(0.0, remaining - delta)


func dividends() -> Dictionary:
	if not receipts.is_empty():
		var out := {}
		for id in receipts:
			out[int(id)] = int((receipts[id] as Dictionary).get("dividend", 0))
		return out
	return super.dividends()
