extends SceneTree

## 手机端支援牌三选一 · 每卡独立确认按钮自检（不依赖真机，force_mobile 模拟）。
## 钉住：
##   1) 手机端三张支援牌各自下方都有一枚「确定选择」按钮；
##   2) 点卡本身只选中高亮、不结算；
##   3) 点某张卡下的确定按钮 = 结算那张卡（不会受之前选中态影响），确认后清空选中态；
##   4) PC 保持原行为：点卡即选、不出现确认按钮。

const SCALE := preload("res://scripts/ui/eve_ui_scale.gd")
const TABLE := preload("res://scripts/data/sc_support_table.gd")
const RAIL_SCRIPT := "res://scripts/starchess/sc_tactical_rail_ui.gd"

var _pass := 0
var _fail := 0

func _ok(c: bool, label: String) -> void:
	if c:
		_pass += 1
		print("PASS  ", label)
	else:
		_fail += 1
		print("FAIL  ", label)


func _make_snapshot(level := 1) -> Dictionary:
	var offers: Array = []
	for id in ["sp_auto_636101", "sp_auto_636106", "sp_auto_636117"]:
		var row: Dictionary = TABLE.CARDS[id].duplicate(true)
		row["id"] = id
		offers.append(row)
	return {
		"supports": [], "tactics": [], "armory": [], "deployed_units": [],
		"amarr_royalty": 0, "shop_open": false,
		"pending_draft": {
			"offers": offers, "quality": 2, "level": level,
			"queued_count": 1, "refresh_left": 1,
		},
		"support_minimized": false,
	}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	print("═══ 手机支援牌每卡确认按钮自检 ═══")
	root.size = Vector2i(1920, 1080)
	await process_frame
	var script: Script = load(RAIL_SCRIPT)
	_ok(script != null, "加载战术栏脚本")

	# ── 手机端 ──
	SCALE.force_mobile = true
	var rail = script.new()
	root.add_child(rail)
	await process_frame
	var picked: Array[int] = []
	rail.connect("support_picked", func(i: int) -> void: picked.append(i))
	rail.call("sync_state", _make_snapshot(1))
	await process_frame
	rail.call("_advance", 0.30)
	await process_frame
	var hits: Dictionary = rail.get("_hits")
	_ok(hits.has("Offer0") and hits.has("Offer1") and hits.has("Offer2"), "手机端三张支援牌按钮都存在")
	for i in 3:
		var ck := "ConfirmSupport%d" % i
		var ok := hits.has(ck)
		_ok(ok, "第 %d 张卡下方有独立确认按钮（%s）" % [i + 1, ck])
		if not ok:
			continue
		var cb: Button = hits[ck]
		var offer: Button = hits["Offer%d" % i]
		_ok(not cb.disabled, "第 %d 张卡的确认按钮默认可点（点按钮即确认）" % [i + 1])
		_ok(cb.position.x == offer.position.x, "第 %d 张确认按钮与卡牌左对齐（%.0f=%.0f）" % [i + 1, cb.position.x, offer.position.x])
		_ok(absf(cb.size.x - offer.size.x) < 0.5, "第 %d 张确认按钮与卡牌同宽（%.0f）" % [i + 1, cb.size.x])
		_ok(cb.position.y >= offer.position.y + offer.size.y, "第 %d 张确认按钮在卡牌下方（%.0f ≥ %.0f）" % [i + 1, cb.position.y, offer.position.y + offer.size.y])
		_ok(cb.position.y + cb.size.y <= 1080.0, "第 %d 张确认按钮不超出设计高度（底边 %.0f）" % [i + 1, cb.position.y + cb.size.y])
		_ok(cb.size.y >= 72.0, "第 %d 张确认按钮高度足够触摸（%.0f）" % [i + 1, cb.size.y])
		_ok(String(cb.accessibility_name).contains("确定选择"), "第 %d 张确认按钮带无障碍名称" % [i + 1])
	# 点第一张：只选中，不结算
	rail.call("_activate", "Offer0")
	await process_frame
	_ok(picked.is_empty(), "手机端点支援牌不立即结算")
	_ok(int(rail.get("_draft_selected")) == 0, "手机端点卡后进入选中态")
	hits = rail.get("_hits")
	_ok(bool(rail.call("_lit", "Offer0")), "选中的支援牌高亮")
	_ok(not bool(rail.call("_lit", "Offer1")), "未选中的牌不亮")
	# 直接点第三张卡下的确认按钮：必须结算第 3 张（不受选中态 0 影响）
	rail.call("_activate", "ConfirmSupport2")
	await process_frame
	_ok(picked == [2], "点第 3 张卡下的确认按钮结算第 3 张（%s）" % str(picked))
	_ok(int(rail.get("_draft_selected")) == -1, "确认后清空选中态")
	# 再选第二张并点第二张的确认按钮
	rail.call("_activate", "Offer1")
	await process_frame
	hits = rail.get("_hits")
	_ok(int(rail.get("_draft_selected")) == 1, "再次点卡进入选中态=1")
	_ok(bool(rail.call("_lit", "Offer1")) and not bool(rail.call("_lit", "Offer0")), "高亮随选择切换")
	rail.call("_activate", "ConfirmSupport1")
	await process_frame
	_ok(picked == [2, 1], "点第 2 张卡下的确认按钮结算第 2 张（%s）" % str(picked))
	rail.queue_free()
	await process_frame

	# ── PC 端：保持点卡即选，不出现确认按钮 ──
	SCALE.force_mobile = false
	var rail_pc = script.new()
	root.add_child(rail_pc)
	await process_frame
	var picked_pc: Array[int] = []
	rail_pc.connect("support_picked", func(i: int) -> void: picked_pc.append(i))
	rail_pc.call("sync_state", _make_snapshot(1))
	await process_frame
	rail_pc.call("_advance", 0.30)
	await process_frame
	var hits_pc: Dictionary = rail_pc.get("_hits")
	_ok(not hits_pc.has("ConfirmSupport0") and not hits_pc.has("ConfirmSupport1") and not hits_pc.has("ConfirmSupport2"), "PC 端不出现确认按钮")
	rail_pc.call("_activate", "Offer0")
	await process_frame
	_ok(picked_pc == [0], "PC 端保持点卡即选（%s）" % str(picked_pc))
	rail_pc.queue_free()
	await process_frame

	print("═══ MOBILE_SUPPORT_CONFIRM RESULT passed=%d failed=%d ═══" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
