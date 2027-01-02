extends SceneTree

## 舰队构成基础层无头验收：数据校验 / 别名 / 本地 10 槽存储 / 关注栏 / 分享码。

const Schema := preload("res://scripts/starchess/sc_fleet_schema.gd")
const Store := preload("res://scripts/starchess/sc_fleet_plans_store.gd")
const FollowBar := preload("res://scripts/starchess/sc_follow_bar.gd")
const Share := preload("res://scripts/starchess/sc_fleet_share.gd")
const Alias := preload("res://scripts/data/sc_fleet_alias.gd")
const Official := preload("res://scripts/data/sc_fleet_plan_table.gd")
const MatchSystems := preload("res://scripts/starchess/sc_match_systems.gd")
const Kits := preload("res://scripts/starchess/sc_commander_kits.gd")

const SAMPLE_SUPPORT := "sp_my2fn96641ta"   # 外置护盾（ref_name 防御领域，playable）
const SAMPLE_EFFECT := "fx_mxt0oetrc336"    # 核心到位（implemented）
const CODE := "69264115695810672"

var pass_n := 0
var fail_n := 0


func _init() -> void:
	_run.call_deferred()


func _ok(cond: bool, label: String, detail := "") -> void:
	if cond:
		pass_n += 1
		print("PASS  " + label + (" | " + detail if detail != "" else ""))
	else:
		fail_n += 1
		print("FAIL  " + label + (" | " + detail if detail != "" else ""))


func _sample_plan() -> Dictionary:
	return {
		"name": "测试构成",
		"source": "official",
		"commander_id": "cm_my1952uz0k3h",
		"summary": "一句话简介",
		"cover": "condor",
		"phase_bounds": [3, 11],
		"thoughts": {"idea": "开局上低费", "position": "前排顶住", "equip": "核心带装备", "counter": "怕控制"},
		"phases": [
			{"key": "early", "label": "前期", "rounds": "1-3 回合",
				"board": [{"ship": "condor", "row": 8, "col": 5}], "bench": ["kestrel"], "note": "前期说明"},
			{"key": "mid", "label": "中期", "rounds": "4-11 回合",
				"board": [{"ship": "condor", "row": 8, "col": 5}, {"ship": "kestrel", "row": 9, "col": 4}], "bench": ["omen"], "note": ""},
			{"key": "late", "label": "后期", "rounds": "12 回合以上",
				"board": [{"ship": "condor", "row": 8, "col": 5}, {"ship": "kestrel", "row": 9, "col": 4}], "bench": ["omen"], "note": "后期说明"},
		],
		"supports": [SAMPLE_SUPPORT],
		"supports_note": "有就选",
		"effects": [SAMPLE_EFFECT],
		"effects_note": "可以用",
		"follows": ["condor", SAMPLE_SUPPORT, SAMPLE_EFFECT],
		"equips": [],
		"commander_note": "指挥官描述",
	}


func _cleanup(path: String) -> void:
	for suffix in ["", ".tmp", ".bad", ".bak"]:
		var p := ProjectSettings.globalize_path(path + suffix)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _run() -> void:
	print("=== Fleet Plans Base Verification ===")

	# ── 1. 表 id 校验 ──────────────────────────────────────────────
	_ok(not Schema.is_valid_commander_id("amarr_stargate"), "旧 4 指挥官 id 被拒（仅允许 NAMED）")
	_ok(Schema.is_valid_commander_id("cm_my17pywdf9cv"), "NAMED 指挥官 id 有效")
	_ok(not Schema.is_valid_commander_id("nope"), "非法指挥官 id 被拒")
	_ok(Schema.is_valid_ship_id("condor") and not Schema.is_valid_ship_id("nope"), "舰船 id 校验")
	_ok(Schema.ship_tier("condor") == 1 and Schema.ship_tier("omen") == 3, "舰船 tier = 表 cost")
	_ok(Schema.is_valid_support_id(SAMPLE_SUPPORT) and not Schema.is_valid_support_id("sp_nope"), "支援牌 id 校验")
	_ok(Schema.is_valid_effect_id(SAMPLE_EFFECT) and not Schema.is_valid_effect_id("fx_nope"), "效应牌 id 校验（需 implemented）")
	_ok(Schema.kind_of_id("condor") == "ship" and Schema.kind_of_id(SAMPLE_SUPPORT) == "support" and Schema.kind_of_id(SAMPLE_EFFECT) == "effect", "kind_of_id 三类牌识别")
	_ok(Official.all() is Array and Official.find("x").is_empty(), "官方表入口可用")
	var off_all: Array = Official.all()
	_ok(off_all.size() == 6, "官方推荐表已录入六套构成", "count=%d" % off_all.size())
	var off_ids: Dictionary = {}
	for off_v in off_all:
		var off: Dictionary = off_v
		var oid := str(off.get("id", ""))
		_ok(not oid.is_empty() and not off_ids.has(oid), "官方构成 id 唯一：" + oid)
		off_ids[oid] = true
		var off_prob: PackedStringArray = Schema.validate_plan(off, {"require_commander_note": true, "require_content": true})
		_ok(off_prob.is_empty(), "官方构成校验通过：" + str(off.get("name", "")), " / ".join(off_prob))
		var off_norm: Dictionary = Schema.normalize_plan(off)
		_ok(not (off_norm["phases"][2]["board"] as Array).is_empty(), "官方构成后期有站位：" + str(off.get("name", "")))
	_ok(str(Official.find("official_sunset_ready").get("commander_id", "")) == "cm_my17pywdf9cv", "艾玛预备流挂在卡特兹名下")
	_ok(str(Official.find("official_zhulu_tactic").get("commander_id", "")) == "cm_my4gd5tms55r", "逐鹿战术牌流挂在梅京名下")
	_ok(str(Official.find("official_jiadali_entry").get("name", "")) == "加达里入场流" and str(Official.find("official_jiadali_entry").get("commander_id", "")) == "cm_my4gd5tms55r", "加达里入场流挂在梅京名下")
	_ok(str(Official.find("official_heluo_core").get("name", "")) == "米玛塔尔核心流" and str(Official.find("official_heluo_core").get("commander_id", "")) == "cm_my17pywdf9cv", "米玛塔尔核心流挂在卡特兹名下")
	_ok(str(Official.find("official_mimic_copy").get("name", "")) == "混编复制流" and str(Official.find("official_mimic_copy").get("commander_id", "")) == "cm_my4m99mtb0oh", "混编复制流挂在威洛普名下")
	_ok(str(Official.find("official_hive_guard").get("name", "")) == "母巢承伤流" and str(Official.find("official_hive_guard").get("commander_id", "")) == "cm_my1952uz0k3h", "母巢承伤流挂在巴瑟普名下")
	var covered_cmds: Dictionary = {}
	for off_v2 in off_all:
		covered_cmds[str((off_v2 as Dictionary).get("commander_id", ""))] = true
	for cmd_row in Kits.playable_commanders():
		var cmd_id := str(cmd_row.get("id", ""))
		_ok(covered_cmds.has(cmd_id), "每个指挥官至少有一套官方推荐：" + str(cmd_row.get("name", "")), "cid=" + cmd_id)

	# ── 2. 校验 / 归一 ────────────────────────────────────────────
	var plan := _sample_plan()
	_ok(Schema.validate_plan(plan).is_empty(), "标准构成校验通过", str(Schema.validate_plan(plan)))
	var bad := plan.duplicate(true)
	bad["name"] = "超过八个字的构成名字啊"
	_ok(not Schema.validate_plan(bad).is_empty(), "构成名 >8 字被拒")
	bad = plan.duplicate(true)
	bad["phases"][2]["board"][0]["row"] = 2
	_ok(not Schema.validate_plan(bad).is_empty(), "站位 row 越界被拒")
	bad = plan.duplicate(true)
	bad["phases"][2]["board"][1]["row"] = 8
	bad["phases"][2]["board"][1]["col"] = 5
	_ok(not Schema.validate_plan(bad).is_empty(), "站位同格重复被拒")
	bad = plan.duplicate(true)
	bad["supports"] = [SAMPLE_SUPPORT, SAMPLE_SUPPORT]
	_ok(not Schema.validate_plan(bad).is_empty(), "推荐支援牌重复被拒")
	bad = plan.duplicate(true)
	bad["follows"] = ["condor", "kestrel", "omen", "condor"]
	_ok(not Schema.validate_plan(bad).is_empty(), "关注超过 3 张被拒")
	bad = plan.duplicate(true)
	bad["follows"] = ["fx_nope"]
	_ok(not Schema.validate_plan(bad).is_empty(), "关注非法牌被拒")
	bad = plan.duplicate(true)
	bad["commander_note"] = ""
	_ok(not Schema.validate_plan(bad, {"require_commander_note": true}).is_empty(), "分享时指挥官描述必填")
	_ok(Schema.validate_plan(bad, {"require_commander_note": false}).is_empty(), "本地保存允许指挥官描述为空")

	var norm := Schema.normalize_plan({"name": " 草稿 ", "commander_id": "cm_my1952uz0k3h"})
	_ok(norm["source"] == "mine" and norm["phases"].size() == 3, "归一补全 source/phases")
	_ok(norm["phases"][0]["rounds"] == "1-3 回合" and norm["phases"][1]["rounds"] == "4-11 回合" and norm["phases"][2]["rounds"] == "12 回合以上", "默认阶段回合文本")
	var reb := Schema.apply_phase_bounds(norm, [4, 12])
	_ok(reb["phases"][0]["rounds"] == "1-4 回合" and reb["phases"][1]["rounds"] == "5-12 回合" and reb["phases"][2]["rounds"] == "13 回合以上", "自定义边界同步 rounds 文本")
	_ok(not Schema.validate_phase_bounds([5, 5]).is_empty(), "非法阶段边界被拒")

	# ── 3. 编辑页关注序列规则 ──────────────────────────────────────
	var f: Array = []
	f = Schema.push_follow_front(f, "condor")
	f = Schema.push_follow_front(f, "kestrel")
	f = Schema.push_follow_front(f, "omen")
	_ok(f == ["omen", "kestrel", "condor"], "新关注排最左、旧的在右")
	f = Schema.push_follow_front(f, SAMPLE_SUPPORT)
	_ok(f == [SAMPLE_SUPPORT, "omen", "kestrel"], "满 3 再加顶掉最右")
	_ok(Schema.remove_follow(f, "omen") == [SAMPLE_SUPPORT, "kestrel"], "移除后左移补位")

	# ── 4. 别名解析 ───────────────────────────────────────────────
	_ok(Alias.resolve_ship_ids("干将莫邪") == ["condor"], "王者英雄名→舰船唯一映射")
	_ok(Alias.resolve_ship_ids("赵云") == ["corax"], "赵云已定案→渡鸦级 corax", str(Alias.resolve_ship_ids("赵云")))
	_ok(Alias.resolve_commander_ids("镜") == ["cm_my4m99mtb0oh"], "棋手镜→威洛普")
	_ok(Alias.resolve_commander_ids("常小娥") == ["cm_my17pywdf9cv"], "棋手常小娥→卡特兹")
	_ok(Alias.resolve_commander_ids("白歌") == ["cm_my4gd5tms55r"], "棋手白歌→梅京")
	_ok(Alias.resolve_commander_ids("瑶妹") == ["cm_my1952uz0k3h"], "棋手瑶妹→巴瑟普")
	_ok(Alias.resolve_commander_ids("香香") == ["cm_my4gd5tms55r"], "棋手香香兜底→梅京")
	_ok(Alias.resolve_support_ids("防御领域").has(SAMPLE_SUPPORT), "王者天赋名→支援牌（ref_name）")
	_ok(Alias.resolve_effect_ids("核心到位").has(SAMPLE_EFFECT), "王者效果牌名→效应牌")
	_ok(Alias.resolve_commander_ids("不存在的棋手").is_empty(), "未知棋手返回空")

	# ── 5. 分享码文案 ─────────────────────────────────────────────
	_ok(Share.is_valid_code(CODE) and not Share.is_valid_code("SCFP-1234-5678"), "分享码必须是 15–20 位纯数字")
	var txt := Share.format_share_text("小灰灰", "测试构成", CODE)
	_ok(txt == "【星舰万象棋】【小灰灰】【测试构成】69264115695810672【复制构成码后，打开我的构成，点击导入按钮使用】", "分享文案格式与王者一致（换抬头）", txt)
	var parsed := Share.parse_share_text(txt)
	_ok(bool(parsed.ok) and parsed.code == CODE and parsed.author == "小灰灰" and parsed.name == "测试构成", "解析整段分享文案")
	var pure := Share.parse_share_text(" " + CODE + "\n")
	_ok(bool(pure.ok) and bool(pure.pure) and pure.code == CODE, "解析纯数字码")
	var vm := Share.parse_share_text("【王者万象棋】【EZ万象棋小灰灰】【嬴律雷霆战机】69864115695810672【复制阵容后，打开我的阵容，点击导入按钮使用】")
	_ok(not bool(vm.ok) and vm.reason == "other_game", "王者码被识别并拒绝")
	_ok(not bool(Share.parse_share_text("").ok) and not bool(Share.parse_share_text("乱写的").ok), "空/非法文本解析失败")
	_ok(Share.extract_code(txt) == CODE and Share.extract_code("乱写") == "", "extract_code 兼容")

	# ── 6. 本地存储：每指挥官 10 槽 ────────────────────────────────
	var tmp_path := "user://verify_fleet_plans_tmp.json"
	_cleanup(tmp_path)
	var store = Store.new(tmp_path)
	_ok(store.slot_limit() == 10, "每指挥官菜单板上限 10")
	var all_ok := true
	const TEST_CMD := "cm_my1952uz0k3h"
	for i in 10:
		var r: Dictionary = store.add_plan(TEST_CMD, plan, "mine_new")
		if not bool(r.get("ok", false)):
			all_ok = false
			print("  add #%d failed: %s" % [i + 1, str(r)])
	_ok(all_ok and store.slot_count(TEST_CMD) == 10, "同一指挥官可贴满 10 张菜单")
	var r11: Dictionary = store.add_plan(TEST_CMD, plan, "mine_new")
	_ok(not bool(r11.get("ok", true)) and r11.get("reason", "") == "slots_full", "第 11 张被槽满拒绝")
	var r_other: Dictionary = store.add_plan("cm_my17pywdf9cv", plan, "mine_new")
	_ok(bool(r_other.get("ok", false)) and store.slot_count("cm_my17pywdf9cv") == 1, "另一位指挥官有独立 10 槽")
	var first: Dictionary = store.my_plans(TEST_CMD)[0]
	var lid := str(first.get("local_id", ""))
	var p2 := plan.duplicate(true)
	p2["name"] = "改名测试"
	var upd: Dictionary = store.update_plan(TEST_CMD, lid, p2)
	_ok(bool(upd.get("ok", false)) and store.slot_count(TEST_CMD) == 10 and store.find_plan(TEST_CMD, lid).get("name", "") == "改名测试", "编辑已有条目不新增槽位")
	var fupd: Dictionary = store.set_follows(TEST_CMD, lid, ["omen", SAMPLE_EFFECT])
	_ok(bool(fupd.get("ok", false)) and store.find_plan(TEST_CMD, lid).get("follows", []) == ["omen", SAMPLE_EFFECT], "set_follows 更新关注牌")
	_ok(not bool(store.add_plan(TEST_CMD, {"name": "坏", "commander_id": TEST_CMD, "phases": [{}, {}, {}]}, "mine_new").get("ok", true)), "非法构成被拒")
	_ok(not bool(store.add_plan("nope", plan).get("ok", true)), "非法指挥官被拒")
	_ok(store.set_active(TEST_CMD, lid) and store.get_active_plan().get("name", "") == "改名测试", "设为当前使用构成")
	store.set_last_tab("mine")
	_ok(store.is_active(TEST_CMD, lid), "is_active 判断")
	var store2 = Store.new(tmp_path)
	_ok(store2.slot_count(TEST_CMD) == 10 and store2.get_active_plan().get("name", "") == "改名测试" and store2.get_last_tab() == "mine", "重新加载后持久化正确")
	_ok(store.remove_plan(TEST_CMD, lid) and store.slot_count(TEST_CMD) == 9 and not store.is_active(TEST_CMD, lid), "删除后释放槽位并清空当前")
	_ok(bool(store.add_plan(TEST_CMD, plan, "mine_import", CODE).get("ok", false)) and store.slot_count(TEST_CMD) == 10, "删除后又可补回 1 张")
	_cleanup(tmp_path)

	# 损坏存档回退 + .bad 备份
	var bad_path := "user://verify_fleet_plans_bad.json"
	_cleanup(bad_path)
	var wf := FileAccess.open(bad_path, FileAccess.WRITE)
	wf.store_string("{ this is not json")
	wf.close()
	var store_bad = Store.new(bad_path)
	_ok(store_bad.slot_count(TEST_CMD) == 0 and FileAccess.file_exists(ProjectSettings.globalize_path(bad_path + ".bad")), "损坏存档回退空档并备份 .bad")
	_cleanup(bad_path)

	# ── 7. 关注栏（最多 3、新左旧右、满 3 顶最右、不跨局、印量）──
	var bar = FollowBar.new()
	bar.load_from_follows(plan["follows"])
	_ok(bar.size() == 3, "从构成 follows 载入 3 张")
	var ids: Array = bar.entries().map(func(e): return str(e.id))
	_ok(ids == ["condor", SAMPLE_SUPPORT, SAMPLE_EFFECT], "载入顺序与 follows 左→右一致")
	var tg: Dictionary = bar.toggle("ship", "omen")
	ids = bar.entries().map(func(e): return str(e.id))
	_ok(bool(tg.followed) and tg.dropped == SAMPLE_EFFECT and ids == ["omen", "condor", SAMPLE_SUPPORT], "满 3 新关注排最左并顶掉最右")
	tg = bar.toggle("ship", "omen")
	ids = bar.entries().map(func(e): return str(e.id))
	_ok(not bool(tg.followed) and ids == ["condor", SAMPLE_SUPPORT], "再点已关注=取消并左移补位")
	bar.clear()
	_ok(bar.size() == 0, "新开一局/清空后不保留上局关注")
	var ms = MatchSystems.new()
	_ok(bar.display_text("ship", "condor", ms) == "14/14", "舰船显示 剩余/总印量（1阶 14/14）", bar.display_text("ship", "condor", ms))
	bar.follow("ship", "condor")
	ms.take_from_pool("condor", 5)
	_ok(bar.display_text("ship", "condor", ms) == "9/14", "买走 5 张后实时 9/14", bar.display_text("ship", "condor", ms))
	_ok(bar.display_text("support", SAMPLE_SUPPORT, ms) == "" and bar.display_text("effect", SAMPLE_EFFECT, ms) == "", "效应牌/支援牌不显示数字")
	bar.load_from_follows(["kestrel"])
	ids = bar.entries().map(func(e): return str(e.id))
	_ok(ids == ["kestrel"], "切构成按新 follows 重建（清掉之前手动关注）")

	print("RESULT passed=%d failed=%d" % [pass_n, fail_n])
	quit(1 if fail_n > 0 else 0)
