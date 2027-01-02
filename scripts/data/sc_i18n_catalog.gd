extends RefCounted

## Star Chess display names only. Gameplay keeps the original IDs and Chinese
## trigger keys. Chinese card names come from the same tables as the simulation.
const DESIGNS := preload("res://scripts/data/sc_ship_design_table.gd")
const SkillMeta := preload("res://scripts/starchess/sc_skill_meta.gd")
const EQUIPMENT := preload("res://scripts/data/sc_equip_table.gd")
const TACTICS := preload("res://scripts/data/sc_tactical_cards.gd")
const SUPPORT := preload("res://scripts/data/sc_support_table.gd")

# [Base hull, upgraded hull]. The base names match EveShipAssetIndex.
# Star Chess assigns Cerberus to two cards; Abaddon upgrades to the Navy Issue.
# The Star Chess Punisher upgrade is displayed as Retribution in English.
const SHIP_NAMES_EN: Dictionary[String, Array] = {
	"condor": ["Condor", "Harpy"],
	"kestrel": ["Kestrel", "Manticore"],
	"bantam": ["Bantam", "Kirin"],
	"cormorant": ["Cormorant", "Flycatcher"],
	"corax": ["Corax", "Stork"],
	"moa": ["Moa", "Cerberus"],
	"caracal": ["Caracal", "Cerberus"],
	"osprey": ["Osprey", "Basilisk"],
	"drake": ["Drake", "Nighthawk"],
	"ferox": ["Ferox", "Vulture"],
	"burst": ["Burst", "Scalpel"],
	"rifter": ["Rifter", "Wolf"],
	"slasher": ["Slasher", "Claw"],
	"stabber": ["Stabber", "Vagabond"],
	"rupture": ["Rupture", "Broadsword"],
	"cyclone": ["Cyclone", "Claymore"],
	"talwar": ["Talwar", "Bifrost"],
	"scythe": ["Scythe", "Scimitar"],
	"thrasher": ["Thrasher", "Sabre"],
	"tempest": ["Tempest", "Vargur"],
	"raven": ["Raven", "Golem"],
	"scorpion": ["Scorpion", "Widow"],
	"rokh": ["Rokh", "Rokh Navy Issue"],
	"typhoon": ["Typhoon", "Panther"],
	"punisher": ["Punisher", "Retribution"],
	"inquisitor": ["Inquisitor", "Deacon"],
	"maelstrom": ["Maelstrom", "Maelstrom Fleet Issue"],
	"incursus": ["Incursus", "Ishkur"],
	"tristan": ["Tristan", "Nemesis"],
	"navitas": ["Navitas", "Navitas Navy Issue"],
	"hurricane": ["Hurricane", "Sleipnir"],
	"algos": ["Algos", "Magus"],
	"catalyst": ["Catalyst", "Eris"],
	"apocalypse": ["Apocalypse", "Paladin"],
	"omen": ["Omen", "Zealot"],
	"dragoon": ["Dragoon", "Pontifex"],
	"executioner": ["Executioner", "Crusader"],
	"armageddon": ["Armageddon", "Redeemer"],
	"maller": ["Maller", "Sacrilege"],
	"augoror": ["Augoror", "Guardian"],
	"coercer": ["Coercer", "Heretic"],
	"abaddon": ["Abaddon", "Abaddon Navy Issue"],
	"harbinger": ["Harbinger", "Absolution"],
	"prophecy": ["Prophecy", "Damnation"],
	"thorax": ["Thorax", "Deimos"],
	"vexor": ["Vexor", "Ishtar"],
	"exequror": ["Exequror", "Oneiros"],
	"brutix": ["Brutix", "Astarte"],
	"myrmidon": ["Myrmidon", "Eos"],
	"dominix": ["Dominix", "Sin"],
	"megathron": ["Megathron", "Kronos"],
	"hyperion": ["Hyperion", "Hyperion Navy Issue"],
}

const KEYWORDS: Dictionary[String, String] = {
	"入场": "Deploy",
	"预备": "Prepare",
	"合流": "Merge",
	"殉爆": "Detonate",
	"接敌": "Engage",
	"突击": "Assault",
	"谐波": "Harmonics",
	"技能": "Skill",
	"共振": "Resonance",
	"共鸣": "Resonance",
	"撤退": "Withdraw",
	"召唤": "Summon",
	"艾玛皇权": "Amarr Sovereignty",
	"核心": "Core",
	"复生": "Revive",
	"科技升级": "Tech upgrade",
	"舾装突破": "Refit",
	"突破": "Breakthrough",
	"加达里": "Caldari",
	"艾玛": "Amarr",
	"米玛塔尔": "Minmatar",
	"盖伦特": "Gallente",
	"临时等级": "Temporary level",
	"普攻": "Basic attack",
	"释放技能": "Skill activation",
	"施放技能": "Skill activation",
	"装甲受损": "Armor damage",
	"装甲维修": "Armor repair",
	"技能吸盾": "Shield siphon",
	"电子战免疫": "EWAR immunity",
	"瘫痪": "Disable",
	"部署": "Deploy",
	"开战": "Battle start",
	"释放": "Activate",
	"特性": "Trait",
	"击毁": "Kill",
	"战胜": "Victory",
	"战败": "Defeat",
	"策略": "Strategy",
	"转瞬": "Fleeting",
	"短程跃迁": "Micro jump",
	"拦截": "Intercept",
	"超频": "Overclock",
	"镜像": "Mirror",
	"装甲": "Armor",
	"护盾": "Shield",
	"等级": "Level",
	"夺取": "Capture",
	"策略牌": "Strategy card",
	"效应牌": "Effect card",
	"T2": "T2 upgrade",
	"REFIT": "Refit",
}

const EQUIP_NAMES_EN: Dictionary[String, String] = {
	"eq_my40fmpxuy2h": "Target Painter",
	"eq_mxy4l72z9t2q": "Composite Armor Plate",  # 复合装甲板
	"eq_mxy4lzleyzrf": "External Armor Plate",  # 外挂式装甲板
	"eq_mxy4mvwcidw5": "Stasis Suppression Field",  # 停滞抑能立场
	"eq_mxy4o0yald1d": "Fleet Defense Command Burst",  # 舰队防御指挥模块
	"eq_mxy4p8nx3wt9": "Reflective Armor Hardener",  # 反射装甲增强器
	"eq_mxy4c4jfxntg": "Focusing Crystal Cluster",  # 聚能晶簇
	"eq_mxy4pljejcqm": "Basic Field Amplifier",  # 初级立场增幅器
	"eq_mxy4r2ccgnrb": "Damage Control",  # 损伤控制模块
	"eq_mxy4rfssn6ja": "Shield Recharger",  # 护盾回充增量器
	"eq_mxy4rqugyc8c": "Deflector Shield Field",  # 偏导护盾力场
	"eq_mxy4sb3sphym": "Incendiary Reactive Armor",  # 灼烧反应装甲
	"eq_mxy4sw5ywtwk": "Capacitor Cell",  # 电容电芯
	"eq_mxy4ti5su7ri": "Thermal Lance",  # 持续灼烧投射器
	"eq_mxy4up8xl89m": "Cap Recharger",  # 电容回充器
	"eq_mxy4v68w38nl": "Pulsed Cap Booster",  # 电容脉冲注入器
	"eq_mxy4vqtxkge9": "Large Cap Battery",  # 大型电容电池组
	"eq_mxy4wn9fnanm": "Rapid Fire Chamber",  # 速射弹膛
	"eq_mxy4x5nyvmlp": "Critical Mass Reactor",  # 临界反应堆
	"eq_mxy4xt8bpn15": "Gyrostabilizer",  # 回转稳定器
	"eq_mxy4y4fanzzc": "Armor-Piercing Sabot",  # 脱壳穿甲弹
	"eq_mxy50lyox1vs": "Guided Warhead Array",  # 追踪弹头阵列
	"eq_mxy51kt3opx8": "Focusing Lens",  # 聚能透镜
	"eq_mxy5263fg6ak": "Shield Penetration Lens",  # 护盾穿透聚焦器
	"eq_mxy52kut5389": "Cryogenic Stasis Beam",  # 冷凝停滞光束
	"eq_mxy53095g5ct": "Phase Distortion Beam",  # 相位畸变光束
	"eq_mxy57z8jf2n8": "Caldari Coalition Standard",  # 加达里联合旗帜
	"eq_mxy56oq6arip": "Target Painter Amplifier",  # 标记投射放大器
	"eq_mxy567mww65f": "Fleet Vitality Command Burst",  # 舰队生命指挥脉冲
	"eq_mxy55bbp34h9": "Resonant Energy Projector",  # 共鸣能量投射器
	"eq_mxy547u6fgtj": "Focused Pulse Projector",  # 聚能脉冲投射器
	"eq_mxy48328ddi2": "Rapid Ballistic Control System",  # 连射弹道系统
	"eq_mxy4a9b04la1": "High-Yield Ballistic Control System",  # 毁伤弹道系统
	"eq_mxy4ark7k219": "Energy Neutralizing Warhead",  # 能量抑制弹头
	"eq_mxy46wmk51qg": "Purifying Focus Array",  # 净化聚能系统
	"eq_mxy04ary1omk": "Alloy Warhead",  # 合金战斗部
	"eq_mxy4dgp8yqcx": "Cluster Beam Projector",  # 集束能量投射器
	"eq_mxy4edqc54px": "Adaptive Shield Hardener",  # 自适应护盾增强器
	"eq_mxy4ezil7w1n": "Armor Maintenance Drone Swarm",  # 无人机装甲维修集群
	"eq_mxy4g1r3ng0w": "Concussive Shield Field",  # 震荡护盾力场
	"eq_mxy4gj62aqpv": "Tactical Fire Control Unit",  # 战术火控单元
	"eq_mxy4hf311q9k": "Point Defense Reactive Armor",  # 近防反应装甲
	"eq_mxy4ibc7lj02": "Emergency Covert Ops Cloak",  # 紧急隐秘行动装置
	"eq_mxy4jeimx00q": "Solo Fire Control System",  # 单舰火控系统
	"eq_mxy4kfe912vg": "Echo Pulse Generator",  # 回波脉冲发生器
	"eq_mxy5cwpkcil9": "Suppressive Fire Control System",  # 压制火控系统
	"eq_mxy5dht11cxk": "Overload Threshold Link",  # 过载临界链路
	"eq_mxy5dygb2edf": "Hull Detonation Core",  # 结构殉爆核心
	"eq_mxy5eczab9zh": "Capacitor Transfer Array",  # 电容传电阵列
	"eq_mxy5eod0a5pe": "Cycling Shield Generator",  # 循环护盾发生器
	"eq_mxy5g0hurxxf": "Targeting Pulse Projector",  # 锁定脉冲投射器
	"eq_mxy5flb8n4pf": "Corrosive Warhead",  # 侵蚀战斗部
	"eq_mxy5f2yz1jvi": "Power Circuit Disruptor",  # 能量回路干扰器
	"eq_mxy5gmpeh2cl": "Energy Siphon Pulse",  # 汲能脉冲器
	"eq_mxy5hblkg0oa": "Micro Jump Core",  # 短程跃迁核心
	"eq_mxy5h25oqweb": "Fleet Coordination Link",  # 舰队协同链路
	"eq_mxy5hxn634b9": "Phase Cutting Beam",  # 相位切割光束
	"eq_mxy5ih0cv7gg": "Vanguard Amplifier",  # 先锋增幅模块
	"eq_mxy5itp6b4u1": "Self-Repairing Armor",  # 自修复装甲
	"eq_mxy5mqdy4zuk": "Learning Implant",  # 知识植入体
	"eq_mxy5n8gj9mhv": "Orbital Strike Beacon",  # 轨道打击呼叫
	"eq_mxy5o8af3pmo": "Charge Accumulation Array",  # 累积聚能阵列
	"eq_mxy5oz160gzh": "Siphon Amplifier Core",  # 虹吸增幅核心
	"eq_mxy5pph3hb5o": "Energy Leech Rig",  # 掠能改装件
	"eq_mxy5q6q38hir": "Silent ECM Jammer",  # 静默 ECM 干扰器
	"eq_mxy5rdll9pxt": "Holographic Decoy Projector",  # 全息诱饵投影仪
	"eq_mxy5r1j1bwp5": "Energy Capture Module",  # 能量捕获模块
	"eq_mxy5qnl3vgre": "Overloaded Fire Rate Amplifier",  # 过载射速增幅器
	"eq_mxy5rq1ldklg": "Wreck Collector",  # 残骸捕捉器
	"eq_mxy5z2v0g2kr": "Charge Barrier",  # 电荷屏障
	"eq_mxy5zndoqref": "Autonomous Fire Control Core",  # 自律火控核心
	"eq_mxy6041zo4i9": "Imperial Sovereignty Node",  # 皇权核心节点
	"eq_mxy60gwd8g5z": "Clone Projector",  # 克隆投射器
	"eq_mxy60shoydmu": "Bastion Armor Core",  # 堡垒装甲核心
	"eq_mxy636vdc38j": "Fusion Amplifier Core",  # 聚变增幅核心
	"eq_mxy5yi6tb1dy": "Charge Router",  # 电荷导流器
	"eq_amarr_royal_armor": "Garrison Armor",  # 卫戍装甲
	"eq_amarr_royal_gun": "Judgment Fire Control",  # 裁决火控
	"eq_amarr_royal_emblem": "Exemption Emblem",  # 豁免徽章
	"eq_amarr_royal_shield": "Alloy Shield",  # 合金护盾
	"eq_amarr_royal_moon": "Royal Might",  # 皇室之力
}

const TACTIC_NAMES_EN: Dictionary[String, String] = {
	"core": "Core",  # 核心
	"core_adv": "Advanced Core",  # 高级核心
	"uprising": "Uprising",  # 起义
	"ship_upgrade": "Ship Upgrade",  # 舰船升级
	"ship_upgrade_adv": "Advanced Ship Upgrade",  # 高级舰船升级
	"cap_mgmt": "Capacitor Management",  # 电容管理
	"cap_mgmt_adv": "Advanced Capacitor Management",  # 高级电容管理
	"ship_select": "Ship Selection",  # 舰船遴选
	"ship_select_adv": "Advanced Ship Selection",  # 高级舰船遴选
	"temp_armor_plate": "Temporary Armor Plate",  # 临时装甲附甲板
	"temp_armor_plate_adv": "Advanced Temporary Armor Plate",  # 高级临时装甲附甲板
	"accel_upgrade": "Accelerated Upgrade",  # 加速升级
	"clone_time": "Ship Replication",  # 复刻时间
	"equip_box": "Equipment Crate",  # 装备箱
	"five_ships": "Five Lucky Ships",  # 五子送福
}

# Additional tokens created directly by the match system and commander kits.
const MATCH_TOKENS: Dictionary[String, Array] = {
	"voucher": ["舰船兑换券", "Ship Voucher"],
	"discover": ["舰船遴选", "Ship Selection"],
	"predict": ["战果预言", "Battle Prediction"],
	"buy_capacity": ["规模升级", "Fleet Expansion"],
	"target_ship": ["指定舰船", "Target Ship"],
	"target_cell": ["指定阵位", "Target Cell"],
	"warp": ["折跃空投", "Warp Drop"],
	"deploy_missing": ["大明星", "Superstar"],
	"copy_fleet": ["舰体镜像", "Hull Mirror"],
	"steal": ["天授", "Heavenly Grant"],
	"random_acquisition": ["二象性", "Duality"],
	"cash_out": ["体面离场", "Graceful Exit"],
	"bank_ships": ["契约瓶", "Contract Bottle"],
	"spring": ["2级电磁弹簧", "Level 2 Electromagnetic Spring"],
	"auction_replay": ["头彩重现：一", "Auction Replay I"],
	"tier_exchange": ["低阶成长", "Low-Tier Growth"],
	"treasure_box": ["珍品宝箱", "Treasure Chest"],
	"scrap_lowest": ["低阶消除", "Low-Tier Salvage"],
	"faction_deployment": ["军威", "Military Might"],
	"bare_hull": ["空手道", "Karate"],
	"risk_chest": ["或穷或富", "Rich or Poor"],
	"risk_bank": ["火山求金", "Volcanic Gold Rush"],
	"liquidate": ["平等交易", "Fair Exchange"],
	"handicap": ["胜之不武", "Unfair Advantage"],
	"broken_core": ["破损核心", "Broken Core"],
	"entry_cache": ["入场缓存", "Entry Cache"],
	"reign": ["统治方案", "Imperial Strategy"],
	"same_tier_training": ["有福同享", "Shared Fortune"],
	"rift": ["混沌裂隙", "Chaos Rift"],
	"travel_pair": ["双人同行", "Traveling Together"],
	"headhunter": ["资深猎头", "Veteran Recruiter"],
	"hive_cover": ["母巢掩护", "Hive Cover"],
	"royal_wealth": ["王之财富", "Royal Wealth"],
	"small_return": ["小额回报", "Small Return"],
	"manual_copy": ["复制手操", "Manual Copy"],
	"small_invest": ["小额投资", "Small Investment"],
	"copy_ship": ["复制", "Copy"],
	"invest_genius": ["投资天才", "Investment Genius"],
	"big_invest": ["大额投资", "Major Investment"],
	"batch_copy": ["批量复制", "Batch Copy"],
	"edict": ["颁诏封爵", "Imperial Decree"],
	"protocol": ["协议升级", "Protocol Upgrade"],
	"split": ["伤害分流链路", "Damage Transfer Link"],
	"exchange": ["能量转换", "Energy Conversion"],
	"warp_echo": ["跃迁回声", "Warp Echo"],
	"dock": ["船坞扩建", "Dock Expansion"],
	"guard": ["帝国卫队", "Imperial Guard"],
	"salvage": ["战利回收", "Battle Salvage"],
}

const COMMANDER_EQUIPMENT: Dictionary[String, Array] = {
	"damage_split_link": ["伤害分流链路", "Damage Transfer Link"],
	"stasis_web": ["停滞缠绕光束", "Stasis Webifier"],
}

# Includes draft and reserve entries so saved reports retain their labels.
const SUPPORT_NAMES_EN: Dictionary[String, String] = {
	"sp_my2fn96641ta": "External Shield",  # 外置护盾
	"sp_my2fzwxr2ted": "Ship Replication",  # 复刻时间
	"sp_my2gduahtwyg": "Accelerated Upgrade",  # 加速升级
	"sp_my2gmxbzukvx": "Gate Acceleration",  # 轨道加速
	"sp_my2god5mcljj": "Magnetic Coil",  # 磁电线圈
	"sp_my2gq3f37oy4": "Match Point",  # 决胜点
	"sp_my2h7twb6qsj": "Amarr Reinforcements",  # 艾玛援军
	"sp_my2h9gfnrkew": "Caldari Reinforcements",  # 加达里援军
	"sp_my2hbr6fbntd": "Paired Arrival",  # 双舰同至
	"sp_my2hcyksf9qa": "Priority Upgrade",  # 升级随机
	"sp_my2hehw2g4mn": "Late Advantage",  # 后发先至
	"sp_my2i2f8o2cjb": "Five Lucky Ships",  # 五子送福
	"sp_my2i74qzhw09": "Small Energy Pack",  # 小额能量充值卡
	"sp_my2i8hp4g1sj": "Capsule",  # 太空舱
	"sp_my2iadn1p5cv": "Minmatar Reinforcements",  # 米玛塔尔援军
	"sp_my2icr291qo8": "Gallente Reinforcements",  # 盖伦特援军
	"sp_my2ik4g8aixl": "Rapid Fire",  # 射击加速
	"sp_auto_613005": "Hold in Reserve",  # 以逸待劳
	"sp_auto_613006": "Lessons in Defeat",  # 以输当赢
	"sp_auto_671003": "Interest Account",  # 有息存款
	"sp_auto_635026": "Gallente Recruit",  # 盖伦特新援
	"sp_auto_681028": "Special Exemption",  # 特级例外
	"sp_auto_671010": "Paradox",  # 二律背反
	"sp_auto_635014": "Minmatar Recruit",  # 米玛塔尔新援
	"sp_auto_671012": "Life or Death",  # 或生或死
	"sp_auto_614005": "Coming of Age",  # 成熟时刻
	"sp_auto_635605": "Kestrel Enhancement",  # 茶隼级·强化
	"sp_auto_681026": "Farewell Bonus",  # 好好再见
	"sp_auto_635604": "Condor Enhancement",  # 小鹰级·强化
	"sp_auto_681025": "Banked Victories",  # 积累胜利
	"sp_auto_681024": "Tier Lottery",  # 品阶摇篮
	"sp_auto_635603": "Punisher Enhancement",  # 惩罚者级·强化
	"sp_auto_681018": "Agency Trap",  # 机构陷阱
	"sp_auto_632006": "Shrewd Deal",  # 好算计
	"sp_auto_623003": "Life for Life",  # 以命赌命
	"sp_auto_671016": "Auction Ace",  # 头彩好手
	"sp_auto_623007": "Victory Pledge",  # 胜利誓约
	"sp_auto_681014": "Engagement Reinforcements",  # 接敌援军
	"sp_auto_622009": "Winning Streak",  # 连战连胜
	"sp_auto_632009": "Matching Tier",  # 同阶同得
	"sp_auto_632010": "Gate Rebate",  # 轨道返利
	"sp_auto_681010": "Fleet Expansion",  # 规模升级
	"sp_auto_632013": "Master Deal",  # 大好算计
	"sp_auto_632014": "Overcharged Fire",  # 射击超加速
	"sp_auto_633001": "Standard Energy Pack",  # 标准能量充值卡
	"sp_auto_633002": "Destroyer Voucher",  # 驱逐舰兑换卡
	"sp_auto_622006": "Cruiser Doctrine",  # 主流选择
	"sp_auto_633013": "Faction Allies",  # 势力同道
	"sp_auto_622005": "Victory Prize",  # 胜利大奖
	"sp_auto_633017": "Well Equipped",  # 装备充分
	"sp_auto_633018": "Maturity Bonus",  # 奖励成熟
	"sp_auto_681008": "Opening Duel",  # 阵前比拼
	"sp_auto_634001": "Large Energy Pack",  # 大额能量充值卡
	"sp_auto_634012": "Two Tiers Up",  # 低阶有路
	"sp_auto_634013": "Faction Reinforcements",  # 势力援军
	"sp_auto_681006": "Defensive Line",  # 防御阵线
	"sp_auto_634015": "Adaptive Equipment",  # 自适应装备
	"sp_auto_634018": "Loaned Equipment",  # 临时装备
	"sp_auto_634019": "Fleet Capacity +1",  # 规模+1
	"sp_auto_622002": "Ship Market",  # 舰船市场
	"sp_auto_634021": "Underdog",  # 人穷志长
	"sp_auto_634025": "Dual-Channel Firepower",  # 双通道火力
	"sp_auto_634026": "Shield Breaker",  # 破盾之力
	"sp_auto_681004": "Mixed Fleet",  # 混合舰队
	"sp_auto_681003": "First Strike",  # 先登
	"sp_auto_634031": "Random Upgrade",  # 随机升级
	"sp_auto_681002": "Mystery Ships",  # 神秘舰船
	"sp_auto_671020": "Ready for Action",  # 摩拳擦掌
	"sp_auto_671017": "Cull the Weak",  # 消除低阶牌
	"sp_auto_615005": "Push the Limit",  # 追求极限
	"sp_auto_614008": "Veteran Experience",  # 成熟经验
	"sp_auto_681027": "Fair Trade",  # 买卖平等
	"sp_auto_636312": "Electromagnetic Array",  # 电磁阵列
	"sp_auto_635002": "Rapid Upgrade",  # 超速升级
	"sp_auto_671015": "Credit Line",  # 贷款
	"sp_auto_614004": "Main Fleet Certification",  # 主力认证
	"sp_auto_614003": "Temporary Upgrade",  # 临时升级
	"sp_auto_635015": "Cyclone Support",  # 米玛塔尔来援
	"sp_auto_671011": "Lucky Streak",  # 好运连连
	"sp_auto_635017": "Minmatar Elites",  # 米玛塔尔精锐
	"sp_auto_614002": "Emergency Recovery",  # 紧急回复
	"sp_auto_635021": "Faction Glory",  # 势力辉煌
	"sp_auto_635024": "Faction Might",  # 势力军威
	"sp_auto_681030": "Empty Slots",  # 空手套
	"sp_auto_635027": "Vexor Support",  # 盖伦特来援
	"sp_auto_671009": "Risk and Reward",  # 福祸相依
	"sp_auto_635029": "Gallente Elites",  # 盖伦特精锐
	"sp_auto_671007": "Comeback",  # 后来居上
	"sp_auto_613010": "Reinforced Defenses",  # 加强型防御阵线
	"sp_auto_623008": "Advanced Replication",  # 高阶舰船复刻
	"sp_auto_671006": "A Little Help",  # 些许贡献
	"sp_auto_613009": "Carry the Load",  # 负重前行
	"sp_auto_613008": "Match Point",  # 赛点
	"sp_auto_635037": "Amarr Relief",  # 艾玛来援
	"sp_auto_671002": "Small but Mighty",  # 小小大人
	"sp_auto_635039": "Amarr Elites",  # 艾玛精锐
	"sp_auto_671001": "Fair Exchange",  # 钱货等值
	"sp_auto_613004": "Talent Pool",  # 人才济济
	"sp_auto_635042": "Caldari Relief",  # 加达里来援
	"sp_auto_646011": "Target Painter Voucher",  # 目标标记装置兑换卷
	"sp_auto_635044": "Caldari Elites",  # 加达里精锐
	"sp_auto_646004": "Resonant Energy Projector Voucher",  # 共鸣能量投射器兑换卷
	"sp_auto_646003": "Power Circuit Disruptor",  # 能量回路干扰器
	"sp_auto_636101": "Divine Sovereignty",  # 神授皇权
	"sp_auto_646002": "Vanguard Amplifier",  # 先锋增幅模块
	"sp_auto_636103": "Prism Tower",  # 光棱塔
	"sp_auto_646001": "Phase Cutting Beam",  # 相位切割光束
	"sp_auto_636105": "Standing Army",  # 拥兵自固
	"sp_auto_636106": "Royal Supplies",  # 皇家特供
	"sp_auto_638008": "Headlong Charge",  # 猪突猛进
	"sp_auto_638003": "Unfair Advantage",  # 胜之不武
	"sp_auto_636516": "Thorn Cage",  # 荆棘牢笼
	"sp_auto_636115": "The More the Better",  # 多多益善
	"sp_auto_636117": "Imperial Prep Edict",  # 皇家预备敕令
	"sp_auto_636514": "Fateful Encounter",  # 因缘际会
	"sp_auto_636201": "Black Market Core",  # 黑市核心
	"sp_auto_636202": "Paid in Full",  # 钱货两讫
	"sp_auto_636512": "Unbreakable",  # 坚不可摧
	"sp_auto_636510": "Totem Awakening",  # 图腾启灵
	"sp_auto_636206": "Black Market Warehouse Key",  # 黑市仓库钥匙
	"sp_auto_636209": "Black Market Special",  # 黑市特供
	"sp_auto_636506": "Bloom of Life",  # 生命绽放
	"sp_auto_636213": "Break the Line",  # 陷阵之志
	"sp_auto_636415": "Rush Order",  # 加急订单
	"sp_auto_636215": "Secondhand Goods",  # 二手货
	"sp_auto_636413": "Power Saver",  # 节能助手
	"sp_auto_636217": "Last Stand",  # 背水一战
	"sp_auto_636218": "Core Recovery",  # 核心回收
	"sp_auto_613002": "Steady Progress",  # 保持进步
	"sp_auto_636412": "Boarding Drone",  # 跳帮战无人机
	"sp_auto_636221": "Void Core Upgrade",  # 虚空核心升级包
	"sp_auto_636224": "Red Bean Pledge",  # 红豆之托
	"sp_auto_636409": "Swarm Tactics",  # 蜂群战术
	"sp_auto_636401": "Energy Recovery System",  # 能源回收系统
	"sp_auto_636304": "Morale Boost",  # 士气鼓舞
	"sp_auto_636317": "Experimental Defenses",  # 实验型防御设备
	"sp_auto_636306": "Lone Caracal",  # 孤胆狞獾
	"sp_auto_636307": "Pincer Maneuver",  # 钳形攻势
	"sp_auto_636314": "Tactical Judgment",  # 谋断
	"sp_auto_636310": "Peerless Valor",  # 勇冠三军
	"sp_auto_636219": "Core Overload",  # 核心超载
	"sp_auto_636313": "Fleet Coordination",  # 舰队协同战术
	"sp_auto_636309": "Raging Tide",  # 怒涛
	"sp_auto_636315": "Three-Ship Tactics",  # 三三制战术
	"sp_auto_636316": "Command Synchronization",  # 指挥同步
	"sp_auto_636305": "Evolution",  # 进化论
	"sp_auto_636318": "Caldari Leader",  # 加达里领袖
	"sp_auto_636303": "Joint Operations Contract",  # 联合作战合约
	"sp_auto_636402": "Windfall",  # 意外之财
	"sp_auto_636403": "Logistics Supply",  # 后勤补给
	"sp_auto_636404": "Drone Tactics",  # 无人机战术
	"sp_auto_636406": "Echo",  # 复现
	"sp_auto_636301": "Rokh Unleashed",  # 鲲鹏瀚海
	"sp_auto_636410": "Promotion",  # 升本
	"sp_auto_636411": "Thermal Overflow Circuit",  # 热能溢出循环装置
	"sp_auto_636220": "Back from Hell",  # 地狱归来
	"sp_auto_636216": "A Fortune for Wine",  # 千金换酒
	"sp_auto_636214": "Unequal Exchange",  # 不等价交换
	"sp_auto_636417": "Automated Factory",  # 全自动工厂
	"sp_auto_636418": "Orbital Support Tower",  # 轨道支援控制塔
	"sp_auto_636505": "Divine Protection",  # 神明庇佑
	"sp_auto_636211": "Detonation Program",  # 殉爆计划
	"sp_auto_636205": "Core Components",  # 核心散件
	"sp_auto_636204": "Core Machine",  # 核心机
	"sp_auto_636203": "Precision Structure",  # 精密化结构
	"sp_auto_636118": "Omen's Breakthrough",  # 技能突破：启示级
	"sp_auto_636114": "Divine Mandate",  # 皇权天授
	"sp_auto_636113": "Rank Conversion",  # 阶级转换
	"sp_auto_636602": "Immortal Program",  # 不灭者计划
	"sp_auto_636604": "Double",  # 身外身
	"sp_auto_637004": "Colossus",  # 巨像
	"sp_auto_636112": "Global Resonance",  # 全域共鸣
	"sp_auto_637018": "Imperial Arrival",  # 帝临
	"sp_auto_638001": "Rising Fame",  # 声名大噪
	"sp_auto_638002": "Covert Tactics",  # 隐蔽战术
	"sp_auto_636108": "Merit Rewards",  # 军功奖励制
	"sp_auto_638004": "Double Boost",  # 双重提升
	"sp_auto_638005": "Rank Theft",  # 对位窃阶
	"sp_auto_638006": "Soul Reaper",  # 摄人心魄
	"sp_auto_638007": "Soul Control",  # 控魂
	"sp_auto_636107": "Centralization",  # 集权制
	"sp_auto_638009": "Split Formation",  # 前后异编
	"sp_auto_638010": "Hull Regeneration",  # 构体再生
	"sp_auto_636104": "Reclaim Authority",  # 撤编归权
	"sp_auto_636102": "Tier Allocation Order",  # 阶位配给令
	"sp_auto_635046": "Hull Mirror",  # 舰体镜像
	"sp_auto_635045": "Caldari Strike Force",  # 加达里强援
	"sp_auto_646005": "Cycling Shield Generator",  # 循环护盾发生器
	"sp_auto_646006": "Self-Repairing Armor",  # 自修复装甲
	"sp_auto_646007": "Energy Siphon Pulse",  # 汲能脉冲器
	"sp_auto_646008": "Targeting Pulse Projector",  # 锁定脉冲投射器
	"sp_auto_646009": "Capacitor Transfer Array",  # 电容传电阵列
	"sp_auto_646010": "Hull Detonation Core",  # 结构殉爆核心
	"sp_auto_635043": "Caldari Squadron",  # 加达里增援
	"sp_auto_646012": "Suppressive Fire Control System",  # 压制火控系统
	"sp_auto_646013": "Micro Jump Core",  # 短程跃迁核心
	"sp_auto_646015": "Fleet Vitality Command Burst",  # 舰队生命指挥脉冲
	"sp_auto_646016": "Target Painter Amplifier",  # 标记投射放大器
	"sp_auto_646017": "Corrosive Warhead",  # 侵蚀战斗部
	"sp_auto_635040": "Amarr Strike Force",  # 艾玛强援
	"sp_auto_635038": "Amarr Squadron",  # 艾玛增援
	"sp_auto_635030": "Gallente Strike Force",  # 盖伦特强援
	"sp_auto_671008": "Victory Reward",  # 胜者的奖励
	"sp_auto_635028": "Gallente Squadron",  # 盖伦特增援
	"sp_auto_635018": "Minmatar Strike Force",  # 米玛塔尔强援
	"sp_auto_635016": "Minmatar Squadron",  # 米玛塔尔增援
	"sp_auto_635013": "Second Payout",  # 二次兑现
	"sp_auto_671013": "High-Tier Resonance",  # 高阶共鸣
	"sp_auto_635012": "Ace Rescue",  # 王牌救援
	"sp_auto_635001": "Extra Large Energy Pack",  # 特大电池包
	"sp_auto_634037": "Elite Supremacy",  # 强者恒强
	"sp_auto_671018": "Use It or Lose It",  # 过期不候
	"sp_auto_671019": "Top of the Class",  # 学霸
	"sp_auto_634035": "Battlefield Honors",  # 每战加封
	"sp_auto_671021": "Unranked Elite",  # 榜外强军
	"sp_auto_681001": "Hold Position",  # 买橘子去
	"sp_auto_634032": "Shield Erosion",  # 蚀盾
	"sp_auto_634030": "Fleet Expansion",  # 编队扩容
	"sp_auto_634028": "Battle Preparation",  # 战前预备
	"sp_auto_634014": "Delayed Gratification",  # 延迟满足
	"sp_auto_633020": "Fully Armed",  # 披甲执锐
	"sp_auto_633014": "Faction Firepower Override",  # 阵营识别·火力解限
	"sp_auto_632012": "Catch Your Breath",  # 调息
	"sp_auto_681011": "Fleet Recruitment",  # 招商引舰
	"sp_auto_681012": "Double Preparation",  # 双发预备
	"sp_auto_681013": "Double Detonation",  # 双发殉爆
	"sp_auto_623001": "Three of a Kind",  # 一掷三舰
	"sp_auto_681015": "Double Deployment",  # 双发入场
	"sp_auto_681016": "Chaos Rift",  # 混沌次元
	"sp_auto_622010": "Tier Three Power",  # 三阶之力
	"sp_auto_622008": "Junior Officers",  # 小字辈
	"sp_auto_622003": "Never Alone",  # 永不独行
	"sp_auto_615006": "Blood Pact",  # 血契
	"sp_auto_681023": "Lucky Numbers",  # 幸运数字
	"sp_auto_615002": "Supply Drop",  # 空投补给
	"sp_auto_615001": "Special Guest",  # 特邀嘉宾
	"sp_auto_614007": "Ace Directive",  # 王牌密令
	"sp_auto_614006": "Trade-Off",  # 有舍有得
	"sp_auto_614001": "Veteran Recruiter",  # 资深猎头
	"sp_auto_613011": "Stairway to Victory",  # 胜利长阶
}

# [zh_CN, en_US]. Keep format placeholders identical in both languages.
const UI_TERMS: Dictionary[String, Array] = {
	# Match, lobby and general controls
	"title": ["星舰万象棋", "Star Chess"],
	"lobby": ["大厅", "Lobby"],
	"commander": ["指挥官", "Commander"],
	"cm_my1952uz0k3h": ["巴瑟普", "Beseep"],
	"cm_my17pywdf9cv": ["卡特兹", "Katz"],
	"cm_my4gd5tms55r": ["梅京", "Meijing"],
	"cm_my4m99mtb0oh": ["威洛普", "Willow"],
	"commander_select": ["指挥官编配", "Select commander"],
	"commander_level": ["指挥官等级", "Commander level"],
	"commander_ranking": ["指挥官排名", "Commander standings"],
	"commander_xp": ["指挥官经验", "Commander XP"],
	"commander_status": ["席位状态", "Commander status"],
	"commander_skill": ["战术指令", "Tactical order"],
	"active_skill": ["主动技能", "Active skill"],
	"active": ["主动", "Active"],
	"activate": ["启动", "Activate"],
	"use": ["使用", "Use"],
	"used": ["已用", "Used"],
	"loaded": ["已装载", "Loaded"],
	"awakened": ["已科技升级", "Tech upgraded"],
	"not_awakened": ["未科技升级", "Not upgraded"],
	"in_combat": ["战斗中", "In combat"],
	"secret_cards": ["秘技牌", "Secret cards"],
	"no_secrets": ["暂无秘技牌", "No secret cards"],
	"use_secret": ["使用秘技牌", "Play secret card"],
	"hide_secrets": ["收起秘技牌", "Hide secret cards"],
	"protocols_full": ["协议已满", "All protocols installed"],
	"milestone_done": ["里程碑已完成", "Milestone complete"],
	"drone_nest": ["无人机母巢", "Drone Nest"],
	"wins": ["胜场", "Wins"],
	"tactical_focus": ["战术倾向", "Tactical focus"],
	"fleet_ready": ["编队系统已就绪", "Fleet ready"],
	"synchronizing": ["正在选择指挥官", "Selecting commander"],
	"calibrating": ["正在校准出击序列", "Preparing launch"],
	"launch_locked": ["出击序列已锁定", "Launch confirmed"],
	"docked": ["轨道观察甲板驻泊", "Docked at the observation deck"],
	"ready": ["已就绪", "Ready"],
	"preview": ["预览中", "Preview"],
	"launch": ["出击", "Launch"],
	"launch_now": ["点击直接出击", "Launch now"],
	"start_match": ["进入对局", "Enter match"],
	"player": ["玩家", "Player"],
	"you": ["你", "You"],
	"me": ["我", "Me"],
	"ally": ["我方", "Allied"],
	"enemy": ["敌方", "Enemy"],
	"opponent": ["对手", "Opponent"],
	"current_opponent": ["本轮对手", "Opponent"],
	"language": ["语言", "Language"],
	"settings": ["设置", "Settings"],
	"back": ["返回", "Back"],
	"back_to_menu": ["返回主菜单", "Main menu"],
	"confirm": ["确认", "Confirm"],
	"cancel": ["取消", "Cancel"],
	"close": ["关闭", "Close"],
	"next_page": ["下一页", "Next"],
	"prev_page": ["上一页", "Previous"],
	"expand": ["展开", "Expand"],
	"collapse": ["收起", "Collapse"],
	"empty": ["暂无", "None"],
	"unknown": ["未知", "Unknown"],
	# Rounds and combat
	"round": ["回合", "Round"],
	"round_number": ["第%02d回合", "Round %02d"],
	"phase": ["阶段", "Phase"],
	"prep": ["备战", "Prep"],
	"prep_phase": ["备战阶段", "Preparation"],
	"formation": ["布阵备战", "Formation"],
	"battle": ["战斗", "Battle"],
	"start_battle": ["开始战斗", "Start battle"],
	"combat": ["战斗", "Combat"],
	"combat_phase": ["战斗阶段", "Combat"],
	"fleet_engagement": ["舰队交锋", "Fleet engagement"],
	"auction": ["抢头彩", "Auction"],
	"auction_phase": ["抢头彩", "Auction"],
	"auction_title": ["抢头彩", "Stellar auction"],
	"auction_rounds": ["抢头彩环节", "Auction rounds"],
	"next_auction": ["下次抢头彩", "Next auction"],
	"final_stage": ["最终阶段", "Final stage"],
	"prep_timer": ["备战倒计时", "Prep timer"],
	"combat_timer": ["战斗倒计时", "Combat timer"],
	"overtime": ["加时", "Overtime"],
	"battle_speed": ["切换战斗速度", "Change battle speed"],
	"skip_battle": ["跳过战斗", "Skip battle"],
	"surviving": ["存活", "Alive"],
	"surviving_ships": ["存活舰船", "Ships remaining"],
	"hp": ["生命", "HP"],
	"damage": ["伤害", "Damage"],
	"dps": ["秒伤", "DPS"],
	"total_damage": ["总伤", "Total damage"],
	"damage_taken": ["承伤", "Damage taken"],
	"repair": ["修复", "Repairs"],
	"combat_stats": ["战斗统计", "Combat statistics"],
	"fleet_damage": ["舰队伤害", "Fleet damage"],
	"result": ["结算", "Result"],
	"battle_result": ["战斗结算", "Battle result"],
	"victory": ["胜利", "Victory"],
	"defeat": ["战败", "Defeat"],
	"draw": ["平局", "Draw"],
	"round_win": ["本轮胜利", "Round won"],
	"round_loss": ["本轮战败", "Round lost"],
	"final_win": ["最终胜利", "Match won"],
	"match_draw": ["战局平分", "Match drawn"],
	"eliminated": ["我方出局", "Eliminated"],
	"opponent_out": ["对手出局", "Opponent eliminated"],
	"hp_unchanged": ["双方指挥官生命不变", "Neither commander lost HP"],
	# Command deck, shop and hand
	"deck": ["指挥台", "Command deck"],
	"shop": ["商店", "Shop"],
	"shop_level": ["商店等级", "Shop level"],
	"shop_tier": ["商店品阶", "Shop tier"],
	"open_shop": ["展开商店", "Open shop"],
	"close_shop": ["收起商店", "Hide shop"],
	"roll": ["刷新", "Reroll"],
	"refresh": ["刷新", "Refresh"],
	"refresh_shop": ["刷新商店", "Refresh shop"],
	"lock": ["锁定", "Lock"],
	"unlock": ["解锁", "Unlock"],
	"locked": ["已锁定", "Locked"],
	"lock_shop": ["锁定商店", "Lock shop"],
	"unlock_shop": ["解锁商店", "Unlock shop"],
	"freeze": ["冻结", "Freeze"],
	"shop_frozen": ["商店已冻结锁定", "Shop locked"],
	"free": ["免费", "Free"],
	"first_free": ["本轮首次刷新免费", "First refresh this round is free"],
	"level": ["等级", "Level"],
	"level_up": ["升级", "Level up"],
	"upgrade": ["升级", "Upgrade"],
	"upgrade_commander": ["升级指挥官", "Level up commander"],
	"max_level": ["已满级", "Max level"],
	"energy": ["能量", "Energy"],
	"energy_reserve": ["能量储备", "Energy reserve"],
	"energy_full": ["能量已满", "Energy full"],
	"energy_low": ["能量不足", "Not enough energy"],
	"credits": ["星币", "Credits"],
	"income": ["下回合收入", "Next round income"],
	"per_round": ["每回合", "Per round"],
	"power": ["战力", "Power"],
	"hand": ["手牌", "Hand"],
	"hand_zone": ["手牌区", "Hand area"],
	"hand_empty": ["手牌为空", "Hand empty"],
	"show_hand": ["查看手牌", "Show hand"],
	"board": ["棋盘", "Board"],
	"full_board": ["查看完整棋盘", "View full board"],
	"fleet": ["编队", "Fleet"],
	"fleet_formation": ["舰船编队", "Fleet formation"],
	"fleet_full": ["编队已满", "Fleet full"],
	"capacity": ["上阵上限", "Fleet capacity"],
	"deploy": ["上阵", "Deploy"],
	"deployment": ["部署", "Deployment"],
	"deploy_here": ["仅可在我方区域部署", "Deploy on your side of the board"],
	"empty_cell": ["需要我方空格", "Select an empty allied cell"],
	"recall": ["撤回", "Recall"],
	"recall_ship": ["撤回部署", "Recall ship"],
	"return_to_hand": ["撤回手牌", "Return to hand"],
	"buy": ["购买", "Buy"],
	"sell": ["出售", "Sell"],
	"sold_out": ["舰船已售罄", "Sold out"],
	"salvage": ["拆解回收", "Salvage"],
	"salvaging": ["舰体切割回收中", "Salvaging hull"],
	"salvage_target": ["待拆解舰体", "Hull to salvage"],
	"merge": ["合流", "Merge"],
	"merge_preview": ["合流预览", "Merge preview"],
	"cost": ["费用", "Cost"],
	"temporary": ["临时", "Temporary"],
	"permanent": ["永久", "Permanent"],
	# Ship cards, codex and inspector
	"codex": ["图鉴", "Codex"],
	"ship": ["舰船", "Ship"],
	"ship_codex": ["舰船图鉴", "Ship codex"],
	"ship_profile": ["舰船档案", "Ship profile"],
	"auction_profile": ["拍品档案", "Auction lot"],
	"tier": ["品阶", "Tier"],
	"faction": ["势力", "Faction"],
	"amarr": ["艾玛", "Amarr"],
	"caldari": ["加达里", "Caldari"],
	"gallente": ["盖伦特", "Gallente"],
	"minmatar": ["米玛塔尔", "Minmatar"],
	"frigate": ["护卫舰", "Frigate"],
	"destroyer": ["驱逐舰", "Destroyer"],
	"cruiser": ["巡洋舰", "Cruiser"],
	"battlecruiser": ["战列巡洋舰", "Battlecruiser"],
	"battleship": ["战列舰", "Battleship"],
	"role": ["定位", "Role"],
	"attack_role": ["攻击型", "Attack"],
	"defense_role": ["防御型", "Defense"],
	"logistics": ["后勤", "Logistics"],
	"weapon": ["武器系统", "Weapon systems"],
	"laser": ["激光炮", "Energy turret"],
	"hybrid": ["混合炮", "Hybrid turret"],
	"projectile": ["射弹炮", "Projectile turret"],
	"missile": ["导弹", "Missile launcher"],
	"defense": ["防御", "Defense"],
	"hull": ["结构", "Hull"],
	"armor": ["装甲", "Armor"],
	"shield": ["护盾", "Shield"],
	"shield_tank": ["盾抗", "Shield tank"],
	"armor_tank": ["甲抗", "Armor tank"],
	"capacitor": ["电容", "Capacitor"],
	"attack": ["攻击", "Attack"],
	"attack_speed": ["攻速", "Attack speed"],
	"firepower": ["火力", "Firepower"],
	"shield_armor_damage": ["盾/甲火力", "Shield / armor damage"],
	"range": ["射程", "Range"],
	"speed": ["航速", "Velocity"],
	"cycle": ["周期", "Cycle time"],
	"cells": ["格", "Cells"],
	"cells_per_second": ["格/秒", "Cells/s"],
	"seconds": ["秒", "Seconds"],
	"telemetry": ["友舰实时遥测", "Allied telemetry"],
	"target_telemetry": ["敌舰目标遥测", "Target telemetry"],
	"standby": ["待命", "Standby"],
	"scanning": ["侦测", "Scanning"],
	"targeting": ["索敌", "Targeting"],
	"engaged": ["交战", "Engaged"],
	"destroyed": ["击毁", "Destroyed"],
	"core_stats": ["核心参数", "Base stats"],
	"standard_fire_control": ["标准火控", "Standard fire control"],
	"tactical_module": ["战术模块", "Tactical module"],
	"tactical_protocol": ["战术协议", "Tactical protocol"],
	"skill": ["技能", "Skill"],
	"combat_skill": ["战斗技能", "Combat skill"],
	"skill_evolution": ["技能进化", "Skill evolution"],
	"keyword": ["关键词", "Keyword"],
	"resonance": ["共振", "Resonance"],
	"t2_upgrade": ["T2科技升级", "T2 upgrade"],
	"refit": ["舾装突破", "Refit"],
	# Equipment, tactics and support
	"rail": ["战术栏", "Tactical rail"],
	"equipment": ["装备", "Equipment"],
	"equip": ["装备", "Equip"],
	"equipment_bay": ["装备仓", "Equipment bay"],
	"fleet_fitting": ["舰队装配", "Fleet fitting"],
	"mounted_equipment": ["搭载装备", "Fitted modules"],
	"mount": ["挂载", "Fit"],
	"direct_mount": ["直接挂载", "Fit now"],
	"unmount": ["拆卸", "Unfit"],
	"unmount_hint": ["点击已装装备拆卸", "Select a fitted module to remove it"],
	"fixed_module": ["无法拆卸", "Cannot be removed"],
	"empty_slot": ["空槽", "Empty slot"],
	"slots_full": ["挂载位已满", "No slots available"],
	"incompatible": ["不可挂载", "Incompatible"],
	"unique_equipment": ["已挂载同名唯一装备", "Unique module already fitted"],
	"wrong_tier": ["舰船品阶不符", "Incompatible tier"],
	"ranged_only": ["仅限远程", "Ranged only"],
	"caldari_only": ["仅限加达里", "Caldari only"],
	"low_tier_only": ["仅限1-3阶", "Tiers 1–3 only"],
	"base_component": ["基础组件", "Base component"],
	"forge": ["锻造", "Forge"],
	"targeted_forge": ["定向锻造", "Targeted forge"],
	"free_forge": ["0费锻造", "Free forge"],
	"equipment_forge": ["装备仓·定向锻造", "Equipment bay · Targeted forge"],
	"no_equipment": ["暂无待挂载装备", "No modules available"],
	"no_ships": ["尚未部署舰船", "No ships deployed"],
	"tactics": ["策略牌", "Strategy cards"],
	"tactical_hand": ["策略副手牌", "Strategy hand"],
	"no_tactics": ["暂无可用策略牌", "No strategy cards"],
	"select_target": ["选择目标", "Select target"],
	"select_ship": ["选择舰船", "Select ship"],
	"target_hint": ["选择舰船或点击棋盘目标", "Choose a ship or a board target"],
	"cancel_hint": ["ESC或右键取消", "Esc or right-click to cancel"],
	"support": ["支援", "Support"],
	"support_cards": ["支援牌", "Support cards"],
	"support_protocols": ["支援协议", "Support protocols"],
	"support_choice": ["支援牌三选一", "Choose one support card"],
	"choose_protocol": ["选择协议", "Select protocol"],
	"open_support": ["展开支援牌", "Show support cards"],
	"no_support": ["尚未签署支援协议", "No support protocols selected"],
	"pending": ["待选", "Pending"],
	"match_refresh": ["本局刷新", "Match refresh"],
	"bronze": ["铜阶", "Bronze"],
	"silver": ["银阶", "Silver"],
	"gold": ["金阶", "Gold"],
	"sovereignty": ["艾玛皇权", "Amarr Sovereignty"],
	"royalty": ["艾玛皇权", "Amarr Sovereignty"],
	"core": ["核心", "Core"],
	"strategy": ["策略牌", "Strategy"],
	"secret": ["隐秘", "Covert"],
	"rule": ["规则", "Rule"],
	"special": ["特殊", "Special"],
	"growth": ["成长", "Growth"],
	"economy": ["经济", "Economy"],
	"reinforce": ["增援", "Reinforce"],
	"copy": ["复刻", "Replicate"],
	"redeem": ["兑换", "Redeem"],
	"buff": ["增益", "Buff"],
	"control": ["控制", "Control"],
	# Event drawer
	"log_title": ["事件与共鸣", "Event & Resonance"],
	"log_pill": ["回合日志", "Round log"],
	"log_empty": ["暂无事件", "No events yet"],
	"log_t2": ["T2 科技升级", "T2 upgrade"],
	"log_refit": ["舾装突破", "Refit"],
	"log_royalty": ["艾玛皇权", "Amarr Sovereignty"],
	"log_distribute": ["分配 +%d 级", "+%d levels allocated"],
	"log_forge": ["定向锻造", "Targeted forge"],
	"log_support": ["支援协议锁定", "Support locked"],
	"log_tactic": ["战术激活", "Tactic activated"],
	"log_battle": ["战斗结算", "Battle result"],
	"log_close_win": ["险胜", "Narrow win"],
	"log_win": ["胜利", "Victory"],
	"log_loss": ["战败", "Defeat"],
	"log_draw": ["平局", "Draw"],
	"log_older": ["更早事件", "Older events"],
	"log_newer": ["更新事件", "Newer events"],
	# Match debrief
	"over_title": ["战局复盘", "Match debrief"],
	"over_victory": ["最终胜利", "Victory"],
	"over_eliminated": ["我方出局", "Eliminated"],
	"over_preview": ["战报预览", "Preview"],
	"over_placement": ["最终排名", "Placement"],
	"over_rounds": ["存活回合", "Rounds survived"],
	"over_damage": ["累计总伤害", "Total damage"],
	"over_last_damage": ["末轮总伤害", "Final-round damage"],
	"over_wins": ["胜场统计", "Rounds won"],
	"over_peak": ["最高舰船等级", "Peak ship level"],
	"over_fleet": ["终局舰队", "Final fleet"],
	"over_protocols": ["支援协议", "Support protocols"],
	"over_sovereignty": ["艾玛皇权", "Amarr sovereignty"],
	"over_cores": ["末轮核心", "Final-round cores"],
	"over_back": ["返回主菜单", "Main menu"],
	"over_replay": ["再来一局", "Play again"],
	"over_bronze": ["铜阶", "Bronze"],
	"over_silver": ["银阶", "Silver"],
	"over_gold": ["金阶", "Gold"],
	"over_empty_fleet": ["未部署舰船", "No ships deployed"],
	"over_empty_protocols": ["未选择支援协议", "No protocols selected"],
	"over_equipment": ["搭载装备", "Equipment"],
	"over_evolution": ["技能进化", "Skill evolution"],
	"over_no_equipment": ["未搭载装备", "No equipment"],
	"over_you": ["你", "You"],
	"over_ship_damage": ["舰船伤害", "Hull damage"],
	"over_mounted": ["已装配", "Fitted"],
	"over_vacant": ["空槽", "Empty slot"],
	"over_t2": ["科技升级", "Tech upgrade"],
}


static func _english(lang: String) -> bool:
	return lang == "en_US" or lang == "en" or lang == "en-US"


static func ship_name(id: String, is_t2: bool, lang: String) -> String:
	var key: String = "condor" if id == "merlin" else id
	if key == "drone_nest":
		return ui_term(key, lang)
	if _english(lang) and SHIP_NAMES_EN.has(key):
		return str(SHIP_NAMES_EN[key][int(is_t2)])
	var row: Dictionary = SkillMeta.design(key)
	if row.is_empty():
		return id
	if is_t2:
		if row.break_type == "REFIT":
			return "%s（舾装突破）" % row.name
		return str(row.t2_name).strip_edges()
	return str(row.name)


static func keyword_label(kw: String, lang: String) -> String:
	if kw == "REFIT":
		return ui_term("refit", lang)
	return str(KEYWORDS.get(kw, kw)) if _english(lang) else kw


static func equip_name(id: String, lang: String) -> String:
	if COMMANDER_EQUIPMENT.has(id):
		return str(COMMANDER_EQUIPMENT[id][int(_english(lang))])
	if _english(lang) and EQUIP_NAMES_EN.has(id):
		return EQUIP_NAMES_EN[id]
	return str(EQUIPMENT.find(id).get("name", id))


static func support_name(id: String, lang: String) -> String:
	if _english(lang) and SUPPORT_NAMES_EN.has(id):
		return SUPPORT_NAMES_EN[id]
	return str(SUPPORT.find(id).get("name", id))


# Battle sends commander actives by their Chinese hand names and other cards by ID.
static func tactic_id(id_or_name: String) -> String:
	for id: String in ["hive_cover", "royal_wealth", "small_return", "manual_copy"]:
		if MATCH_TOKENS[id][0] == id_or_name:
			return id
	return id_or_name


static func tactic_name(id: String, lang: String) -> String:
	if id.begins_with("sp_"):
		return support_name(id, lang)
	if not MATCH_TOKENS.has(id):
		id = tactic_id(id)
	if MATCH_TOKENS.has(id):
		return str(MATCH_TOKENS[id][int(_english(lang))])
	if _english(lang) and TACTIC_NAMES_EN.has(id):
		return TACTIC_NAMES_EN[id]
	return str(TACTICS.find(id).get("name", id))


static func commander_name(id: String, lang: String) -> String:
	return ui_term(id, lang)


static func ui_term(key: String, lang: String) -> String:
	if UI_TERMS.has(key):
		return str(UI_TERMS[key][int(_english(lang))])
	return keyword_label(key, lang)
