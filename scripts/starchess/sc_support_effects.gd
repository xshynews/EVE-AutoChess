extends RefCounted

## Compiled support protocols. IDs are authoritative, including the two 强者恒强.
## Immutable descriptors are copied per pick. Counters live on that copy, never
## in the catalog, on the shared RNG, or in a reference to a combat simulator.
const SUPPORT_CAP := 5
const Table := preload("res://scripts/data/sc_support_table.gd")
const Catalog := preload("res://scripts/starchess/sc_match_catalog.gd")
const Adapter := preload("res://scripts/starchess/sc_ship_adapter.gd")
const Designs := preload("res://scripts/data/sc_ship_design_table.gd")
const SkillMeta := preload("res://scripts/starchess/sc_skill_meta.gd")
const Tokens := preload("res://scripts/data/sc_tactical_cards.gd")
const Keywords := preload("res://scripts/starchess/sc_keyword_engine.gd")
const CardMeta := preload("res://scripts/starchess/sc_card_meta_view.gd")

const _COMPILED_RULES := {
	"sp_my2fn96641ta": {"num":1,"kind":"commander_guard","amount":2}, # 铜 · 外置护盾
	"sp_my2fzwxr2ted": {"num":2,"kind":"grant","token":"clone_time","count":2}, # 铜 · 复刻时间
	"sp_my2gduahtwyg": {"num":3,"kind":"grant","token":"accel_upgrade","count":2}, # 铜 · 加速升级
	"sp_my2gmxbzukvx": {"num":4,"kind":"shop_discount","on":"refresh","count":1,"amount":1,"minimum":0}, # 铜 · 轨道加速
	"sp_my2god5mcljj": {"num":5,"kind":"ship_level","threshold":20,"perm_cap_delta":-10,"once_per_ship":true}, # 铜 · 磁电线圈
	"sp_my2gq3f37oy4": {"num":6,"kind":"commander_level","level":5,"reward":{"kind":"grant","token":"equip_box","count":1,"coins":6}}, # 铜 · 决胜点
	"sp_my2h7twb6qsj": {"num":7,"kind":"grant","ships":2,"tiers":[2,3],"faction":"艾玛","coins":2,"choices":0}, # 铜 · 艾玛援军
	"sp_my2h9gfnrkew": {"num":8,"kind":"grant","ships":2,"tiers":[2,3],"faction":"加达里","coins":2,"choices":0}, # 铜 · 加达里援军
	"sp_my2hbr6fbntd": {"num":9,"kind":"grant","ships":2,"tiers":[2,3],"faction":"","coins":0,"choices":0}, # 铜 · 双舰同至
	"sp_my2hcyksf9qa": {"num":10,"kind":"battle_start","target":"highest_tier","count":1,"perm_level":4}, # 铜 · 升级随机
	"sp_my2hehw2g4mn": {"num":11,"kind":"play_t2","crit_rate":0.22,"lifesteal":0.11,"once_per_ship":true}, # 铜 · 后发先至
	"sp_my2i2f8o2cjb": {"num":12,"kind":"grant","token":"five_ships","count":1}, # 铜 · 五子送福
	"sp_my2i74qzhw09": {"num":13,"kind":"grant","coins":5}, # 铜 · 小额星币充值卡
	"sp_my2i8hp4g1sj": {"num":14,"kind":"battle_start","target":"random_enemies","count":2,"pod_sec":3}, # 铜 · 太空舱
	"sp_my2iadn1p5cv": {"num":15,"kind":"grant","ships":2,"tiers":[2,3],"faction":"米玛塔尔","coins":2,"choices":0}, # 铜 · 米玛塔尔援军
	"sp_my2icr291qo8": {"num":16,"kind":"grant","ships":2,"tiers":[2,3],"faction":"盖伦特","coins":2,"choices":0}, # 铜 · 盖伦特援军
	"sp_my2ik4g8aixl": {"num":17,"kind":"basic_attack","back_rows":2,"atk_speed":0.03,"armor_dmg":3,"stacks":10}, # 铜 · 射击加速
	"sp_auto_613005": {"num":18,"kind":"round_start","if_no_ship_played":true,"coins":2}, # 铜 · 以逸待劳
	"sp_auto_613006": {"num":19,"kind":"loss_reward","losses":2,"xp":6,"once":true}, # 铜 · 以输当赢
	"sp_auto_671003": {"num":20,"kind":"interest","coins":3,"per_coins":7,"bonus":1}, # 铜 · 有息存款
	"sp_auto_635026": {"num":21,"kind":"grant","ships":1,"tiers":[2,3],"faction":"盖伦特","coins":2,"choices":0}, # 铜 · 逐鹿新援
	"sp_auto_681028": {"num":22,"kind":"auto_refresh","higher_tier":1,"count":1,"tier_cap":5}, # 铜 · 特级例外
	"sp_auto_671010": {"num":23,"kind":"random_acquisition"}, # 铜 · 二律背反
	"sp_auto_635014": {"num":24,"kind":"grant","ships":1,"tiers":[2,3],"faction":"米玛塔尔","coins":2,"choices":0}, # 铜 · 河洛新援
	"sp_auto_671012": {"num":25,"kind":"prediction"}, # 铜 · 或生或死
	"sp_auto_614005": {"num":26,"kind":"prep_total_level","threshold":30,"xp":6,"once":true}, # 铜 · 成熟时刻
	"sp_auto_635605": {"num":27,"kind":"extra_entry","ship":"kestrel"}, # 铜 · 孙尚香·强化
	"sp_auto_681026": {"num":28,"kind":"cash_out","per_step":3}, # 铜 · 好好再见
	"sp_auto_635604": {"num":29,"kind":"opening_cup","ship":"condor","equip":"eq_mxy4up8xl89m"}, # 铜 · 干将·强化
	"sp_auto_681025": {"num":30,"kind":"bank_ships","per_win":3}, # 铜 · 积累胜利
	"sp_auto_681024": {"num":31,"kind":"random_tier","level":4}, # 铜 · 品阶摇篮
	"sp_auto_635603": {"num":32,"kind":"prep_speed","ship":"punisher","atk_speed":0.1}, # 铜 · 狂铁·强化
	"sp_auto_681018": {"num":33,"kind":"spring","level":2}, # 铜 · 班叔的遗留物
	"sp_auto_632006": {"num":34,"kind":"sell_board","random_count":1,"level":2}, # 铜 · 好算计
	"sp_auto_623003": {"num":35,"kind":"wager","initial_hp":-10,"temp_level":2}, # 铜 · 以命赌命
	"sp_auto_671016": {"num":36,"kind":"auction_replay"}, # 银 · 头彩好手
	"sp_auto_623007": {"num":37,"kind":"win","initial_coins":2,"coins":2}, # 银 · 胜利誓约
	"sp_auto_681014": {"num":38,"kind":"grant","ships":2,"keyword":"接敌"}, # 铜 · 接敌援军
	"sp_auto_622009": {"num":39,"kind":"win","streak":2,"coins":2,"hp":4}, # 银 · 连战连胜
	"sp_auto_632009": {"num":40,"kind":"play_ship","first_per_round":true,"grant_same_tier":1,"cap_commander":true}, # 银 · 同阶同得
	"sp_auto_632010": {"num":41,"kind":"spend","every":15,"reward":{"kind":"grant","token":"accel_upgrade","count":1}}, # 银 · 轨道返利
	"sp_auto_681010": {"num":42,"kind":"buy_capacity","cost":8,"capacity":1,"limit":2}, # 金 · 规模升级
	"sp_auto_632013": {"num":43,"kind":"sell_board","random_count":1,"level":3}, # 银 · 大好算计
	"sp_auto_632014": {"num":44,"kind":"basic_attack","back_rows":2,"atk_speed":0.05,"armor_dmg":5,"stacks":10}, # 银 · 射击超加速
	"sp_auto_633001": {"num":45,"kind":"grant","coins":8}, # 银 · 标准星币充值卡
	"sp_auto_633002": {"num":46,"kind":"grant","coins":2,"vouchers":2,"tiers":[2]}, # 银 · 驱逐舰兑换卡
	"sp_auto_622006": {"num":47,"kind":"play_ship","tier":3,"level":4}, # 银 · 主流选择
	"sp_auto_633013": {"num":48,"kind":"play_ship","every_same_faction":4,"reset_round":true,"same_faction":1}, # 银 · 势力同道
	"sp_auto_622005": {"num":49,"kind":"win","copy_highest_level":1}, # 银 · 胜利大奖
	"sp_auto_633017": {"num":50,"kind":"battle_start","min_equips":2,"damage":0.15,"dmg_reduce":0.15}, # 银 · 装备充分
	"sp_auto_633018": {"num":51,"kind":"ship_level","threshold":30,"same_faction":2}, # 银 · 奖励成熟
	"sp_auto_681008": {"num":52,"kind":"level_duel","pod_sec":3,"barrier_ratio":0.3}, # 银 · 阵前比拼
	"sp_auto_634001": {"num":53,"kind":"grant","coins":10}, # 银 · 大额星币充值卡
	"sp_auto_634012": {"num":54,"kind":"tier_exchange","count":3,"max_tier":2,"promotion":2,"bonus":10}, # 银 · 低阶有路
	"sp_auto_634013": {"num":55,"kind":"target_ship","grant_same_faction":4}, # 银 · 势力援军
	"sp_auto_681006": {"num":56,"kind":"battle_start","front_rows":1,"temp_armor":100}, # 银 · 防御阵线
	"sp_auto_634015": {"num":57,"kind":"target_ship","matching_equips":2,"quality":1,"choices":3}, # 银 · 自适应装备
	"sp_auto_634018": {"num":58,"kind":"battle_start","random_count":3,"temp_equips":1,"quality":2,"hp_flat":100}, # 银 · 临时装备
	"sp_auto_634019": {"num":59,"kind":"grant","capacity":1}, # 银 · 规模+1
	"sp_auto_622002": {"num":60,"kind":"grant","ships":3,"choices":3,"shop_max":true}, # 银 · 舰船市场
	"sp_auto_634021": {"num":61,"kind":"battle_start","max_coins":3,"reward":{"kind":"grant","ships":1,"tiers":[3,4],"faction":"","coins":0,"choices":0}}, # 银 · 人穷志长
	"sp_auto_634025": {"num":62,"kind":"battle_start","t2":true,"both_damage":40,"all_t2_lifesteal":0}, # 银 · 强者恒强
	"sp_auto_634026": {"num":63,"kind":"basic_attack","enemy_max_shield":0.05}, # 银 · 破盾之力
	"sp_auto_681004": {"num":64,"kind":"play_ship","distinct_tiers":3,"reset_round":true,"fleet_level":3}, # 银 · 混合舰队
	"sp_auto_681003": {"num":65,"kind":"first_strike","rounds":5,"goal":20,"reward_coins":10}, # 银 · 先登
	"sp_auto_634031": {"num":66,"kind":"battle_start","target":"highest_tier","count":1,"perm_level":6}, # 银 · 随机升级
	"sp_auto_681002": {"num":67,"kind":"mystery_ship","count":2,"manual_min_commander":true,"destroy_rate":0.15,"coins":3}, # 银 · 神秘舰船
	"sp_auto_671020": {"num":68,"kind":"hold_tier","initial_base_equip":1,"goal":4}, # 银 · 摩拳擦掌
	"sp_auto_671017": {"num":69,"kind":"scrap_lowest","count":4}, # 银 · 消除低阶牌
	"sp_auto_615005": {"num":70,"kind":"grant","hp":-15,"coins":15}, # 银 · 追求极限
	"sp_auto_614008": {"num":71,"kind":"prep_total_level","threshold":30,"xp":9,"once":true}, # 银 · 成熟经验
	"sp_auto_681027": {"num":72,"kind":"market","buy_delta":1,"sell_delta":1}, # 银 · 买卖平等
	"sp_auto_636312": {"num":73,"kind":"magnetic_array","side":3,"max_side":6,"base_damage":30,"growth":10,"every":5,"stacks":0}, # 银 · 电磁阵列
	"sp_auto_635002": {"num":74,"kind":"target_ship","level":15}, # 银 · 超速升级
	"sp_auto_671015": {"num":75,"kind":"credit","limit":15}, # 银 · 贷款
	"sp_auto_614004": {"num":76,"kind":"certification","min_high":3,"tiers":[2,3]}, # 银 · 主力认证
	"sp_auto_614003": {"num":77,"kind":"battle_start","distribute_temp_level":20,"per_round":5}, # 银 · 临时升级
	"sp_auto_635015": {"num":78,"kind":"grant","coins":3,"ship_id":"cyclone"}, # 银 · 米玛塔尔来援
	"sp_auto_671011": {"num":79,"kind":"commander_level","reward":{"kind":"target_ship","level_range":[5,20],"cost_range":[1,5]}}, # 银 · 好运连连
	"sp_auto_635017": {"num":80,"kind":"grant","ships":1,"tiers":[4,5],"faction":"米玛塔尔","coins":0,"choices":3}, # 银 · 米玛塔尔强援
	"sp_auto_614002": {"num":81,"kind":"grant","token":"equip_box","count":1,"hp":10}, # 银 · 紧急回复
	"sp_auto_635021": {"num":82,"kind":"target_ship","uses":2,"grant_same_faction":1,"tier_add":[1,2],"tier_cap":5}, # 银 · 前辈荣光
	"sp_auto_635024": {"num":83,"kind":"faction_deployment"}, # 银 · 势力上限
	"sp_auto_681030": {"num":84,"kind":"bare_hull"}, # 银 · 空手套
	"sp_auto_635027": {"num":85,"kind":"grant","coins":3,"ship_id":"vexor"}, # 银 · 盖伦特来援
	"sp_auto_671009": {"num":86,"kind":"risk_chest"}, # 银 · 福祸相依
	"sp_auto_635029": {"num":87,"kind":"grant","ships":1,"tiers":[4,5],"faction":"盖伦特","coins":0,"choices":3}, # 银 · 盖伦特强援
	"sp_auto_671007": {"num":88,"kind":"battle_start","min_rank":3,"damage":0.1,"hp_pct":0.2}, # 银 · 后来居上
	"sp_auto_613010": {"num":89,"kind":"commander_guard","amount":3}, # 银 · 加强型防御阵线
	"sp_auto_623008": {"num":90,"kind":"target_ship","uses":2,"copies":1}, # 银 · 高阶舰船复刻
	"sp_auto_671006": {"num":91,"kind":"battle_start","min_low_tier":4,"damage":0.3,"atk_speed":0.6}, # 银 · 小小的助力
	"sp_auto_613009": {"num":92,"kind":"loss_reward","losses":2,"xp":9,"once":true}, # 银 · 卧薪尝胆
	"sp_auto_613008": {"num":93,"kind":"commander_level","level":5,"reward":{"kind":"grant","coins":8,"token":"equip_box","count":1,"effect_high":1}}, # 银 · 重大里程碑（赛点：高阶非策略效应牌）
	"sp_auto_635037": {"num":94,"kind":"grant","coins":3,"ship_id":"harbinger"}, # 银 · 日落海来客
	"sp_auto_671002": {"num":95,"kind":"battle_start","hp_pct":-0.2,"atk_speed":0.6,"crit_rate":0.4,"model_scale":0.7}, # 银 · 小身体大能量
	"sp_auto_635039": {"num":96,"kind":"grant","ships":1,"tiers":[4,5],"faction":"艾玛","coins":0,"choices":3}, # 银 · 日落海精兵
	"sp_auto_671001": {"num":97,"kind":"liquidate","brackets":[2,5]}, # 银 · 钱货等值
	"sp_auto_613004": {"num":98,"kind":"commander_level","discount":2,"reward":{"kind":"grant","ships":1,"choices":3,"shop_max":true}}, # 银 · 人才济济
	"sp_auto_635042": {"num":99,"kind":"grant","coins":3,"ship_id":"drake"}, # 银 · 三分来客
	"sp_auto_646011": {"num":100,"kind":"grant","equip":"eq_my40fmpxuy2h"}, # 银 · 目标标记装置兑换卷
	"sp_auto_635044": {"num":101,"kind":"grant","ships":1,"tiers":[4,5],"faction":"加达里","coins":0,"choices":3}, # 银 · 三分精兵
	"sp_auto_646004": {"num":102,"kind":"grant","equip":"eq_mxy55bbp34h9"}, # 银 · 法潮灵杖
	"sp_auto_646003": {"num":103,"kind":"grant","equip":"eq_mxy5f2yz1jvi"}, # 银 · 断念
	"sp_auto_636101": {"num":104,"kind":"convert_royalty","step":30,"limit":100}, # 银 · 能量改造
	"sp_auto_646002": {"num":105,"kind":"grant","equip":"eq_mxy5ih0cv7gg"}, # 银 · 破阵战芒
	"sp_auto_636103": {"num":106,"kind":"prism","hits":6,"growth":0.01}, # 银 · 光棱塔
	"sp_auto_646001": {"num":107,"kind":"grant","equip":"eq_mxy5hxn634b9"}, # 银 · 破妄之刃
	"sp_auto_636105": {"num":108,"kind":"round_start","royalty_per_commander_level":3}, # 银 · 场外供能
	"sp_auto_636106": {"num":109,"kind":"prep_equip","goal":5,"limit":3}, # 银 · 皇家特供
	"sp_auto_638008": {"num":110,"kind":"blink_kill","duration":0.5}, # 银 · 瞬影连斩
	"sp_auto_638003": {"num":111,"kind":"victory_handicap","uses":3,"bonus":20,"cost_damage":10}, # 银 · 胜之不武
	"sp_auto_636516": {"num":112,"kind":"thorn_cage","interval":5,"duration":2}, # 银 · 荆棘牢笼
	"sp_auto_636115": {"num":113,"kind":"fleet_attacks","initial_royalty":10,"every":10,"royalty":1}, # 银 · 动能灌注
	"sp_auto_636117": {"num":114,"kind":"extra_prep"}, # 银 · 智能装甲
	"sp_auto_636514": {"num":115,"kind":"fate_totem"}, # 银 · 因缘际会
	"sp_auto_636201": {"num":116,"kind":"prismatic_core","bonus":7}, # 银 · 黑市核心
	"sp_auto_636202": {"num":117,"kind":"sell_core","goal":3,"equip":"eq_mxy5h25oqweb"}, # 银 · 以物易物
	"sp_auto_636512": {"num":118,"kind":"totem_shield","per_round":100}, # 银 · 坚不可摧
	"sp_auto_636510": {"num":119,"kind":"temporary_totem"}, # 银 · 图腾启灵
	"sp_auto_636206": {"num":120,"kind":"core_legacy"}, # 银 · 传家宝
	"sp_auto_636209": {"num":121,"kind":"bonus_core","bonus":2}, # 银 · 黑市特供
	"sp_auto_636506": {"num":122,"kind":"bloom_seed","initial_ship":"algos","heal":0.03}, # 银 · 生命绽放
	"sp_auto_636213": {"num":123,"kind":"sacrifice_gift","initial_ship":"cyclone","bonus":3}, # 银 · 献祭之赐
	"sp_auto_636415": {"num":124,"kind":"round_start","ships":1,"initial_ships":1,"faction":"盖伦特"}, # 银 · 贤士登门
	"sp_auto_636215": {"num":125,"kind":"break_core"}, # 银 · 零钱兑换
	"sp_auto_636413": {"num":126,"kind":"deduction_strategy"}, # 银 · 乘胜追击
	"sp_auto_636217": {"num":127,"kind":"final_guard","speed":0.5,"per_death":0.25}, # 银 · 最终守卫
	"sp_auto_636218": {"num":128,"kind":"sacrifice_core","goal":3}, # 银 · 核心回收
	"sp_auto_613002": {"num":129,"kind":"round_start","initial_vouchers":1,"tiers":[3],"xp":1,"coins_if_max":1}, # 银 · 保持进步
	"sp_auto_636412": {"num":130,"kind":"devour","initial_ship":"myrmidon","goal":6,"hp_gain":0.3}, # 银 · 鲸吞
	"sp_auto_636221": {"num":131,"kind":"lucky_core","chance":0.5}, # 银 · 幸运硬币
	"sp_auto_636224": {"num":132,"kind":"red_bean","initial_ship":"burst","thresholds":[100,200,400]}, # 银 · 红豆之托
	"sp_auto_636409": {"num":133,"kind":"summon_growth","bonus":6}, # 银 · 强力小弟
	"sp_auto_636401": {"num":134,"kind":"cast_reward","every":6,"limit":5,"faction":"盖伦特"}, # 银 · 技高一筹
	"sp_auto_636304": {"num":135,"kind":"keyword","keyword":"入场","faction":"加达里","random_count":2,"level":2}, # 银 · 乐善好施
	"sp_auto_636317": {"num":136,"kind":"battle_start","faction":"加达里","empty_hp":1,"recovery":0.2}, # 银 · 膨化生命
	"sp_auto_636306": {"num":137,"kind":"dragon","initial_ship":"caracal"}, # 银 · 孤胆狞獾
	"sp_auto_636307": {"num":138,"kind":"ally_cast","initial_ship":"scorpion","center":"scorpion","radius":1,"faction":"加达里","exclude_center":true,"cap":10}, # 银 · 卧龙威势
	"sp_auto_636314": {"num":139,"kind":"double_entry"}, # 银 · 谋断
	"sp_auto_636310": {"num":140,"kind":"share_crit","initial_ship":"caracal"}, # 银 · 勇冠三军
	"sp_auto_636219": {"num":141,"kind":"core_power","count":4}, # 金 · 钱生战力
	"sp_auto_636313": {"num":142,"kind":"control_growth","shield_dmg":20,"bonus":1}, # 金 · 控制感应
	"sp_auto_636309": {"num":143,"kind":"tide"}, # 金 · 怒涛
	"sp_auto_636315": {"num":144,"kind":"battle_start","faction":"加达里","multiple":3,"temp_level":33}, # 金 · 三三得三
	"sp_auto_636316": {"num":145,"kind":"target_ship","faction":"加达里","match_nearest_faction_level":true}, # 金 · 挂帅上阵
	"sp_auto_636305": {"num":146,"kind":"low_hp","faction":"加达里","front_rows":2,"below":0.5,"heal_per_sec":0.05,"atk_speed":0.5}, # 金 · 搏战
	"sp_auto_636318": {"num":147,"kind":"grant","equip":"eq_mxy57z8jf2n8"}, # 金 · 三分领袖
	"sp_auto_636303": {"num":148,"kind":"battle_start","min_factions":3,"temp_per_commander_level":5}, # 金 · 四重奏
	"sp_auto_636402": {"num":149,"kind":"merge_cache","goal":4}, # 金 · 意外之财
	"sp_auto_636403": {"num":150,"kind":"strategy","initial":true,"upgrade_at":5}, # 金 · 令行如流
	"sp_auto_636404": {"num":151,"kind":"soldiers","limit":3}, # 金 · 无人机战术
	"sp_auto_636406": {"num":152,"kind":"replicate"}, # 金 · 复现
	"sp_auto_636301": {"num":153,"kind":"fallen","goal":4}, # 金 · 鬼神降临
	"sp_auto_636410": {"num":154,"kind":"strategy_upgrade","threshold":5}, # 金 · 演武
	"sp_auto_636411": {"num":155,"kind":"casting_shield","ratio":0.05,"duration":3}, # 金 · 罡气护体
	"sp_auto_636220": {"num":156,"kind":"revival_rage","speed":2,"crit":1,"guard":0.7,"duration":1.5}, # 金 · 暴君归来
	"sp_auto_636216": {"num":157,"kind":"drunken_echo","initial_ship":"hurricane","goal":12}, # 金 · 千金换酒
	"sp_auto_636214": {"num":158,"kind":"silk_road","goal":4}, # 金 · 丝绸之路
	"sp_auto_636417": {"num":159,"kind":"round_start","ships":1,"faction":"盖伦特","win_copy":true}, # 金 · 春风化雨
	"sp_auto_636418": {"num":160,"kind":"crystal_dome","radius":1}, # 金 · 水晶穹顶
	"sp_auto_636505": {"num":161,"kind":"totem_aura","hp":0.1,"speed":0.2}, # 金 · 神明庇佑
	"sp_auto_636211": {"num":162,"kind":"selflessness"}, # 金 · 自我奉献
	"sp_auto_636205": {"num":163,"kind":"shared_wealth","bonus":3}, # 金 · 一起发财
	"sp_auto_636204": {"num":164,"kind":"core_machine","goal":4}, # 金 · 核心机
	"sp_auto_636203": {"num":165,"kind":"core_appreciation"}, # 金 · 升值
	"sp_auto_636118": {"num":166,"kind":"knights","initial_ship":"omen"}, # 金 · 技能突破：亚瑟
	"sp_auto_636114": {"num":167,"kind":"steal_royalty","amount":20}, # 金 · 皇权裂痕
	"sp_auto_636113": {"num":168,"kind":"royalty_exchange","cost":20,"coins":10}, # 金 · 能源置换
	"sp_auto_636602": {"num":169,"kind":"ascension","seconds":8,"limit":5}, # 金 · 升格
	"sp_auto_636604": {"num":170,"kind":"monkey","initial_ship":"brutix","stacks":2}, # 金 · 身外身
	"sp_auto_637004": {"num":171,"kind":"colossus","pair":["inquisitor","tristan"],"goal":100}, # 金 · 巨像
	"sp_auto_636112": {"num":172,"kind":"star_origin","quality":5}, # 金 · 全域共鸣
	"sp_auto_637018": {"num":173,"kind":"reign","pair":["thorax","maelstrom"]}, # 金 · 帝临
	"sp_auto_638001": {"num":174,"kind":"keyword","keyword":"入场","every":4,"reward":{"kind":"grant","ships":1}}, # 金 · 慕名而来
	"sp_auto_638002": {"num":175,"kind":"wild_veil","seconds":10.0}, # 金 · 狂野帷幕
	"sp_auto_636108": {"num":176,"kind":"royalty_attribute"}, # 金 · 双重分配
	"sp_auto_638004": {"num":177,"kind":"round_start","keyword":"预备","level_per_matching_ship":2}, # 金 · 超级蓄能
	"sp_auto_638005": {"num":178,"kind":"level_mirror","ratio":0.33}, # 金 · 镜像迷离
	"sp_auto_638006": {"num":179,"kind":"permanent_seizure","levels":3}, # 金 · 摄人心魄
	"sp_auto_638007": {"num":180,"kind":"capture_soul","seconds":5.0}, # 金 · 控魂
	"sp_auto_636107": {"num":181,"kind":"faction_level","faction":"艾玛","every":10,"royalty":4}, # 金 · 积少成多
	"sp_auto_638009": {"num":182,"kind":"dual_blink","front_hp":0.3,"resist":0.1,"crit":0.2,"crit_dmg":0.4}, # 金 · 双生相
	"sp_auto_638010": {"num":183,"kind":"summon_revive","tiers":[4,5]}, # 金 · 生生不息
	"sp_auto_636104": {"num":184,"kind":"sell_board","royalty":true}, # 金 · 能量汲取
	"sp_auto_636102": {"num":185,"kind":"royalty","priority":"most_equipped","faction":"艾玛","limit":200}, # 金 · 定向传输
	"sp_auto_635046": {"num":186,"kind":"grant","token":"copy_fleet","count":1}, # 金 · 点兵点将
	"sp_auto_635045": {"num":187,"kind":"grant","ships":3,"tiers":[4,5],"faction":"加达里","coins":5,"choices":0}, # 金 · 三分强援
	"sp_auto_646005": {"num":188,"kind":"grant","equip":"eq_mxy5eod0a5pe"}, # 金 · 护命灵珠
	"sp_auto_646006": {"num":189,"kind":"grant","equip":"eq_mxy5itp6b4u1"}, # 金 · 光辉圣铠
	"sp_auto_646007": {"num":190,"kind":"grant","equip":"eq_mxy5gmpeh2cl"}, # 金 · 魂祭绝刃
	"sp_auto_646008": {"num":191,"kind":"grant","equip":"eq_mxy5g0hurxxf"}, # 金 · 根源之力
	"sp_auto_646009": {"num":192,"kind":"grant","equip":"eq_mxy5eczab9zh"}, # 金 · 灵泉项链
	"sp_auto_646010": {"num":193,"kind":"grant","equip":"eq_mxy5dygb2edf"}, # 金 · 魂灭灵冠
	"sp_auto_635043": {"num":194,"kind":"grant","ships":3,"tiers":[3,4],"faction":"加达里","coins":0,"choices":0}, # 金 · 三分增援
	"sp_auto_646012": {"num":195,"kind":"grant","equip":"eq_mxy5cwpkcil9"}, # 金 · 强敌克星
	"sp_auto_646013": {"num":196,"kind":"grant","equip":"eq_mxy5hblkg0oa"}, # 金 · 灵泉法杖
	"sp_auto_646015": {"num":197,"kind":"grant","equip":"eq_mxy567mww65f"}, # 金 · 鼓舞之戒
	"sp_auto_646016": {"num":198,"kind":"grant","equip":"eq_mxy56oq6arip"}, # 金 · 梦魇之牙
	"sp_auto_646017": {"num":199,"kind":"grant","equip":"eq_mxy5flb8n4pf"}, # 金 · 末世
	"sp_auto_635040": {"num":200,"kind":"grant","ships":3,"tiers":[4,5],"faction":"艾玛","coins":5,"choices":0}, # 金 · 日落海强援
	"sp_auto_635038": {"num":201,"kind":"grant","ships":3,"tiers":[3,4],"faction":"艾玛","coins":0,"choices":0}, # 金 · 日落海增援
	"sp_auto_635030": {"num":202,"kind":"grant","ships":3,"tiers":[4,5],"coins":5,"faction":"盖伦特"}, # 金 · 逐鹿强援
	"sp_auto_671008": {"num":203,"kind":"elimination","initial_hp":10,"vouchers":2,"tiers":[5]}, # 金 · 拾荒者
	"sp_auto_635028": {"num":204,"kind":"grant","ships":3,"tiers":[3,4],"faction":"盖伦特"}, # 金 · 逐鹿增援
	"sp_auto_635018": {"num":205,"kind":"grant","ships":3,"tiers":[4,5],"coins":5,"faction":"米玛塔尔"}, # 金 · 河洛强援
	"sp_auto_635016": {"num":206,"kind":"grant","ships":3,"tiers":[3,4],"faction":"米玛塔尔"}, # 金 · 河洛增援
	"sp_auto_635013": {"num":207,"kind":"round_start","ships":1,"initial_ships":1,"tiers":[5]}, # 金 · 天兵
	"sp_auto_671013": {"num":208,"kind":"battle_start","initial_vouchers":2,"tiers":[4,5],"min_count":5,"temp_level":20}, # 金 · 群星璀璨
	"sp_auto_635012": {"num":209,"kind":"guardian","tier":5,"minimum":80,"per_round":10}, # 金 · 守护灵
	"sp_auto_635001": {"num":210,"kind":"grant","coins":12}, # 金 · 特大电池包
	"sp_auto_634037": {"num":211,"kind":"battle_start","t2":true,"both_damage":50,"all_t2_lifesteal":0.2}, # 金 · 强者恒强
	"sp_auto_671018": {"num":212,"kind":"round_start","free_rerolls":3,"expires":true}, # 金 · 无影手
	"sp_auto_671019": {"num":213,"kind":"first_in_class","initial_coins":5,"goal":2}, # 金 · 学霸
	"sp_auto_634035": {"num":214,"kind":"battle_start","target":"highest_tier","count":1,"perm_level":9}, # 金 · 随机强化
	"sp_auto_671021": {"num":215,"kind":"battle_start","min_rank":3,"damage":0.2,"hp_pct":0.25}, # 金 · 绝境逆袭
	"sp_auto_681001": {"num":216,"kind":"target_cell","every_rounds":2,"copies":1}, # 金 · 买橘子去
	"sp_auto_634032": {"num":217,"kind":"basic_attack","enemy_max_hp":0.03}, # 金 · 破败神威
	"sp_auto_634030": {"num":218,"kind":"same_tier_training","uses":2,"amount":4}, # 金 · 战略中枢
	"sp_auto_634028": {"num":219,"kind":"battle_start","random_count":3,"temp_equips":2,"quality":2,"hp_flat":300}, # 金 · 虚构武装
	"sp_auto_634014": {"num":220,"kind":"target_ship","level":10,"after_rounds":3,"extra_level":25}, # 金 · 延迟满足
	"sp_auto_633020": {"num":221,"kind":"battle_start","min_equips":2,"damage":0.15,"dmg_reduce":0.15,"initial_base_equip":1}, # 金 · 全副武装
	"sp_auto_633014": {"num":222,"kind":"battle_start","same_faction":6,"both_damage":50,"atk_speed":0.5}, # 金 · 同心协力
	"sp_auto_632012": {"num":223,"kind":"round_start","hp":3,"xp_if_full":4}, # 金 · 泉水
	"sp_auto_681011": {"num":224,"kind":"buy_capacity","cost":8,"capacity":1,"limit":3}, # 金 · 扩编高峰
	"sp_auto_681012": {"num":225,"kind":"round_start","initial_ships":1,"ships":1,"keyword":"预备"}, # 金 · 双发预备
	"sp_auto_681013": {"num":226,"kind":"round_start","initial_ships":1,"ships":1,"keyword":"殉爆"}, # 金 · 补给线：牺牲
	"sp_auto_623001": {"num":227,"kind":"grant","ships":3,"tiers":[4,5],"faction":"","coins":0,"choices":0}, # 金 · 三人游
	"sp_auto_681015": {"num":228,"kind":"round_start","initial_ships":1,"ships":1,"keyword":"入场"}, # 金 · 双发入场
	"sp_auto_681016": {"num":229,"kind":"rift","multiplier":2}, # 金 · 混沌次元
	"sp_auto_622010": {"num":230,"kind":"play_ship","tier":3,"level":6}, # 金 · 中流砥柱
	"sp_auto_622008": {"num":231,"kind":"battle_start","low_only_copy":true}, # 金 · 小咖秀
	"sp_auto_622003": {"num":232,"kind":"travel_pair","last_tier":3}, # 金 · 永不独行
	"sp_auto_615006": {"num":233,"kind":"grant","coins":25,"hp":-20}, # 金 · 搏命
	"sp_auto_681023": {"num":234,"kind":"purchases","every":3,"sum":10,"coins":1}, # 金 · 危险数字
	"sp_auto_615002": {"num":235,"kind":"grant","token":"equip_box","count":1,"hp":15,"vouchers":1,"tiers":[5]}, # 金 · 紧急救援
	"sp_auto_615001": {"num":236,"kind":"deploy_missing","tier":5,"level_per_commander":7,"progress":1,"every_rounds":2,"add":1}, # 金 · 大明星
	"sp_auto_614007": {"num":237,"kind":"elite_pouch","tiers":[4,5],"min_count":3}, # 金 · 王牌部队
	"sp_auto_614006": {"num":238,"kind":"refit","merge_delta":-1}, # 金 · 有舍有得
	"sp_auto_614001": {"num":239,"kind":"headhunter","tier":4,"choices":2,"copies":4}, # 金 · 资深猎头
	"sp_auto_613011": {"num":240,"kind":"round_start","initial_vouchers":1,"tiers":[2],"xp":2,"coins_if_max":2}, # 金 · 胜利长阶
}

static var RULES := _playable_rules()


static func _playable_rules() -> Dictionary:
	var result := {}
	for id in _COMPILED_RULES:
		var raw := Table.find(id)
		var row: Dictionary = Catalog.SUPPORTS.get(id, {})
		if not Table.is_playable(raw) or not Table.is_playable(row): continue
		var rule: Dictionary = _COMPILED_RULES[id]
		if Table.is_disabled(rule) or raw.quality != row.quality: continue
		if rule.get("kind") != raw.effect.kind or rule.get("num") != raw.effect.num: continue
		if rule.kind != row.effect.kind or rule.num != row.effect.num: continue
		result[id] = rule
	result.make_read_only()
	return result


var sys
var s: Dictionary
var rng: RandomNumberGenerator


static func definition(card_id: String) -> Dictionary:
	if not RULES.has(card_id): return {}
	var c: Dictionary = Table.CARDS[card_id].duplicate(true)
	c.effect = RULES[card_id].duplicate(true)
	c.effect.id = card_id
	c.get_or_add("status", Catalog.SUPPORTS[card_id].get("status",""))
	c.grade = ["","铜","银","金"][c.quality]
	c.tag = c.effect.kind
	return c


# A fresh dispatch frame makes nested events (e.g. a purchase generating
# tactics for the same seat) safe. Preview duels can reuse a seat number.
static func dispatch(system, seat_idx: int, event: String, ctx: Dictionary) -> Dictionary:
	var seat: Dictionary = ctx.get("seat",system.seats.get(seat_idx,{}))
	if seat.is_empty(): return {"ok":false,"reason":"未知席位"}
	var frame = new()
	frame.sys = system
	frame.s = seat
	frame.rng = ctx.get("rng",system.support_rng)
	frame._run(event,ctx)
	return ctx


static func on_pick(sys, seat_idx: int, card_id: String, ctx: Dictionary) -> Dictionary:
	ctx.card_id = card_id
	return dispatch(sys,seat_idx,"pick",ctx)


static func on_round_start(sys, seat_idx: int, round_no: int, ctx: Dictionary) -> Dictionary:
	ctx.round_no = round_no
	return dispatch(sys,seat_idx,"round",ctx)


static func on_shop_refresh(sys, seat_idx: int, is_free: bool, ctx: Dictionary) -> Dictionary:
	ctx.is_free = is_free
	ctx.get_or_add("automatic",false)
	return dispatch(sys,seat_idx,"refresh",ctx)


static func on_ship_bought(sys, seat_idx: int, ship_inst: Dictionary, cost: int, ctx: Dictionary) -> Dictionary:
	ctx.u = ship_inst
	ctx.cost = cost
	return dispatch(sys,seat_idx,"buy",ctx)


static func on_ship_sold(sys, seat_idx: int, ship_inst: Dictionary, refund: int, ctx: Dictionary) -> Dictionary:
	ctx.u = ship_inst
	ctx.refund = refund
	ctx.get_or_add("from_hand",false)
	return dispatch(sys,seat_idx,"sell",ctx)


static func on_ship_deployed(sys, seat_idx: int, ship_inst: Dictionary, ctx: Dictionary) -> Dictionary:
	ctx.u = ship_inst
	return dispatch(sys,seat_idx,"deploy",ctx)


static func on_tactic_played(sys, seat_idx: int, tactic_id: String, target_ship: Dictionary, ctx: Dictionary) -> Dictionary:
	ctx.u = target_ship
	ctx.get_or_add("token",Tokens.find(tactic_id))
	ctx.get_or_add("choice",0)
	return dispatch(sys,seat_idx,"tactic",ctx)


static func on_tier_upgraded(sys, seat_idx: int, new_tier: int, ctx: Dictionary) -> Dictionary:
	ctx.tier = new_tier
	return dispatch(sys,seat_idx,"tier",ctx)


static func on_combat_start(sys, seat_idx: int, fleet: Array, enemy_fleet: Array, ctx: Dictionary) -> Dictionary:
	ctx.fleet = fleet
	ctx.enemy_fleet = enemy_fleet
	return dispatch(sys,seat_idx,"combat" if ctx.has("k") else "prepare",ctx)


static func on_combat_end(sys, seat_idx: int, won: bool, damage_dealt: int, damage_taken: int, ctx: Dictionary) -> Dictionary:
	ctx.won = won
	ctx.damage_dealt = damage_dealt
	ctx.damage_taken = damage_taken
	ctx.get_or_add("draw",false)
	return dispatch(sys,seat_idx,"end",ctx)


static func get_card_live_telemetry(sys, seat_idx: int, card_id: String) -> Dictionary:
	return telemetry(sys.seats.get(seat_idx,{}),card_id)


static func telemetry(seat: Dictionary, card_id: String) -> Dictionary:
	for card in seat.get("supports",[]):
		if card.id != card_id: continue
		var e: Dictionary = card.effect
		var count: int = int(e.get("stacks",e.get("progress",e.get("triggers",0))))
		var goal: int = int(e.get("goal",e.get("every",0)))
		var active: bool = e.get("active",not e.get("paid",false))
		var label := ""
		match e.kind:
			"commander_guard":
				count = e.amount
				label = "减伤 %d" % count
			"prep_total_level":
				count = e.get("levels",0)
				goal = e.threshold
				label = "舰队 %d/%d 级" % [count,goal]
			"commander_level":
				count = seat.level
				goal = e.get("level",6)
				label = "指挥官 %d/%d 级" % [count,goal]
			"loss_reward":
				count = mini(e.get("lost",0),e.losses)
				goal = e.losses
				active = count < goal
				label = "败场 %d/%d" % [count,goal]
			"win":
				count = seat.get("streak",0)
				goal = e.get("streak",1)
				label = "连胜 %d/%d" % [count,goal]
			"spend": count = seat.get("rebate_progress",0)
			"purchases": count = seat.get("recent_buys",[]).size()
			"fleet_attacks": count = e.get("attacks",0) % e.every
			"cast_reward":
				count = seat.get("cast_coins",0)
				goal = e.limit
				label = "已获 %d/%d 能量" % [count,goal]
			"random_tier":
				count = e.tier
				label = "本轮 %d 阶" % count
			"interest":
				count = floori(maxi(0,seat.coins)/float(e.per_coins))
				label = "利息 +%d" % count
			"keyword":
				if goal>0: count %= goal
			"play_ship":
				if e.has("distinct_tiers"):
					count = seat.get("played_tiers",[]).size()
					goal = e.distinct_tiers
					label = "不同品阶 %d/%d" % [count,goal]
				elif e.has("every_same_faction"):
					goal = e.every_same_faction
					for value in seat.get("played_factions",{}).values(): count = maxi(count,value % goal)
					label = "同势力 %d/%d" % [count,goal]
				elif e.has("first_per_round"):
					active = seat.get("played",0)==0
					label = "首次打出" if active else "本轮已领取"
			"target_cell":
				if e.has("cell"):
					goal = e.every_rounds
					count = (seat.round-e.start)%goal
					label = "%d/%d 回合" % [count,goal]
				else: label = "请选择阵位"
			"faction_level":
				label = "等级 %d/%d" % [count,goal]
			"prep_equip":
				active = e.get("paid",0)<e.limit
				label = "预备 %d/%d · 装备 %d/%d" % [count,goal,e.get("paid",0),e.limit]
			"crystal_dome": label = "护盾 %d" % count
			"core_power": label = "已累计 +%d 级" % count
			"royalty_exchange","prism","convert_royalty","royalty":
				count = seat.amarr_royalty
				label = "皇权 %d 级" % count
			"credit":
				count = maxi(0,-seat.coins)
				goal = e.limit
				label = "已借 %d/%d" % [count,goal]
			"low_hp":
				label = "前排 · 生命低于 50%"
			"shop_discount":
				var offers: Array = seat.get("offers",[])
				var discounts: Array = seat.get("shop_discounts",[])
				count = 0
				for idx: int in mini(offers.size(),discounts.size()):
					if not offers[idx].is_empty() and discounts[idx] == -e.amount:
						count += 1
				label = "折扣 %d 张" % count
			"mystery_ship":
				count = 0
				for ship: Dictionary in seat.get("hand",[]):
					if ship.get("mystery",false):
						count += 1
				label = "神秘舰船 %d" % count
			"wager":
				count = e.temp_level
				label = "临时等级 +%d" % count
			"basic_attack":
				if e.has("back_rows"):
					count = e.get("shots",0)
					goal = e.stacks
					if seat.has("battle_ref"):
						var battle: EveBattleSimulator = seat.battle_ref.get_ref()
						if battle:
							count = 0
							var key := "shots_"+str(e.armor_dmg)
							for shooter: EveShip in battle.ships:
								if shooter.team == seat.battle_team and shooter.alive and shooter.total_hp() > 0.:
									count = maxi(count,mini(goal,shooter.skill_memory.get(key,0)))
					label = "最高 %d/%d 层" % [count,goal]
			"buy_capacity":
				goal = e.limit
				count = e.get("spent",0)
				active = count < goal
			"battle_start":
				if e.has("distribute_temp_level"):
					count = e.distribute_temp_level + (seat.round-e.acquired_round)*e.per_round
					label = "临时等级 +%d" % count
				if e.has("multiple"):
					count = seat.get("units",[]).filter(func(a): return a.get("faction_cn","")==e.faction).size()
					active = count > 0 and count % e.multiple == 0
					label = "%s %d 艘" % [e.faction,count]
			"round_start":
				if e.has("free_rerolls"):
					count = seat.free_rerolls
					label = "免费刷新 %d" % count
			"target_ship","deploy_missing","grant","prediction":
				if e.has("after_rounds") and e.has("due"):
					goal = e.after_rounds
					count = clampi(goal+seat.round-e.due,0,goal)
					label = "%d/%d 回合" % [count,goal]
					active = count < goal
				else:
					count = seat.get("tactics",[]).filter(func(t): return t.get("support_id","")==card_id).size()
					active = count>0 or e.has("cell") or (e.has("equip") or e.has("capacity"))
					label = "余 %d 张" % count if count else "已领取"
					if e.num==188 and seat.has("battle_ref"):
						var battle: EveBattleSimulator = seat.battle_ref.get_ref()
						active = false
						count = 0
						if battle:
							for ship in battle.ships:
								if ship.team!=seat.battle_team or not ship.alive: continue
								if not ship.skill_memory.get("equipment",[]).any(func(p): return p.has("shielded_bonus")): continue
								for shield in ship.skill_barriers:
									if shield.layer==&"shield" and shield.left>0.:
										count += ceili(shield.left)
										active = true
						label = "护盾 %d" % count
		if label.is_empty():
			label = "%d/%d" % [count,goal] if goal>0 else ("已触发 %d 次" % count if count else ("生效中" if active else "已完成"))
		var fraction := clampf(float(count)/goal,0.,1.) if goal>0 else float(active or count>0 or e.kind=="grant")
		var counter_text := label if e.kind == "mystery_ship" else str(e.get("counter_text",label))
		return {"counter_text":counter_text,"active":active,"stacks":count,"progress":fraction}
	return {"counter_text":"未选择","active":false,"stacks":0,"progress":0.0}


func _run(event: String, ctx: Dictionary) -> void:
	match event:
		"pick":
			var card := definition(ctx.card_id)
			var owned: Array = s.get_or_add("supports",[])
			ctx.ok = not card.is_empty() and owned.size() < SUPPORT_CAP and not owned.any(func(c): return c.id==ctx.card_id)
			if not ctx.ok: return
			for u in sys._board(s):
				u.get_or_add("_support_level",u.get("level",1))
			owned.append(card)
			var before: int = s.tactics.size()
			_acquire(card)
			_custom(event,card.effect,ctx)
			for i in range(before,s.tactics.size()):
				s.tactics[i].get_or_add("support_id",card.id)
			sys._milestones(s,rng)
			return
		"round":
			if s.get("_support_round",-1) == ctx.round_no: return
			s._support_round = ctx.round_no
			s.round = ctx.round_no
			_retry_ship_awards()
			_round(ctx)
		"distribute": _distribute_royalty(ctx.units)
		"tier":
			s.level = ctx.tier
			sys.first_levels.get_or_add(ctx.tier,s.seat)
			for e in sys._effects(s,"commander_level"):
				if not e.has("level"): _reward(e.reward)
		"deploy":
			if bool(ctx.u.get("_entry_settled",false)): return
			_deploy(ctx.u)
		"buy":
			var slot := int(ctx.get("slot", -1))
			var discounts: Array = s.get("shop_discounts", [])
			if slot >= 0 and slot < discounts.size(): discounts[slot] = 0
			_buy(ctx.u.id)
		"refresh": _refresh(ctx.get("offers",s.get("offers",[])),ctx.automatic)
		"sell":
			if not ctx.from_hand:
				for e in sys._effects(s,"sell_board"):
					if e.has("royalty"): Keywords.add_amarr_royalty(s,int(ctx.u.get("level",1)))
					else:
						for a in sys._sample(sys._board(s),e.random_count,rng): sys._gain_level(s,a,e.level,rng)
		"level": _level(ctx.u,ctx.amount,bool(ctx.get("combat_only",false)))
		"milestone": _milestone(ctx.levels,bool(ctx.get("combat_only",false)))
		"keyword":
			# Native keyword publications include a unit index and may be explicit
			# repeats on an already deployed unit. A redeploy is not a publication.
			var unit: Dictionary = ctx.get("u",{})
			if not ctx.has("unit_index") and not ctx.get("bonus_prep",false) and not unit.is_empty():
				if ctx.keyword in ["入场","预备"] and bool(unit.get("_entry_settled",false)): return
				if ctx.keyword in ["预备"]:
					if unit.get("_support_prep_round",-1) == s.round: return
					unit._support_prep_round = s.round
			_keyword(ctx.keyword)
		"merge":
			for e in sys._effects(s,"merge"):
				if sys._faction(ctx.u) == e.faction and sys._count(e,"progress") % e.every == 0:
					var tier := rng.randi_range(1,5)
					sys._strategy(s,rng,tier>=4)
					s.tactics.back().tier = tier
		"spend":
			for e in sys._effects(s,"spend"):
				var total: int = sys._count(s,"rebate_progress",ctx.amount)
				while total >= e.every:
					total -= e.every
					_linked_token(e.reward.token,"sp_auto_652006",{"support_id":e.id})
				s.rebate_progress = total
		"elimination":
			for e in sys._effects(s,"elimination"): sys._vouchers(s,e.vouchers,e.tiers)
		"use":
			if ctx.token.id in ["spring","rift"]:
				var cell: Vector2i = ctx.get("cell",ctx.get("u",{}).get("cell",Vector2i(-1,-1)))
				ctx.ok = false
				if cell.x<EveBoard.own_zone_row0() or cell.x>=EveBoard.ROWS or cell.y<0 or cell.y>=EveBoard.COLS: return
				for effect in sys._effects(s,ctx.token.id):
					effect.cell = cell
					ctx.ok = true
				return
		"tactic":
			var token: Dictionary = ctx.token
			var e: Dictionary = token.get("effect",{})
			if token.id=="buy_capacity": sys._count(e,"spent")
			if e.has("after_rounds"):
				for effect in sys._effects(s,"target_ship"):
					if effect.id==e.id: effect.due = s.round+e.after_rounds
		"sync":
			_retry_ship_awards()
			_silver_sync_tactics()
			# Native keyword grants and resonance can change levels outside
			# _gain_level. Reconcile those gains before the next snapshot.
			if not s.supports.is_empty() and not s.get("combat_prepared",false):
				sys._milestones(s,rng)
		"prepare":
			if s.get("_support_prepare_round",-1) == s.round and s.has("combat_cards"):
				ctx.cards = s.combat_cards
				return
			s._support_prepare_round = s.round
			ctx.units = ctx.get("fleet",sys._board(s))
			for c in s.get("supports",[]): _custom(event,c.effect,ctx)
			ctx.cards = _prepare(ctx.units,ctx)
			s.combat_cards = ctx.cards
			for c in s.get("supports",[]): _custom("cards",c.effect,ctx)
			return
		"combat": _opening(ctx)
		"attack": _attack(ctx.ship)
		"tick":
			for e in sys._effects(s,"low_hp"):
				_low_hp(e,ctx.k,ctx.team,ctx.dt)
		"cast": _cast(ctx.k,ctx.ship)
		"end": _finish(ctx.won,ctx.draw)
	for card in s.get("supports",[]): _custom(event,card.effect,ctx)


# basic_channels reads basic_flat only on the shield channel, before crit,
# front-layer selection and bypass. Never add this term to shared hit.raw.
static func basic_shield_bonus(seat: Dictionary, victim: EveShip) -> float:
	var bonus := 0.
	for card: Dictionary in seat.get("supports",[]):
		var effect: Dictionary = card.effect
		if effect.has("enemy_max_shield"):
			bonus += float(effect.enemy_max_shield) * victim.max_hp.shield
		if effect.has("enemy_max_hp"):
			bonus += float(effect.enemy_max_hp) * victim.total_max_hp()
	return bonus


func _custom(event: String, e: Dictionary, ctx: Dictionary) -> void:
	var n: int = e.num
	if n<=50: _bronze_a(n,event,e,ctx)
	elif n<=100: _bronze_b(n,event,e,ctx)
	elif n<=170: _silver(n,event,e,ctx)
	else: _gold(n,event,e,ctx)


# Each reward rolls against the current shop ceiling, even after a level-up.
func _reward(rule: Dictionary) -> void:
	if rule.get("num",0) in [7,8,9,15,16,21,24,38]:
		sys._count(s,"coins",rule.get("coins",0))
		_award_ships(rule,rule.ships)
		return
	if not rule.get("shop_max",false):
		sys._reward(s,rule,rng)
		return
	var options: Array = sys._candidates({"tiers":[mini(5,s.level)]})
	if options.is_empty(): return
	for i in rule.ships:
		var offers: Array = sys._sample(options,rule.choices,rng).duplicate(true)
		_linked_token("discover","sp_auto_651004",{"offers":offers})


# Retry only the missing prints, preserving the tier/faction at trigger time.
func _award_ships(rule: Dictionary, count: int, maturity_id: int = 0) -> bool:
	for i in count:
		if sys._reinforce(s,rule,rng): continue
		s.get_or_add("_pending_support_ships",[]).append({
			"rule":rule.duplicate(true),"count":count-i,"maturity_id":maturity_id})
		return false
	return true


func _retry_ship_awards() -> void:
	if not s.has("_pending_support_ships"): return
	var pending: Array = s._pending_support_ships
	s.erase("_pending_support_ships")
	for award: Dictionary in pending:
		if not _award_ships(award.rule,award.count,award.maturity_id): continue
		if not award.maturity_id: continue
		# A claim belongs to the seat even after a sale, merge or recall.
		for u: Dictionary in sys._board(s) + s.get("hand",[]):
			if u.get("maturity_pending",0) == award.maturity_id:
				u.erase("maturity_pending")
				u.maturity_paid = true


func _linked_token(id: String, subcard: String, data: Dictionary = {}) -> void:
	var row: Dictionary = Table.SUBCARDS[subcard]
	data.merge({"name":row.name,"desc":row.desc.replace("星币","能量")})
	sys._token(s,id,data)


func _acquire(card: Dictionary) -> void:
	var e: Dictionary = card.effect
	e.acquired_round = s.get("round",1)
	if e.has("initial_hp"): sys._heal(s,e.initial_hp)
	if e.has("initial_coins"): sys._count(s,"coins",e.initial_coins)
	if e.has("initial_royalty"): Keywords.add_amarr_royalty(s, e.initial_royalty)
	if e.has("initial_base_equip"): sys.grant_base_equipment(s,rng)
	if e.has("initial_vouchers"): sys._vouchers(s,e.initial_vouchers,e.tiers)
	if e.has("initial_ship") and sys._give_copy(s,e.initial_ship):
		# The permanent bloom_seed marker follows the wearer through merges.
		if e.kind=="bloom_seed": s.hand.back().bloom_seed = true
	if e.has("initial_ships"): _award_ships(e,e.initial_ships)
	match e.kind:
		"grant":
			var linked := {2:"sp_auto_651007",3:"sp_auto_652006",12:"sp_auto_652001"}
			if linked.has(e.num):
				for i in e.count: _linked_token(e.token,linked[e.num],{"support_id":card.id})
			else:
				_reward(e)
		"interest": sys._count(s,"coins",e.coins)
		"random_tier": e.tier = rng.randi_range(1,5)
		"prediction":
			_linked_token("predict","sp_auto_6710122",{"win":true})
			_linked_token("predict","sp_auto_6710123",{"win":false})
		"target_ship":
			var targets := {55:"sp_auto_652003",57:"sp_auto_652005",74:"sp_auto_652008",
				82:"sp_auto_635022",90:"sp_auto_651008"}
			if targets.has(e.num):
				for i in e.get("uses",1):
					_linked_token("target_ship",targets[e.num],{"target_mode":"ally_ship",
						"effect":e.duplicate(true),"support_id":card.id})
			else: sys._target_token(s,e,card.name,card.desc.replace("星币","能量"))
		"target_cell","deploy_missing","buy_capacity":
			var issued_name: String = "大明星" if e.num == 236 else card.name
			sys._token(s,e.kind,{"name":issued_name,"effect":e,"cost":e.get("cost",0),"uses":e.get("limit",1),
				"target_mode":"cell" if e.kind=="target_cell" else "none","desc":card.desc.replace("星币","能量")})
		"steal_royalty": sys._steal_token(s,e.amount)
		"strategy":
			if e.has("initial"): sys._strategy(s,rng,s.level >= e.upgrade_at)


func _round(ctx: Dictionary) -> void:
	var units: Array = sys._board(s)
	var round_no: int = ctx.round_no
	var rested: bool = ctx.get("rested", s.get("played",0)==0)
	# The keyword engine publishes each actual prep, including repeats.
	for e in sys._effects(s,"round_start"):
		if e.has("if_no_ship_played") and rested: sys._count(s,"coins",e.coins)
		if e.has("free_rerolls"):
			s.free_rerolls += e.free_rerolls
			if e.get("expires", false): s.free_rerolls_expiring = int(s.get("free_rerolls_expiring", 0)) + int(e.free_rerolls)
		if e.has("royalty_per_commander_level"): Keywords.add_amarr_royalty(s, s.level*e.royalty_per_commander_level)
		if e.has("xp"):
			if s.level >= 6: sys._count(s,"coins",e.coins_if_max)
			else: sys._count(s,"xp",e.xp)
		if e.has("hp"):
			if s.hp == 60: sys._count(s,"xp",e.xp_if_full)
			else: sys._heal(s,e.hp)
		if e.has("initial_ships"):
			_award_ships(e,e.ships)
		else:
			for i in e.get("ships",0): sys._reinforce(s,e,rng)
		if e.has("win_copy") and s.get("last_win",false):
			var stocked: Array = units.filter(func(u): return sys._faction(u)==e.faction and sys.pool.get(u.id,0)>0)
			for a in sys._sample(stocked,1,rng): sys._give_ship(s,a.id)
		if e.has("level_per_matching_ship"):
			var group: Array = units.filter(Keywords._has_prep)
			for a in group: sys._gain_level(s,a,e.level_per_matching_ship*group.size(),rng)
	for e in sys._effects(s,"strategy"):
		sys._strategy(s,rng,s.get("last_win",false) if e.has("win_upgrade") else s.level >= e.upgrade_at)
	for e in sys._effects(s,"random_tier"): e.tier = rng.randi_range(1,5)
	for e in sys._effects(s,"refit"):
		for a in sys._sample(units.filter(func(u): return not u.get("tech_upgraded",false) and not u.get("summon",false) and int(u.get("tech_progress",0)) < 3),1,rng): sys._progress(s,a)
	for e in sys._effects(s,"steal_royalty"): sys._steal_token(s,e.amount)
	for e in sys._effects(s,"royalty_exchange"):
		if s.amarr_royalty >= e.cost:
			s.amarr_royalty -= e.cost
			sys._count(s,"coins",e.coins)
	for e in sys._effects(s,"target_cell"):
		if e.has("cell") and round_no>e.start and (round_no-e.start)%e.every_rounds==0:
			for a in units:
				if sys._cell(a)==e.cell: sys._give_ship(s,a.id)


func _finish(won: bool, draw: bool) -> void:
	s.last_win = won
	s.streak = s.get("streak",0)+1 if won else 0
	if won:
		sys._count(s,"wins")
		for e in sys._effects(s,"win"):
			if s.streak < e.get("streak",1): continue
			sys._count(s,"coins",e.get("coins",0))
			sys._heal(s,e.get("hp",0))
			if e.has("copy_highest_level") and not sys._board(s).is_empty():
				var sorted: Array = sys._board(s).filter(func(a): return sys._cards.has(a.id) and not a.get("summon",false))
				if sorted.is_empty(): continue
				sorted.sort_custom(func(a,b): return a.get("level",1)>b.get("level",1))
				sys._give_copy(s,sorted[0].id)
		for e in sys._effects(s,"wager"):
			sys._heal(s,1)
			e.temp_level += 1
	elif not draw:
		for e in sys._effects(s,"loss_reward"):
			if sys._count(e,"lost") == e.losses: sys._count(s,"xp",e.xp)
	if s.has("prediction"):
		if not draw and s.prediction == won:
			if won: sys._vouchers(s,2,[3])
			else: sys._count(s,"coins",4)
		s.erase("prediction")
	for e in sys._effects(s,"interest"):
		sys._count(s,"coins",floori(maxi(0,s.coins)/float(e.per_coins))*e.bonus)


func _refresh(offers: Array, automatic: bool) -> void:
	var discounts: Array[int] = []
	discounts.resize(offers.size())
	if not offers.is_empty():
		if automatic and sys._has(s,"auto_refresh"):
			var higher := mini(5, s.level+1)
			var taken := offers.slice(1).map(func(offer): return offer.get("id",""))
			var options: Array = sys._by_tier[higher].filter(func(card): return card.id not in taken)
			var candidate: Dictionary = sys._draw(options,rng,sys._flow(s),false)
			if not candidate.is_empty(): offers[0] = candidate
		for e in sys._effects(s,"shop_discount"):
			discounts[rng.randi_range(0,offers.size()-1)] -= e.amount
	s.shop_discounts = discounts
	s.offers = offers


func _buy(id: String) -> void:
	for e in sys._effects(s,"purchases"):
		var recent: Array = s.get_or_add("recent_buys",[])
		recent.append(id)
		if recent.size() == e.every:
			sys._count(s,"coins",e.coins)
			var sum := 0
			var available := []
			for key in recent:
				if sys._cards.has(key):
					sum += int(sys._cards[key].tier)
					if sys.pool.get(key, 0) > 0: available.append(key)
				else:
					var effect: Dictionary = sys.EFFECT_TABLE.find(key)
					sum += int(effect.get("tier", 0))
					if effect.get("implemented", false): available.append(key)
			if sum == e.sum:
				for key in sys._sample(available, 1, rng):
					if sys._cards.has(key):
						sys._give_ship(s, key)
					else:
						sys.EFFECT_CARDS.grant_to(sys, s, key, rng)
			recent.clear()


func _level(u: Dictionary, amount: int, combat_only := false) -> void:
	var previous: int = u.level-amount
	amount += maxi(0,previous-int(u.get("_support_level",previous)))
	u._support_level = u.level
	if sys._faction(u) == "艾玛":
		for e in sys._effects(s,"faction_level"):
			var n: int = sys._count(e,"progress",amount)
			if n >= e.every: Keywords.add_amarr_royalty(s, floori(float(n)/e.every)*e.royalty)
			e.progress = n % e.every
	if combat_only: return
	for e in sys._effects(s,"ship_level"):
		if e.has("same_faction") and u.level >= e.threshold and not u.has("maturity_paid"):
			if u.has("maturity_pending"):
				_retry_ship_awards()
				continue
			var claim: int = sys._count(e,"maturity_claims")
			if _award_ships({"faction":sys._faction(u)},e.same_faction,claim):
				u.maturity_paid = true
			else:
				u.maturity_pending = claim


func _milestone(levels: int, combat_only := false) -> void:
	for u in sys._board(s):
		var current := int(u.get("level",1))
		var previous := int(u.get("_support_level",current))
		if current > previous: _level(u,current-previous,combat_only)
		u._support_level = current
		if current >= 20 and not u.has("coil"):
			for e in sys._effects(s,"ship_level"):
				if e.has("perm_cap_delta"):
					u.coil = true
					sys._count(u,"perm_cap_delta",e.perm_cap_delta)
		if not combat_only:
			for e in sys._effects(s,"ship_level"):
				if e.has("same_faction") and current >= e.threshold and not u.has("maturity_paid"):
					if u.has("maturity_pending"):
						_retry_ship_awards()
						continue
					var claim: int = sys._count(e,"maturity_claims")
					if _award_ships({"faction":sys._faction(u)},e.same_faction,claim):
						u.maturity_paid = true
					else:
						u.maturity_pending = claim
	if combat_only: return
	for e in sys._effects(s,"prep_total_level"):
		if s.get("combat_prepared",false) or s.get("settled_round",-1)==s.round: continue
		e.levels = levels
		if levels >= e.threshold and not e.has("paid"):
			e.paid = true
			sys._count(s,"xp",e.xp)
	for e in sys._effects(s,"commander_level"):
		if e.has("level") and s.level >= e.level and not e.has("paid"):
			e.paid = true
			sys._reward(s,e.reward,rng)


func _deploy(u: Dictionary) -> void:
	# Keep the original baseline through a promotion that returns the card to hand.
	if not u.has("_support_level"):
		u._support_level = int(u.get("level",1))
	u._deployed = true
	if (u.get("t2",false) or u.get("tech_upgraded",false)) and sys._has(s,"play_t2"):
		u.follow_through = true
	var first: bool = sys._count(s,"played") == 1
	var faction: String = sys._faction(u)
	for e in sys._effects(s,"random_tier"):
		if u.tier == e.tier: sys._gain_level(s,u,e.level,rng)
	for e in sys._effects(s,"play_ship"):
		if first and e.has("grant_same_tier"):
			_award_ships({"tiers":[mini(u.tier,s.level)]},e.grant_same_tier)
		if e.get("tier",0) == u.tier: sys._gain_level(s,u,e.level,rng)
		if e.has("every_same_faction"):
			if sys._count(s.get_or_add("played_factions",{}),faction) % e.every_same_faction == 0:
				_award_ships({"faction":faction},e.same_faction)
		if e.has("distinct_tiers"):
			var tiers: Array = s.get_or_add("played_tiers",[])
			if u.tier not in tiers: tiers.append(u.tier)
			if tiers.size() >= e.distinct_tiers:
				for a in sys._board(s): sys._gain_level(s,a,e.fleet_level,rng)
				tiers.clear()
	sys._milestones(s,rng)


func _keyword(keyword: String) -> void:
	for e in sys._effects(s,"keyword"):
		if e.keyword != keyword: continue
		if e.has("random_count"):
			var pool_units: Array = sys._board(s).filter(func(a): return sys._faction(a) == e.faction)
			for u in sys._sample(pool_units,e.random_count,rng): sys._gain_level(s,u,e.level,rng)
		elif sys._count(e,"progress") % e.every == 0:
			_award_ships(e.reward,e.reward.ships)


func _prepare(units: Array, ctx: Dictionary = {}) -> Array:
	var online_remote := bool(ctx.get("online_remote",false))
	var econ_rng: RandomNumberGenerator = null if online_remote else (ctx.get("econ_rng",rng) as RandomNumberGenerator)
	var by_faction := {}
	var high := 0
	var top := 0
	var all_t2 := true
	for u in units:
		sys._count(by_faction,sys._faction(u))
		top = maxi(top,u.tier)
		if u.tier >= 4: high += 1
		if not sys.is_motherhive(u) and not bool(u.get("summon",false)):
			if not (u.get("t2",false) or u.get("tech_upgraded",false)): all_t2 = false
		u.round_kills = 0
		u.get_or_add("temp_level",0)
		u.get_or_add("equips",[])
	for e in sys._effects(s,"battle_start"):
		if e.has("perm_level"):
			for u in sys._sample(units.filter(func(a): return a.tier==top),1,rng):
				u.level = int(u.get("level",1)) + int(e.perm_level)
				sys._support_event(s,"level",{"u":u,"amount":int(e.perm_level),"combat_only":true},rng)
				sys._support_event(s,"milestone",{"levels":0,"combat_only":true},rng)
				if econ_rng != null:
					sys._milestones(s,econ_rng)
		if e.has("max_coins") and s.coins <= e.max_coins and econ_rng != null:
			var saved_rng := rng
			rng = econ_rng
			_award_ships(e.reward,e.reward.ships)
			rng = saved_rng
		if e.has("low_only_copy") and high==0 and econ_rng != null:
			var stocked := units.filter(func(a): return sys.pool.get(a.id,0)>0)
			for a in sys._sample(stocked,1,econ_rng): sys._give_ship(s,a.id)
		if e.has("distribute_temp_level") and not units.is_empty():
			var n: int = e.distribute_temp_level + (s.round-e.acquired_round)*e.per_round
			for i in n: units[rng.randi_range(0,units.size()-1)].temp_level += 1
	if econ_rng != null:
		sys._milestones(s,econ_rng)
	_distribute_royalty(units)
	var cards := []
	for u in units:
		var c: Dictionary = u.duplicate(true)
		if c.get("nest",false): c.id = "tristan"
		var mods := {"guard":u.get("perm_guard",0.),"lifesteal":u.get("perm_lifesteal",0.)}
		var faction: String = sys._faction(u)
		for e in sys._effects(s,"wager"): c.temp_level += e.temp_level
		# A pre-staged roster without deployment events counts as its
		# initial play. A ship already played before the pick must replay.
		var staged_upgrade: bool = not c.get("_deployed",false) and (c.get("t2",false) or c.get("tech_upgraded",false))
		if c.get("follow_through",false) or staged_upgrade:
			for e in sys._effects(s,"play_t2"): sys._sum_mods(mods,e,["crit_rate","lifesteal"])
		for e in sys._effects(s,"battle_start"):
			if e.has("faction") and e.faction != faction: continue
			if e.has("multiple") and by_faction[faction] % e.multiple != 0: continue
			if e.has("min_count") and (high < e.min_count or u.tier not in e.tiers): continue
			if e.has("min_rank") and s.get("rank",1) < e.min_rank: continue
			if e.has("same_faction") and by_faction[faction] < e.same_faction: continue
			if e.has("min_low_tier") and (units.size()-high < e.min_low_tier or u.tier<=3): continue
			if e.has("min_equips") and c.equips.size() < e.min_equips: continue
			if e.has("front_rows") and sys._row(c) >= e.front_rows: continue
			if e.has("t2") and not (c.get("t2",false) or c.get("tech_upgraded",false)): continue
			if e.has("temp_level"): c.temp_level += e.temp_level
			if e.has("min_factions") and by_faction.size() >= e.min_factions:
				c.temp_level += e.temp_per_commander_level*s.level
			if e.has("both_damage"):
				for key in ["temp_shield_dmg","temp_armor_dmg"]: sys._count(c,key,e.both_damage)
			if all_t2: mods.lifesteal += e.get("all_t2_lifesteal",0.)
			mods.guard += e.get("dmg_reduce",0.)
			sys._sum_mods(mods,e,["damage","hp_pct","atk_speed","crit_rate","temp_armor","empty_hp","recovery"])
		mods.temp_armor = mods.get("temp_armor",0)+u.get("temp_armor",0)
		c.support_mods = mods
		u.temp_level = c.temp_level
		cards.append(c)
	for e in sys._effects(s,"battle_start"):
		if not e.has("temp_equips"): continue
		var eligible := cards.filter(func(c): return not _temporary_choices(c,e.quality).is_empty())
		for c in sys._sample(eligible,e.random_count,rng):
			sys._count(c.support_mods,"temp_armor",e.hp_flat)
			for i in e.temp_equips:
				var choices := _temporary_choices(c,e.quality)
				if choices.is_empty(): break
				var item: Dictionary = choices[rng.randi_range(0,choices.size()-1)].duplicate(true)
				# Adapter reads all slots for stats. MatchSystems mounts only the
				# first three for combat triggers, so retain the overflow separately.
				if sys._mounted_items(c).size() >= sys.EQUIP_CAP:
					c.get_or_add("_bonus_equipment",[]).append(item.params)
				c.equips.append(item)
	return cards


func _temporary_choices(card: Dictionary, quality: int) -> Array:
	if card.get("no_equipment",false): return []
	# Bypass only the permanent slot cap. Keep hull restrictions and uniqueness.
	var probe := card.duplicate()
	probe.equips = []
	var occupied := {}
	for slot in card.equips: occupied[sys._item(slot).get("id","")] = true
	return sys._gear[quality].filter(func(item):
		return not (item.unique and occupied.has(item.id)) and sys.can_equip(probe,item).ok)


func _distribute_royalty(units: Array) -> void:
	if s.get("no_royalty_distribution",false): return
	var eligible := []
	for u in units:
		if sys._mounted(u).any(func(p): return bool(p.get("no_royalty_share",false))): continue
		if u.get("star_origin",false) or sys._faction(u) == "艾玛" or sys._mounted(u).any(func(p): return p.has("royalty")): eligible.append(u)
	if eligible.is_empty(): return
	var levels := int(s.get("amarr_royalty",0))
	for e in sys._effects(s,"royalty"):
		var amarr := eligible.filter(func(a): return sys._faction(a) == e.faction)
		if amarr.is_empty(): continue
		amarr.sort_custom(func(a,b): return a.equips.size()>b.equips.size())
		var bonus := mini(e.limit,levels)
		amarr[0].temp_level += bonus
		sys._support_event(s,"royalty",{"u":amarr[0],"amount":bonus},rng)
		_push_royalty_alloc_fx(s, units, amarr[0], bonus)
		levels -= bonus
	for i in eligible.size():
		var share := floori(float(levels)/eligible.size()) + int(i < levels%eligible.size())
		var distributed := mini(levels >> 1,share)
		eligible[i].temp_level += distributed
		if distributed:
			sys._support_event(s,"royalty",{"u":eligible[i],"amount":distributed},rng)
			_push_royalty_alloc_fx(s, units, eligible[i], distributed)


## 给战斗开始视觉层提供「皇权池分配到具体舰船」的目标索引事件（cards 与 units 顺序一一对应）。
func _push_royalty_alloc_fx(s: Dictionary, units: Array, target_u: Dictionary, amount: int) -> void:
	if amount <= 0 or int(s.get("seat", 0)) != 0:
		return
	var idx := units.find(target_u)
	if idx < 0:
		return
	s.get_or_add("events", []).append({
		"kind": "royalty", "unit_index": idx, "target_indices": [idx],
		"label": "艾玛皇权", "tag": "艾玛皇权", "delta_level": amount, "alloc": true,
	})


func _attack(ship: EveShip) -> void:
	var m := ship.skill_memory
	var card: Dictionary = ship.get_meta(&"sc_card_ref",{})
	for e in sys._effects(s,"basic_attack"):
		if not e.has("back_rows") or sys._row(card)<4-e.back_rows: continue
		if sys._count(m,"shots_"+str(e.armor_dmg)) > e.stacks: continue
		e.shots = maxi(e.get("shots",0),m["shots_"+str(e.armor_dmg)])
		m.gear_speed = m.get("gear_speed",0.)+e.atk_speed
		sys._count(m.mods,"armor_dmg_flat",e.armor_dmg)
	for e in sys._effects(s,"fleet_attacks"):
		if sys._count(e,"attacks")%e.every == 0: Keywords.add_amarr_royalty(s, e.royalty)


func _cast(k, ship: EveShip) -> void:
	for e in sys._effects(s,"cast_reward"):
		if ship.faction == EveShip.FACTION_NAMES.find_key(e.faction) and s.get("cast_coins",0)<e.limit:
			if sys._count(s,"gallente_casts")%e.every == 0:
				sys._count(s,"cast_coins")
				sys._count(s,"coins")
	for e in sys._effects(s,"ally_cast"):
		var faction = EveShip.FACTION_NAMES.find_key(e.faction)
		for center in k.sim.ships:
			if center.team != ship.team or center.ship_key != e.center or not center.alive: continue
			for ally in k.aim.around(center,center.body.position,k.CELL*e.radius,true):
				if ally!=center and ally.faction==faction: k._charge(k._proc(ship),ally,e.cap)

func _low_hp(e: Dictionary, k, team: int, dt: float) -> void:
	var faction = EveShip.FACTION_NAMES.find_key(e.faction)
	for ship: EveShip in k.sim.ships:
		if ship.team!=team or not ship.alive or not k.originals.has(ship.id): continue
		var u: Dictionary = k.originals[ship.id]
		var m := ship.skill_memory
		if ship.faction!=faction or sys._row(u)>=e.front_rows: continue
		var below: bool = ship.total_hp() < ship.total_max_hp()*e.below
		if below != m.get("enraged",false):
			m.enraged = below
			m.gear_speed += e.atk_speed if below else -e.atk_speed
		if below: k._heal_total(k._proc(ship),ship,e.heal_per_sec*ship.total_max_hp()*dt)


func _opening(ctx: Dictionary) -> void:
	var k = ctx.k
	var cards: Array = s.get("combat_cards",[])
	for i in mini(cards.size(),ctx.fleet.size()):
		var memory: Dictionary = ctx.fleet[i].skill_memory
		for p: Dictionary in cards[i].get("_bonus_equipment",[]):
			if p.has("break_stun"):
				memory.shock = p
				memory.equipment.append({"battle_start_shield":p.battle_start_shield})
			else:
				memory.equipment.append(p)
	for e in sys._effects(s,"basic_attack"):
		e.shots = 0
	for e in sys._effects(s,"battle_start"):
		if not e.has("pod_sec") or ctx.fleet.is_empty(): continue
		for target in sys._sample(ctx.enemy_fleet,e.count,rng):
			k._effect(k._proc(ctx.fleet[0]),target,"stun",e.pod_sec)
			if target.skill_effects.has("stun"): target.skill_memory.pod_until = k.sim.elapsed+e.pod_sec


# Combat-only bodies use the adapter for equipment, weapon, HP and cap.
# They never enter the ownership ledger or the permanent formation.
# MatchSystems handles late-discovered gear summons. Bodies registered here
# already carry support_summon and bypass that scan.
func _summon_rank_bonuses(unit: EveShip) -> void:
	var mods := {}
	for rule in sys._effects(s,"battle_start"):
		if rule.has("min_rank") and s.get("rank",1)>=rule.min_rank:
			sys._sum_mods(mods,rule,["damage","hp_pct"])
	if mods.is_empty(): return
	sys._apply_support_hp(unit,mods)
	sys._sum_mods(unit.skill_memory.mods,mods,["damage"])


func _summon(k, source: EveShip, id: String, level: int, gear: Array = []) -> EveShip:
	var card: Dictionary = sys._fresh(id)
	card.level = maxi(1,level)
	card.equips = gear.duplicate(true)
	var unit: EveShip = Adapter.build_fleet([card],source.team)[0]
	unit.id = 105 + k.sim.ships.size()
	while k.sim._ship_by_id.has(unit.id): unit.id += 1
	unit.set_meta(&"sc_summon",true)
	unit.remove_meta(&"sc_card_ref")
	unit.body.position = source.body.position+Vector3.RIGHT*k.CELL*.5
	unit.body.previous_position = unit.body.position
	unit.body.aim_dir = source.body.aim_dir
	var m := unit.skill_memory
	m.summoner_id = source.id
	m.creator_id = source.id
	m.mods = unit.get_meta(&"sc_mods",{}).duplicate(true)
	m.equipment = sys._mounted(card)
	for slot_i in m.equipment.size():
		var eq_p: Dictionary = m.equipment[slot_i]
		if eq_p.has("break_stun"):
			m.shock = eq_p
			m.equipment[slot_i] = {"battle_start_shield": eq_p.battle_start_shield}
		if eq_p.has("basic_hp_steal"):
			m.siphon = maxf(0.0, eq_p.basic_hp_steal * (eq_p.melee_mult if unit.range_cells <= 1 else 1.0))
			m.equipment[slot_i] = {"siphon": m.siphon}
	m.timers = {}
	m.silenced = true
	m.support_summon = true
	_summon_rank_bonuses(unit)
	var stats: Dictionary = k.Rules.Stats.get_stats(unit.ship_key)
	unit.skill_cap_max = maxi(10,int(stats.get("cap_max",0))+int(unit.get_meta(&"sc_cap_max_delta",0)))
	unit.skill_cap = minf(unit.skill_cap_max,stats.get("cap_init",0))
	k.sim.ships.append(unit)
	k.sim._ship_by_id[unit.id] = unit
	k.sim._stations[unit.id] = unit.body.position
	if not m.equipment.is_empty():
		k.Gear.prepare(unit)
		if k.sim.tick>0: k.Gear.open(k,unit)
	sys._support_event(s,"summon",{"k":k,"team":source.team,"ship":unit,"source":source},rng)
	return unit


func _bronze_a(n: int, event: String, e: Dictionary, ctx: Dictionary) -> void:
	match n:
		23:
			if event=="pick":
				_linked_token("random_acquisition","sp_auto_6710102",{"target_mode":"ally_ship"})
			elif event=="use" and ctx.token.id=="random_acquisition":
				ctx.ok = false
				if ctx.u.is_empty() or ctx.u.get("summon",false): return
				var branches: Array[Dictionary] = []
				var same_tier := {"tiers":[ctx.u.tier],"ships":3}
				var same_faction := {"tiers":[mini(5,s.level)],"faction":sys._faction(ctx.u),"ships":2}
				for branch in [same_tier,same_faction]:
					if sys._available_prints(branch)>=branch.ships: branches.append(branch)
				if branches.is_empty(): return
				var selected: Dictionary = branches[rng.randi_range(0,branches.size()-1)]
				for i in selected.ships: sys._reinforce(s,selected,rng)
				ctx.ok = true
		27:
			if event=="round":
				var index: int = sys._board(s).find_custom(func(u): return u.id==e.ship)
				if index>=0:
					Keywords.replay_entry(s,index,rng)
				else:
					# A virtual Kestrel can trigger resonance without occupying a slot.
					Keywords._ensure(s)
					sys._count(s,"free_rerolls")
					Keywords._resonate(s,"入场",{"rng":rng})
					sys._support_event(s,"keyword",{"u":sys._fresh(e.ship),"keyword":"入场"},rng)
				sys._count(e,"triggers")
		28:
			if event=="pick":
				_linked_token("cash_out","sp_auto_6810024",{"target_mode":"ally_ship"})
			elif event=="use" and ctx.token.id=="cash_out":
				var u: Dictionary = ctx.u
				if sys._copies(u)<1 or u.get("summon",false): return
				var progress := clampi(u.get("tech_progress",0),0,3)
				sys._board(s).erase(u)
				sys.on_unit_salvaged(s,u)
				sys._count(s,"coins",e.per_step*(1+progress))
				ctx.ok = true
		29:
			if event=="cards":
				for c in ctx.cards:
					if c.id==e.ship and sys.can_equip(c,sys._item(e.equip)).ok:
						c.equips.append(sys._item(e.equip).duplicate(true))
						sys._count(e,"triggers")
		30:
			if event=="pick":
				_linked_token("bank_ships","sp_auto_6810023")
				e.active = true
				e.stacks = 0
			elif event=="end" and e.active and not ctx.draw:
				e.stacks = e.stacks+e.per_win if ctx.won else floori(e.stacks*.5)
				_update_bank(e)
			elif event=="use" and ctx.token.id=="bank_ships" and e.stacks>0:
				for i in e.stacks:
					if not sys._reinforce(s,{},rng): break
					ctx.ok = true
					e.stacks -= 1
				if ctx.get("ok",false):
					e.active = e.stacks > 0
					# use_tactic consumes one use after a successful partial claim.
					if e.active: ctx.token.uses = 2
					_update_bank(e)
		32:
			if event=="keyword" and ctx.keyword in ["预备"]:
				for u in sys._board(s):
					if u.id==e.ship and (ctx.u.is_empty() or is_same(u,ctx.u)):
						u.perm_atk_speed = u.get("perm_atk_speed",0.)+e.atk_speed
						sys._count(e,"triggers")
		33:
			if event=="pick":
				_linked_token("spring","sp_auto_681019",{"target_mode":"cell"})
			elif event=="combat": e.active = e.has("cell")
			elif event=="tick" and e.get("active",false):
				var k = ctx.k
				var side := 1 if ctx.team==0 else -1
				var pos := Vector3(e.cell.y-5,0,(sys._row(e)+2)*side)*EveShipDatabase.CELL_METERS
				for foe in k.sim.ships:
					if foe.team==ctx.team or not foe.alive or foe.body.position.distance_to(pos)>k.CELL*.55: continue
					foe.body.position.z = -5.*side*k.CELL
					foe.body.previous_position = foe.body.position
					foe.body.velocity = Vector3.ZERO
					e.active = false
					sys._count(e,"triggers")
					break
		36:
			if event=="auction":
				# Winners may still be waiting for later receipts. Dividend-only
				# seats arrive last, so their stock check can use the full list.
				var offers: Array = _auction_choices()
				if not ctx.get("won_lot",true) and not offers.any(
						func(u: Dictionary) -> bool: return sys.pool.get(u.id,0)>0 or u.get("is_effect_card",false)):
					return
				var stage := clampi(int(s.get("auction_stage", 1)) - 1, 0, 2)
				_linked_token("auction_replay","sp_auto_671016%d" % (stage+2),
					{"offers":offers,"round":s.round,"cost":4 if stage==2 else 0})
			elif event=="sync":
				for token in s.tactics:
					if token.id=="auction_replay" and token.round==s.round and not s.has("auction_offers"):
						var choices := _auction_choices()
						if choices.size()>token.offers.size(): token.offers = choices
			elif event=="use" and ctx.token.id=="auction_replay":
				var choices: Array = ctx.token.offers
				if choices.is_empty(): choices = _auction_choices()
				var cost: int = ctx.token.get("cost",0)
				ctx.ok = false
				if not sys._valid(choices,ctx.choice) or not sys._affordable(s,cost): return
				var chosen: Dictionary = choices[ctx.choice]
				if chosen.get("is_effect_card", false):
					if sys.EFFECT_CARDS.grant_to(sys, s, str(chosen.id), rng).is_empty(): return
				elif not sys._give_ship(s, chosen.id): return
				if cost>0: sys.spend(s,cost)
				ctx.ok = true


func _update_bank(e: Dictionary) -> void:
	e.counter_text = "已累计 %d 艘" % e.stacks if e.active else "已领取"
	var description: String = Table.SUBCARDS["sp_auto_6810023"].desc
	for token in s.tactics:
		if token.id == "bank_ships": token.desc = description.replace("当前0张","当前%d张" % e.stacks)


func _auction_choices() -> Array:
	var options: Array = s.get("auction_offers",[])
	var won: String = s.get("auction_won","")
	if not options.is_empty():
		return options.filter(func(u): return u.id!=won).slice(0,5,1,true)
	# The arena publishes receipts one seat at a time. Module-bearing
	# winnings arrive after on_auction_end, so resolve this list lazily.
	var result: Array = []
	for other in sys.seats.values():
		if is_same(other,s) or other.get("auction_reward_round",0)!=s.round: continue
		var u: Dictionary = other.get("auction_receipt",{})
		if u.get("is_effect_card", false):
			result.append({"id": str(u.get("effect_card_id", u.get("id",""))), "is_effect_card": true, "name": u.get("name","")})
		elif not u.is_empty() and u.has("id"):
			result.append(sys._fresh(str(u.id)))
	return result.slice(0,5)


func _bronze_b(n: int, event: String, e: Dictionary, ctx: Dictionary) -> void:
	match n:
		52:
			if event == "combat":
				_bronze_b_duel(e,ctx.k,ctx.team)
		54:
			if event == "pick":
				for i in e.count:
					_linked_token("tier_exchange","sp_auto_652002",{"target_mode":"ally_ship"})
			elif event == "use" and ctx.token.id == "tier_exchange":
				var u: Dictionary = ctx.u
				if u.tier > e.max_tier or sys._copies(u) < 1: return
				if not sys._reinforce(s,{"tiers":[u.tier+e.promotion]},rng): return
				s.hand.back().level = u.get("level",1)+e.bonus
				sys._board(s).erase(u)
				sys.on_unit_salvaged(s,u)
				ctx.ok = true
		65:
			if event == "pick":
				sys.grant_quality_equipment(s,2,rng)
				e.stacks = 0
				e.active = true
			elif event == "end" and e.active:
				var elapsed: int = s.round-e.acquired_round
				if elapsed < e.rounds:
					e.stacks += maxi(0,ctx.damage_dealt)
					if e.stacks >= e.goal:
						sys._count(s,"coins",e.reward_coins)
						e.paid = true
				e.active = not e.get("paid",false) and elapsed+1 < e.rounds
				e.counter_text = "伤害 %d/%d · %d/%d 回合" % [e.stacks,e.goal,mini(elapsed+1,e.rounds),e.rounds]
		67:
			if event == "pick":
				for i in e.count:
					if sys._reinforce(s,{},rng): s.hand.back().mystery = true
			elif event == "refresh" and not ctx.automatic:
				_bronze_b_reroll_mysteries()
			elif event == "round" and s.round > e.acquired_round:
				for idx in range(s.hand.size()-1,-1,-1):
					if s.hand[idx].get("mystery",false) and rng.randf() < e.destroy_rate:
						sys.on_unit_salvaged(s,s.hand.pop_at(idx))
						sys._count(s,"coins",e.coins)
			elif event == "deploy":
				ctx.u.erase("mystery")
		68:
			if event == "pick":
				e.initial_tier = s.level
				e.active = true
				e.stacks = 0
			elif event in ["round","tier"] and e.active:
				e.stacks = mini(e.goal,s.round-e.acquired_round)
				if s.level != e.initial_tier or ctx.get("tier",s.level) != e.initial_tier:
					e.active = false
					e.counter_text = "指挥官已升级"
				elif e.stacks == e.goal:
					# 珍品宝箱 (7090) offers a choice among support and special gear.
					var choices: Array = sys._sample(sys._gear[3]+sys._gear[5],3,rng)
					sys._token(s,"treasure_box",{"name":"珍品宝箱","offers":choices.duplicate(true),
						"desc":"从三件支援装备或特殊装备中选择一件。"})
					e.active = false
					e.paid = true
			elif event == "use" and ctx.token.id == "treasure_box":
				if ctx.token.get("support_id",e.id)!=e.id: return
				if not sys._valid(ctx.token.offers,ctx.choice): return
				s.armory.append(ctx.token.offers[ctx.choice].duplicate(true))
				ctx.ok = true
		69:
			if event == "pick":
				_linked_token("scrap_lowest","sp_auto_6710172")
			elif event == "use" and ctx.token.id == "scrap_lowest":
				var board: Array = sys._board(s)
				var eligible: Array = board.filter(func(u): return sys._copies(u)>0 and not u.get("summon",false))
				if eligible.size() < e.count: return
				eligible.sort_custom(func(a,b): return a.get("level",1)<b.get("level",1))
				for i in e.count:
					var u: Dictionary = eligible[i]
					board.erase(u)
					sys.on_unit_salvaged(s,u)
					sys._count(s,"coins",3)
					sys._vouchers(s,1,[u.tier])
					sys._token(s,"ship_upgrade",{"name":"简易协作"})
				ctx.ok = true
		73:
			if event in ["combat","kill","tick"]:
				_bronze_b_array(e,event,ctx)
		76:
			if event == "prepare" and not bool(ctx.get("online_remote",false)):
				var erng: RandomNumberGenerator = ctx.get("econ_rng",rng) as RandomNumberGenerator
				var heavy: Array = ctx.units.filter(func(u): return u.tier in [4,5])
				if heavy.size() >= e.min_high and erng != null:
					sys._grant_effect(s, erng, e.tiers[erng.randi_range(0,e.tiers.size()-1)])
		83:
			if event == "pick":
				_linked_token("faction_deployment","sp_auto_635025",{"target_mode":"ally_ship"})
			elif event == "use" and ctx.token.id == "faction_deployment":
				ctx.ok = _bronze_b_fill(sys._faction(ctx.u))
		84:
			if event == "pick":
				sys._token(s,"bare_hull",{"name":"空手道","target_mode":"ally_ship",
					"desc":"取消装备槽位，战斗开始时获得等同于真实等级的临时等级。"})
			elif event == "use" and ctx.token.id == "bare_hull":
				var u: Dictionary = ctx.u
				ctx.ok = false
				if u.get("no_equipment",false): return
				if sys.is_motherhive(u) and u.get("protocol_armor",false): return
				for slot: Variant in u.get("equips",[]):
					var fitting: Dictionary = sys._item(slot)
					if fitting.get("no_remove",false) or fitting.get("noRemove",false): return
				s.armory.append_array(u.get("equips",[]))
				u.equips = []
				u.no_equipment = true
				u.bare_hull = true
				ctx.ok = true
			elif event == "prepare":
				for u in ctx.units:
					if u.get("bare_hull",false): sys._count(u,"temp_level",u.get("level",1))
		86:
			if event == "pick":
				_linked_token("risk_chest","sp_auto_6710092")
			elif event == "use" and ctx.token.id == "risk_chest":
				sys.grant_base_equipment(s,rng)
				_linked_token("risk_bank","sp_auto_6710093")
				e.stacks = 0
				e.active = true
				ctx.ok = true
			elif event == "use" and ctx.token.id == "risk_bank" and e.stacks > 0:
				for i in e.stacks: sys.grant_base_equipment(s,rng)
				e.active = false
				ctx.ok = true
			elif event == "end" and not ctx.draw:
				for i in s.tactics.size():
					if s.tactics[i].id != "risk_bank": continue
					if ctx.won:
						e.stacks += 1
						s.tactics[i].desc = "已累积 %d 件基础装备，使用时领取。失败时销毁并获得2能量。" % e.stacks
					else:
						e.active = false
						e.stacks = 0
						s.tactics.remove_at(i)
						sys._count(s,"coins",2)
					break
		95:
			if event == "combat":
				for ship: EveShip in ctx.k.sim.ships:
					if ship.team != ctx.team: continue
					ship.body.radius *= e.model_scale
					ship.set_meta(&"sc_model_scale",e.model_scale)
				e.scale_pending = true
			elif event=="tick" and e.get("scale_pending",false):
				e.scale_pending = false
				_scale_arena_models(ctx.k,ctx.team,e.model_scale)
		97:
			if event == "pick":
				_linked_token("liquidate","sp_auto_6710012")
			elif event == "use" and ctx.token.id == "liquidate":
				var amount: int = s.coins
				ctx.ok = false
				if amount<0 or (amount<e.brackets[0] and sys._available_prints({})<2): return
				if amount>0 and not sys.spend(s,amount): return
				if amount<e.brackets[0]:
					for i in 2: sys._reinforce(s,{},rng)
				elif amount<e.brackets[1]:
					sys.grant_base_equipment(s,rng)
				else:
					sys._vouchers(s,1,[5])
					sys.EFFECT_CARDS.grant_high(sys,s,rng,1,5,2)
				e.stacks = amount
				ctx.ok = true


# Arena.bind_combat runs after the match hook. At tick one its contact
# listener identifies this simulator's arena, even with multiple previews.
# Headless duels have no attached arena and only need the body modifier.
func _scale_arena_models(k, team: int, factor: float) -> void:
	for connection in k.sim.attack_resolved.get_connections():
		var listener: Callable = connection.callable
		var owner: Object = listener.get_object()
		if not is_instance_valid(owner) or not owner.has_method("get_ship_visual"): continue
		for ship: EveShip in k.sim.ships:
			if ship.team!=team or not ship.has_meta(&"sc_model_scale"): continue
			var visual = owner.get_ship_visual(ship.id)
			if visual==null or visual.ship!=ship or visual.hull_root==null: continue
			var root: Node3D = visual.hull_root
			k.scaled_models.append({"team":team,"root":weakref(root),"scale":root.scale})
			root.scale *= factor
		break


func _bronze_b_duel(e: Dictionary, k, team: int) -> void:
	var champion: EveShip
	var rival: EveShip
	for ship: EveShip in k.sim.ships:
		if not ship.alive: continue
		if ship.team == team:
			if not champion or k._sc_level(ship) > k._sc_level(champion): champion = ship
		elif not rival or k._sc_level(ship) > k._sc_level(rival):
			rival = ship
	if not champion or not rival: return
	var difference: int = k._sc_level(champion)-k._sc_level(rival)
	if difference > 0:
		champion.skill_memory.perfect_revive = true
		e.counter_text = "比拼获胜 · 完美复生"
	elif difference < 0:
		k._effect(k._proc(rival),champion,"stun",e.pod_sec)
		champion.skill_memory.pod_until = k.sim.elapsed+e.pod_sec
		k._barrier(k._proc(champion),champion,&"shield",champion.total_max_hp()*e.barrier_ratio,INF)
		e.counter_text = "比拼失利 · 护盾 30%"
	else:
		e.counter_text = "比拼平局"


func _bronze_b_reroll_mysteries() -> void:
	var tiers: Array = range(clampi(s.level,1,5),6)
	for i in s.hand.size():
		var old: Dictionary = s.hand[i]
		if not old.get("mystery",false): continue
		var choices: Array = sys._candidates({"tiers":tiers})
		if choices.is_empty(): continue
		var replacement: Dictionary = sys._draw(choices,rng)
		if replacement.is_empty() or not sys.take_from_pool(replacement.id): continue
		sys.on_unit_salvaged(s,old)
		var hull: Dictionary = sys._fresh(replacement.id)
		hull.mystery = true
		s.hand[i] = hull


func _bronze_b_fill(faction: String) -> bool:
	if s.get("deploy_locked",false): return false
	var board: Array = sys._board(s)
	var initial: int = board.size()
	var remaining: int = sys.board_capacity(s)-initial
	var candidates: Array = sys._candidates({"faction":faction,"tiers":range(1,mini(s.level,5)+1)})
	# One ship per hull ID, as in normal deployment and the simulator's ID map.
	for hull in board:
		candidates = candidates.filter(func(u): return u.id != hull.id)
	if candidates.is_empty() or remaining <= 0: return false
	for row in range(7,11):
		for col in [5,4,6,3,7,2,8,1,9,0,10]:
			if remaining <= 0 or candidates.is_empty(): return board.size() > initial
			var cell := Vector2i(row,col)
			if board.any(func(u): return sys._cell(u)==cell): continue
			var chosen: Dictionary = candidates.pop_at(rng.randi_range(0,candidates.size()-1))
			if not sys.take_from_pool(chosen.id): continue
			var u: Dictionary = sys._fresh(chosen.id)
			u.cell = cell
			board.append(u)
			remaining -= 1
	return board.size() > initial


func _bronze_b_inside(e: Dictionary, point: Vector3) -> bool:
	var delta: Vector3 = (point-e.origin)/EveShipDatabase.CELL_METERS
	var radius: float = e.side*0.5
	return delta.x>=-radius and delta.x<radius and delta.z>=-radius and delta.z<radius


func _bronze_b_array(e: Dictionary, event: String, ctx: Dictionary) -> void:
	var ships: Array = ctx.k.sim.ships
	if event == "combat":
		# No explicit placement selector. Center the fixed square on the
		# frontmost central Caldari ship, or the front center of an empty zone.
		e.origin = Vector3(0,0,2 if ctx.team==0 else -2)*EveShipDatabase.CELL_METERS
		var nearest: float = INF
		for ship: EveShip in ships:
			if ship.team != ctx.team or ship.faction != EveShip.Faction.CALDARI: continue
			var distance: float = ship.body.position.length_squared()
			if distance < nearest:
				nearest = distance
				e.origin = ship.body.position
	elif event == "kill" and e.has("origin"):
		if ctx.victim.team == ctx.team or not _bronze_b_inside(e,ctx.victim.body.position): return
		e.stacks += 1
		if e.stacks % e.every == 0: e.side = mini(e.max_side,e.side+1)
	if not e.has("origin"): return
	var damage: int = e.base_damage+e.stacks*e.growth
	if event != "tick": e.counter_text = "%d×%d · 双攻 +%d" % [e.side,e.side,damage]
	for ship: EveShip in ships:
		if not ship.alive or ship.team != ctx.team or ship.faction != EveShip.Faction.CALDARI: continue
		var m: Dictionary = ship.skill_memory
		var bonus: int = damage if _bronze_b_inside(e,ship.body.position) else 0
		var change: int = bonus-m.get("array_damage",0)
		if change == 0: continue
		var mods: Dictionary = m.get_or_add("mods",{})
		for key in ["armor_dmg_flat","shield_dmg_flat"]:
			mods[key] = mods.get(key,0)+change
		m.array_damage = bonus


# Legacy support terms map to the compiled keyword engine (古币 = 核心,
# 精致古币 = 高级核心, 登场 = 入场, 整备 = 预备 and 牺牲 = 殉爆).
const SILVER_NODE := "eq_mxy6041zo4i9"
const AMARR_ROYAL_IDS := ["eq_amarr_royal_armor", "eq_amarr_royal_gun", "eq_amarr_royal_emblem", "eq_amarr_royal_shield", "eq_amarr_royal_moon"]


func _random_amarr_royal_item() -> Dictionary:
	var id: String = AMARR_ROYAL_IDS[rng.randi_range(0, AMARR_ROYAL_IDS.size() - 1)]
	return sys._item(id).duplicate(true)
const SILVER_COINS := ["core", "core_adv", "broken_core", "uprising"]
const SILVER_TOTEMS := ["先知图腾", "因缘图腾", "往生图腾"]


func _silver(n: int, event: String, e: Dictionary, ctx: Dictionary) -> void:
	if n in [116,117,120,121,125,131,141,152,154,157,158,163,164,165]:
		_silver_tactics(n,event,e,ctx)
	if n in [112,115,118,119,122,161]:
		_silver_totem(n,event,e,ctx)
	if n in [123,127,128,143,153,162]:
		_silver_death(n,event,e,ctx)
	if n in [133,151,169,170]:
		_silver_summons(n,event,e,ctx)
	var k = ctx.get("k")
	var ship: EveShip = ctx.get("ship")
	var victim: EveShip = ctx.get("victim")
	match n:
		104:
			if event == "pick": s.no_royalty_distribution = true
			if event == "round":
				var eligible: Array = sys._board(s).filter(func(a): return Keywords._entry(a) or Keywords._has_prep(a))
				e.stacks = 0
				if eligible.is_empty(): return
				for i in mini(e.limit, floori(float(s.amarr_royalty)/e.step)):
					var chosen: Dictionary = eligible[rng.randi_range(0,eligible.size()-1)]
					_silver_repeat(chosen,Keywords._has_prep(chosen))
					e.stacks += 1
		106:
			if event == "pick": s.no_royalty_distribution = true
			if event == "combat": e.next = 1.
			if event == "tick" and k.sim.elapsed + .000001 >= e.next:
				e.next += 1.
				var allies: Array = _silver_alive(k,ctx.team)
				if allies.is_empty() or s.amarr_royalty <= 0: return
				var host: EveShip = allies.front()
				var targets: Array = k.aim.around(host,host.body.position)
				for foe in sys._sample(targets,1,rng):
					var cast: Dictionary = k._proc(host)
					for i in e.hits:
						if not foe.alive: break
						k._hit(cast,foe,s.amarr_royalty,"impact",false)
			if event == "kill":
				var rate: int = roundi(float(e.growth)*100.0)
				var hundredths: int = int(e.get("fraction_hundredths",0)) + int(s.amarr_royalty)*rate
				var remainder: int = posmod(hundredths,100)
				e.fraction_hundredths = remainder
				e.fraction = remainder / 100.0 # Display only. Never accumulate this float.
				@warning_ignore("integer_division")
				Keywords.add_amarr_royalty(s,(hundredths-remainder)/100)
		109:
			if event == "keyword" and ctx.keyword in ["预备"] and e.get("paid",0)<e.limit:
				if sys._count(e,"stacks") == e.goal:
					e.stacks = 0
					sys._count(e,"paid")
					s.armory.append(_random_amarr_royal_item())
		110:
			if event != "kill" or ship.skill_memory.get("blink_disabled",false): return
			var u: Dictionary = k.originals.get(ship.id,{})
			if not _has_blink(ship,u): return
			var c: Dictionary = k._proc(ship)
			c.kill_blink = true
			k._effect(c,ship,"invulnerable",e.duration,1.)
			k.kill_blink(ship,victim)
		111:
			if event == "pick":
				for i in e.uses:
					sys._token(s,"handicap",{"name":"胜之不武","desc":"下场战斗全舰+20临时等级，对敌方指挥官伤害-10。"})
			if event == "use" and ctx.token.id == "handicap":
				ctx.ok = true
				sys._count(e,"stacks")
				sys._count(s,"commander_damage_penalty",e.cost_damage)
			if event == "cards":
				for c in ctx.cards: sys._count(c,"temp_level",e.bonus*e.get("stacks",0))
			if event == "combat": k.seats[1-ctx.team].opponent_penalty = s.get("commander_damage_penalty",0)
			if event == "end":
				s.commander_damage_penalty = 0
				e.stacks = 0
		114:
			if event == "pick": s.armory.append(_random_amarr_royal_item())
			if event == "keyword" and ctx.keyword in ["预备"] and not ctx.get("bonus_prep",false):
				var unit: Dictionary = ctx.get("u",{})
				for item in unit.get("equips",[]):
					if sys._item(item).get("params",{}).get("star_source",false): _silver_repeat(unit,true,true)
		126:
			if event == "round": sys._token(s,"cap_mgmt_adv" if s.get("last_win",false) else "cap_mgmt",{"expires":s.round})
		130:
			if event == "combat":
				e.stacks = 0
				e.eaten = 0
			if event == "cast" and ship.faction == EveShip.Faction.GALLENTE and sys._count(e,"stacks") >= e.goal:
				e.stacks = 0
				for host in _silver_alive(k,ctx.team):
					if host.ship_key != &"myrmidon" or not k.originals.has(host.id): continue
					if e.eaten >= (3 if host.get_meta(&"sc_t2",false) else 1): break
					var targets: Array = k.aim.around(host,host.body.position)
					if targets.is_empty(): return
					targets.sort_custom(func(a,b): return k._sc_level(a)<k._sc_level(b))
					var prey: EveShip = targets[0]
					var gain: int = roundi(prey.total_max_hp()*e.hp_gain)
					e.eaten += 1
					# Execute directly on prey (bypassing redirect/split/DAMAGE_LINK transfers) while publishing actual death/revive hooks.
					var hit_limit: Variant = prey.skill_memory.get("hit_limit")
					prey.skill_memory.erase("hit_limit")
					prey.skill_memory._devour_direct = true
					k._hit(k._proc(host),prey,prey.total_max_hp()*10000.,"impact",false)
					prey.skill_memory.erase("_devour_direct")
					if hit_limit != null: prey.skill_memory.hit_limit = hit_limit
					if prey.total_hp() <= 0.:
						sys._count(k.originals[host.id],"perm_armor",gain)
						host.max_hp.armor += gain
						host.hp.armor += gain
					break
		132:
			if event == "milestone":
				for mark in e.thresholds:
					if ctx.levels >= mark and not e.get_or_add("granted",[]).has(mark):
						if sys._give_ship(s,e.initial_ship): e.granted.append(mark)
				e.stacks = ctx.levels
				e.goal = e.thresholds[mini(2,e.get("granted",[]).size())]
		137:
			if event=="hit" and ship.skill_memory.has("dragon_leech"):
				_expire_dragon_leech(ship,k.sim.elapsed)
			if event=="tick":
				for ally in k.sim.ships:
					if ally.team != ctx.team: continue
					if ally.skill_memory.has("dragon_leech"):
						_expire_dragon_leech(ally,k.sim.elapsed)
					if ally.alive and ally.ship_key == &"caracal":
						var cur_r: float = ally.total_hp() / maxf(1., ally.total_max_hp())
						ally.skill_memory.dragon_prev_ratio = maxf(float(ally.skill_memory.get("dragon_prev_ratio", 1.0)), cur_r)
			if event == "before_cast" and ship.ship_key == &"caracal":
				var foe: EveShip = k.aim.nearest(ship,ship.body.position)
				if foe:
					var cast: Dictionary = k._proc(ship)
					k._move(cast,ship,foe.body.position,0.,150.)
					var memory := ship.skill_memory
					if not memory.has("dragon_leech"):
						memory.dragon_leech = {"armor_lifesteal":.5,"hp_below":0.,"low_hp_mult":1.}
						memory.equipment.append(memory.dragon_leech)
					memory.dragon_leech.until = k.sim.elapsed+2.
					for target in k.aim.around(ship,foe.body.position,k.CELL):
						k._hit(cast,target,1.5*k._power(ship,true),"dragon")
			if event == "damaged" and victim.ship_key == &"caracal":
				var ratio: float = victim.total_hp() / maxf(1., victim.total_max_hp())
				var before: float = float(victim.skill_memory.get("dragon_prev_ratio", 1.0))
				victim.skill_memory.dragon_prev_ratio = ratio
				if (before > .7 and ratio <= .7) or (before > .3 and ratio <= .3): victim.skill_cap = victim.skill_cap_max
		139:
			if event == "pick": sys._token(s,"entry_cache",{"name":"入场缓存","desc":"本回合打出的入场舰船额外触发一次【入场】效果。"})
			if event == "use" and ctx.token.id == "entry_cache":
				ctx.ok = true
				e.replay_round = s.round
			if event == "deploy" and e.get("replay_round",-1) == s.round and Keywords._entry(ctx.u):
				_silver_repeat(ctx.u,false)
		140:
			if event in ["tick","combat"]: _silver_share_crit(k,ctx.team)
		142:
			if event == "control":
				for ally in _silver_alive(k,ctx.team):
					if ally.faction == EveShip.Faction.CALDARI:
						sys._count(ally.skill_memory.mods,"shield_dmg_flat",e.shield_dmg)
						Adapter.apply_mid_combat_temp_level(ally,e.bonus)
		149:
			if event == "merge" and sys._faction(ctx.u) == "盖伦特" and sys._count(e,"stacks") == e.goal:
				e.stacks = 0
				sys._grant_effect(s, rng, rng.randi_range(1,5))
		155:
			if event == "cast" and ship.faction == EveShip.Faction.GALLENTE:
				ship.skill_memory.cast_shield_at = k.sim.elapsed+1.
			if event == "tick":
				for ally in _silver_alive(k,ctx.team):
					if not k.casts.has(ally.id) or k.sim.elapsed+.000001<ally.skill_memory.get("cast_shield_at",INF): continue
					ally.skill_memory.cast_shield_at += 1.
					k._barrier(k._proc(ally),ally,&"shield",e.ratio*ally.total_max_hp(),e.duration)
		156:
			if event == "revive":
				var m: Dictionary = ship.skill_memory
				if not m.has("rage_end"):
					m.gear_speed = m.get("gear_speed",0.)+e.speed
					m.mods.crit_rate = m.mods.get("crit_rate",0.)+e.crit
					if m.equipment.is_empty(): m.equipment.append({"support":true})
				m.rage_end = k.sim.elapsed+e.duration
			if event == "incoming" and k.sim.elapsed < victim.skill_memory.get("rage_end",0.): ctx.raw *= 1.-e.guard
			if event == "tick":
				for ally in _silver_alive(k,ctx.team):
					var m: Dictionary = ally.skill_memory
					if k.sim.elapsed >= m.get("rage_end",INF):
						m.gear_speed -= e.speed
						m.mods.crit_rate -= e.crit
						m.erase("rage_end")
		160:
			if event == "combat":
				e.stacks = 0.
				e.counter_text = "护盾 0"
				var allies: Array = _silver_alive(k,ctx.team)
				if allies.is_empty(): return
				var center: EveShip = allies[0]
				var largest: Array = []
				for anchor in allies:
					var nearby: Array = k.aim.around(anchor,anchor.body.position,k.CELL*e.radius,true)
					if nearby.size()>largest.size():
						largest = nearby
						center = anchor
				e.center_position = center.body.position
				for ally in largest:
					e.stacks += ally.hp.shield
					ally.hp.shield = 0.
					for b in ally.skill_barriers:
						if b.layer==&"shield":
							e.stacks += b.left
							b.left = 0.
				e.center = center.id
				e.counter_text = "护盾 %d" % roundi(e.stacks)
			if event == "incoming" and e.get("stacks",0.) > 0. and victim.team == ctx.team:
				if victim.body.position.distance_to(e.center_position) > k.CELL*e.radius: return
				var absorbed: float = minf(ctx.raw,e.stacks)
				ctx.raw -= absorbed
				e.stacks -= absorbed
				e.counter_text = "护盾 %d" % roundi(e.stacks)
		166:
			_silver_knights(event,ctx)


func _expire_dragon_leech(ship: EveShip, now: float) -> void:
	var memory := ship.skill_memory
	if now < memory.dragon_leech.until: return
	memory.equipment.erase(memory.dragon_leech)
	memory.erase("dragon_leech")


func _has_blink(ship: EveShip, unit: Dictionary) -> bool:
	return Keywords._has_assault(unit) or unit.get("blink",false) or unit.get("id","")=="abaddon" \
		or ship.skill_memory.get("equipment",[]).any(func(p): return p.has("opening_warp"))


func _silver_alive(k, team: int) -> Array:
	return k.sim.ships.filter(func(a): return a.alive and a.total_hp()>0. and a.team==team)


func _silver_repeat(u: Dictionary, prep: bool, bonus_prep := false) -> void:
	var index: int = sys._board(s).find_custom(func(a): return is_same(a,u))
	if index < 0: return
	Keywords._ensure(s)
	if prep: Keywords._prep(s,index,rng,bonus_prep)
	else: Keywords.replay_entry(s,index,rng)
	sys._milestones(s,rng)


func _silver_share_crit(k, team: int) -> void:
	var rate := 0.
	var allies: Array = _silver_alive(k,team)
	for ally in allies:
		if ally.ship_key == &"caracal":
			rate = clampf(k._own_crit(ally),0.,1.)
			break
	for ally in allies:
		if ally.ship_key == &"caracal": continue
		var m: Dictionary = ally.skill_memory
		m.mods.crit_rate = float(m.mods.get("crit_rate",0.))-float(m.get("shared_crit",0.))+rate
		m.shared_crit = rate
		if m.equipment.is_empty(): m.equipment.append({"support":true})
		if rate>=1. and not m.has("shared_shield_crit"):
			m.shared_shield_crit = {"shield_crit":true,"shared_crit":true}
			m.equipment.append(m.shared_shield_crit)
		elif rate<1. and m.has("shared_shield_crit"):
			m.equipment.erase(m.shared_shield_crit)
			m.erase("shared_shield_crit")


func _silver_knights(event: String, ctx: Dictionary) -> void:
	if event not in ["combat","attack","before_cast"] or not ctx.has("k"): return
	var k = ctx.k
	if event == "combat":
		for captain in _silver_alive(k,ctx.team):
			if captain.ship_key != &"omen": continue
			for escort in k.aim.around(captain,captain.body.position,k.CELL,true):
				if escort == captain: continue
				escort.ship_name = "圣殿骑士"
				escort.skill_memory.knight = true
				escort.skill_memory.silenced = true
		return
	var ship: EveShip = ctx.ship
	if ship.ship_key != &"omen": return
	var knights: Array = _silver_alive(k,ctx.team).filter(func(a): return a.skill_memory.get("knight",false))
	if knights.is_empty(): return
	ctx.replace = true
	var cast: Dictionary = k._proc(ship)
	if event == "attack":
		knights.sort_custom(func(a,b): return a.total_hp()<b.total_hp())
		k._heal_total(cast,knights[0],k._power(ship,true))
	else:
		for knight in knights:
			var foe: EveShip = k.aim.nearest(knight,knight.body.position)
			if foe:
				k._move(cast,knight,foe.body.position,0.,300.)
				k.Gear._queue(k,knight,foe,k._power(knight,true),"hit",.3)


func _silver_rule(number: int) -> Dictionary:
	for owned in s.get("supports",[]):
		if owned.effect.get("num",0)==number: return owned.effect
	return {}


# The battle UI routes ordinary tokens through the keyword engine directly.
# Route only affected tokens through MatchSystems, retaining their category
# for strategy counts, resonance and first-use copies.
func _silver_sync_tactics() -> void:
	if s.get("supports",[]).is_empty(): return
	for token in s.get("tactics",[]).duplicate():
		if not token.has("support_checked"): _silver_route(token,true)


func _silver_route(t: Dictionary, _external: bool) -> void:
	if t.has("support_checked"): return
	var category: String = str(t.get("original_category",t.get("category","")))
	var coin: bool = t.id in SILVER_COINS
	if not coin and category != "strategy": return
	var hooked := false
	for owned in s.supports:
		var number: int = owned.effect.get("num",0)
		if number == 152 or (coin and number in [116,117,120,121,125,131,141,157,158,163,164,165]): hooked = true
		if number == 154 and category=="strategy" and s.level>=5 and not str(t.id).ends_with("_adv"):
			var upgraded: Dictionary = Tokens.find(t.id+"_adv")
			if not upgraded.is_empty():
				t.merge(upgraded.duplicate(true),true)
				t.params = t.effect
	if not hooked: return
	if coin and t.id in ["core","core_adv"] and not _silver_rule(125).is_empty():
		var fragments: int = 4 if t.id=="core_adv" else 2
		t.merge({"id":"broken_core","name":"破损核心","effect":{"level":0},"desc":"触发核心效果，不提供等级。"},true)
		for i in fragments-1:
			var copy: Dictionary = t.duplicate(true)
			_silver_route(copy,false)
			s.tactics.append(copy)
	if coin and not _silver_rule(120).is_empty(): t.erase("expires")
	t.support_checked = true
	t.original_category = category
	t.category = "support_token"


func _silver_tactics(n: int,event: String,e: Dictionary,ctx: Dictionary) -> void:
	var t: Dictionary = ctx.get("token",{})
	var u: Dictionary = ctx.get("u",{})
	if event == "token":
		_silver_route(t,false)
		return
	if event == "pick":
		for existing in s.tactics: existing.erase("support_checked")
		_silver_sync_tactics()
		match n:
			116,121: sys._token(s,"core")
			157:
				if not s.hand.is_empty() and s.hand.back().id == e.initial_ship: s.hand.back().blink = true
			164:
				var machine: Dictionary = sys._fresh("tristan")
				machine.merge({"id":"core_machine","hull_id":"tristan","keywords":[],"name":"核心机","core_machine":true,"summon":true,"copies":0,
					"no_equipment":true},true)
				var board: Array = sys._board(s)
				for row in range(EveBoard.ROWS-1,EveBoard.own_zone_row0()-1,-1):
					for col in [5,4,6,3,7,2,8,1,9,0,10]:
						var cell := Vector2i(row,col)
						if board.any(func(a): return sys._cell(a)==cell): continue
						machine.cell = cell
						board.append(machine)
						return
			165:
				for i in 2: sys._token(s,"core")
		return
	if event == "round" and n==120:
		var held: Array = s.tactics.filter(func(a): return a.id in SILVER_COINS)
		for coin in held:
			coin.erase("expires")
			sys._count(coin,"legacy_bonus",2 if held.size()>=8 else 1)
		e.stacks = held.size()
	if event == "sell":
		if u.id in SILVER_COINS:
			if n==117 and sys._count(e,"stacks")==e.goal:
				e.stacks = 0
				s.armory.append(sys._item(e.equip).duplicate(true))
			if n==158: sys._reinforce(s,{"faction":"米玛塔尔"},rng)
		elif n==158 and not ctx.from_hand and sys._count(e,"stacks")==e.goal:
			e.stacks = 0
			sys._token(s,"core")
	if event == "use" and not ctx.has("ok") and t.get("id","") in SILVER_COINS:
		ctx.ok = _silver_play_core(u,t,ctx.get("automatic",false))
	if event == "tactic":
		var strategy: bool = t.get("original_category",t.get("category",""))=="strategy"
		var coin: bool = t.id in SILVER_COINS
		if n==152 and strategy:
			Keywords._ensure(s)
			s.tactics_this_round += 1
			Keywords._resonate(s,"谐波",{"target":s.units.find(u),"strategy":true,"core":false})
		if n==152 and (strategy or coin or t.get("is_effect_card", false) or t.id in ["accel_upgrade","clone_time","target_ship"]) \
				and s.get("_last_target_pre_faction",sys._faction(u))=="盖伦特" and e.get("last",-1)!=s.round:
			var copy: Dictionary = t.duplicate(true)
			copy.expires = s.round
			copy.uses = 1
			s.tactics.append(copy)
			e.last = s.round
		if not coin: return
		var uses: int = 2 if t.id=="uprising" else 1
		match n:
			141: sys._count(e,"stacks",uses)
			157:
				if u.get("id","")==e.initial_ship:
					u.received_cores = int(u.get("received_cores",0)) + uses
					e.stacks = u.received_cores
			163:
				for faction in ["米玛塔尔","盖伦特","艾玛","加达里"]:
					if faction==sys._faction(u): continue
					var choices: Array = sys._board(s).filter(func(a): return sys._faction(a)==faction)
					for ally in sys._sample(choices,1,rng): sys._gain_level(s,ally,e.bonus*uses,rng)
			164:
				if u.get("core_machine",false):
					sys._count(e,"stacks",2 if t.id=="core_adv" else uses)
					if e.stacks>=e.goal:
						e.stacks -= e.goal
						match sys._count(e,"redeemed"):
							1:
								_award_ships({"faction":"米玛塔尔"},5)
							2:
								# The compiled lethal-protection chassis carries this unique revival.
								var item: Dictionary = sys._item("eq_mxy4ibc7lj02").duplicate(true)
								item.merge(CardMeta.SAGE_GUARD_COPY, true)
								item.sage_guard = true
								s.armory.append(item)
							_:
								match rng.randi_range(0,2):
									0: sys._target_token(s,{"level":15},"超速成长","指定舰船等级+15。")
									1: sys.grant_quality_equipment(s,2,rng)
									2: sys._count(s,"coins",8)
	if event == "end" and n==165 and ctx.won: sys._count(e,"stacks")
	if event == "cards" and n==141:
		var group: Array = ctx.cards.filter(func(a): return sys._faction(a)=="米玛塔尔")
		for a in sys._sample(group,e.count,rng): sys._count(a,"temp_level",e.get("stacks",0))
	if event == "combat" and n==164:
		for ally in _silver_alive(ctx.k,ctx.team):
			var card: Dictionary = ctx.k.originals.get(ally.id,{})
			if card.get("core_machine",false):
				ally.skill_memory.silenced = true
				ally.set_meta(&"sc_card_ref",card)
			if card.get("equips",[]).any(func(a): return a is Dictionary and a.get("sage_guard",false)):
				ally.skill_memory.perfect_revive = true
				ally.skill_memory.equipment = ally.skill_memory.equipment.filter(func(p): return not p.has("fatal_cloak_sec"))
	if event == "cast" and n==157 and str(ctx.ship.ship_key)==e.initial_ship:
		var m: Dictionary = ctx.ship.skill_memory
		if not m.has("core_echo"):
			m.core_echo = floori(float(ctx.k.originals.get(ctx.ship.id,{}).get("received_cores",0))/e.goal)
		if m.core_echo>0:
			m.core_echo -= 1
			m.echo = true
		else: m.erase("core_echo")


# Both the hand and Keywords._cast send "use", then one "tactic" receipt.
func _silver_play_core(u: Dictionary, t: Dictionary, automatic := false) -> bool:
	if u.is_empty(): return false
	var transform: Dictionary = _silver_rule(116)
	if not automatic and not transform.is_empty() and t.id!="broken_core" and not u.get("core_machine",false):
		if sys._faction(u)=="米玛塔尔" or u.get("summon",false): return false
		var copies: int = sys.pool_backed_copies(u)
		var options: Array = sys._candidates({"tiers":[u.tier]}).filter(func(a):
			return sys._faction(a)!="米玛塔尔" and a.id!=u.id and sys.pool[a.id]>=copies and not s.units.any(func(b): return a.id==b.id))
		if options.is_empty(): return false
		var replacement: Dictionary = sys._draw(options,rng)
		if copies>0:
			if not sys.take_from_pool(replacement.id,copies): return false
			sys.return_to_pool(u.id,copies)
		# Carry the existing promotion across without granting or removing REFIT levels.
		var promoted: bool = u.get("tech_upgraded",false) or u.get("t2",false)
		u.merge(replacement,true)
		var design: Dictionary = SkillMeta.design(u.id)
		u.break_type = design.get("break_type","T2")
		u.tech_upgraded = promoted
		u.t2 = promoted and u.break_type != "REFIT"
		u.elite = u.t2
		u.kw_effects = design.get("t2_kw" if u.t2 else "kw_effects",{})
		# Move the mounted instance, including any unique name and effect overrides.
		var slots: Array = u.get("equips",[])
		for i in range(slots.size()-1,-1,-1):
			var gear: Dictionary = sys._item(slots[i])
			if str(gear.get("restrict","")).is_empty(): continue
			if sys.can_equip(replacement,gear).ok: continue
			var slot: Variant = slots.pop_at(i)
			s.armory.append(slot if slot is Dictionary else gear.duplicate(true))
		sys._gain_level(s,u,transform.bonus,rng)
	var lucky: Dictionary = _silver_rule(131)
	var repeats := 1
	if not lucky.is_empty() and rng.randf()<lucky.chance:
		repeats += rng.randi_range(1,3)
		lucky.stacks = repeats-1
	Keywords._ensure(s)
	var base: int = int(t.get("effect",{}).get("level",1))
	base += int(t.get("legacy_bonus",0))+int(_silver_rule(121).get("bonus",0))+int(_silver_rule(165).get("stacks",0))
	for i in repeats*(2 if t.id=="uprising" else 1):
		var gain := base
		for other in s.units:
			if other.id=="maelstrom": gain += Keywords._rank(other)
		if u.id=="rupture" and Keywords._rank(u)==2: gain *= 2
		if t.id!="broken_core" and not u.get("core_machine",false): sys._gain_level(s,u,gain,rng)
		s.cores_this_round += 1
		s.tactics_this_round += 1
		Keywords._resonate(s,"谐波",{"target":s.units.find(u),"strategy":false,"core":true})
	return true


func _silver_totem(n: int,event: String,e: Dictionary,ctx: Dictionary) -> void:
	if n==115 and event=="pick":
		s.get_or_add("totems",[]).append({"name":"因缘图腾","level":1})
	if n==119:
		if event in ["round","end"]:
			s.totems = s.get("totems",[]).filter(func(t): return not t.get("temporary",false))
		if event in ["pick","round"]:
			s.get_or_add("totems",[]).append({"name":SILVER_TOTEMS[rng.randi_range(0,2)],"level":1,"temporary":true})
	if event=="combat":
		var k = ctx.k
		var allies: Array = _silver_alive(k,ctx.team)
		if allies.is_empty(): return
		# Create persistent and round-only totems before applying any auras,
		# independent of pick order. Only simulator bodies are temporary.
		var host: EveShip = allies[0]
		if not host.skill_memory.has("totems_built"):
			host.skill_memory.totems_built = true
			var pending: Array = s.get("totems",[]).duplicate()
			for a in allies:
				var u: Dictionary = k.originals.get(a.id,{})
				if u.get("bloom_seed",false): pending.append({"name":"先知图腾","level":1})
				if u.get("totem","") in SILVER_TOTEMS: a.skill_memory.totem = u.totem
			for spec in pending:
				var totem: EveShip = _summon(k,host,"tristan",spec.get("level",1))
				totem.ship_name = spec.name
				totem.skill_memory.totem = spec.name
				totem.body.position = host.body.position+Vector3.RIGHT*k.CELL*.5
				totem.body.previous_position = totem.body.position
		if n==112: e.next = float(e.interval)
		for totem in _silver_alive(k,ctx.team):
			if not totem.skill_memory.has("totem"): continue
			if n==118 and totem.skill_memory.totem in SILVER_TOTEMS:
				k._barrier(k._proc(totem),totem,&"shield",s.round*e.per_round,INF)
			if n==161:
				for ally in k.aim.around(totem,totem.body.position,k.CELL,true):
					if ally==totem: continue
					for layer in ally.max_hp:
						ally.max_hp[layer] *= 1.+e.hp
						ally.hp[layer] *= 1.+e.hp
					ally.skill_memory.gear_speed = ally.skill_memory.get("gear_speed",0.)+e.speed
	if n==122 and event=="tick":
		for ally in _silver_alive(ctx.k,ctx.team):
			if ctx.k.originals.get(ally.id,{}).get("bloom_seed",false):
				ctx.k._heal_total(ctx.k._proc(ally),ally,ally.total_max_hp()*e.heal*ctx.dt)
	if n!=112: return
	if event=="tick" and ctx.k.sim.elapsed+.000001>=e.get("next",INF):
		e.next += e.interval
		for source in _silver_alive(ctx.k,ctx.team):
			if source.skill_memory.get("totem","")!="先知图腾": continue
			var target: EveShip = ctx.k.aim.nearest(source,source.body.position,INF,false,true)
			if target:
				ctx.k._effect(ctx.k._proc(source),target,"stun",e.duration)
				if target.skill_effects.has("stun"): target.skill_memory.thorn_until = ctx.k.sim.elapsed+e.duration
	if event=="kill" and ctx.k.sim.elapsed<ctx.victim.skill_memory.get("thorn_until",0.) and ctx.victim.skill_effects.has("stun"):
		var bear: EveShip = _summon(ctx.k,ctx.ship,"brutix",ctx.k._sc_level(ctx.victim))
		bear.ship_name = "熊灵"


func _silver_sacrifice(k, victim: EveShip) -> bool:
	var u: Dictionary = k.originals.get(victim.id,{})
	if u.is_empty(): return false
	var tags: Array = u.get("keywords",[])
	if "殉爆" in tags or u.get("scythe_mark",false): return true
	for owned in k.seats[victim.team].get("supports",[]):
		if owned.effect.get("num",0)==143 and victim.faction == EveShip.Faction.CALDARI: return true
		if owned.effect.get("num",0)==162 and victim.faction == EveShip.Faction.MINMATAR: return true
	return false


func _silver_death(n: int,event: String,e: Dictionary,ctx: Dictionary) -> void:
	if event=="combat" and n in [127,153,162]:
		e.stacks = 0
		e.levels = 0
		e.spent = false
	if event=="keyword" and ctx.keyword in ["殉爆"]:
		if n==128: _silver_contract(e)
		if n==123 and ctx.get("revived",false):
			# Native resonance already granted Cyclone its rank bonus.
			for ally: EveShip in _silver_alive(ctx.k,ctx.team):
				if ally.ship_key==&"cyclone": Adapter.apply_mid_combat_temp_level(ally,e.bonus)
	if event not in ["damaged","death","kill"]: return
	var k = ctx.k
	var victim: EveShip = ctx.victim
	if event=="damaged":
		if n!=127 or e.get("spent",false) or victim.total_hp()>0. or victim.faction != EveShip.Faction.MINMATAR: return
		if _silver_alive(k,ctx.team).any(func(a): return a.faction == EveShip.Faction.MINMATAR): return
		e.spent = true
		victim.hp[&"hull" if victim.max_hp.hull > 0. else &"armor"] = 1.
		var cast: Dictionary = k._proc(victim)
		k._effect(cast,victim,"invulnerable",1.+e.stacks*e.per_death,1.)
		k._effect(cast,victim,"speed",1.,e.speed)
		return
	if n==123 and _silver_sacrifice(k,victim):
		for ally in _silver_alive(k,ctx.team):
			if ally.ship_key!=&"cyclone": continue
			var rank: int = 2 if ally.get_meta(&"sc_t2",false) else 1
			if event=="kill" and rank!=2: continue
			# Native keyword hooks also deliver the underlying cyclone passive.
			var native: bool = event=="death" and k.sim.has_meta(&"sc_keyword_hooks") and (victim.ship_key in [&"slasher",&"talwar",&"tempest",&"tristan"] or k.originals.get(victim.id,{}).get("scythe_mark",false))
			Adapter.apply_mid_combat_temp_level(ally,e.bonus+(0 if native else 10*rank))
	if event!="death" or not k.originals.has(victim.id): return
	match n:
		127:
			if _silver_sacrifice(k,victim): sys._count(e,"stacks")
		128:
			if _silver_sacrifice(k,victim): _silver_contract(e)
		143:
			if victim.faction == EveShip.Faction.CALDARI:
				# A spirit supplies real Cormorant stats without joining the fleet.
				# Pending EMP hits require a live source after the sacrificed hull dies.
				var spirit: EveShip = Adapter.build_fleet([{"id":"cormorant","level":k._sc_level(victim)}],ctx.team)[0]
				spirit.id = victim.id
				spirit.body.position = victim.body.position
				spirit.skill_memory.mods = {}
				spirit.skill_memory.equipment = []
				var targets: Array = k._nearest_n(spirit,spirit.body.position,3)
				if targets.is_empty(): return
				for i in 3:
					var foe: EveShip = targets[i%targets.size()]
					var cast: Dictionary = k._proc(spirit)
					cast.index = i
					cast.count = 3
					k._emit(cast,"shot",foe,{"index":i,"count":3,"flight":.845,"free":true})
					k._pending.append({"c":cast,"target":foe,"at":k.sim.elapsed+.845,"action":"emp"})
		153:
			if victim.faction != EveShip.Faction.CALDARI or e.spent: return
			e.levels += k._sc_level(victim)
			if sys._count(e,"stacks")==e.goal:
				e.spent = true
				_summon(k,victim,"rokh",maxi(1,floori(float(e.levels)*.5)))
		162:
			if victim.faction == EveShip.Faction.MINMATAR:
				var gain: int = sys._count(e,"stacks")
				for ally in _silver_alive(k,ctx.team):
					if ally!=victim: Adapter.apply_mid_combat_temp_level(ally,gain)


func _silver_contract(e: Dictionary) -> void:
	if sys._count(e,"stacks")==e.goal:
		e.stacks = 0
		sys._token(s,"core")


static func _detach_summon(owner: EveShip, body: EveShip) -> void:
	# Tristan tracks guard bodies and their expiry times at matching indices.
	var units: Array = owner.skill_memory.get("guard_units",[])
	var index := units.find(body)
	if index >= 0:
		units.remove_at(index)
		var times: Array = owner.skill_memory.get("guards",[])
		if index < times.size(): times.remove_at(index)
	var wing: Array = owner.skill_memory.get("wing",[])
	for i in range(wing.size()-1,-1,-1):
		if wing[i].unit == body: wing.remove_at(i)


func _silver_summons(n: int,event: String,e: Dictionary,ctx: Dictionary) -> void:
	var k = ctx.get("k")
	var ship: EveShip = ctx.get("ship")
	match n:
		133:
			if event in ["pick","round"]: sys._count(e,"stacks",e.bonus)
			if event=="summon": Adapter.apply_mid_combat_temp_level(ship,e.stacks)
		151:
			if event=="cast" and ship.faction == EveShip.Faction.GALLENTE:
				var drones: Array = _silver_alive(k,ctx.team).filter(func(a): return a.skill_memory.get("support_drone",false))
				if drones.size()>=e.limit: return
				var at: Vector3 = ship.body.position+Vector3.RIGHT.rotated(Vector3.UP,drones.size()*TAU/e.limit)*k.CELL*.5
				var drone: EveShip = k.Gear.summon(k,ship,k._sc_level(ship)-1,at)
				drone.ship_name = "无人机"
				drone.skill_memory.support_drone = true
				drone.skill_memory.summoner_id = ship.id
				drone.skill_memory.creator_id = ship.id
				drone.skill_memory.support_summon = true
				_summon_rank_bonuses(drone)
				sys._support_event(s,"summon",{"k":k,"team":ship.team,"ship":drone,"source":ship},rng)
				k._emit(k._proc(ship),"drone",drone,{"count":drones.size()+1,"level":k._sc_level(drone),"armor":drone.hp.armor})
		169:
			if event=="combat": e.stacks = 0
			if event=="summon":
				# The hive, core machine and Tristan share a hull. Bind once to
				# the actual creator, even if another discovery pass runs later.
				var memory := ship.skill_memory
				var source: EveShip = ctx.get("source")
				if not memory.has("creator_id"):
					if memory.has("summoner_id"): memory.creator_id = memory.summoner_id
					elif source: memory.creator_id = source.id
					else: return
				memory.summoner_id = memory.creator_id
				memory.get_or_add("ascend_at",k.sim.elapsed+e.seconds)
			if event=="tick" and e.stacks<e.limit:
				for body in _silver_alive(k,ctx.team):
					if k.sim.elapsed+.000001<body.skill_memory.get("ascend_at",INF): continue
					body.skill_memory.erase("ascend_at")
					var owner: EveShip = k.sim._ship_by_id.get(body.skill_memory.get("creator_id",-1))
					if not owner: continue
					var level: int = k._sc_level(body)
					var ratio: float = body.total_hp()/body.total_max_hp()
					var original: Dictionary = k.originals.get(owner.id,{})
					var template := {"id":str(owner.ship_key),"level":level}
					if sys.is_motherhive(original) or original.get("core_machine",false):
						for field in ["id","hull_id","nest","core_machine","name"]:
							if original.has(field): template[field] = original[field]
					var copy: EveShip = sys.build_board_fleet([template],ctx.team)[0]
					for key in ["ship_key","ship_name","cost","ship_class","faction","role","role_id","attack",
							"dmg_shield","dmg_armor","base_crit_rate","base_crit_effect","weapon_cycle","weapon_damage",
							"weapon_id","weapon_profile","hp","max_hp","resists","armor_struct","range_cells","optimal_range","falloff"]:
						body.set(key,copy.get(key))
					body.body.max_speed = copy.body.max_speed
					for layer in body.hp: body.hp[layer] *= ratio
					_detach_summon(owner,body)
					body.skill_memory.erase("expires")
					if copy.has_meta(&"sc_motherhive"):
						body.skill_memory.drone_only = true
						body.set_meta(&"sc_motherhive",true)
					else:
						body.skill_memory.erase("drone_only")
					body.skill_memory.erase("support_drone")
					body.skill_memory.erase("stage")
					body.skill_memory.erase("rule")
					body.skill_memory.equipment = body.skill_memory.get("equipment",[]).filter(func(p): return not p.has("clone_chance"))
					body.skill_memory.instant_clone = true
					body.skill_memory.silenced = true
					body.incoming_mult = 1.
					body.skill_memory.mods.damage = 0.
					_summon_rank_bonuses(body)
					e.stacks += 1
					if e.stacks>=e.limit: break
		170:
			if event=="pick" and not s.hand.is_empty() and s.hand.back().id==e.initial_ship:
				s.hand.back().blink = true
				s.hand.back().seize = true
			if event=="end" and ctx.won: e.stacks += 1
			if event=="cast" and str(ship.ship_key)==e.initial_ship:
				for i in e.stacks:
					var foe: EveShip = k.aim.nearest(ship,ship.body.position)
					if not foe: break
					var image: EveShip = _summon(k,ship,e.initial_ship,k._sc_level(ship))
					image.ship_name = "猴毛化身"
					image.skill_memory.drone_only = true
					image.skill_memory.expires = k.sim.elapsed+.25
					k._hit(k._proc(image),foe,k._power(image,true),"clone_attack")


# Gold rules whose behaviour isn't shared with lower rarities. Pair IDs come
# from ships_52.refHero. Summoned ships never withdraw prints or enter the bench.
func _gold(n: int, event: String, e: Dictionary, ctx: Dictionary) -> void:
	match n:
		171, 173:
			if event == "pick":
				for hull in e.pair: sys._give_copy(s,hull)
			elif n == 171 and event == "combat": _gold_beasts(e,ctx)
			elif n == 173 and event == "round":
				var aboard: Array = sys._board(s).map(func(u): return u.id)
				if e.pair[0] in aboard and e.pair[1] in aboard:
					var edicts: Array = e.get_or_add("edicts",[0,0])
					sys._token(s,"reign",{"name":"统治方案","expires":s.round,
						"choices":["舰队升级 +%d" % (edicts[0]+1),"补充战术 ×%d" % (edicts[1]+1)],
						"desc":"选择全舰永久升级或获得推演战术。所选方案下次增强。"})
			elif n == 173 and event == "use" and ctx.token.id == "reign" and ctx.choice in [0,1]:
				e.edicts[ctx.choice] += 1
				if ctx.choice == 0:
					for u in sys._board(s): sys._gain_level(s,u,e.edicts[0],rng)
				else:
					for i in e.edicts[1]: sys._strategy(s,rng,s.level>=5)
				e.stacks = e.edicts[0]+e.edicts[1]
				e.counter_text = "升级 +%d · 战术 ×%d" % [e.edicts[0]+1,e.edicts[1]+1]
				ctx.ok = true
		172:
			if event == "pick":
				s.star_source_resonance = true
				s.armory.append(_random_amarr_royal_item())
			elif event == "combat":
				e.stacks = 0
				for ship: EveShip in ctx.k.sim.ships:
					if ship.team != ctx.team: continue
					ship.set_meta(&"royal_all_factions", true)
					e.stacks += 1
		175:
			if event == "combat":
				e.stacks = 0
			elif event == "post_open":
				for ship: EveShip in ctx.k.sim.ships:
					if not ship.alive or _silver_sacrifice(ctx.k,ship): continue
					var veil: Dictionary = ctx.k._proc(ship)
					veil.key = "wild_veil"
					ctx.k._effect(veil,ship,"untargetable",e.seconds)
					var cloak: Dictionary = ship.skill_effects.get("untargetable",{})
					if cloak.get("serial",-1)==veil.serial: cloak.support_id = e.id
					e.stacks += 1
		176:
			if event == "prepare":
				e.attribute = ["双攻","攻速","初始电容量"][rng.randi_range(0,2)]
				e.stacks = 0
				for u in ctx.units: u.erase("royalty_points")
			elif event == "royalty":
				sys._count(ctx.u,"royalty_points",ctx.amount)
				sys._count(e,"stacks",ctx.amount)
				e.counter_text = "%s +%d" % [e.attribute,e.stacks]
			elif event == "combat":
				for ship: EveShip in ctx.k.sim.ships:
					if ship.team != ctx.team: continue
					var points: int = ctx.k.originals.get(ship.id,{}).get("royalty_points",0)
					if points <= 0: continue
					var m: Dictionary = ship.skill_memory
					match e.attribute:
						"双攻":
							for key in ["shield_dmg_flat","armor_dmg_flat"]:
								m.mods[key] = float(m.mods.get(key,0.))+points
						"攻速": m.gear_speed = float(m.get("gear_speed",0.))+points*.01
						"初始电容量": ship.skill_cap = minf(ship.skill_cap_max,ship.skill_cap+points)
			elif event == "end":
				for u in sys._board(s): u.erase("royalty_points")
		178:
			if event == "combat": _gold_mirror(e,ctx)
		179, 180:
			if event == "kill" and ctx.ship.team != ctx.victim.team: _gold_seize(n,e,ctx)
		182:
			if event == "combat": _gold_blink(e,ctx)
		183:
			if event == "summon" and ctx.ship.cost in e.tiers:
				ctx.ship.skill_memory.perfect_revive = true
				sys._count(e,"stacks")
		209:
			if event == "combat": e.active = true
			if event in ["combat","death","tick"] and e.get("active",false):
				var survivor: EveShip = null
				for ship: EveShip in ctx.k.sim.ships:
					if ship.team != ctx.team or not ship.alive or ship.total_hp() <= 0.: continue
					if survivor != null: return
					survivor = ship
				if survivor != null:
					e.active = false
					e.stacks = maxi(e.minimum,s.round*e.per_round)
					_gold_reinforcement(ctx,survivor,e.tier,e.stacks)
		213:
			if event in ["pick","tier"]:
				for tier in [5,6]:
					if s.level < tier or tier in e.get_or_add("claimed",[]): continue
					e.claimed.append(tier)
					if sys.first_levels.get(tier,s.seat) != s.seat:
						sys._token(s,"voucher",{"name":"留级证明","tiers":[tier-1],"desc":"领取一艘上一个品阶的舰船。"})
					elif tier == 5: sys._vouchers(s,2,[5])
					else: sys.grant_quality_equipment(s,3,rng)
					e.stacks = e.claimed.size()
		218:
			if event == "pick":
				sys._count(s,"capacity_bonus")
				for i in e.uses:
					sys._token(s,"same_tier_training",{"name":"有福同享","target_mode":"ally_ship",
						"desc":"指定一艘舰船，场上同品阶舰船等级+4。"})
			elif event == "use" and ctx.token.id == "same_tier_training" and not ctx.u.is_empty():
				for u in sys._board(s):
					if u.tier == ctx.u.tier: sys._gain_level(s,u,e.amount,rng)
				ctx.ok = true
		229: _gold_rift(event,e,ctx)
		232:
			if event == "pick" or (event == "round" and s.level <= e.last_tier):
				sys._token(s,"travel_pair",{"name":"双人同行","desc":"随机获得两艘舰船。"})
			elif event == "use" and ctx.token.id == "travel_pair":
				for i in 2:
					if sys._reinforce(s,{},rng): ctx.ok = true
		237:
			if event == "prepare" and not bool(ctx.get("online_remote",false)):
				var erng: RandomNumberGenerator = ctx.get("econ_rng",rng) as RandomNumberGenerator
				e.stacks = ctx.units.filter(func(u): return u.tier in e.tiers).size()
				if e.stacks >= e.min_count and erng != null:
					sys._grant_effect(s, erng, erng.randi_range(4,5))
		239:
			if event in ["pick","tier","round","sync"] and s.level >= e.tier:
				if not e.get("issued",false):
					e.issued = true
					sys._token(s,"headhunter",{"name":"资深猎头","support_id":e.id,"offers":[],
						"desc":"选择一种4阶舰船，获得其四张同名牌。"})
				# The token itself holds the entitlement even at L6 with no stock.
				for token: Dictionary in s.tactics:
					if token.id == "headhunter" and token.offers.is_empty():
						sys._choice_options(token,rng)
			elif event == "use" and ctx.token.id == "headhunter" and sys._valid(ctx.token.offers,ctx.choice):
				var hull: String = ctx.token.offers[ctx.choice].id
				if not sys.take_from_pool(hull,e.copies): return
				for i in e.copies: s.hand.append(sys._fresh(hull))
				ctx.ok = true
				e.stacks = e.copies


func _gold_beasts(e: Dictionary, ctx: Dictionary) -> void:
	var summoners := {}
	for ship: EveShip in ctx.k.sim.ships:
		if ship.team != ctx.team or not ctx.k.originals.has(ship.id): continue
		summoners[ctx.k.originals[ship.id].id] = ship
	var blue: EveShip = summoners.get(e.pair[0])
	var red: EveShip = summoners.get(e.pair[1])
	if not blue or not red: return
	e.stacks = ctx.k._sc_level(blue)+ctx.k._sc_level(red)
	var azure: EveShip = _summon(ctx.k,blue,"inquisitor",ctx.k._sc_level(blue))
	azure.ship_name = "蔚蓝神兽"
	if e.stacks >= e.goal:
		var scarlet: EveShip = _summon(ctx.k,red,"tristan",ctx.k._sc_level(red))
		scarlet.ship_name = "猩红神兽"


func _gold_mirror(e: Dictionary, ctx: Dictionary) -> void:
	var other: Dictionary = ctx.k.seats[1-ctx.team]
	if other.get("supports",[]).any(func(c): return c.id == e.id): return
	# Board card IDs distinguish the machine and hive from their shared Tristan hull.
	var foes := {}
	for ship: EveShip in ctx.k.sim.ships:
		if ship.team != ctx.team and ctx.k.originals.has(ship.id):
			foes.get_or_add(ctx.k.originals[ship.id].id,[]).append(ship)
	e.stacks = 0
	for ship: EveShip in ctx.k.sim.ships:
		if ship.team != ctx.team or not ctx.k.originals.has(ship.id): continue
		var same: Array = foes.get(ctx.k.originals[ship.id].id,[])
		if same.is_empty(): continue
		var foe: EveShip = same.pop_front()
		var steal: int = floori(float(ctx.k._sc_level(foe))*e.ratio)
		if steal <= 0: continue
		# Unlike ordinary temporary bonuses this may fall below permanent level.
		e.stacks += Keywords._adjust_level(ship,-Keywords._adjust_level(foe,-steal))
	e.counter_text = "临时夺取 %d 级" % e.stacks


func _gold_seize(n: int, e: Dictionary, ctx: Dictionary) -> void:
	var killer: EveShip = ctx.ship
	var victim: EveShip = ctx.victim
	var u: Dictionary = ctx.k.originals.get(killer.id,{})
	var lost: Dictionary = ctx.k.originals.get(victim.id,{})
	if u.is_empty() or lost.is_empty(): return
	# The compiled drain hull and HP siphon equipment both seize resources.
	if not (u.get("seize",false) or "夺取" in u.get("keywords",[]) or u.id=="armageddon" or sys.mounted_siphon_rate(killer)>0.0): return
	if n == 179:
		var amount: int = mini(e.levels,int(lost.get("level",1))-1)
		if amount <= 0: return
		lost.level -= amount
		u.level = int(u.get("level",1)) + amount
		sys._support_event(s,"level",{"u":u,"amount":amount,"combat_only":true},rng)
		sys.Adapter.apply_mid_combat_temp_level(killer,amount)
		sys._count(e,"stacks",amount)
		e.counter_text = "已夺取 %d 级" % e.stacks
	else:
		var soul: EveShip = _summon(ctx.k,killer,String(victim.ship_key),ctx.k._sc_level(victim))
		soul.body.position = victim.body.position
		soul.body.previous_position = soul.body.position
		soul.skill_memory.expires = ctx.k.sim.elapsed+e.seconds
		# Restore active combat skills without restoring card/keyword listeners.
		soul.skill_memory.erase("silenced")
		soul.skill_cap_max = maxf(10.,victim.skill_cap_max)
		soul.skill_cap = soul.skill_cap_max
		sys._count(e,"stacks")


func _gold_blink(e: Dictionary, ctx: Dictionary) -> void:
	e.stacks = 0
	for ship: EveShip in ctx.k.sim.ships:
		if ship.team != ctx.team or not ctx.k.originals.has(ship.id): continue
		var u: Dictionary = ctx.k.originals[ship.id]
		var m: Dictionary = ship.skill_memory
		if not _has_blink(ship,u): continue
		e.stacks += 1
		if sys._row(u) == 0:
			# Copy parameters before removing warp so other wearers keep theirs.
			for i in m.equipment.size():
				if m.equipment[i].has("opening_warp"):
					m.equipment[i] = m.equipment[i].duplicate()
					m.equipment[i].erase("opening_warp")
					m.equipment[i].erase("warp_on_kill")
			m.blink_disabled = true
			m.assault_disabled = true
			m.support_guard = float(m.get("support_guard",0.0)) + float(e.resist)
			for layer in EveCombatCore.LAYERS:
				ship.hp[layer] *= 1.+e.front_hp
				ship.max_hp[layer] *= 1.+e.front_hp
				var resists: PackedFloat32Array = ship.resists[layer].duplicate()
				for j in resists.size(): resists[j] = minf(1.,resists[j]+e.resist)
				ship.resists[layer] = resists
			ship.armor_struct = ship.max_hp.armor
		else:
			m.mods.crit_rate = float(m.mods.get("crit_rate",0.))+e.crit
			# Crit damage uses the largest equipment bonus. Preserve that bonus
			# when adding the formation's 40 percentage points.
			var existing := 0.
			for item in m.equipment: existing = maxf(existing,item.get("crit_dmg",0.))
			m.equipment.append({"crit_dmg":existing+e.crit_dmg})


# Select fully equipped bodies independently of the shop ledger. Restriction
# checks include every previously selected item (slots, range and uniqueness).
func _gold_reinforcement(ctx: Dictionary, source: EveShip, min_tier: int, level: int) -> EveShip:
	var choices: Array = sys._cards.values().filter(func(c): return c.tier>=min_tier)
	var hull: Dictionary = choices[rng.randi_range(0,choices.size()-1)].duplicate()
	hull.equips = []
	for i in sys.EQUIP_CAP:
		var legal: Array = sys._gear[2].filter(func(item): return sys.can_equip(hull,item).ok)
		hull.equips.append(legal[rng.randi_range(0,legal.size()-1)].duplicate(true))
	return _summon(ctx.k,source,hull.id,level,hull.equips)


func _gold_rift(event: String, e: Dictionary, ctx: Dictionary) -> void:
	if event == "pick":
		sys._token(s,"rift",{"name":"混沌裂隙","target_mode":"cell",
			"desc":"选定阵位。开战前吞噬此格舰船并累计双倍等级，开战时召唤满装备舰船。"})
	elif event == "prepare" and e.has("cell"):
		for i in ctx.units.size():
			var u: Dictionary = ctx.units[i]
			if sys._cell(u) != e.cell or u.get("summon",false): continue
			sys._count(e,"stacks",int(u.get("level",1))*e.multiplier)
			e.counter_text = "裂隙 %d 级" % e.stacks
			ctx.units.remove_at(i)
			if not bool(ctx.get("online_remote",false)):
				sys.on_unit_salvaged(s,u)
			break
	elif event == "combat" and e.has("cell"):
		# Even an otherwise empty fleet has a spatial origin for the rift.
		var origin: EveShip = EveShip.create(-1,"混沌裂隙",0,0,ctx.team,1)
		var row: int = e.cell.x-7 if e.cell.x>=7 else e.cell.x
		origin.body.position = Vector3(e.cell.y-5,0.,(row+2)*(1 if ctx.team==0 else -1))*ctx.k.CELL
		var summon: EveShip = _gold_reinforcement(ctx,origin,mini(5,s.level),maxi(1,e.get("stacks",0)))
		summon.body.position = origin.body.position
		summon.body.previous_position = origin.body.position
		ctx.k.sim._stations[summon.id] = origin.body.position
