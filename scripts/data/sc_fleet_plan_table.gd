extends RefCounted

## 星舰万象棋 · 官方推荐「舰队构成」表（进包）
##
## [WHY] `data/` 目录有 .gdignore，官方表只能放 scripts/data/。
## [WHY] 不写 class_name：热更 pck 不能更新全局类表，调用方一律 preload 本路径。
## [SRC] 四套搬运自王者万象棋 S1「官方入门 5 套」（大河流域在 52 船里无对应势力，大河图腾流不采用；S2 开服后官方接口已清 S1 码，
##       故取 S1 存档：新手流 JSON（站位/装备/运营阶段）+ S1 玩法笔记（天赋/棋手/技巧）），
##       英雄名按 sc_fleet_alias.gd 映射成我方 ship id；文案已改写成我方舰船名与关键词
##       （整备→预备、登场→入场、古币→核心、觉醒→科技升级、阿科米亚核心→艾玛皇权、战术牌→策略牌）。
## [NOTE] 棋子站位：王者 7 列 positionX(0..6) + 4 排 positionZ(0 后排..3 前排)
##       → 我方 11 列 row 7..10：col = X + 2，row = 10 - Z。字段口径与 sc_fleet_schema.gd 一致。

const PLANS: Array = [
	{
		"id": "official_sunset_ready",
		"source": "official",
		"name": "艾玛预备流",
		"summary": "以养成艾玛皇权为主的构成，操作简单，凑齐核心舰船后全员自动成长",
		"commander_id": "cm_my17pywdf9cv",
		"cover": "maller",
		"phase_bounds": [2, 7],
		"thoughts": {
			"idea": "先驱者级【接敌】触发友舰【预备】，惩罚者级、强制者级、检察官级、暴君级靠【预备】堆艾玛皇权；开战时皇权以临时等级分给艾玛舰船，暴君级吃等级当核心输出。",
			"position": "先驱者级顶前排抗伤；暴君级放后排角落，用其他舰船包住防【闪现】；灾难级、奥格诺级、检察官级站后排输出与辅助。",
			"equip": "暴君级：电容回充器、护盾穿透聚焦器、自适应护盾增强器；先驱者级：损伤控制模块、舰队防御指挥模块、护盾回充增量器。",
			"counter": "决赛只留先驱者级和一名主C，让皇权等级集中。",
		},
		"phases": [
			{
				"key": "early",
				"board": [{"ship": "punisher", "row": 7, "col": 5}],
				"bench": [],
				"note": "开局先买惩罚者级：【预备】每回合给艾玛皇权+2级，最稳的前期过渡；第 2 回合升 2 级。",
			},
			{
				"key": "mid",
				"board": [
					{"ship": "punisher", "row": 7, "col": 4},
					{"ship": "coercer", "row": 7, "col": 5},
					{"ship": "maller", "row": 10, "col": 2},
					{"ship": "augoror", "row": 10, "col": 3},
					{"ship": "inquisitor", "row": 10, "col": 4},
				],
				"bench": [],
				"note": "回合3-4先买检察官级、强制者级；第一次拍卖优先拿奥格诺级和暴君级；回合4升3级，其余位置都用带【预备】的艾玛舰，核心输出选暴君级；5-7回合继续合成，优先科技升级奥格诺级和暴君级。",
			},
			{
				"key": "late",
				"board": [
					{"ship": "punisher", "row": 7, "col": 4},
					{"ship": "coercer", "row": 7, "col": 5},
					{"ship": "harbinger", "row": 7, "col": 6},
					{"ship": "maller", "row": 10, "col": 2},
					{"ship": "augoror", "row": 10, "col": 3},
					{"ship": "inquisitor", "row": 10, "col": 4},
					{"ship": "apocalypse", "row": 10, "col": 8},
				],
				"bench": ["abaddon"],
				"note": "第二次拍卖优先拿灾难级和先驱者级；回合8-11升到5级，主找灾难级（皇权升级时能多给等级）和先驱者级；12回合后若还有空位可补地狱天使级（露娜）多触发【预备】。",
			},
		],
		"supports": ["sp_auto_636104", "sp_auto_636117"],
		"supports_note": "皇家整备敕令（智能装甲）让【预备】多触发，撤编归权（能量汲取）卖舰换皇权。",
		"effects": ["fx_mxt1sqyldqdw", "fx_mxt1y4xs2ijf", "fx_mxsf2zwqj05r"],
		"effects_note": "皇权加授、皇权拥护堆艾玛皇权；全军预备一口气再触发全员【预备】。",
		"follows": [],
		"equips": ["eq_mxy4up8xl89m", "eq_mxy5263fg6ak", "eq_mxy4edqc54px", "eq_mxy4r2ccgnrb", "eq_mxy4o0yald1d", "eq_mxy4rfssn6ja"],
		"commander_note": "卡特兹的王之财富、封爵给全队加永久等级，与艾玛皇权的成长同路。",
	},
	{
		"id": "official_zhulu_tactic",
		"source": "official",
		"name": "逐鹿战术牌流",
		"summary": "全员产战术牌喂等级，让装备最多的狂怒者级一路吃成核心。",
		"commander_id": "cm_my4gd5tms55r",
		"cover": "vexor",
		"phase_bounds": [3, 7],
		"thoughts": {
			"idea": "西施、白起、老夫子、庄周、鲁班七号产的战术牌（舰船升级、电容管理、舰船遴选）每打出一张，阿尔格斯级就给装备最多的盖伦特舰加等级，装备全堆狂怒者级。",
			"position": "促进级、弥尔米顿级顶前排；纳维达斯级、阿尔格斯级、布鲁提克斯级、狂怒者级、万王宝座级放后排。",
			"equip": "狂怒者级：毁伤弹道系统、自适应护盾增强器、电容回充器；促进级：损伤控制模块、护盾回充增量器、外挂式装甲板。",
			"counter": "阿尔格斯级只给装备最多的舰升，别让别人装备数追上狂怒者级。",
		},
		"phases": [
			{
				"key": "early",
				"board": [{"ship": "algos", "row": 10, "col": 3}],
				"bench": [],
				"note": "开局用任意低费舰过渡，第 2 回合升 2 级开始找阿尔格斯级（芈月），她是全队的等级发动机。",
			},
			{
				"key": "mid",
				"board": [
					{"ship": "catalyst", "row": 7, "col": 4},
					{"ship": "navitas", "row": 10, "col": 2},
					{"ship": "algos", "row": 10, "col": 3},
					{"ship": "brutix", "row": 10, "col": 4},
				],
				"bench": [],
				"note": "回合4-7升3级，找阿尔格斯级、布鲁提克斯级、纳维达斯级、促进级，优先科技升级阿尔格斯级；期间升 4 级。",
			},
			{
				"key": "late",
				"board": [
					{"ship": "catalyst", "row": 7, "col": 4},
					{"ship": "myrmidon", "row": 7, "col": 5},
					{"ship": "navitas", "row": 10, "col": 2},
					{"ship": "algos", "row": 10, "col": 3},
					{"ship": "brutix", "row": 10, "col": 4},
					{"ship": "vexor", "row": 10, "col": 5},
					{"ship": "megathron", "row": 10, "col": 6},
				],
				"bench": [],
				"note": "回合8-11升5级，主找狂怒者级、弥尔米顿级、万王宝座级，优先科技升级阿尔格斯级、布鲁提克斯级、促进级；12回合后补齐七艘。",
			},
		],
		"supports": ["sp_auto_636403", "sp_auto_636417"],
		"supports_note": "后勤补给（令行如流）每回合多拿战术牌；全自动工厂（春风化雨）稳定补盖伦特舰。",
		"effects": ["fx_mxt1iws2yq0x", "fx_mxrkxg44vykl", "fx_mxrksx6ae8la"],
		"effects_note": "等级转移把等级匀给主C；急速成长拉起低等级舰；随机复刻补同名牌。",
		"follows": [],
		"equips": ["eq_mxy4a9b04la1", "eq_mxy4edqc54px", "eq_mxy4up8xl89m", "eq_mxy4r2ccgnrb", "eq_mxy4rfssn6ja", "eq_mxy4lzleyzrf"],
		"commander_note": "梅京的合流计数攒【小额投资】，经济滚起来喂高星主C。",
	},
	{
		"id": "official_jiadali_entry",
		"source": "official",
		"name": "加达里入场流",
		"summary": "以幼龙级为核心的【入场】构成，低阶舰互相拉等级，适合新手。",
		"commander_id": "cm_my4gd5tms55r",
		"cover": "drake",
		"phase_bounds": [3, 10],
		"thoughts": {
			"idea": "矮脚鸡级、渡鸦级、巨鸟级、狞獾级、乌鸦级靠【入场】互相拉等级，幼龙级每看到一次【入场】就给随机3艘加等级，越打越滚雪球。",
			"position": "渡鸦级、巨鸟级、狞獾级、乌鸦级、鹏鲲级放前排；矮脚鸡级、幼龙级站后排，幼龙级用其他舰围住防【闪现】。",
			"equip": "鹏鲲级：近防反应装甲、毁伤弹道系统、护盾回充增量器。",
			"counter": "后期换掉茶隼级，把等级转给鹏鲲级当主C。",
		},
		"phases": [
			{
				"key": "early",
				"board": [
					{"ship": "kestrel", "row": 10, "col": 2},
					{"ship": "bantam", "row": 8, "col": 4},
					{"ship": "corax", "row": 8, "col": 5},
					{"ship": "caracal", "row": 7, "col": 6},
				],
				"bench": [],
				"note": "开局优先买茶隼级（孙尚香）；第 2 回合升 2 级，先补矮脚鸡级（蔡文姬）：之后每用一张【加达里】舰船牌都升等级；搭配渡鸦级（赵云）和狞獾级（曹操），第一次拍卖优先拿矮脚鸡级、狞獾级、渡鸦级。",
			},
			{
				"key": "mid",
				"board": [
					{"ship": "kestrel", "row": 10, "col": 2},
					{"ship": "drake", "row": 10, "col": 3},
					{"ship": "moa", "row": 8, "col": 3},
					{"ship": "bantam", "row": 8, "col": 4},
					{"ship": "corax", "row": 8, "col": 5},
					{"ship": "caracal", "row": 7, "col": 6},
				],
				"bench": [],
				"note": "回合4-5升3级，继续找矮脚鸡级和狞獾级并优先科技升级；3级后养巨鸟级（貂蝉）当输出；6-7回合升4级找核心幼龙级（小乔），不断打出带【入场】的舰船牌拉全队等级；第二次拍卖优先拿鹏鲲级（吕布）、乌鸦级（周瑜）。",
			},
			{
				"key": "late",
				"board": [
					{"ship": "raven", "row": 7, "col": 4},
					{"ship": "rokh", "row": 7, "col": 5},
					{"ship": "caracal", "row": 7, "col": 6},
					{"ship": "moa", "row": 8, "col": 3},
					{"ship": "bantam", "row": 8, "col": 4},
					{"ship": "corax", "row": 8, "col": 5},
					{"ship": "drake", "row": 10, "col": 3},
				],
				"bench": [],
				"note": "5级后主找鹏鲲级（吕布），吸血与坦度都是后期主力；可用效应牌把低阶舰的等级转给鹏鲲级；茶隼级后期换掉。",
			},
		],
		"supports": ["sp_auto_636304", "sp_auto_681015"],
		"supports_note": "士气鼓舞让【入场】额外给加达里加等级；双发入场每回合补带【入场】的舰船。",
		"effects": ["fx_mxt0m1a35ekn", "fx_mxt0fnrunhm2", "fx_mxt1iws2yq0x"],
		"effects_note": "入局补带【入场】的舰船；将星轮转、等级转移把低阶舰等级换给鹏鲲级。",
		"follows": [],
		"equips": ["eq_mxy4hf311q9k", "eq_mxy4a9b04la1", "eq_mxy4rfssn6ja"],
		"commander_note": "白歌对应梅京：合流计数攒【小额投资】，经济滚起来喂高星幼龙级。",
	},
	{
		"id": "official_heluo_core",
		"source": "official",
		"name": "米玛塔尔核心流",
		"summary": "以长尾鲛级为单核，靠【预备】不断产核心把等级养起来，后期强力。",
		"commander_id": "cm_my17pywdf9cv",
		"cover": "thrasher",
		"phase_bounds": [4, 8],
		"thoughts": {
			"idea": "爆发级、断崖级、镰刀级、暴风级全是【预备】产核心，弯刀级和伐木者级靠【殉爆】配合，核心全喂长尾鲛级，飓风级兜底吃【殉爆】阵亡成长。",
			"position": "弯刀级、断崖级、镰刀级、伐木者级顶前排；长尾鲛级、爆发级、飓风级、暴风级放后排，长尾鲛级缩角落保命。",
			"equip": "长尾鲛级：回转稳定器、毁伤弹道系统、自适应护盾增强器；断崖级：外挂式装甲板、大型电容电池组、护盾回充增量器。",
			"counter": "核心优先全喂长尾鲛级，保住它比堆前排更重要。",
		},
		"phases": [
			{
				"key": "early",
				"board": [
					{"ship": "burst", "row": 10, "col": 3},
					{"ship": "talwar", "row": 7, "col": 4},
					{"ship": "slasher", "row": 7, "col": 5},
				],
				"bench": [],
				"note": "回合1先买爆发级（李元芳）和伐木者级（苏烈）保战力，第 2 回合升 2 级；3-4 回合刷新商店找长尾鲛级（百里玄策）和弯刀级（盾山），用核心把长尾鲛级等级拉高；第一次拍卖优先拿长尾鲛级，其次断崖级、弯刀级。",
			},
			{
				"key": "mid",
				"board": [
					{"ship": "talwar", "row": 7, "col": 4},
					{"ship": "scythe", "row": 7, "col": 5},
					{"ship": "rupture", "row": 7, "col": 6},
					{"ship": "thrasher", "row": 10, "col": 2},
					{"ship": "burst", "row": 10, "col": 3},
				],
				"bench": [],
				"note": "回合4-5升3级继续刷新，优先科技升级长尾鲛级，再补断崖级（程咬金）、镰刀级（钟馗）；断崖级和弯刀级能产核心，都喂给长尾鲛级；6-8回合升4级，其余能量留着升级；第二次拍卖优先拿飓风级（太乙真人）、暴风级（上官婉儿）。",
			},
			{
				"key": "late",
				"board": [
					{"ship": "talwar", "row": 7, "col": 4},
					{"ship": "scythe", "row": 7, "col": 5},
					{"ship": "rupture", "row": 7, "col": 6},
					{"ship": "thrasher", "row": 10, "col": 2},
					{"ship": "burst", "row": 10, "col": 3},
					{"ship": "hurricane", "row": 10, "col": 8},
					{"ship": "cyclone", "row": 9, "col": 2},
				],
				"bench": [],
				"note": "回合9-11升5级主找飓风级（太乙真人）：它阵亡后能复生，给长尾鲛级多一层容错；暴风级每回合稳定产核心并给全队用，继续抬高整体战力；优先科技升级飓风级和镰刀级。",
			},
		],
		"supports": ["sp_auto_636209", "sp_auto_636218"],
		"supports_note": "黑市特供（古币翻新）核心额外+2级；核心回收（古币契约）靠【殉爆】补核心。",
		"effects": ["fx_mxt0oetrc336", "fx_mxt0riab86yq", "fx_mxt0zujqlkh3"],
		"effects_note": "核心到位直接给长尾鲛级+2；核心充足补2张；振奋人心叠高额临时等级。",
		"follows": [],
		"equips": ["eq_mxy4xt8bpn15", "eq_mxy4a9b04la1", "eq_mxy4edqc54px", "eq_mxy4lzleyzrf", "eq_mxy4vqtxkge9", "eq_mxy4rfssn6ja"],
		"commander_note": "姜导对应卡特兹：王之财富与封爵把永久等级集中喂给单核长尾鲛级。",
	},
]


## 全部官方构成（副本，改它不会污染本表）。
static func all() -> Array:
	var out: Array = []
	for p in PLANS:
		out.append((p as Dictionary).duplicate(true))
	return out


## 按 id 找官方构成；找不到返回 {}。
static func find(plan_id: String) -> Dictionary:
	for p in PLANS:
		var d: Dictionary = p
		if str(d.get("id", "")) == plan_id:
			return d.duplicate(true)
	return {}
