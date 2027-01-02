extends RefCounted
## 网站效应牌库快照（真源：https://xshy.top/design/effects.html 浏览器 localStorage）
## 由 运维/sync_effects_from_web.py 自动生成（2026-12-30，共 87 张，实装 50 张）。
## 未标 implemented 的卡只作数据保留，绝不进入商店/头彩/随机奖励池，避免发出无法生效的牌。

const SHOP_RATE_LOW := 0.10  # Lv.1-2 效应牌出现率
const SHOP_RATE_HIGH := 0.15 # Lv.3-6 效应牌出现率
const HIGH_EFFECT_TIERS := [4, 5]  # 支援牌「赛点」给的高阶效应牌品阶范围

const CARDS: Array = [
	{"id": "fx_mxsj0f8zuwcy", "name": "临时附甲板", "tier": 1, "buy_cost": 0, "type": "盖伦特", "sources": ["词条效果"], "text": "全体在场【盖伦特】舰船本回合获得25*本回合战场策略牌打出次数的临时装甲值", "implemented": false, "spec": {}},
	{"id": "fx_mxpu12pup07l", "name": "初级指挥官成长加速", "tier": 1, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "加速指挥官成长3点经验值", "implemented": false, "spec": {}},
	{"id": "fx_mxptzb9xg9ed", "name": "护卫舰兑换卷", "tier": 1, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "从随机3艘护卫舰中选择1艘。", "implemented": false, "spec": {}},
	{"id": "fx_mxt0oetrc336", "name": "核心到位", "tier": 1, "buy_cost": 0, "type": "米玛塔尔", "sources": ["词条效果"], "text": "【瞬消】指定一艘【米玛塔尔】舰船等级+2。", "implemented": true, "spec": {"kind": "faction_target_level", "req_faction": "米玛塔尔", "amount": 2, "target_mode": "ally_ship"}},
	{"id": "fx_mxpu3xfodwfb", "name": "3次刷新兑换卷", "tier": 1, "buy_cost": 1, "type": "通用", "sources": ["升级奖励"], "text": "获得3次免费加速轨道刷新次数", "implemented": false, "spec": {}},
	{"id": "fx_my355ej2clw4", "name": "舰船3选1", "tier": 1, "buy_cost": 3, "type": "通用", "sources": ["升级奖励"], "text": "从舰船库中3选1。", "implemented": false, "spec": {}},
	{"id": "fx_mxptwztwf929", "name": "舰船4选1", "tier": 1, "buy_cost": 3, "type": "通用", "sources": ["升级奖励"], "text": "从舰船库中4选1", "implemented": false, "spec": {}},
	{"id": "fx_mxr2v7wvh1h7", "name": "越级舰船兑换卷", "tier": 1, "buy_cost": 4, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "随机获得一艘比指挥官等级高1级的舰船（最高战列）", "implemented": true, "spec": {"kind": "grant_random_tier", "offset": 1, "max_tier": 5, "count": 1}},
	{"id": "fx_mxszhouzpex5", "name": "电容管理", "tier": 2, "buy_cost": 0, "type": "盖伦特", "sources": ["词条效果"], "text": "【瞬消】指定一艘【盖伦特】舰船，使其本回合电容值上限-5（每次使用该牌都会-5，上限-20）", "implemented": false, "spec": {}},
	{"id": "fx_mxszertbfpgy", "name": "舰船升级", "tier": 2, "buy_cost": 0, "type": "盖伦特", "sources": ["词条效果"], "text": "【瞬消】指定一艘在场舰船等级+4", "implemented": false, "spec": {}},
	{"id": "fx_mxszm61ttw04", "name": "舰船遴选", "tier": 2, "buy_cost": 0, "type": "盖伦特", "sources": ["词条效果"], "text": "【瞬消】随机获得1艘【盖伦特】舰船。", "implemented": false, "spec": {}},
	{"id": "fx_mxszjqp7jejq", "name": "集体提升", "tier": 2, "buy_cost": 0, "type": "盖伦特", "sources": ["词条效果"], "text": "【瞬消】所有在场己方舰船等级+1。", "implemented": false, "spec": {}},
	{"id": "fx_mxr30suwj6d0", "name": "驱逐舰兑换卷", "tier": 2, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "从随机3艘驱逐舰中选择1艘。", "implemented": false, "spec": {}},
	{"id": "fx_mxt1sqyldqdw", "name": "皇权加授", "tier": 2, "buy_cost": 1, "type": "艾玛", "sources": ["加速轨道"], "text": "指定1艘【艾玛】舰船，夺取【艾玛皇权】至多5级等级。", "implemented": true, "spec": {"kind": "royalty_seize", "req_faction": "艾玛", "amount": 5, "target_mode": "ally_ship"}},
	{"id": "fx_mxrjhhsvoi0h", "name": "协同升级", "tier": 2, "buy_cost": 1, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "指定1己方艘舰船等级+3，随机其他1艘己方舰船等级+2", "implemented": true, "spec": {"kind": "target_plus_random_level", "main": 3, "other": 2, "target_mode": "ally_ship"}},
	{"id": "fx_mxrjl2gdr8ed", "name": "二次预备", "tier": 2, "buy_cost": 2, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "指定一艘己方舰船，触发其【预备】效果", "implemented": true, "spec": {"kind": "trigger_prep", "target_mode": "ally_ship"}},
	{"id": "fx_mxt0riab86yq", "name": "核心充足", "tier": 2, "buy_cost": 2, "type": "米玛塔尔", "sources": ["加速轨道"], "text": "获得2张【核心到位】。", "implemented": true, "spec": {"kind": "grant_named_cards", "count": 2, "card_id": "fx_mxt0oetrc336"}},
	{"id": "fx_mxr9zueuuoly", "name": "返场", "tier": 2, "buy_cost": 2, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "指定一艘舰船，触发其【入场】效果", "implemented": true, "spec": {"kind": "replay_entry", "target_mode": "ally_ship"}},
	{"id": "fx_mxt1fwphkxyn", "name": "入世", "tier": 3, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "获得2艘带有【入场】效果的舰船。", "implemented": false, "spec": {}},
	{"id": "fx_mxt0x0fjfw37", "name": "定制核心", "tier": 3, "buy_cost": 0, "type": "米玛塔尔", "sources": ["词条效果"], "text": "【瞬消】指定1艘【米玛塔尔】舰船等级+4。", "implemented": false, "spec": {}},
	{"id": "fx_mxrk0wxfov8t", "name": "巡洋舰兑换卷", "tier": 3, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "从随机3艘巡洋舰选择1艘。", "implemented": false, "spec": {}},
	{"id": "fx_mxszni88vzk3", "name": "民主呼声", "tier": 3, "buy_cost": 0, "type": "盖伦特", "sources": ["升级奖励"], "text": "获得2艘随机【盖伦特】舰船。", "implemented": false, "spec": {}},
	{"id": "fx_mxt0uqb2l13r", "name": "独立自主", "tier": 3, "buy_cost": 0, "type": "米玛塔尔", "sources": ["升级奖励"], "text": "获得2艘随机【米玛塔尔】舰船。", "implemented": false, "spec": {}},
	{"id": "fx_mxt1w185jvt8", "name": "皇权至上", "tier": 3, "buy_cost": 0, "type": "艾玛", "sources": ["升级奖励"], "text": "获得2张随机【艾玛】舰船牌。", "implemented": true, "spec": {"kind": "grant_faction_ships", "faction": "艾玛", "count": 2}},
	{"id": "fx_mxt0ikbbegrr", "name": "秩序之光", "tier": 3, "buy_cost": 0, "type": "加达里", "sources": ["升级奖励"], "text": "获得2艘随机【加达里】舰船。", "implemented": false, "spec": {}},
	{"id": "fx_mxt1h2jiqdcu", "name": "预备役", "tier": 3, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "获得2艘带有【预备】效果的舰船。", "implemented": false, "spec": {}},
	{"id": "fx_mxrkbihv51tf", "name": "高级指挥官成长加速", "tier": 3, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "加速指挥官成长4点经验值", "implemented": false, "spec": {}},
	{"id": "fx_mxrk3k5vpsm7", "name": "4次刷新兑换卷", "tier": 3, "buy_cost": 2, "type": "通用", "sources": ["升级奖励"], "text": "获得4次免费加速轨道刷新次数", "implemented": false, "spec": {}},
	{"id": "fx_mxt1btbs6brj", "name": "势力大团结", "tier": 3, "buy_cost": 2, "type": "通用", "sources": ["加速轨道"], "text": "指定1艘舰船等级+2，场上己方每多一艘势力来源的舰船，多触发1次该效果。", "implemented": true, "spec": {"kind": "multi_trigger_level", "amount": 2, "target_mode": "ally_ship"}},
	{"id": "fx_mxt0fnrunhm2", "name": "将星轮转", "tier": 3, "buy_cost": 2, "type": "加达里", "sources": ["加速轨道"], "text": "指定1艘【加达里】舰船与最近的【加达里】舰船交换等级。", "implemented": true, "spec": {"kind": "swap_levels_nearest", "req_faction": "加达里", "target_mode": "ally_ship"}},
	{"id": "fx_mxt1y4xs2ijf", "name": "皇权拥护", "tier": 3, "buy_cost": 2, "type": "艾玛", "sources": ["加速轨道"], "text": "【艾玛皇权】等级+2，场上每有1艘【艾玛】舰船该效果多触发1次。", "implemented": true, "spec": {"kind": "royalty_burst", "amount": 2}},
	{"id": "fx_mxrkgjrt99q5", "name": "高级协同升级", "tier": 3, "buy_cost": 2, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "指定1艘己方舰船等级+4，随机1艘己方舰船等级+3。", "implemented": true, "spec": {"kind": "target_plus_random_level", "main": 4, "other": 3, "target_mode": "ally_ship"}},
	{"id": "fx_mxrk9n95i6qq", "name": "势力响应", "tier": 3, "buy_cost": 3, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "指定1艘舰船，随机获得该势力所属的随机1艘舰船（阶数不超过指挥官等级）", "implemented": true, "spec": {"kind": "faction_ship_draw", "target_mode": "ally_ship"}},
	{"id": "fx_mxrkl3glmhtq", "name": "舰船移除", "tier": 3, "buy_cost": 3, "type": "通用", "sources": ["升级奖励"], "text": "指定1艘在场己方舰船将其移除，并将其【真实等级】转移至随机1艘在场其他己方舰船", "implemented": false, "spec": {}},
	{"id": "fx_mxrk7tmhrx2i", "name": "舰船5选2", "tier": 3, "buy_cost": 4, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "从随机的5艘舰船中选择2艘", "implemented": true, "spec": {"kind": "offers_grant", "offer_kind": "ship", "offer_tiers": [1, 2, 3, 4, 5], "offer_count": 5, "uses": 2}},
	{"id": "fx_mxrksx6ae8la", "name": "随机复刻", "tier": 3, "buy_cost": 4, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "随机获得1艘在场的己方舰船", "implemented": true, "spec": {"kind": "copy_random_board"}},
	{"id": "fx_mxrkur47inm3", "name": "战列巡洋舰兑换卷", "tier": 4, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "从随机3艘战列巡洋舰中选择1艘。", "implemented": true, "spec": {"kind": "offers_grant", "offer_kind": "ship", "offer_tiers": [4], "offer_count": 3, "uses": 1}},
	{"id": "fx_mxt0xxknwh27", "name": "明知陨落", "tier": 4, "buy_cost": 0, "type": "米玛塔尔", "sources": ["升级奖励"], "text": "获得2艘带【殉爆】的舰船。", "implemented": false, "spec": {}},
	{"id": "fx_mxsiimd0yhwj", "name": "科技提升", "tier": 4, "buy_cost": 0, "type": "通用", "sources": ["词条效果"], "text": "指定1艘在场舰船，使其科技等级+1。", "implemented": true, "spec": {"kind": "tech_upgrade", "progress": 3, "target_mode": "ally_ship"}},
	{"id": "fx_mxt1loyzcd2g", "name": "突击手", "tier": 4, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "获得2艘带有【突击】效果的舰船。", "implemented": false, "spec": {}},
	{"id": "fx_mxszv2zxemex", "name": "高级临时附甲板", "tier": 4, "buy_cost": 0, "type": "盖伦特", "sources": ["词条效果"], "text": "【瞬消】全体在场【盖伦特】舰船本回合获得50*本回合战场策略牌打出次数的临时装甲值", "implemented": false, "spec": {}},
	{"id": "fx_mxszqp5m2c9x", "name": "高级舰船升级", "tier": 4, "buy_cost": 0, "type": "盖伦特", "sources": ["词条效果"], "text": "【瞬消】指定1艘舰船等级+8", "implemented": false, "spec": {}},
	{"id": "fx_mxt05er0emk3", "name": "高级舰船遴选", "tier": 4, "buy_cost": 0, "type": "盖伦特", "sources": ["词条效果"], "text": "【瞬消】从3艘【盖伦特】舰船中选择1艘。", "implemented": false, "spec": {}},
	{"id": "fx_mxszqeldhstz", "name": "高级集体提升", "tier": 4, "buy_cost": 0, "type": "盖伦特", "sources": ["词条效果"], "text": "【瞬消】所有在场己方舰船等级+2。", "implemented": false, "spec": {}},
	{"id": "fx_mxt1ocu0l8c3", "name": "势力祝愿", "tier": 4, "buy_cost": 2, "type": "通用", "sources": ["加速轨道"], "text": "在场各势力中的随机1艘舰船等级+4。", "implemented": true, "spec": {"kind": "each_faction_boost", "amount": 4}},
	{"id": "fx_mxrkxg44vykl", "name": "急速成长", "tier": 4, "buy_cost": 2, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "使在场等级最低的1艘己方舰船的等级+9。", "implemented": true, "spec": {"kind": "lowest_level_boost", "amount": 9}},
	{"id": "fx_mxszow06kayh", "name": "战场策略", "tier": 4, "buy_cost": 2, "type": "盖伦特", "sources": ["加速轨道"], "text": "随机获得2张【战场策略牌】", "implemented": true, "spec": {"kind": "grant_strategy_cards", "count": 2}},
	{"id": "fx_mxt0zujqlkh3", "name": "振奋人心", "tier": 4, "buy_cost": 2, "type": "米玛塔尔", "sources": ["加速轨道"], "text": "指定1艘在场己方舰船，获得自身品阶*3的【临时等级】", "implemented": true, "spec": {"kind": "temp_level_by_tier", "mult": 3, "target_mode": "ally_ship"}},
	{"id": "fx_mxt0m1a35ekn", "name": "入局", "tier": 4, "buy_cost": 3, "type": "加达里", "sources": ["加速轨道"], "text": "从3艘带【入场】的舰船中选择1艘。", "implemented": true, "spec": {"kind": "offers_grant", "offer_kind": "entry_ship", "offer_count": 3, "uses": 1}},
	{"id": "fx_mxt1iws2yq0x", "name": "等级转移", "tier": 4, "buy_cost": 3, "type": "通用", "sources": ["加速轨道"], "text": "指定1艘在场己方舰船，转移最近1名己方舰船的等级（最多10级，不包括【临时等级】）", "implemented": true, "spec": {"kind": "transfer_level", "max_amount": 10, "target_mode": "ally_ship"}},
	{"id": "fx_mxt20g96dty3", "name": "皇家秘藏", "tier": 4, "buy_cost": 5, "type": "艾玛", "sources": ["加速轨道"], "text": "从5件艾玛专属装备中随机获得1件（不会重复获得，即最多触发5次）。", "implemented": true, "spec": {"kind": "royal_treasure"}},
	{"id": "fx_mxrl11mv3a2v", "name": "装备重领", "tier": 4, "buy_cost": 5, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "指定1艘舰船，掠去其所有装备，随机获得对应数量+1的基础装备。", "implemented": true, "spec": {"kind": "strip_regear", "target_mode": "ally_ship"}},
	{"id": "fx_mxrl4jaj93gw", "name": "战列舰兑换卷", "tier": 5, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "从随机3艘战列舰当中选择1艘。", "implemented": true, "spec": {"kind": "offers_grant", "offer_kind": "ship", "offer_tiers": [5], "offer_count": 3, "uses": 1}},
	{"id": "fx_mxrlmkzufj9o", "name": "星币补充", "tier": 5, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "获得5星币。", "implemented": false, "spec": {}},
	{"id": "fx_mxsg9r4o5m3t", "name": "精品宝箱", "tier": 5, "buy_cost": 0, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "【高级装备】或【战场支援牌】3选1", "implemented": true, "spec": {"kind": "offers_grant", "offer_kind": "equip", "min_quality": 2, "offer_count": 3, "uses": 1}},
	{"id": "fx_mxt071fzh0z1", "name": "高级电容管理", "tier": 5, "buy_cost": 0, "type": "盖伦特", "sources": ["词条效果"], "text": "【瞬消】指定一艘【盖伦特】舰船，使其本回合电容值上限-10（每次使用该牌都会-5，上限-40）", "implemented": false, "spec": {}},
	{"id": "fx_mxt0n2rwmf0j", "name": "充电完成", "tier": 5, "buy_cost": 1, "type": "加达里", "sources": ["加速轨道"], "text": "指定1艘【加达里】舰船，下回合战斗开始后立即释放技能。", "implemented": true, "spec": {"kind": "next_cast_full_cap", "req_faction": "加达里", "target_mode": "ally_ship"}},
	{"id": "fx_mxrlki7jva1r", "name": "开局爆燃", "tier": 5, "buy_cost": 1, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "指定1艘舰船，在回合开始15秒内，可以无视电容量释放技能。", "implemented": true, "spec": {"kind": "burst_cap", "seconds": 15, "target_mode": "ally_ship"}},
	{"id": "fx_mxsfwpr81593", "name": "装备售出", "tier": 5, "buy_cost": 1, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "指定1艘舰船，将其所有装备售出，售出1件获得4星币，2件获得1张【升级勋章】，3级获得1张【精品盲盒】", "implemented": false, "spec": {}},
	{"id": "fx_mxt0dav6y99t", "name": "战场老将", "tier": 5, "buy_cost": 2, "type": "盖伦特", "sources": ["加速轨道"], "text": "指定一艘已升级T2的【盖伦特】舰船，获得1艘该舰船。", "implemented": true, "spec": {"kind": "copy_t2_faction", "req_faction": "盖伦特", "target_mode": "ally_ship"}},
	{"id": "fx_mxsf2zwqj05r", "name": "全军预备", "tier": 5, "buy_cost": 3, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "立刻触发在场己方舰船的【预备】效果。", "implemented": true, "spec": {"kind": "all_prep"}},
	{"id": "fx_mxsg438rs0c6", "name": "同阶同升", "tier": 5, "buy_cost": 3, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "指定1艘舰船，场上其他与其同阶的舰船一起等级+4", "implemented": true, "spec": {"kind": "same_tier_boost", "amount": 4, "target_mode": "ally_ship"}},
	{"id": "fx_mxt1qwuov3iw", "name": "有教无类", "tier": 5, "buy_cost": 3, "type": "通用", "sources": ["加速轨道"], "text": "随机获得1张场上主要势力所属的效应牌。", "implemented": true, "spec": {"kind": "major_faction_effect_card"}},
	{"id": "fx_mxrlh84z2r2g", "name": "集群入场", "tier": 5, "buy_cost": 3, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "立刻触发所有在场己方舰船【入场】效果", "implemented": true, "spec": {"kind": "replay_all_entry"}},
	{"id": "fx_mxrlnns6tz07", "name": "势力召唤", "tier": 5, "buy_cost": 4, "type": "通用", "sources": ["加速轨道", "升级奖励"], "text": "指定1艘舰船，从该舰船所属势力的3艘舰船中选择1艘到队列中。", "implemented": true, "spec": {"kind": "faction_offers_target", "offer_count": 3, "target_mode": "ally_ship"}},
	{"id": "fx_mxsg0xgi96co", "name": "等级承接", "tier": 5, "buy_cost": 4, "type": "通用", "sources": ["升级奖励"], "text": "下场战斗开始后，随机1艘舰船获得敌方当前等级最高的1艘舰船的一半等级（包含【临时等级】）", "implemented": false, "spec": {}},
	{"id": "fx_mxrlctjp27tx", "name": "等级抽取", "tier": 5, "buy_cost": 4, "type": "通用", "sources": ["升级奖励"], "text": "指定1艘10级以上在场己方舰船，将其等级随机分配给在场3艘【真实等级】最低的舰船（不会分配给同1艘舰船）", "implemented": false, "spec": {}},
	{"id": "fx_mxt08jwr8rzw", "name": "外置加强型无人机", "tier": 5, "buy_cost": 5, "type": "盖伦特", "sources": ["加速轨道"], "text": "获得1件【盖伦特】舰船可装备的【外置无人机挂仓】：战斗开始后，放出两架加强型无人机，继承该舰船1/3等级（四舍五入取整数，就高不就低）", "implemented": false, "spec": {}},
	{"id": "fx_mxt13hmi0p4p", "name": "无惧陨落", "tier": 5, "buy_cost": 7, "type": "米玛塔尔", "sources": ["加速轨道"], "text": "获得1件【米玛塔尔】舰船可装备的【核心保护装置】：装备后在首次被击毁以后，核心保护生效，可再次出现在战场上，保留完整的结构值和一半的装甲值。", "implemented": false, "spec": {}},
	{"id": "fx_mxsieu3eqpey", "name": "一分为四", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "随机从5艘巡洋、战巡、战列舰船中，选择1艘，并使其一分为四。", "implemented": true, "spec": {"kind": "offers_grant", "offer_kind": "ship", "offer_tiers": [3, 4, 5], "offer_count": 5, "uses": 1, "grant_count": 4}},
	{"id": "fx_mxsitbxftfae", "name": "免费轨道", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "本回合刷新加速轨道不消耗星币。", "implemented": true, "spec": {"kind": "free_track"}},
	{"id": "fx_mxshyaj54iap", "name": "变废为宝", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "指定在场护卫、驱逐、巡洋舰船变为不在场的战列舰，使其升为T2，并保留当前等级（包括【临时等级】）", "implemented": true, "spec": {"kind": "turn_to_battleship", "target_mode": "ally_ship"}},
	{"id": "fx_mxsi1mjqxzxa", "name": "应劫而生", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "指挥官的生命值变为1，随机获得10张【战场效应牌】（不包括【战场策略牌】）", "implemented": true, "spec": {"kind": "desperation", "hp": 1, "count": 10}},
	{"id": "fx_mxsi9gzrw1j4", "name": "急速提升", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "指定1艘舰船升级+20，之后每过1回合，回合开始时等级+10。", "implemented": true, "spec": {"kind": "cumulative_growth", "now": 20, "per_round": 10, "target_mode": "ally_ship"}},
	{"id": "fx_mxsgeyryb8av", "name": "急速量产", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "随机获得3艘相同的场上舰船。", "implemented": false, "spec": {}},
	{"id": "fx_mxsicyofhbj7", "name": "战列天降", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "获得随机4张【战列舰兑换卷】", "implemented": true, "spec": {"kind": "grant_named_cards", "count": 4, "card_id": "fx_mxrl4jaj93gw"}},
	{"id": "fx_mxsi9lzmbmho", "name": "星币大礼包", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "随机获得10到20星币。", "implemented": true, "spec": {"kind": "coin_jackpot", "min_coins": 10, "max_coins": 20}},
	{"id": "fx_mxsinhe9btdf", "name": "星辰不灭", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "获得两张【紧急损控控制】装备牌，在你的指挥官生命值低于0时，紧急回升至1，使其不会在当前回合淘汰。", "implemented": false, "spec": {}},
	{"id": "fx_mxsgcctqw6el", "name": "深空遗珠", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "随机获得1张其他6阶战场效应牌", "implemented": true, "spec": {"kind": "random_other_high_effect", "min_tier": 6, "max_tier": 6, "exclude_self": true, "count": 1}},
	{"id": "fx_mxsi7rrbwmhq", "name": "爆燃无极限", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["升级奖励", "头彩"], "text": "获得3张【开局爆燃】。", "implemented": true, "spec": {"kind": "grant_named_cards", "count": 3, "card_id": "fx_mxrlki7jva1r"}},
	{"id": "fx_mxsilt9gekpb", "name": "生力军", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "可上阵舰船数量+1。", "implemented": true, "spec": {"kind": "board_capacity", "amount": 1}},
	{"id": "fx_mxsikwuvpy4u", "name": "科技大提速", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "获得3张【科技提升】", "implemented": true, "spec": {"kind": "grant_named_cards", "count": 3, "card_id": "fx_mxsiimd0yhwj"}},
	{"id": "fx_mxsgiq9qsg4y", "name": "紧急提升", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "指挥官等级+1，若已满级，则获得10星币。", "implemented": true, "spec": {"kind": "commander_level_up"}},
	{"id": "fx_mxsiy6mqorju", "name": "群星闪耀时", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "己方在场所有舰船等级+10，若持有在手不打出，则每回合等级再+5。", "implemented": true, "spec": {"kind": "star_shine", "amount": 10}},
	{"id": "fx_mxsgkhc6talj", "name": "翻云覆雨", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["头彩"], "text": "获得随机4张5阶效应牌", "implemented": true, "spec": {"kind": "random_effect_bundle", "min_tier": 5, "max_tier": 5, "count": 4}},
	{"id": "fx_mxsi5p9ck4h2", "name": "装备库", "tier": 6, "buy_cost": 0, "type": "通用", "sources": ["升级奖励"], "text": "随机获得3张基础装备牌。", "implemented": false, "spec": {}},
	{"id": "fx_mxsiuxoww3dn", "name": "群星所望", "tier": 6, "buy_cost": 1, "type": "通用", "sources": ["头彩"], "text": "指定1艘在场舰船，转移其他在场舰船各10级到自身。", "implemented": true, "spec": {"kind": "absorb_levels", "max_per": 10, "target_mode": "ally_ship"}},
]

static func find(card_id: String) -> Dictionary:
	for c: Dictionary in CARDS:
		if c.id == card_id:
			return c
	return {}


static func shop_rate(level: int) -> float:
	return SHOP_RATE_LOW if level <= 2 else SHOP_RATE_HIGH


static func shop_pool() -> Array:
	var out: Array = []
	for c: Dictionary in CARDS:
		if c.implemented and c.sources.has("加速轨道"):
			out.append(c)
	return out


static func auction_pool() -> Array:
	var out: Array = []
	for c: Dictionary in CARDS:
		if c.implemented and int(c.tier) == 6 and c.sources.has("头彩"):
			out.append(c)
	return out


static func high_pool(min_tier: int = 4, max_tier: int = 5, exclude_id: String = "") -> Array:
	var out: Array = []
	for c: Dictionary in CARDS:
		if c.implemented and int(c.tier) >= min_tier and int(c.tier) <= max_tier \
				and c.id != exclude_id and not str(c.name).contains("策略") and str(c.name) != "战场策略":
			out.append(c)
	return out
