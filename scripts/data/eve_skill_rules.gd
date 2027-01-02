extends RefCounted

## Executable counterpart of the v2 skill descriptions. Keys are game IDs.
## Reach is in database cells. Omitted = current weapon reach, -1 = fleet-wide.
## StarChess uses independent shield and armor attack stats.
## Times are in ms, relative to activation. Salvos split one listed total unless
## "each" is specified. Art/audio are consumers and never drive the combat clock.
const Catalog := preload("res://scripts/data/eve_skill_preview_catalog.gd")
const Stats := preload("res://scripts/data/eve_skill_preview_stats.gd")
## Campaign combat keeps its original charge curves and bomb.
const PVE_CAP := {
	"kestrel": [15, 50],
	"bantam": [30, 50],
	"cormorant": [27, 45],
	"corax": [15, 50],
	"moa": [30, 50],
	"caracal": [30, 50],
	"osprey": [30, 50],
	"drake": [33, 55],
	"ferox": [33, 55],
	"burst": [24, 40],
	"rifter": [24, 40],
	"slasher": [24, 40],
	"stabber": [30, 50],
	"rupture": [30, 50],
	"cyclone": [33, 55],
	"talwar": [27, 45],
	"scythe": [30, 50],
	"thrasher": [27, 45],
	"tempest": [36, 60],
	"raven": [36, 60],
	"scorpion": [36, 60],
	"rokh": [36, 60],
	"typhoon": [36, 60],
	"punisher": [24, 40],
	"inquisitor": [24, 40],
	"maelstrom": [36, 60],
	"incursus": [24, 40],
	"tristan": [24, 40],
	"navitas": [24, 40],
	"hurricane": [33, 55],
	"algos": [27, 45],
	"catalyst": [27, 45],
	"apocalypse": [36, 60],
	"omen": [30, 50],
	"dragoon": [27, 45],
	"executioner": [24, 40],
	"armageddon": [36, 60],
	"maller": [30, 50],
	"augoror": [30, 50],
	"coercer": [27, 45],
	"abaddon": [36, 60],
	"harbinger": [33, 55],
	"prophecy": [33, 55],
	"thorax": [30, 50],
	"vexor": [30, 50],
	"exequror": [30, 50],
	"brutix": [33, 55],
	"myrmidon": [33, 55],
	"dominix": [36, 60],
	"megathron": [36, 60],
	"hyperion": [36, 60],
	"condor": [24, 40],
}
const PVE_SLASHER := {"pick":"near", "reach":1, "radius":1, "flat":80, "shield":.8, "shred":.04, "duration":5, "first":795}
const PVE_OVERRIDES := {
	"stabber": {"speed":.4, "overflow":.03, "stacks":3, "duration":5},
	"hyperion": {"boost":1., "bonus":100, "restore":1.5, "duration":5},
	"slasher": PVE_SLASHER,
	"burst": {"shield":1.5, "restore":.5},
	"rifter": {"pick":"weak", "reach":2, "flat":100, "shield":1., "first":957, "dash":631},
	"coercer": {"shield":.65, "armor":.65, "each":true},
	"drake": {"pick":"near", "shield":.1, "stun":3., "ticks":15, "interval":200, "first":600},
	"tempest": {"shield":.8, "each":true},
	"omen": {"pick":"near", "reach":1, "radius":1, "armor":.5, "reduction":.15, "duration":5, "assist":50, "ticks":5, "first":600},
	"prophecy": {"armor":1., "radius":2, "evolution":[10,20], "dash":365, "first":1800},
}


const BOOK := {
	"condor": {"flat":100, "shield":.5, "crit_down":.5, "duration":5},
	"kestrel": {"flat":50, "shield":.5},
	"bantam": {"pick":"shield", "reach":-1, "repair":50, "ticks":4, "first":710},
	"cormorant": {"flat":100, "shield":1., "stun":1.},
	"corax": {"flat":150, "armor":.5, "repair":40},
	"moa": {"shield":.8, "fire":340, "first":1180, "split":2230, "duration":10},
	"caracal": {"pick":"far", "reach":3, "flat":50, "shield":1., "repair":200, "restore":.75},
	"osprey": {"pick":"near", "flat":50, "shield":1., "stun":1., "bonus":100, "duration":4, "first":1406},
	"drake": {"pick":"near", "flat":10, "shield":.15, "stun":3., "ticks":15, "interval":200, "first":600},
	"ferox": {"pick":"far", "reach":3, "flat":50, "shield":.5, "stun":1., "window":3, "threshold":3},
	"burst": {"rounds":1, "flat":0, "shield":1.5, "repair_flat":75, "restore":0.},
	"rifter": {"pick":"weak", "reach":2, "flat":80, "shield":3., "first":957, "dash":631},
	"slasher": {"pick":"near", "reach":1, "radius":1, "flat":50, "shield":.5, "ticks":2, "interval":200, "first":795},
	"stabber": {"speed":.4, "overflow_flat":10, "overflow":.03, "stacks":3, "duration":5},
	"rupture": {"pick":"self_damage", "reach":-1, "restore":.15, "ticks":3, "first":1000},
	"cyclone": {"flat":50, "shield":1.8},
	"talwar": {"pick":"near", "flat":50, "reduction":.25, "duration":3, "ticks":3, "first":1000},
	"scythe": {"pick":"far", "reach":-1, "flat":50, "shield":1., "dash":940, "first":1440},
	"thrasher": {"pick":"far", "reach":-1, "flat":50, "shield":7., "first":2456},
	"tempest": {"flat":20, "shield":.8, "each":true},
	"raven": {"pick":"cluster", "flat":100, "shield":.5, "radius":2, "burn":.05, "growth":.1, "restore":.1},
	"scorpion": {"flat":150, "shield":1., "secondary":[100,.5], "cone":60., "first":820},
	"rokh": {"pick":"cluster", "radius":2, "flat":150, "shield":1.5, "stun":2., "shield_down":.7, "duration":5, "restore":.1, "regen":.2},
	"typhoon": {"pick":"all", "reach":-1, "flat":50, "shield":.65, "first":807, "interval":178, "flight":59},
	"punisher": {"flat":25, "armor":.15, "each":true},
	# 固伤：旧版30 × 本作/王者同阶基础生命比(302/240) ≈ 37.75，取整38。
	"inquisitor": {"pick":"far", "reach":-1, "flat":30, "speed":.6, "duration":5, "first":740, "drones":1, "drone_limit":1, "servant_damage":.2},
	"maelstrom": {"pick":"random", "reach":-1, "flat":100, "shield":.75, "recovery_down":.5, "duration":6, "channel":8000, "interval":750, "first":750, "flight":310},
	"incursus": {"pick":"near", "reach":2, "flat":100, "armor":1.5, "secondary":[50,1.], "dash":490, "first":960},
	"tristan": {"duration":20, "absorb":.05},
	"navitas": {"pick":"near", "flat":50, "armor":1., "bonus":100, "duration":4, "dash":736, "first":1035},
	"hurricane": {"pick":"far", "reach":-1, "flat":100, "shield":1., "first":573, "rails":[500,521,542,563]},
	"algos": {"pick":"highest", "reach":-1, "flat":20, "armor":.8, "ticks":10, "first":880, "fire":925, "flight":230, "cast_count":1},
	"catalyst": {"pick":"near", "reach":1, "radius":1, "flat":100, "armor":1., "first":2000},
	"apocalypse": {"flat":120, "armor":.8, "first":710},
	"omen": {"pick":"near", "reach":1, "radius":1, "flat":20, "armor":.5, "reduction":.15, "duration":5, "assist":50, "ticks":5, "first":600},
	"dragoon": {"flat":150, "armor":1., "first":569, "collision":1355},
	"executioner": {"flat":40, "armor":.3, "burn":.1, "ticks":4, "first":750},
	"armageddon": {"flat":120, "armor":.6, "drain":10, "drones":8},
	"maller": {"pick":"line", "flat":5, "armor":.1, "ticks":30, "interval":100, "first":524},
	"augoror": {"pick":"armor", "reach":-1, "flat":75, "armor":1., "capacitor":5, "ticks":8, "first":1000},
	"coercer": {"shield_flat":50, "shield":.65, "armor_flat":0, "armor":.65, "each":true},
	"abaddon": {"pick":"far", "reach":-1, "flat":100, "shield":1., "mark":.15, "dash":490, "first":1008},
	"harbinger": {"flat":30, "radius":1, "restore":.3, "duration":6, "first":2000},
	"prophecy": {"flat":50, "armor":1., "stage2":[100,1.], "radius":2, "evolution":[10,20], "dash":365, "first":1800},
	# [2027-01-01] 星舰万象棋平衡：一发射满 + 80 发全喂最近一艘 ⇒ 一轮 914 对甲伤害（同阶vexor≈167/maller≈200），
	# 孤船直接融化。加「挡枪判定」：每发独立判命中率 = scatter × 2格内敌舰数，封顶 scatter_cap；命中随机落在
	# 其中一艘上，落空不结算（无伤害、不发 shot 事件）。只在星舰生效（s.has_meta(&"sc_v21")），EVE 战役不动。
	"thorax": {"pick":"near", "reach":2, "flat":10, "armor":.1, "each":true, "rounds":80, "interval":62.5, "fire":240, "first":600, "scatter":.30, "scatter_cap":.75},
	"vexor": {"pick":"random", "reach":-1, "flat":15, "armor":.25, "focus":.6, "drones":3, "ticks":3, "first":879, "flight":169, "cast_count":1},
	"exequror": {"pick":"armor", "reach":-1, "flat":50, "armor":.7, "links":3, "linger":3, "ticks":5, "first":1000},
	"brutix": {"pick":"near", "flat":50, "armor":1., "second":3000, "secondary":[100,1.], "radius":1},
	"myrmidon": {"pick":"fleet", "reach":-1, "bonus":200, "duration":5, "radius":2},
	"dominix": {"pick":"cluster", "flat":50, "armor":.7, "radius":1, "stun":1., "inherit":.5, "dash":940, "first":1320},
	"megathron": {"pick":"near", "reach":2, "flat":100, "armor":1.5, "recovery_down":.7, "first":1200},
	"hyperion": {"boost_flat":50, "boost":1., "bonus":100, "restore":1.5, "duration":5},
}

## Irregular projectile timings from the accepted prototype fire/impact frames.
## First row is launch, second is contact. No dependency on exported sound files.
const SALVOS := {
	"tempest": [[450,765,1055,1320,1570,1800,2010], [640,955,1245,1510,1760,1990,2200]],
	"kestrel": [[240,357,474,591], [1100,1217,1334,1451]],
	"corax": [[225,373,521,669], [1436,1584,1732,1880]],
	"condor": [[380], [910]],
	"cormorant": [[310], [1155]],
	"caracal": [[220], [630]],
	"cyclone": [[500,583,666,749,832,915], [1410,1541,1672,1803,1934,2065]],
	"coercer": [[490,990,1540], [550,1050,1600]],
	"punisher": [[360,485,870,995,1380,1505,1890,2015], [630,755,1140,1265,1650,1775,2160,2285]],
	"ferox": [[0,740,1111,1482,1853], [660,852,1223,1594,1965]],
	"rokh": [[550,650,750,850,950], [1184,1348,1512,1676,1840]],
	"burst": [
		[290, 381, 472, 563, 654, 745, 836, 927, 1018, 1109, 1200, 1291, 1382, 1473, 1564, 1655, 1746, 1837, 1928, 2019, 2110, 2201],
		[605, 696, 787, 878, 969, 1060, 1151, 1242, 1333, 1424, 1515, 1606, 1697, 1788, 1879, 1970, 2061, 2152, 2243, 2334, 2425, 2516],
	],
	"raven": [
		[450, 511, 572, 633, 694, 755, 816, 877, 938, 999, 1060, 1121],
		[1085, 1255, 1318, 1342, 1442, 1452, 1521, 1623, 1637, 1690, 1852, 1963],
	],
	"armageddon": [
		[1070, 1100, 1141, 1177, 1213, 1248, 1273, 1301, 1325, 1356, 1376, 1400, 1427, 1458, 1477, 1508, 1532, 1561, 1588, 1621, 1654, 1680, 1708, 1729, 1750, 1780, 1812, 1832, 1864, 1889, 1914, 1935, 1960, 1987, 2008, 2034, 2064, 2082, 2104, 2137, 2169, 2203, 2233, 2261, 2294, 2326, 2360, 2394, 2414, 2434, 2453, 2475, 2493, 2511, 2529, 2553, 2588, 2606, 2632, 2660, 2696, 2724, 2753, 2772, 2793, 2811, 2834, 2859, 2889, 2917, 2937, 2972, 3006, 3035, 3056, 3076, 3102, 3125, 3153, 3187, 3215, 3236],
		[1175, 1205, 1246, 1282, 1318, 1353, 1378, 1406, 1430, 1461, 1481, 1505, 1532, 1563, 1582, 1613, 1637, 1666, 1693, 1726, 1759, 1785, 1813, 1834, 1855, 1885, 1917, 1937, 1969, 1994, 2019, 2040, 2065, 2092, 2113, 2139, 2169, 2187, 2209, 2242, 2274, 2308, 2338, 2366, 2399, 2431, 2465, 2499, 2519, 2539, 2558, 2580, 2598, 2616, 2634, 2658, 2693, 2711, 2737, 2765, 2801, 2829, 2858, 2877, 2898, 2916, 2939, 2964, 2994, 3022, 3042, 3077, 3111, 3140, 3161, 3181, 3207, 3230, 3258, 3292, 3320, 3341],
	],
	"brutix": [
		[340, 378, 591, 629, 842, 880, 1093, 1131, 1344, 1382, 1595, 1633, 1846, 1884],
		[560, 598, 811, 849, 1062, 1100, 1313, 1351, 1564, 1602, 1815, 1853, 2066, 2104],
	],
}

## Stage deltas override BOOK cumulatively. Durations are seconds, scheduled
## offsets are milliseconds. Never mutate the baseline or another ship's rule.
const EVOLUTIONS := {
	"condor": {10:{"flat":150,"shield":1.5},40:{"extra_from":2},100:{"shield":2.,"crit_down":1.,"duration":10}},
	"kestrel": {10:{"flat":100,"shield":1.},40:{"flat":150,"shield":1.5},100:{"flat":200,"shield":2.,"echo_ms":3000}},
	"bantam": {10:{"radius":2,"armor_repair":30},40:{"repair":100},100:{"radius":3,"repair":150,"armor_repair":50}},
	"cormorant": {10:{"shield":1.5},40:{"emp_every":5,"stun":2.,"shield":2.},100:{"flat":200,"shield":3.,"stun":4.}},
	"corax": {10:{"flat":200,"armor":1.,"repair":80},40:{"below_half":[250,1.5]},100:{"below_third":[300,3.]}},
	"moa": {10:{"shield":1.2},40:{"missiles":3,"recipients":3},100:{"shield":2.,"recipients":5}},
	"caracal": {10:{"shield":1.5},40:{"path_ratio":.5},100:{"burst_every":4,"missiles":5}},
	"osprey": {10:{"bonus":300},40:{"bonus":400,"stun":3.},100:{"bonus":700,"stun":5.}},
	"drake": {10:{"flat":20,"shield":.25},40:{"nearest":2},100:{"nearest":3}},
	"ferox": {10:{"shield":.8},40:{"stun":2.,"finisher":[50,1.]},100:{"bounces":8}},
	"burst": {10:{"flat":0,"shield":1.5,"repair_flat":125,"restore":0.},40:{"basic_repair":15},100:{"speed_per_cast":.25,"speed_stacks":5}},
	"rifter": {10:{"path_dmg":[100,2.]},40:{"speed":.3,"duration":3},100:{"flat":200,"shield":5.,"chain_kill":true}},
	"slasher": {10:{"flat":100,"shield":1.},40:{"revive":.5},100:{"revive":1.,"revive_stun":1.,"revive_damage":.15}},
	"stabber": {10:{"speed":1.},40:{"precision_every":3,"precision_flat":100,"precision":1.5},100:{"precision_every":1,"stun_every":10,"stun":.5}},
	"rupture": {10:{"restore":.2},40:{"reduction":.15},100:{"missing_heal":.25}},
	"cyclone": {10:{"flat":100,"shield":2.2},40:{"nearest":3},100:{"revive":1.,"revenge_guard":.75,"piercing":[110,1.3],"falloff":.7}},
	"talwar": {10:{"duration":8,"ticks":8,"reduction":.35},40:{"reach":3,"slow":.35},100:{"permanent":true}},
	"scythe": {10:{"full_cap":true},40:{"shield":1.5},100:{"cap_delta":-20}},
	"thrasher": {10:{"flat":200,"shield":8.},40:{"decay":.3,"min_damage":.4},100:{"decay":0.}},
	"tempest": {10:{"flat":30,"shield":1.2},40:{"sustain":true},100:{"charge_kill":true}},
	"raven": {10:{"shield":1.5,"regen":.2},40:{"reignite":1.5},100:{"global_ash":true}},
	"scorpion": {10:{"shield":2.},40:{"kill_charge":.7},100:{"flat":350,"shield":3.}},
	"rokh": {10:{"shield":2.},40:{"speed":1.},100:{"fleet_wide":true,"reach":-1,"armor_plate":.1}},
	"typhoon": {10:{"shield":1.},40:{"speed":.15,"chain":[75,.5],"jumps":3,"decay":.25,"restore":.4,"limit":300,"duration":8},100:{"opening":[100,.5],"permanent":true}},
	"punisher": {10:{"flat":40,"armor":.3},40:{"rounds":16,"shred":.02,"duration":5},100:{"mark_speed":.5}},
	"inquisitor": {10:{"drones":2,"drone_limit":2,"servant_damage":.5},40:{"servant_armor":2.0},100:{"drone_limit":4}},
	"maelstrom": {10:{"shield":1.},40:{"explosion":[100,1.25]},100:{"permanent":true,"explode_every":5}},
	"incursus": {10:{"barrier":[100,1.],"duration":5},40:{"stun_every":3,"stun":1.},100:{"followup":[150,1.5],"heal":[200,1.]}},
	"tristan": {10:{"absorb":.1},40:{"drones":2},100:{"drones":4}},
	"navitas": {10:{"flat":100,"armor":1.5,"bonus":250},40:{"stack_bonus":40,"stacks":5},100:{"full_stacks":true,"heal":10}},
	"hurricane": {10:{"shield":1.5},40:{"step":.5,"limit":1.5},100:{"shield":2.4}},
	"algos": {10:{"armor":1.5,"cast_count":3},40:{"cast_count":5},100:{"heal":[50,.5]}},
	"catalyst": {10:{"flat":150,"armor":1.75},40:{"expand_every":3},100:{"flat":200,"armor":2.,"stun":2.}},
	"apocalypse": {10:{"flat":150,"armor":1.},40:{"behind":1},100:{"beam_every":4,"beam":[150,2.],"width":3}},
	"omen": {10:{"flat":30,"armor":.8,"reduction":.3},40:{"ticks":8,"duration":8},100:{"pick":"cluster","reach":-1,"dash":0,"slam":.15,"cap_lock":3.}},
	"dragoon": {10:{"armor":1.5},40:{"mark":.4,"duration":5},100:{"counter":1.5,"radius":1,"stun":2.,"reduction":.7}},
	"executioner": {10:{"burn":.15},40:{"radius":1},100:{"spread":.5}},
	"armageddon": {10:{"armor":.8,"drain":15},40:{"spread_drain":10},100:{"detonate":1.,"radius":1}},
	"maller": {10:{"flat":10,"armor":.2},40:{"beams":3},100:{"extend_ms":2000,"growth":.15}},
	"augoror": {10:{"flat":100,"armor":1.5,"capacitor":10},40:{"permanent":true,"shield_heal":[20,.2]},100:{"full_count":2}},
	"coercer": {10:{"rounds":5,"stun":1.5},40:{"rounds":7,"armor_flat":100,"armor":1.5},100:{"nearest":2,"radius":2}},
	"abaddon": {10:{"shield":2.},40:{"kill_cap":20},100:{"repeat":2}},
	"harbinger": {10:{"restore":.5},40:{"stun":1.5},100:{"radius":2}},
	"prophecy": {10:{"flat":100,"armor":1.5,"stage2":[150,2.]},40:{"final_stage":30,"attack_gain":2,"shield_bonus":.1},100:{"orbit":true,"shield_pierce":true}},
	"thorax": {10:{"flat":15,"armor":.15},40:{"rounds":100,"interval":50.,"extend_ms":2000},100:{"rounds":120,"interval":41.6666666667,"reach_step":2,"reach_max":6}},
	"vexor": {10:{"flat":30,"armor":.5},40:{"focus":.9},100:{"flat":40,"armor":.6,"focus":1.,"growth":.1,"cast_count":2}},
	"exequror": {10:{"armor":1.},40:{"links":5},100:{"link_speed":.4}},
	"brutix": {10:{"flat":100,"armor":1.2,"secondary":[100,1.5]},40:{"track":true,"stun":2.},100:{"stun":4.}},
	"myrmidon": {10:{"bonus":300},40:{"stun_immune":true},100:{"fleet_wide":true,"radius":INF}},
	"dominix": {10:{"armor":1.,"bonus":250},40:{"stun":2.},100:{"perm_divisor":3}},
	"megathron": {10:{"flat":150,"stun":1.},40:{"dot":[50,1.],"ticks":4},100:{"flat":200,"armor":3.,"dot":[100,1.],"ticks":6,"stun":2.}},
	"hyperion": {10:{"boost_flat":70,"boost":1.5,"bonus":200,"restore":2.},40:{"duration":7},100:{"bonus":300,"restore":3.,"boost":3.,"boost_flat":300,"duration":10}},
}


static func milestone(level: int) -> int:
	return 100 if level >= 100 else 40 if level >= 40 else 10 if level >= 10 else 0


static func for_level(id: String, level: int) -> Dictionary:
	var key := Catalog.game_id(id)
	var base: Dictionary = BOOK.get(key, {})
	if level < 10 or base.is_empty(): return base
	var result := base.duplicate()
	for stage in [10,40,100]:
		if level >= stage: result.merge(EVOLUTIONS[key][stage], true)
	return result
