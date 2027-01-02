extends RefCounted

## Compact captions are paired with each icon so similar modules can be
## distinguished in the forge. Detailed values stay in the gameplay tables.
const Catalog = preload("res://scripts/data/sc_i18n_catalog.gd")
const META := preload("res://scripts/starchess/sc_card_meta_view.gd")
const SUPPORT = preload("res://scripts/data/sc_support_table.gd")
const TEXTURES: Dictionary[String, Texture2D] = {
	"mod_adaptive_invuln": preload("res://assets/ui/sc_hardware/mod_adaptive_invuln.png"),
	"mod_ancillary_booster": preload("res://assets/ui/sc_hardware/mod_ancillary_booster.png"),
	"mod_autocannon": preload("res://assets/ui/sc_hardware/mod_autocannon.png"),
	"mod_ballistic_computer": preload("res://assets/ui/sc_hardware/mod_ballistic_computer.png"),
	"mod_capacitor_cell": preload("res://assets/ui/sc_hardware/mod_capacitor_cell.png"),
	"mod_cloak_emitter": preload("res://assets/ui/sc_hardware/mod_cloak_emitter.png"),
	"mod_damage_control": preload("res://assets/ui/sc_hardware/mod_damage_control.png"),
	"mod_drone_array": preload("res://assets/ui/sc_hardware/mod_drone_array.png"),
	"mod_drone_nav_link": preload("res://assets/ui/sc_hardware/mod_drone_nav_link.png"),
	"mod_energy_nosferatu": preload("res://assets/ui/sc_hardware/mod_energy_nosferatu.png"),
	"mod_heat_sink": preload("res://assets/ui/sc_hardware/mod_heat_sink.png"),
	"mod_laser": preload("res://assets/ui/sc_hardware/mod_laser.png"),
	"mod_mag_stabilizer": preload("res://assets/ui/sc_hardware/mod_mag_stabilizer.png"),
	"mod_missile": preload("res://assets/ui/sc_hardware/mod_missile.png"),
	"mod_mwd_thruster": preload("res://assets/ui/sc_hardware/mod_mwd_thruster.png"),
	"mod_nanite_repairer": preload("res://assets/ui/sc_hardware/mod_nanite_repairer.png"),
	"mod_neural_implant": preload("res://assets/ui/sc_hardware/mod_neural_implant.png"),
	"mod_quantum_siphon": preload("res://assets/ui/sc_hardware/mod_quantum_siphon.png"),
	"mod_railgun": preload("res://assets/ui/sc_hardware/mod_railgun.png"),
	"mod_reactive_armor": preload("res://assets/ui/sc_hardware/mod_reactive_armor.png"),
	"mod_shield_emitter": preload("res://assets/ui/sc_hardware/mod_shield_emitter.png"),
	"mod_shield_flux_coil": preload("res://assets/ui/sc_hardware/mod_shield_flux_coil.png"),
	"mod_stasis_web": preload("res://assets/ui/sc_hardware/mod_stasis_web.png"),
	"mod_warp_scrambler": preload("res://assets/ui/sc_hardware/mod_warp_scrambler.png"),
	"tac_aux_armor": preload("res://assets/ui/sc_hardware/tac_aux_armor.png"),
	"tac_cap_flux": preload("res://assets/ui/sc_hardware/tac_cap_flux.png"),
	"tac_core_adv": preload("res://assets/ui/sc_hardware/tac_core_adv.png"),
	"tac_core_std": preload("res://assets/ui/sc_hardware/tac_core_std.png"),
	"tac_fleet_select": preload("res://assets/ui/sc_hardware/tac_fleet_select.png"),
	"tac_ship_upgrade": preload("res://assets/ui/sc_hardware/tac_ship_upgrade.png"),
	"tac_sovereign_seal": preload("res://assets/ui/sc_hardware/tac_sovereign_seal.png"),
	"tac_warp_drop": preload("res://assets/ui/sc_hardware/tac_warp_drop.png"),
}

# Each base module is followed by its four forge choices. Key on the
# simulation ID so changing locale does not change the visual or caption.
const _EQUIPMENT: Dictionary[String, Array] = {
	"eq_my40fmpxuy2h": ["mod_warp_scrambler", "要害+50%·盾伤破绽"],
	"eq_mxy4l72z9t2q": ["mod_reactive_armor", "防御锻造·四选一"],  # 复合装甲板
	"eq_mxy4lzleyzrf": ["mod_reactive_armor", "前15秒格挡普攻"],  # 外挂式装甲板
	"eq_mxy4mvwcidw5": ["mod_stasis_web", "反制·敌攻速-20%"],  # 停滞抑能立场
	"eq_mxy4o0yald1d": ["mod_drone_nav_link", "邻舰护盾+100·自身双倍"],  # 舰队防御指挥模块
	"eq_mxy4p8nx3wt9": ["mod_adaptive_invuln", "反射30%直击装甲"],  # 反射装甲增强器

	"eq_mxy4c4jfxntg": ["mod_quantum_siphon", "对盾锻造·四选一"],  # 聚能晶簇
	"eq_mxy4dgp8yqcx": ["mod_laser", "施法叠加盾伤"],  # 集束能量投射器
	"eq_mxy4edqc54px": ["mod_adaptive_invuln", "受控后免控15秒"],  # 自适应护盾增强器
	"eq_mxy4ezil7w1n": ["mod_drone_array", "受击群疗5%"],  # 无人机装甲维修集群
	"eq_mxy4g1r3ng0w": ["mod_shield_emitter", "破盾范围眩晕"],  # 震荡护盾力场

	"eq_mxy4pljejcqm": ["mod_shield_emitter", "防御锻造·四选一"],  # 初级立场增幅器
	"eq_mxy4r2ccgnrb": ["mod_damage_control", "高血量减伤40%"],  # 损伤控制模块
	"eq_mxy4rfssn6ja": ["mod_shield_flux_coil", "治疗护盾+30%"],  # 护盾回充增量器
	"eq_mxy4rqugyc8c": ["mod_shield_emitter", "护盾+100"],  # 偏导护盾力场
	"eq_mxy4sb3sphym": ["mod_reactive_armor", "灼烧·减疗50%"],  # 灼烧反应装甲

	"eq_mxy4sw5ywtwk": ["mod_capacitor_cell", "功能锻造·四选一"],  # 电容电芯
	"eq_mxy4ti5su7ri": ["mod_laser", "点燃·盾伤3秒"],  # 持续灼烧投射器
	"eq_mxy4up8xl89m": ["mod_ancillary_booster", "每秒电容+5"],  # 电容回充器
	"eq_mxy4v68w38nl": ["mod_warp_scrambler", "开局眩晕1至5秒"],  # 电容脉冲注入器
	"eq_mxy4vqtxkge9": ["mod_capacitor_cell", "受击电容+10"],  # 大型电容电池组

	"eq_mxy4wn9fnanm": ["mod_autocannon", "对甲锻造·四选一"],  # 速射弹膛
	"eq_mxy4x5nyvmlp": ["mod_heat_sink", "暴击率+20%"],  # 临界反应堆
	"eq_mxy4xt8bpn15": ["mod_mag_stabilizer", "攻速+50%"],  # 回转稳定器
	"eq_mxy4y4fanzzc": ["mod_railgun", "普攻削甲3点"],  # 脱壳穿甲弹
	"eq_mxy50lyox1vs": ["mod_missile", "远程追击两舰"],  # 追踪弹头阵列

	"eq_mxy51kt3opx8": ["mod_laser", "对甲锻造·四选一"],  # 聚能透镜
	"eq_mxy5263fg6ak": ["mod_ballistic_computer", "护盾穿透+15"],  # 护盾穿透聚焦器
	"eq_mxy52kut5389": ["mod_stasis_web", "普攻减速15%"],  # 冷凝停滞光束
	"eq_mxy53095g5ct": ["mod_laser", "盾伤+20%·变形"],  # 相位畸变光束
	"eq_mxy547u6fgtj": ["mod_mag_stabilizer", "攻速提升·附盾伤"],  # 聚能脉冲投射器

	"eq_mxy04ary1omk": ["mod_missile", "对甲锻造·四选一"],  # 合金战斗部
	"eq_mxy48328ddi2": ["mod_autocannon", "每8秒四连射"],  # 连射弹道系统
	"eq_mxy4a9b04la1": ["mod_ballistic_computer", "暴伤+60%"],  # 毁伤弹道系统
	"eq_mxy4ark7k219": ["mod_missile", "普攻减疗70%"],  # 能量抑制弹头
	"eq_mxy46wmk51qg": ["mod_nanite_repairer", "每2秒净化增伤"],  # 净化聚能系统

	"eq_mxy4gj62aqpv": ["mod_ballistic_computer", "对甲锻造·四选一"],  # 战术火控单元
	"eq_mxy4hf311q9k": ["mod_reactive_armor", "近敌增甲·对甲增伤"],  # 近防反应装甲
	"eq_mxy4ibc7lj02": ["mod_cloak_emitter", "致命免死·1.5秒"],  # 紧急隐秘行动装置
	"eq_mxy4jeimx00q": ["mod_ballistic_computer", "孤舰增伤·受击叠伤"],  # 单舰火控系统
	"eq_mxy4kfe912vg": ["mod_quantum_siphon", "35% 技能连发"],  # 回波脉冲发生器

	"eq_mxy57z8jf2n8": ["mod_nanite_repairer", "40%伤害转群疗"],  # 加达里联合旗帜
	"eq_mxy56oq6arip": ["mod_ballistic_computer", "盾伤+35%·标记"],  # 标记投射放大器
	"eq_mxy567mww65f": ["mod_drone_nav_link", "同阵营生命+30%"],  # 舰队生命指挥脉冲
	"eq_mxy55bbp34h9": ["mod_quantum_siphon", "叠加左右舰盾伤"],  # 共鸣能量投射器
	"eq_mxy5cwpkcil9": ["mod_ballistic_computer", "15%穿盾·4击眩晕"],  # 压制火控系统
	"eq_mxy5dht11cxk": ["mod_drone_nav_link", "盾伤可暴击"],  # 过载临界链路
	"eq_mxy5dygb2edf": ["mod_damage_control", "殉爆·直击25%最大甲"],  # 结构殉爆核心
	"eq_mxy5eczab9zh": ["mod_capacitor_cell", "邻舰电容+4/秒"],  # 电容传电阵列
	"eq_mxy5eod0a5pe": ["mod_shield_flux_coil", "有盾增伤25%"],  # 循环护盾发生器
	"eq_mxy5g0hurxxf": ["mod_laser", "每4秒600%盾伤"],  # 锁定脉冲投射器
	"eq_mxy5flb8n4pf": ["mod_missile", "普攻偷取2%生命"],  # 侵蚀战斗部
	"eq_mxy5f2yz1jvi": ["mod_warp_scrambler", "敌舰生命上限-20%"],  # 能量回路干扰器
	"eq_mxy5gmpeh2cl": ["mod_energy_nosferatu", "吸血30%·开局半血"],  # 汲能脉冲器
	"eq_mxy5hblkg0oa": ["mod_mwd_thruster", "跃迁重击300%"],  # 短程跃迁核心
	"eq_mxy5h25oqweb": ["mod_drone_nav_link", "每3秒协同升级"],  # 舰队协同链路
	"eq_mxy5hxn634b9": ["mod_laser", "30%穿盾直击甲"],  # 相位切割光束
	"eq_mxy5ih0cv7gg": ["mod_mag_stabilizer", "低阶增伤提速"],  # 先锋增幅模块
	"eq_mxy5itp6b4u1": ["mod_nanite_repairer", "每秒回血50+4%"],  # 自修复装甲

	"eq_mxy5mqdy4zuk": ["mod_neural_implant", "每轮升8%·至少3级"],  # 知识植入体
	"eq_mxy5n8gj9mhv": ["mod_railgun", "每2秒无差别打击"],  # 轨道打击呼叫
	"eq_mxy5o8af3pmo": ["mod_ancillary_booster", "击杀永久盾伤+5"],  # 累积聚能阵列
	"eq_mxy5oz160gzh": ["mod_quantum_siphon", "盾伤吸血+60%"],  # 虹吸增幅核心
	"eq_mxy5pph3hb5o": ["mod_energy_nosferatu", "甲伤吸血+30%"],  # 掠能改装件
	"eq_mxy5q6q38hir": ["mod_warp_scrambler", "施法后断电5秒"],  # 静默 ECM 干扰器
	"eq_mxy5rdll9pxt": ["mod_cloak_emitter", "开局召唤诱饵"],  # 全息诱饵投影仪
	"eq_mxy5r1j1bwp5": ["mod_capacitor_cell", "击杀能量+1"],  # 能量捕获模块
	"eq_mxy5qnl3vgre": ["mod_mag_stabilizer", "攻速上限5.0"],  # 过载射速增幅器
	"eq_mxy5rq1ldklg": ["mod_reactive_armor", "战后永久装甲+400"],  # 残骸捕捉器
	"eq_mxy5z2v0g2kr": ["mod_ancillary_booster", "开场护盾·分流承伤"],  # 电荷屏障
	"eq_mxy5zndoqref": ["mod_ballistic_computer", "增伤60%·免负面"],  # 自律火控核心
	"eq_mxy6041zo4i9": ["mod_neural_implant", "皇权·群体回电回血"],  # 皇权核心节点
	"eq_mxy60gwd8g5z": ["mod_drone_array", "普攻30%召唤分身"],  # 克隆投射器
	"eq_mxy60shoydmu": ["mod_damage_control", "单次承伤上限15%"],  # 堡垒装甲核心
	"eq_mxy636vdc38j": ["mod_railgun", "击杀永久甲伤+5"],  # 聚变增幅核心
	"eq_mxy5yi6tb1dy": ["mod_drone_nav_link", "攻速+100%·转伤"],  # 电荷导流器

	"damage_split_link": ["mod_drone_nav_link", "母巢分担30%伤害"],  # 伤害分流链路
	"stasis_web": ["mod_stasis_web", "缠绕减速15%"],  # 停滞缠绕光束
}

const _TACTICS: Dictionary[String, Array] = {
	"core": ["tac_core_std", "等级+1·触发谐波"],
	"core_adv": ["tac_core_adv", "等级+4·触发谐波"],
	"uprising": ["tac_warp_drop", "连续使用两张核心"],
	"ship_upgrade": ["tac_ship_upgrade", "舰船等级+4"],
	"ship_upgrade_adv": ["tac_ship_upgrade", "舰船等级+8"],
	"cap_mgmt": ["tac_cap_flux", "电容上限最多减20"],
	"cap_mgmt_adv": ["tac_cap_flux", "电容上限最多减40"],
	"ship_select": ["tac_fleet_select", "随机盖伦特舰×1"],
	"ship_select_adv": ["tac_fleet_select", "盖伦特舰三选一"],
	"temp_armor_plate": ["tac_aux_armor", "50甲+25/策略"],
	"temp_armor_plate_adv": ["tac_aux_armor", "100甲+50/策略"],
	"accel_upgrade": ["mod_mwd_thruster", "舰船等级+5"],
	"clone_time": ["tac_fleet_select", "复制1至3阶舰船"],
	"equip_box": ["tac_aux_armor", "随机基础装备×1"],
	"five_ships": ["tac_fleet_select", "随机舰船×5"],

	# Commander secrets use card_id/card_name in commander snapshots.
	"hive_cover": ["mod_drone_array", "前置母巢掩护"],
	"royal_wealth": ["tac_ship_upgrade", "随机友舰永久升级"],
	"small_return": ["mod_quantum_siphon", "投资进度+1"],
	"manual_copy": ["mod_neural_implant", "获得复制牌"],
	"warp": ["tac_warp_drop", "前排空投护卫舰"],
	"protocol": ["tac_cap_flux", "选择母巢协议"],
	"small_invest": ["tac_core_std", "随机复制1艘"],
	"copy_ship": ["tac_warp_drop", "复制舰船·瞬消形态"],
	"invest_genius": ["tac_core_adv", "指定友舰×4"],
	"big_invest": ["tac_fleet_select", "未升级舰至多3艘"],
	"batch_copy": ["mod_ballistic_computer", "复制至多4种舰船"],
	"edict": ["tac_sovereign_seal", "连续封爵4次"],
	"warp_echo": ["tac_warp_drop", "开战复制先锋舰"],
	"dock": ["tac_ship_upgrade", "最低级舰+4后+6"],
	"guard": ["tac_aux_armor", "先锋+6级·减伤4%"],
	"salvage": ["tac_ship_upgrade", "低等级舰升级提速"],

	# Match and support rewards can enter the rail without a catalog card.
	"split": ["tac_aux_armor", "母巢分担30%伤害"],
	"exchange": ["tac_cap_flux", "3能量换效应牌"],
	"steal": ["tac_sovereign_seal", "窃取至多20级皇权"],
	"broken_core": ["tac_core_std", "仅触发核心效果"],
	"discover": ["tac_fleet_select", "选一艘舰船入手"],
	"voucher": ["tac_fleet_select", "兑换随机舰船"],
	"predict": ["tac_core_std", "猜中胜局得2张3阶兑换券，猜中败局得4能量"],
	"buy_capacity": ["tac_ship_upgrade", "8能量扩编1艘"],
	"target_cell": ["tac_fleet_select", "选定复制阵位"],
	"deploy_missing": ["tac_warp_drop", "空投未上阵的舰船"],
	"copy_fleet": ["tac_fleet_select", "全舰各复制1张"],
	"random_acquisition": ["tac_fleet_select", "随机舰船援军"],
	"cash_out": ["tac_fleet_select", "移除舰船换能量"],
	"bank_ships": ["tac_fleet_select", "领取累计舰船"],
	"spring": ["tac_warp_drop", "弹回敌方后排"],
	"auction_replay": ["tac_fleet_select", "补选头彩舰船"],
	"tier_exchange": ["tac_ship_upgrade", "换舰升2阶加10级"],
	"treasure_box": ["tac_aux_armor", "装备三选一"],
	"scrap_lowest": ["tac_fleet_select", "回收最低级4舰"],
	"faction_deployment": ["tac_warp_drop", "同势力舰补满编队"],
	"bare_hull": ["tac_ship_upgrade", "装备槽换临时等级"],
	"risk_chest": ["tac_aux_armor", "基础装备和火山求金，失败销毁并获2能量"],
	"risk_bank": ["tac_aux_armor", "领取累计基础装备"],
	"liquidate": ["tac_aux_armor", "花光能量换奖励"],
	"handicap": ["tac_ship_upgrade", "全舰临时等级+20"],
	"entry_cache": ["tac_warp_drop", "额外触发一次入场"],
	"reign": ["tac_sovereign_seal", "全舰升级或获战术"],
	"same_tier_training": ["tac_ship_upgrade", "同阶舰船等级+4"],
	"travel_pair": ["tac_fleet_select", "随机舰船×2"],
	"headhunter": ["tac_fleet_select", "自选四阶舰×4"],
	"rift": ["tac_warp_drop", "吞噬后召唤满装舰"],
}

# Only used for uncatalogued modules. Specific combinations must precede
# broad terms, e.g. shield boosters before shields and attack speed before speed.
const _MODULE_TERMS: Dictionary[String, Array] = {
	"mod_cloak_emitter": ["隐形", "隐秘", "隐身", "免死", "致命", "cloak", "stealth", "fatal", "lethal", "deathsave", "invulnondeath"],
	"mod_stasis_web": ["停滞", "缠绕", "减速", "降低移速", "stasis", "web", "slow"],
	"mod_warp_scrambler": ["扰频", "扰断", "干扰", "跃迁扰", "反跳", "scram", "disrupt", "jammer", "ecm"],
	"mod_railgun": ["磁轨", "导轨炮", "轨道炮", "混合炮", "混合武器", "rail", "hybrid"],
	"mod_laser": ["激光", "光束", "棱镜", "透镜", "晶体", "laser", "beam", "prism", "lens"],
	"mod_missile": ["导弹", "鱼雷", "弹头", "战斗部", "missile", "torpedo", "warhead"],
	"mod_autocannon": ["射弹", "弹丸", "自动炮", "投射炮", "火炮", "加农炮", "机炮", "榴弹炮", "projectile", "autocannon", "artillery"],
	"mod_damage_control": ["损伤控制", "损控", "伤害控制", "船体", "结构", "damagecontrol", "hull"],
	"mod_reactive_armor": ["反应装甲", "反应式", "装甲板", "附甲板", "reactive", "armorplate", "armourplate"],
	"mod_drone_nav_link": ["链路", "链接", "分流", "导流", "协同", "link", "shunt", "transfer"],
	"mod_drone_array": ["无人机", "母巢", "drone"],
	"mod_quantum_siphon": ["量子", "虹吸", "回波", "回声", "重复释放", "技能连发", "siphon", "echo", "recast"],
	"mod_energy_nosferatu": ["掠能", "汲能", "吸血", "吸能", "掠取", "nosferatu", "vamp", "leech", "lifesteal"],
	"mod_adaptive_invuln": ["自适应", "适应性", "抗性", "硬化", "adaptive", "hardener", "invuln"],
	"mod_ancillary_booster": ["辅助", "电荷", "注入", "ancillary", "charge"],
	"mod_shield_flux_coil": ["护盾回充", "护盾增量", "护盾增效", "护盾增强", "通量", "shieldboost", "shieldrecharge", "flux"],
	"mod_nanite_repairer": ["维修", "修复", "纳米", "再生", "回血", "生命恢复", "repair", "nanite", "regen"],
	"mod_shield_emitter": ["护盾", "偏导", "力场", "shield", "deflector"],
	"mod_heat_sink": ["散热", "冷却", "热沉", "heatsink", "cooldown"],
	"mod_mag_stabilizer": ["回转", "陀螺", "磁场稳定", "磁稳", "攻速", "攻击速度", "射速", "gyro", "magstab", "magneticstab", "magneticfieldstabil", "attackspeed", "atkspeed", "firerate"],
	"mod_mwd_thruster": ["微曲", "微型跃迁", "推进", "推力", "移速", "速度", "加速", "mwd", "speed", "thruster", "microwarp"],
	"mod_neural_implant": ["植入", "神经", "经验", "等级", "升级", "implant", "neural", "xp", "experience", "level"],
	"mod_capacitor_cell": ["电容", "电池", "能量", "capacitor", "battery", "energy"],
	"mod_ballistic_computer": ["火控", "弹道", "伤害", "增伤", "firecontrol", "ballistic", "damage"],
}

const _TACTIC_TERMS: Dictionary[String, Array] = {
	"tac_sovereign_seal": ["皇权", "封爵", "颁诏", "royalty", "edict", "sovereign", "decree"],
	"tac_core_adv": ["高级核心", "advancedcore", "coreadv"],
	"tac_warp_drop": ["空投", "起义", "跃迁", "warp", "uprising"],
	"tac_ship_upgrade": ["升级", "等级", "协议", "upgrade", "level", "protocol"],
	"tac_cap_flux": ["电容", "能量", "capacitor", "capmgmt", "tempcap"],
	"tac_aux_armor": ["装甲", "附甲", "装备", "armor", "armour", "equip"],
	"tac_fleet_select": ["遴选", "舰船", "复刻", "兑换", "选取", "select", "fleet", "ship"],
	"tac_core_std": ["核心", "core"],
}

# Prefer faction and named mechanics to incidental nouns in the reward text.
const _SUPPORT_TERMS: Dictionary[String, Array] = {
	"tac_cap_flux": ["存款", "利息", "星币", "经济", "贷款", "返利", "折扣", "购买", "刷新",
			"interest", "deposit", "economy", "discount", "coins", "spend", "income"],
	"mod_railgun": ["磁轨", "轨道炮", "混合炮", "穿甲", "破甲", "对甲伤害", "armorpierc", "armordmg", "railgun"],
	"mod_autocannon": ["米玛塔尔", "射弹", "机炮", "连射", "射击", "多发", "齐射", "multishot", "minmatar", "autocannon"],
	"mod_neural_implant": ["经验", "训练", "植入", "成长", "学习", "xp", "growth", "implant"],
	"tac_sovereign_seal": ["艾玛", "皇权", "封爵", "诏", "皇室", "amarr", "royalty", "edict"],
	"mod_drone_array": ["盖伦特", "无人机", "母巢", "召唤", "克隆", "gallente", "drone", "summon"],
	"mod_missile": ["加达里", "导弹", "鱼雷", "caldari", "missile"],
	"mod_laser": ["激光", "光束", "灼烧", "点燃", "laser"],
	"mod_cloak_emitter": ["隐", "免死", "无敌", "复生", "短程跃迁", "cloak", "blink"],
	"tac_warp_drop": ["增援", "援军", "跃迁", "空投", "突击", "warp", "reinforce", "deploymissing"],
	"mod_drone_nav_link": ["编队", "阵型", "协同", "同势力", "相邻", "连携", "formation", "faction"],
	"mod_stasis_web": ["太空舱", "眩晕", "减速", "控制", "stun", "podsec"],
	"mod_reactive_armor": ["装甲", "附甲", "防弹", "armor"],
	"mod_adaptive_invuln": ["屏障", "格挡", "减伤", "伤害减少", "抗性", "guard", "barrier", "dmgreduce"],
	"mod_shield_emitter": ["护盾", "防御", "力场", "shield", "defense"],
	"mod_nanite_repairer": ["修复", "治疗", "恢复", "回血", "recovery", "heal"],
	"mod_energy_nosferatu": ["吸能", "汲取", "偷取", "lifesteal"],
	"mod_capacitor_cell": ["能量", "电容", "电池", "电磁", "capacitor", "energy", "capdelta"],
	"mod_mag_stabilizer": ["攻速", "射速", "atkspeed"],
	"mod_ballistic_computer": ["火控", "要害", "普攻", "伤害", "攻击", "武器", "combat", "attack", "damage", "crit", "weapon"],
	"tac_core_adv": ["升级", "等级", "核心", "群星璀璨", "提升", "level", "upgrade", "core"],
	"tac_aux_armor": ["装备", "锻造", "equip"],
	"tac_fleet_select": ["复刻", "兑换", "复制", "扩编", "舰队", "艘", "舰船", "fleet", "ship", "voucher", "clone"],
}
static var _support_icons: Dictionary[String, Texture2D] = {}
static var _equip_ids: Dictionary[String, String] = {}
static var _tactic_ids: Dictionary[String, String] = {}
static var _display_cache: Dictionary[Texture2D, Texture2D] = {}
# Effect dictionaries include punctuation around keys and values. Give short
# words like "xp" the same boundaries here as in a plain module name.
static var _separators: RegEx = RegEx.create_from_string("[\\s\\p{P}]+")


static func _static_init() -> void:
	# Also accept name-only previews in either language. "discover" and
	# "ship_select" have the same localized name but different rewards.
	for id: String in _EQUIPMENT:
		_equip_ids[Catalog.equip_name(id, "zh").to_lower()] = id
		_equip_ids[Catalog.equip_name(id, "en").to_lower()] = id
	for id: String in _TACTICS:
		if id != "discover":
			_tactic_ids[Catalog.tactic_name(id, "zh").to_lower()] = id
			_tactic_ids[Catalog.tactic_name(id, "en").to_lower()] = id
	_tactic_ids["破损核心"] = "broken_core"


static func _equip_id(row: Dictionary) -> String:
	var id: String = str(row.get("id", ""))
	if _EQUIPMENT.has(id):
		return id
	if META.is_sage_guard(row):
		return "eq_mxy4ibc7lj02"
	return _equip_ids.get(str(row.get("name", "")).strip_edges().to_lower(), id)


static func _tactic_id(row: Dictionary) -> String:
	var id: String = str(row.get("card_id", row.get("id", "")))
	if _TACTICS.has(id):
		return id
	var label: String = str(row.get("card_name", row.get("name", "")))
	return _tactic_ids.get(label.strip_edges().to_lower(), id)


static func _by_keyword(row: Dictionary, terms: Dictionary[String, Array], fallback: String) -> Texture2D:
	# Prefer what the module is called over incidental effects in a long description.
	var label: String = str(row.get("card_name", row.get("name", "")))
	var id: String = str(row.get("card_id", row.get("id", "")))
	var effect: String = str(row.get("effect", "")) + " " + str(row.get("params", ""))
	var description: String = str(row.get("card_desc", row.get("desc", ""))) + " " + str(row.get("type", ""))
	for field: String in [label, effect, id, description]:
		var words: String = _separators.sub(field.to_lower(), " ", true).strip_edges()
		if words.is_empty():
			continue
		var value: String = words.replace(" ", "")
		for key: String in terms:
			for token: String in terms[key]:
				# Keep "recharge" and "explosive" from matching charge and XP.
				if token in ["charge", "xp"] and not (" " + words + " ").contains(" " + token + " "):
					continue
				if value.contains(token):
					return TEXTURES[key]
	return TEXTURES[fallback]


static func equip_texture(row: Dictionary) -> Texture2D:
	var id: String = _equip_id(row)
	if _EQUIPMENT.has(id):
		return TEXTURES[_EQUIPMENT[id][0]]
	return _by_keyword(row, _MODULE_TERMS, "mod_ballistic_computer")


static func tactic_texture(row: Dictionary) -> Texture2D:
	var id: String = _tactic_id(row)
	if _TACTICS.has(id):
		return TEXTURES[_TACTICS[id][0]]
	return _by_keyword(row, _TACTIC_TERMS, "tac_core_std")


static func support_texture(card: Dictionary) -> Texture2D:
	# Resolve known IDs from the same source in drafts, localized snapshots and previews.
	var id := str(card.get("id", ""))
	if _support_icons.has(id):
		return _support_icons[id]
	var known := SUPPORT.CARDS.has(id)
	var row: Dictionary = SUPPORT.CARDS[id] if known else card
	var tex := _support_model(row)
	if known:
		_support_icons[id] = tex
	return tex


static func _support_model(row: Dictionary) -> Texture2D:
	# The primary mechanic wins over incidental rewards and flavour names.
	var effect: Dictionary = row.effect if row.get("effect") is Dictionary else {}
	var kind := str(row.get("archetype", "")).trim_prefix("sup_")
	if kind.is_empty():
		kind = str(effect.get("kind", ""))
	if effect.has("armor_dmg") or kind == "armor_pierce":
		return TEXTURES.mod_railgun
	match kind:
		"interest", "deposit", "economy", "income", "spend", "shop_discount", "market", "auto_refresh":
			return TEXTURES.tac_cap_flux
		"multi_shot", "multishot", "volley", "basic_attack":
			return TEXTURES.mod_autocannon
		"damage":
			return TEXTURES.mod_ballistic_computer
		"growth", "implant", "prep_total_level":
			return TEXTURES.mod_neural_implant
		"level", "ship_level", "commander_level":
			return TEXTURES.tac_core_adv
	if effect.has("damage") or effect.has("both_damage"):
		return TEXTURES.mod_ballistic_computer
	if effect.has("temp_level") or effect.has("perm_level") or effect.has("level"):
		return TEXTURES.tac_core_adv
	if effect.has("free_rerolls") or (effect.has("coins") and not effect.has("ships") and not effect.has("ship_id")):
		return TEXTURES.tac_cap_flux
	var hints := {"name": row.get("name", ""), "effect": row.get("effect", {}),
			"params": [row.get("empire", ""), kind], "desc": row.get("desc", ""), "id": row.get("id", "")}
	return _by_keyword(hints, _SUPPORT_TERMS, "tac_core_std")


# Group by the silhouette of the actual render. In particular the tactical
# cores, seal, capacitor and side-on weapon barrels all read as long tubes.
static func silhouette(texture: Texture2D) -> StringName:
	match TEXTURES.find_key(texture):
		"mod_stasis_web", "mod_warp_scrambler", "mod_quantum_siphon", "mod_mag_stabilizer":
			return &"orb"
		"mod_neural_implant", "tac_ship_upgrade", "tac_aux_armor", "mod_reactive_armor":
			return &"plate"
		"mod_shield_emitter", "mod_shield_flux_coil":
			return &"upright"
		"mod_drone_array", "mod_drone_nav_link":
			return &"antenna"
		"mod_railgun", "mod_autocannon":
			return &"turret"
		"mod_adaptive_invuln", "mod_damage_control", "mod_ballistic_computer", "mod_heat_sink":
			return &"block"
		_:
			return &"barrel"


# Reserve the first occurrence of each thematic model before allocating
# alternatives, so a repeated core cannot steal the next card's own symbol.
static func draft_textures(offers: Array) -> Array[Texture2D]:
	var models: Array[Texture2D] = []
	var used := {}
	for card: Dictionary in offers:
		var model := support_texture(card)
		var family := silhouette(model)
		models.append(null if used.has(family) else model)
		used[family] = true
	for i in models.size():
		if models[i] != null:
			continue
		var key: String = TEXTURES.find_key(support_texture(offers[i]))
		var alternatives: Array[Texture2D] = []
		match key:
			"tac_cap_flux", "mod_capacitor_cell", "mod_energy_nosferatu":
				alternatives = [TEXTURES.mod_quantum_siphon, TEXTURES.mod_damage_control]
			"mod_missile", "mod_laser", "mod_autocannon", "mod_railgun", "mod_ballistic_computer":
				alternatives = [TEXTURES.mod_ballistic_computer, TEXTURES.mod_autocannon, TEXTURES.mod_laser]
			"tac_core_adv", "tac_core_std", "mod_neural_implant", "tac_ship_upgrade":
				alternatives = [TEXTURES.mod_neural_implant, TEXTURES.tac_core_adv, TEXTURES.mod_drone_nav_link]
			"mod_nanite_repairer", "mod_cloak_emitter", "mod_adaptive_invuln":
				alternatives = [TEXTURES.mod_shield_emitter]
			"tac_fleet_select", "tac_warp_drop":
				alternatives = [TEXTURES.mod_drone_array]
		alternatives.append_array([TEXTURES.mod_neural_implant, TEXTURES.mod_quantum_siphon, TEXTURES.mod_shield_emitter])
		for option: Texture2D in alternatives:
			var family := silhouette(option)
			if not used.has(family):
				models[i] = option
				used[family] = true
				break
	return models


static func _fallback_tag(row: Dictionary, fallback: String) -> String:
	for key: String in ["summary", "card_desc", "desc", "subclass", "type"]:
		var tag: String = str(row.get(key, "")).strip_edges().trim_suffix("。")
		if not tag.is_empty() and tag.length() <= 10 and not tag.contains("\n") and not tag.contains("\r"):
			return tag
	return fallback


static func short_equip_tag(row: Dictionary) -> String:
	if META.is_sage_guard(row):
		return META.SAGE_GUARD_COPY.tag
	var tag := str(row.get("tag", "")).strip_edges()
	if not tag.is_empty():
		return tag
	var id: String = _equip_id(row)
	if _EQUIPMENT.has(id):
		if META.custom_equipment_copy(row):
			return _fallback_tag(row, str(row.get("name", "舰船装备")).left(10))
		return _EQUIPMENT[id][1]
	return _fallback_tag(row, "舰船装备")


static func short_tactic_tag(row: Dictionary) -> String:
	var id: String = _tactic_id(row)
	if _TACTICS.has(id):
		return _TACTICS[id][1]
	if id == "target_ship" and row.get("effect") is Dictionary:
		var effect: Dictionary = row.get("effect", {})
		if effect.has("after_rounds"): return "先升10级再升25级"
		if effect.has("level"): return ("舰船等级+%d" % int(effect.level)).left(10)
		if effect.has("level_range"): return "花能量升5至20级"
		if effect.has("copies"): return "复制指定舰船"
		if effect.has("matching_equips"): return "适配装备×2"
		if effect.has("grant_same_faction"): return "同势力舰船援军"
		if effect.has("match_nearest_faction_level"): return "同步邻舰等级"
	return _fallback_tag(row, "选择友舰" if row.get("target_mode") == "ally_ship" else "即时生效")


## The PNG imports have no mip levels. Generate once on the rendering client,
## leaving the shared source textures and import settings intact.
static func display_texture(source: Texture2D) -> Texture2D:
	if source == null or DisplayServer.get_name() == "headless":
		return source
	if _display_cache.has(source):
		return _display_cache[source]
	var texture: Texture2D = source
	var image: Image = source.get_image()
	if image != null and not image.is_empty() and not image.has_mipmaps():
		if (not image.is_compressed() or image.decompress() == OK) and image.generate_mipmaps() == OK:
			texture = ImageTexture.create_from_image(image)
	_display_cache[source] = texture
	return texture
