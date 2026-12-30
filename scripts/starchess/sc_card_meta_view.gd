extends RefCounted

const Design := preload("res://scripts/data/sc_ship_design_table.gd")
const EquipmentTable := preload("res://scripts/data/sc_equip_table.gd")
const SKILL_UPGRADES := ["corax", "burst", "slasher", "maller", "coercer", "harbinger"]

## Presentation copy compiled from ships_52 / equipment v2.1. Keys follow the hull art.
## Each face has two intentional lines. Slot effects and listeners stay independent.
const SHIPS := {
	"condor": {
		"name": "小鹰级", "t2_name": "女妖级", "break_type": "T2",
		"tag": "释放", "effect": "震爆弹使敌舰的要害伤害降低50%，持续5秒。", "t2_tag": "释放", "t2_effect": "震爆弹可多发射一枚",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "震爆弹", "cap": [24, 40], "skill_text": "发射一枚震爆弹，对敌人造成100+50%对盾伤害，并降低敌方舰船50%的要害伤害，效果持续5秒",
		"stages": ["震爆弹造成的伤害提升到150+150%对盾伤害", "第二次发射震爆弹时，多发射一枚", "震爆弹的伤害提升到150+200%对盾伤害，降低敌人100%的要害伤害，持续效果延长到10秒"],
		"captions": [["震爆弹削弱要害伤害", "降低50%，持续5秒"], ["施放震爆弹时", "额外发射1枚"]],
	},
	"kestrel": {
		"name": "茶隼级", "t2_name": "蝎尾怪级", "break_type": "T2",
		"tag": "入场", "effect": "获得1次免费刷新", "t2_tag": "入场", "t2_effect": "获得2次免费刷新",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "导弹攻击", "cap": [24, 40], "skill_text": "释放一轮导弹齐射，造成50+50%的对盾伤害",
		"stages": ["导弹齐射伤害提升至100+100%的对盾伤害", "导弹齐射伤害提升至150+150%对盾伤害", "释放一轮导弹齐射后3秒，再齐射一轮，伤害提升至200+200%对盾伤害"],
		"captions": [["获得1次", "免费商店刷新"], ["获得2次", "免费商店刷新"]],
	},
	"bantam": {
		"name": "矮脚鸡级", "t2_name": "麒麟级", "break_type": "T2",
		"tag": "合流", "effect": "每当打出【加达里】舰船牌时，等级最低其他3艘【加达里】舰船等级+1", "t2_tag": "合流", "t2_effect": "每当打出【加达里】舰船牌时，等级最低的其他3艘【加达里】舰船等级+2",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "护盾恢复", "cap": [24, 40], "skill_text": "每秒为己方单独舰船回复50点护盾值",
		"stages": ["每秒为两格范围内己方舰船提供50点护盾值和30点装甲值", "回复的护盾值提升至100点", "技能效果扩大到周围3格，护盾回复值提升至150点，装甲回复提升至50点"],
		"captions": [["打出加达里舰船时", "另3艘最低级同族舰+1级"], ["打出加达里舰船时", "另3艘最低级同族舰+2级"]],
	},
	"cormorant": {
		"name": "海燕级", "t2_name": "飞燕级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "释放", "t2_effect": "EMP导弹改为发射一枚影响3×3格范围的拦截泡，让敌方舰船在5秒内不可移动，控制时间按海燕级等级提升",
		"res_kw": "入场", "res_effect": "舰船触发2次【入场】效果后，海燕级的电容量上限永久-5且等级+1", "t2_res_effect": "舰船触发2次【入场】效果后，海燕级的电容量上限永久-5且等级+1",
		"skill_name": "舰船瘫痪", "cap": [27, 45], "skill_text": "发射一枚EMP导弹，瘫痪敌方舰船1秒，造成100+100%的对盾伤害",
		"stages": ["EMP导弹伤害提升至100+150%", "第5次攻击必定发射EMP导弹，瘫痪时间延长到2秒，造成的伤害提升至100+200%对盾伤害", "EMP导弹无效时间延长到4秒，造成的伤害提升到200+300%对盾伤害"],
		"captions": [["入场触发2次后+1级", "电容上限永久-5"], ["EMP改为3×3拦截泡", "禁移5秒，随等级延长"]],
	},
	"corax": {
		"name": "渡鸦级", "t2_name": "鹳鸟级", "break_type": "T2",
		"tag": "入场", "effect": "自身及随机2艘其他舰船等级+1", "t2_tag": "入场", "t2_effect": "自身及随机2艘其他舰船等级+2",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "导弹改造", "cap": [27, 45], "skill_text": "导弹攻击加强对甲攻击，造成150对盾攻击+50%对甲攻击，并恢复自身40点护盾值",
		"stages": ["造成的伤害提升至200对盾伤害+100%对甲伤害，恢复护盾值提升至80点", "自身生命值低于50%时，造成的伤害提升至250对盾伤害+150%对甲伤害", "自身生命值低于30%时，造成的伤害提升至300对盾伤害+300%对甲伤害"],
		"captions": [["自身与随机2艘友舰", "等级+1"], ["自身与随机2艘友舰", "等级+2"]],
	},
	"moa": {
		"name": "巨鸟级", "t2_name": "希尔博拉斯级", "break_type": "T2",
		"tag": "入场", "effect": "【加达里】舰船等级+1", "t2_tag": "入场", "t2_effect": "【加达里】舰船等级+2",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "裂解导弹", "cap": [30, 50], "skill_text": "发射一枚裂解导弹，每枚裂解导弹可对敌人造成80%对盾攻击的伤害，且可回收裂解产生的残骸回复距离敌人最近的友军80%对盾攻击的护盾值，持续10秒",
		"stages": ["裂解导弹的伤害提升到120%对盾攻击，对友军护盾值提升到120%对盾伤害", "发射3枚裂解导弹，且对3艘最近的友军舰船生效", "伤害提升到200%对盾攻击，对友军护盾值提升到200%对盾伤害，且对距离敌人最近的5艘友军舰船生效"],
		"captions": [["全体加达里舰船", "等级+1"], ["全体加达里舰船", "等级+2"]],
	},
	"caracal": {
		"name": "狞獾级", "t2_name": "希尔博拉斯级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "入场", "res_effect": "自身及随机2艘其他在场舰船等级+1", "t2_res_effect": "自身及随机2艘其他在场舰船等级+2",
		"skill_name": "疾速导弹", "cap": [30, 50], "skill_text": "发射一枚疾速导弹攻击3格内最远的敌方舰船，造成50+100%的对盾伤害，并恢复自己200+75%对盾伤害的护盾值",
		"stages": ["疾速导弹造成的对盾伤害提升到50+150%", "疾速导弹可对路径上的敌人造成50%的对盾伤害", "每发射3次疾速导弹，下次将同时发射5枚疾速导弹"],
		"captions": [["自身与随机2艘友舰", "等级+1"], ["自身与随机2艘友舰", "等级+2"]],
	},
	"osprey": {
		"name": "鱼鹰级", "t2_name": "皇冠蜥级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "当有舰船释放技能，该舰船获得2级临时等级", "t2_res_effect": "当有舰船释放技能，该舰船获得4级临时等级",
		"skill_name": "谐波阵列", "cap": [30, 50], "skill_text": "激活部署在舰船周身的阵列发出谐波，对敌人造成50+100%的对盾攻击，并瘫痪敌人1秒，护盾临时增加100点，持续4秒",
		"stages": ["护盾临时增加300点", "护盾临时增加400点，瘫痪敌人时间延长到3秒", "护盾临时增加700点，瘫痪敌人时间延长到5秒"],
		"captions": [["舰船释放技能时", "施放者临时等级+2"], ["舰船释放技能时", "施放者临时等级+4"]],
	},
	"drake": {
		"name": "幼龙级", "t2_name": "夜鹰级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "每当你的舰船触发【入场】效果，随机3艘舰船等级+1", "t2_res_effect": "每当你的舰船触发【入场】效果，随机3艘舰船等级+2",
		"skill_name": "定向干扰", "cap": [33, 55], "skill_text": "强化电子干扰阵列，对最近的敌方舰船造成瘫痪效果，持续3秒，瘫痪期间持续每0.2秒受到10+15%对盾伤害",
		"stages": ["伤害提升到20+25%对盾伤害", "可干扰2艘最近的敌方舰船", "可干扰3艘最近的敌方舰船"],
		"captions": [["友舰触发入场时", "随机3艘舰船等级+1"], ["友舰触发入场时", "随机3艘舰船等级+2"]],
	},
	"ferox": {
		"name": "猛鲑级", "t2_name": "兀鹫级", "break_type": "T2",
		"tag": "入场", "effect": "获得一张带【入场】的舰船牌", "t2_tag": "入场", "t2_effect": "从带【入场】的3张舰船牌中选择一张",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "电能流转", "cap": [33, 55], "skill_text": "激发电磁加强型弹药射向三格内最远的敌方舰船，随后电流将在敌方舰船3格最远的敌人之间流转，最多流转4次，每次造成50+50%对盾伤害，若敌方舰船在3秒内被3次电磁弹药攻击到，则瘫痪1秒。若附近无其他敌方舰船，则直接瘫痪1秒。",
		"stages": ["电磁弹药伤害提升至50+80%对盾伤害", "瘫痪时间延长到2秒，结束时对敌人再对敌人造成50+100%对盾伤害", "流转次数提升到8次"],
		"captions": [["获得1张舰船牌", "带有【入场】效果"], ["检索3张入场舰船牌", "选择其中1张"]],
	},
	"burst": {
		"name": "爆发级", "t2_name": "手术刀级", "break_type": "T2",
		"tag": "预备", "effect": "对最近的一艘【米玛塔尔】舰船使用一张【核心】", "t2_tag": "预备", "t2_effect": "对最近的两艘【米玛塔尔】舰船使用一张【起义】",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "远程护盾回冲/支援射击", "cap": [24, 40], "skill_text": "远程护盾回冲：按攻速对己方场上护盾值最低的舰船恢复20+50%对盾伤害的护盾值。\n支援射击：爆发级进行一轮齐射，造成50+150%护盾伤害。",
		"stages": ["恢复护盾值提升至50+75%对盾伤害，伤害提升至75+175%护盾伤害。", "恢复2艘舰船护盾。", "每次技能释放后增加15%射击速度。"],
		"captions": [["为最近的米玛塔尔舰", "使用1张【核心】"], ["为最近2艘米玛塔尔舰", "使用1张【起义】"]],
	},
	"rifter": {
		"name": "裂谷级", "t2_name": "猎狼级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "释放", "t2_effect": "技能伤害会恢复猎狼级30%护盾值。",
		"res_kw": "殉爆", "res_effect": "每当你拥有【殉爆】效果的舰船被击毁，本回合裂谷级的攻击速度+20%。", "t2_res_effect": "每当你拥有【殉爆】效果的舰船被击毁，本回合裂谷级的攻击速度+20%。",
		"skill_name": "胜利突进", "cap": [24, 40], "skill_text": "裂谷级朝2格内总血量最低的敌方突进，对命中敌人造成80+300%对盾伤害。",
		"stages": ["突进对途中碰撞的敌方舰船造成100+200%对盾伤害。", "突进后攻击速度提升30%，持续3秒。", "突击提升至200+500%对盾伤害，击毁敌方后，朝2格内总血量最低的敌方再次突进。"],
		"captions": [["己方殉爆舰阵亡时", "本回合攻速+20%"], ["技能造成伤害时", "回复自身30%护盾"]],
	},
	"slasher": {
		"name": "伐木者级", "t2_name": "利爪级", "break_type": "T2",
		"tag": "殉爆", "effect": "伐木者级等级永久+2", "t2_tag": "殉爆", "t2_effect": "伐木者级等级永久+4",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "微型立体炸弹", "cap": [24, 40], "skill_text": "伐木者级激活微型立体炸弹，对周围1格的敌方造成2次50+50%护盾伤害。",
		"stages": ["技能伤害提升至造成100+100%护盾伤害。", "战斗中首次被击败后复生，并且拥有50%最高护盾、装甲、结构值。", "复生后拥有100%最高护盾、装甲、结构值，对周围1格敌方造成1秒眩晕并造成15%最高护盾、装甲、结构值的伤害。"],
		"captions": [["自身等级", "永久+2"], ["自身等级", "永久+4"]],
	},
	"stabber": {
		"name": "刺客级", "t2_name": "流浪级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "释放", "t2_effect": "每次快速射击后射程+1。",
		"res_kw": "谐波", "res_effect": "对刺客级使用【核心】时，其攻击速度永久+5%。", "t2_res_effect": "对刺客级使用【核心】时，其攻击速度永久+5%。",
		"skill_name": "快速射击", "cap": [30, 50], "skill_text": "刺客级获得1层超载效果，增加自身40%基础攻击速度，持续5秒，若已经达到攻速上限，则增加10+3%对盾伤害，最多叠加3次。",
		"stages": ["基础攻速增益提升至100%。", "每3次攻击触发1次精准射击，对目标造成100+150%攻击力护盾伤害", "攻击必定触发精准射击，并且每10次攻击触发瘫痪射击，额外造成0.5秒瘫痪效果。"],
		"captions": [["对自身使用【核心】", "攻击速度永久+5%"], ["每次快速射击后", "自身射程+1格"]],
	},
	"rupture": {
		"name": "断崖级", "t2_name": "阔刀级", "break_type": "T2",
		"tag": "预备", "effect": "获得一张【核心】，对自己使用一张【核心】。", "t2_tag": "预备", "t2_effect": "获得一张【核心】，对自己使用一张【核心】，对自己使用【核心】获得双倍加成。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "快速维修", "cap": [30, 50], "skill_text": "3秒内持续恢复15%最大总血量。",
		"stages": ["恢复效果提升至20%最大总血量。", "技能持续期间获得15%伤害减免。", "技能发动时立即恢复25%已损失总血量。"],
		"captions": [["获得1张【核心】", "并对自身使用1张"], ["获得并自用【核心】", "自用时加成翻倍"]],
	},
	"cyclone": {
		"name": "飓风级", "t2_name": "月刃级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "殉爆", "res_effect": "每当你拥有【殉爆】效果的舰船牌阵亡时，飓风级的临时等级+10。", "t2_res_effect": "每当你拥有【殉爆】效果的舰船牌阵亡时，飓风级的临时等级+20。",
		"skill_name": "重型导弹齐射", "cap": [33, 55], "skill_text": "0.5秒延迟后，对当前目标敌人造成50+180%护盾伤害。",
		"stages": ["伤害提升至100+220%护盾伤害。", "技能目标增加至3名。", "飓风级阵亡后，以复仇形态完美复生。（复仇形态：受到伤害降低75%，普通攻击改为穿透射击，对首个命中目标造成110+130%护盾伤害，对后续目标造成70%伤害，射程变为无限）"],
		"captions": [["己方殉爆舰阵亡时", "自身临时等级+10"], ["己方殉爆舰阵亡时", "自身临时等级+20"]],
	},
	"talwar": {
		"name": "弯刀级", "t2_name": "天梯级", "break_type": "T2",
		"tag": "殉爆", "effect": "获得一张【核心】", "t2_tag": "殉爆", "t2_effect": "获得2张【核心】，每张使指定舰船等级+1。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "适应性护盾增强", "cap": [27, 45], "skill_text": "启动适应性护盾增强进入防御形态获得25%伤害减免，持续3秒。期间每秒对身前敌人造成50点护盾伤害。",
		"stages": ["伤害减免提升至35%，持续时间延长至8秒。", "护盾形成立场扩大至面前3格，并降低当前正在攻击敌人敌人35%攻击速度。", "开战后立即进入防御立场形态，持续至回合结束。"],
		"captions": [["获得1张", "【核心】"], ["获得2张【核心】", "每张等级+1"]],
	},
	"scythe": {
		"name": "镰刀级", "t2_name": "曲剑级", "break_type": "T2",
		"tag": "预备", "effect": "自身及左右1格的舰船获得【殉爆】：击败者等级临时降低10%（每回合战斗限1次）。", "t2_tag": "施放技能", "t2_effect": "每当使用技能时，自身及随机2艘其他在场舰船临时等级+3。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "逆向虫洞发生器", "cap": [30, 50], "skill_text": "将距离自己最远的1名敌人拉到身边，造成50+100%护盾伤害，并使其成为友军的优先攻击目标。",
		"stages": ["战斗开始时充满电容器。", "技能伤害提升至50+150%护盾伤害。", "减少20点最大电容。"],
		"captions": [["自身与左右邻舰殉爆", "击败者临时降级10%"], ["每次施放技能时", "自身与2艘友舰临时+3级"]],
	},
	"thrasher": {
		"name": "长尾鲛级", "t2_name": "剑齿虎级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "释放", "t2_effect": "瞄准射击对命中的敌方造成1秒瘫痪效果。",
		"res_kw": "殉爆", "res_effect": "每当你拥有的【殉爆】舰船牌阵亡时，本回合长尾鲛级的电容量上限-10。", "t2_res_effect": "每当你拥有的【殉爆】舰船牌阵亡时，本回合长尾鲛级的电容量上限-10。",
		"skill_name": "瞄准射击", "cap": [27, 45], "skill_text": "朝最远的敌方（舰船牌优先）射击。子弹对首名命中敌人造成50+700%护盾伤害。",
		"stages": ["瞄准射击伤害提升至200+800%护盾攻击力。", "瞄准射击在击败敌人后会继续行进但伤害衰减30%，最多衰减60%。", "瞄准射击的伤害不再衰减。"],
		"captions": [["己方殉爆舰阵亡时", "本回合电容上限-10"], ["瞄准射击命中时", "使目标瘫痪1秒"]],
	},
	"tempest": {
		"name": "狂暴级", "t2_name": "恶狼级", "break_type": "T2",
		"tag": "殉爆", "effect": "临时等级+10。", "t2_tag": "殉爆", "t2_effect": "临时等级+20。进入堡垒形态，无法移动，免疫控制，全抗+30%。蓄力3秒后瘫痪全体敌舰2.5秒，造成80+60%装甲伤害。",
		"res_kw": "谐波", "res_effect": "本回合每使用5张【核心牌】，获得1次复生。", "t2_res_effect": "本回合每使用5张【核心牌】，获得1次复生。",
		"skill_name": "突击形态", "cap": [36, 60], "skill_text": "对目标发起7次连续射击，每段造成20+80%护盾伤害。",
		"stages": ["伤害提升至30+120%护盾伤害。", "连续射击持续至目标阵亡。", "若目标被击败，将立即回满电容量，并冲锋至随机敌人处。"],
		"captions": [["自身临时等级+10", "每用5张核心可复生"], ["自身临时等级+20", "每用5张核心可复生"]],
	},
	"raven": {
		"name": "乌鸦级", "t2_name": "魔像级", "break_type": "T2",
		"tag": "入场", "effect": "全体己方舰船等级+1", "t2_tag": "入场", "t2_effect": "全体己方舰船等级+1",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "爆燃弹幕", "cap": [36, 60], "skill_text": "发射导弹弹幕，引燃周围2格内敌方舰船造成100+50%的对盾伤害，并回复自身100+50%对盾伤害的护盾值，引燃区域会产生持续的灰烬区域，持续到乌鸦级被击败，灰烬区域内敌方舰船每秒受到5%护盾值伤害，乌鸦级则每秒提升10%对盾伤害，同时每秒回复10%护盾值。",
		"stages": ["弹幕伤害提升至100+150%对盾伤害，回复的护盾值提升至100+150对盾伤害，灰烬区域恢复提升至20%对盾伤害+10%护盾值。", "若释放弹幕时存在灰烬区域，下一次技能将再次点燃灰烬区域，对敌方舰船造成100+150%的对盾伤害，并瘫痪敌方舰船1.5秒。", "战斗开始时，将整个战场都变成灰烬区域。"],
		"captions": [["全体己方舰船", "等级+1"], ["全体己方舰船", "等级+1"]],
	},
	"scorpion": {
		"name": "毒蝎级", "t2_name": "寡妇级", "face_listener": true, "break_type": "T2",
		"tag": "释放", "effect": "向目标发射60°电磁喷流。", "t2_tag": "释放", "t2_effect": "向目标发射60°电磁喷流。",
		"res_kw": "谐波", "res_effect": "己方舰船释放技能时，自身获得15点电容与4级临时等级。", "t2_res_effect": "友舰施放技能时，电容+40，临时+8级。",
		"skill_name": "电磁喷流", "cap": [36, 60], "skill_text": "激发舰船电磁阵列，向目标敌方舰船方向发射60°电磁喷流，对直面的敌方舰船造成150+100%对盾伤害，并对喷流方向上其他敌方舰船造成100+50%对盾伤害。",
		"stages": ["电磁喷流造成的伤害提升至150+200%对盾伤害", "电磁喷流若击败敌方舰船，则回复自身70%最大电容量", "电磁喷流造成的伤害提升至350+300%对盾伤害"],
		"captions": [["友舰施放技能时", "电容+15，临时+4级"], ["友舰施放技能时", "电容+40，临时+8级"]],
	},
	"rokh": {
		"name": "鹏鲲级", "t2_name": "鹏鲲级海军型", "break_type": "T2",
		"tag": "接敌", "effect": "等级最高的3艘【加达里】舰船获得自身20%对盾伤害、对甲伤害的护盾值、装甲值。若其中包含鹏鲲级，则效果翻倍到40%。", "t2_tag": "接敌", "t2_effect": "等级最高的6艘【加达里】舰船获得自身20%对盾伤害、对甲伤害的护盾值、装甲值。若其中包含鹏鲲级，则效果翻倍到40%。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "瘫痪弹幕", "cap": [36, 60], "skill_text": "发射5枚EMP导弹，发射向敌方舰船密集区域，瘫痪2格内敌方舰船2秒，并造成150+150%对盾伤害，同时降低敌方舰船70%护盾回复效果，持续5秒。每有一枚EMP导弹命中敌方舰船，则回复10%护盾值，5秒内每秒回复20%对盾伤害的护盾值。",
		"stages": ["EMP导弹造成的伤害提升至150+200%的对盾伤害", "技能释放后的5秒内额外提升自身100攻速", "EMP导弹可发射到全部战场，释放技能后，再获得10%装甲值的外置装甲板"],
		"captions": [["加达里前3舰获盾甲", "伤害20%，本舰入选×2"], ["加达里前6舰获盾甲", "伤害20%，本舰入选×2"]],
	},
	"typhoon": {
		"name": "台风级", "t2_name": "黑豹级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "你的其他舰船牌获得临时等级时，台风级获得一半效果（不超过自身真实等级的1倍）", "t2_res_effect": "你的其他舰船牌获得临时等级时，黑豹级获得全部效果。",
		"skill_name": "雷霆打击", "cap": [36, 60], "skill_text": "对全场敌人造成50+65%护盾伤害",
		"stages": ["伤害提升至50+100%护盾伤害。", "技能释放后进入战场支配模式。\n战场支配：基础攻击速度增加15%。普攻额外造成75+50%护盾伤害，可传导3次，伤害逐次递减25%。传导伤害的40%会转化为自身护盾，上限300点，持续8秒。", "战斗开始时，进入战场支配模式并轰击全场造成100+50%护盾伤害，持续到回合结束。"],
		"captions": [["友舰临时升级共享50%", "上限为自身永久等级"], ["友舰临时升级时", "自身获得全部效果"]],
	},
	"punisher": {
		"name": "惩罚者级", "t2_name": "复仇级", "break_type": "T2",
		"tag": "预备", "effect": "艾玛皇权的等级+2", "t2_tag": "预备", "t2_effect": "艾玛皇权的等级+2，触发2次",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "连续射击", "cap": [24, 40], "skill_text": "朝当前方向连续射击8次，每次射击造成25+15%装甲伤害，通过技能击败敌人后，下1次技能额外增加8次射击。",
		"stages": ["射击伤害提升至40+30%装甲伤害。", "连续射击提升至16发，每次射击减少敌人2点物理防御，持续5秒（可叠加）", "被惩罚者级连续射击命中的敌人将被打上标记，友军攻击标记敌人会提升50%攻击速度。"],
		"captions": [["【艾玛皇权】", "等级+2"], ["【艾玛皇权】等级+2", "连续触发2次"]],
	},
	"inquisitor": {
		"name": "检察官级", "t2_name": "执事级", "break_type": "T2",
		"tag": "预备", "effect": "检察官级的临时等级及艾玛皇权等级额外+3。", "t2_tag": "预备", "t2_effect": "自身临时等级与艾玛皇权等级\n各+3，连续触发2次。",
		"res_kw": "谐波", "res_effect": "召唤单位临时等级+3。", "t2_res_effect": "召唤单位临时等级+6。",
		"skill_name": "侍僧I型无人机", "cap": [24, 40], "skill_text": "检察官级在距离自己最远的敌人附近召唤1个无人机，继承自己100%对甲伤害。\n无人机每次攻击造成30+20%对甲伤害，无人机到达最大数量后，再次施放技能，增加无人机60%攻击速度，持续5秒（不可叠加）。",
		"stages": ["每次召唤2个无人机；攻击伤害提升至30+50%装甲伤害。", "无人机获得200%装甲伤害的额外装甲值；无人机到达上限后，再次施放技能转而恢复无人机的所有生命值。", "无人机上限提升至4。"],
		"captions": [["自身临时等级与", "艾玛皇权等级各+3"], ["自身临时等级与皇权", "各+3，触发2次"]],
	},
	"maelstrom": {
		"name": "死亡漩涡级", "t2_name": "死亡漩涡级舰队型", "break_type": "T2",
		"tag": "入场", "effect": "获得1张【高级核心】", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "【核心】牌提升的等级+1", "t2_res_effect": "【核心】牌提升的等级+2",
		"skill_name": "无序火力覆盖", "cap": [36, 60], "skill_text": "持续引导8秒，每隔0.75秒随机选择1名敌人引爆，命中时造成100+75%护盾伤害，并使其恢复效果降低50%，持续6秒（不可叠加）。",
		"stages": ["伤害提升至100+100%护盾伤害。", "引导结束时还会生成1个额外爆炸对所有敌人造成100+125%护盾伤害。", "持续引导到回合结束，并且每造成5次伤害后生成额外爆炸，对所有敌人造成100+125%护盾伤害。"],
		"captions": [["获得1张【高级核心】", "核心升级额外+1"], ["【核心】提升的等级", "额外+2"]],
	},
	"incursus": {
		"name": "因卡萨斯级", "t2_name": "伊什库尔级", "break_type": "T2",
		"tag": "合流", "effect": "每次有己方舰船合流，该舰船额外提升1级", "t2_tag": "合流", "t2_effect": "每次有己方舰船合流，该舰船额外提升1级",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "极速突击", "cap": [24, 40], "skill_text": "点燃微型跃迁引擎朝着最近的敌方舰船突进2格，对最近的敌方舰船造成100+150%对甲伤害，对路线上的其他敌方舰船造成50+100%对甲伤害。",
		"stages": ["额外获得100+100%对甲伤害的护盾，持续5秒。", "每第3次释放技能，额外对沿线敌方舰船造成瘫痪1秒。", "释放技能后额外获得一次强化攻击，无视衰减，对沿线敌方舰船造成150+150%对甲伤害，并回复自身200+100%对甲伤害的装甲值。"],
		"captions": [["友舰合流时", "该舰额外提升1级"], ["友舰合流时", "该舰额外提升1级"]],
	},
	"tristan": {
		"name": "特里斯坦级", "t2_name": "纳美西斯级", "break_type": "T2",
		"tag": "殉爆", "effect": "发射2架与自身等级相同的无人机", "t2_tag": "殉爆", "t2_effect": "发射2架与自身等级相同的无人机。每次发射无人机，向最近的敌方舰船方向突进3格",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "无人机挂仓", "cap": [24, 40], "skill_text": "发射一架与自身等级相同的无人机，持续存在20秒，每架无人机承担5%特里斯坦受到的伤害。",
		"stages": ["无人机承担的伤害上升到10%。", "每次可发射的无人机上升到2架。", "每次可发射的无人机上升到4架。"],
		"captions": [["发射2架无人机", "等级与自身相同"], ["发射2架同级无人机", "向最近敌舰突进3格"]],
	},
	"navitas": {
		"name": "纳维达斯级", "t2_name": "纳维达斯级海军型", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "每回合首次有舰船【合流】时，获得一张【舰船遴选】策略牌", "t2_res_effect": "每回合首次有舰船【合流】时，获得一张【高级舰船遴选】策略牌",
		"skill_name": "舰艏向敌", "cap": [24, 40], "skill_text": "强化舰艏防御，激活加力燃烧器，急速冲向最近的敌方舰船，对敌方舰船造成50+100%的对甲伤害，并获得100点临时装甲值，持续4秒。",
		"stages": ["造成的伤害提升子100+150%对甲伤害，临时装甲值提升到250点。", "本回合内每次获得的临时装甲值额外再+40点，最多获得5次。", "每次冲击立即获得最多的临时装甲值，不再需要多次冲击，并额外回复自身10装甲值。"],
		"captions": [["每回合首次合流时", "获得【舰船遴选】"], ["每回合首次合流时", "获得【高级舰船遴选】"]],
	},
	"hurricane": {
		"name": "暴风级", "t2_name": "斯雷普尼级", "break_type": "T2",
		"tag": "预备", "effect": "随机对3名不同【米玛塔尔】舰船牌使用1张【核心】。", "t2_tag": "预备", "t2_effect": "随机对6名不同【米玛塔尔】舰船牌使用1张【核心】。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "穿透射击", "cap": [33, 55], "skill_text": "朝最远处的敌人打出一轮齐射，对沿途敌人造成100+100%护盾伤害。",
		"stages": ["伤害提升至100+150%护盾伤害。", "每命中1名敌人护盾伤害提升50%，最多150%", "伤害提升至100+240%护盾伤害。"],
		"captions": [["随机3艘米玛塔尔舰", "各使用1张【核心】"], ["随机6艘米玛塔尔舰", "各使用1张【核心】"]],
	},
	"algos": {
		"name": "阿尔格斯级", "t2_name": "占星级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "每当你使用效应牌时，己方装备最多的1艘【盖伦特】舰船等级+1。", "t2_res_effect": "每当你使用效应牌时，己方装备最多的1艘【盖伦特】舰船等级+2。",
		"skill_name": "后勤型无人机", "cap": [27, 45], "skill_text": "为等级最高的己方舰船派驻一架后勤型无人机，持续10秒，无人机每次可回复己方舰船20+80%阿尔格斯级对甲伤害的装甲值，同时对敌方舰船造成20+80%阿尔格斯级对甲伤害。",
		"stages": ["后勤型无人机的伤害提升至150%对甲伤害，装甲值回复提升至150%对甲伤害。", "可一次发射5架后勤型无人机，对5艘己方舰船生效。", "无人机回复的装甲值提升至50+50%对甲伤害。"],
		"captions": [["使用效应牌后", "装备最多的盖伦特舰+1"], ["使用效应牌后", "装备最多的盖伦特舰+2"]],
	},
	"catalyst": {
		"name": "促进级", "t2_name": "厄里斯级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "每回合首次使用效应牌时，获得一张【临时装甲附甲板】", "t2_res_effect": "每回合首次使用效应牌时，获得一张【高级临时装甲附甲板】",
		"skill_name": "延迟引信", "cap": [27, 45], "skill_text": "向周围一格范围内的发射延迟引信，2秒后引爆并对范围内敌方舰船造成100+100%对甲伤害",
		"stages": ["引信爆炸的伤害提升至150+175%对甲伤害", "每第3次引爆延迟引信，扩大一格爆炸范围。", "引信爆炸的伤害提升到200+200%到甲伤害，并瘫痪敌方舰船2秒。"],
		"captions": [["每回合首用效应牌", "获得临时装甲附甲板"], ["每回合首用效应牌", "获高级临时装甲附甲板"]],
	},
	"apocalypse": {
		"name": "灾难级", "t2_name": "帕拉丁级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "每当【艾玛皇权】等级提升时，【艾玛皇权】等级额外+1。", "t2_res_effect": "每当【艾玛皇权】等级提升时，【艾玛皇权】等级额外+2。每次普攻恢复双倍电容量。",
		"skill_name": "毁灭光束", "cap": [36, 60], "skill_text": "大型激光齐射，对目标造成120+80%对甲伤害。",
		"stages": ["伤害提升至150+100%对甲伤害。", "齐射穿透至目标身后的1格敌人，对其造成100%对甲伤害。", "第四次发动技能时，齐射升格为贯穿全场的毁灭光束，对3格直线上的所有敌人造成150+200%对甲伤害。"],
		"captions": [["艾玛皇权升级时", "皇权等级额外+1"], ["皇权升级时额外+2级", "普攻回复双倍电容"]],
	},
	"omen": {
		"name": "启示级", "t2_name": "狂热级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "每当你使用【艾玛】舰船牌时，【艾玛皇权】等级+3。", "t2_res_effect": "每当你使用【艾玛】舰船牌时，【艾玛皇权】等级+6。",
		"skill_name": "誓约立场", "cap": [30, 50], "skill_text": "超载自身护盾，持续5秒。每秒对1格内敌人造成20+50%对甲伤害并获得15%伤害减免，启示级每次参与击杀获得50点临时装甲值。",
		"stages": ["伤害提升至30+80%对甲伤害，伤害减免提高至30%。", "持续时间延长至8秒。", "突进至敌方人群密集处，额外造成自身15%总生命值的对甲伤害并禁止范围内所有敌人恢复电容值，持续3秒"],
		"captions": [["打出艾玛舰船牌时", "艾玛皇权等级+3"], ["打出艾玛舰船牌时", "艾玛皇权等级+6"]],
	},
	"dragoon": {
		"name": "龙骑兵级", "t2_name": "教皇级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "每当你出售4艘场上舰船后，获得1次临时刷新。", "t2_res_effect": "每当你出售2艘场上舰船后，获得1次临时刷新。",
		"skill_name": "以攻待守", "cap": [27, 45], "skill_text": "对敌人造成150+100%装甲伤害，并将其向敌方舰船密集处击退，撞到敌人时停止。",
		"stages": ["伤害提升至150+150%装甲伤害。", "技能对目标施加5秒印记，期间友军对携带印记的敌人造成的伤害提升40%。", "击退敌人后获得2秒70%伤害减免，并朝着当前目标突击，对范围内敌人造成150%装甲伤害和2秒瘫痪。"],
		"captions": [["每出售4艘在场舰船", "获得1次临时刷新"], ["每出售2艘在场舰船", "获得1次临时刷新"]],
	},
	"executioner": {
		"name": "刽子手级", "t2_name": "十字军级", "break_type": "T2",
		"tag": "入场", "effect": "自身及艾玛皇权等级+3", "t2_tag": "入场", "t2_effect": "自身及【艾玛皇权】等级+6。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "灼热射击", "cap": [24, 40], "skill_text": "对目标射击，造成40+30%对甲伤害，并点燃目标（每秒10%装甲伤害，持续 3 秒）。",
		"stages": ["点燃伤害提升至每秒15%对甲伤害。", "射击对目标附近1格内所有敌人同时施加点燃。", "被点燃的目标被击败时爆炸，对周围敌人造成50%装甲伤害并传播点燃。"],
		"captions": [["自身与艾玛皇权", "等级+3"], ["自身与艾玛皇权", "等级+6"]],
	},
	"armageddon": {
		"name": "末日沙场级", "t2_name": "救世级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "每当你出售2艘场上舰船牌后，【艾玛皇权】等级+1。", "t2_res_effect": "每当你出售场上舰船牌后，【艾玛皇权】等级+1。",
		"skill_name": "掠能无人机", "cap": [36, 60], "skill_text": "释放无人机群攻击目标，造成120+60%对甲伤害，并抽取目标10点电容量。",
		"stages": ["伤害提升至120+80%对甲伤害，抽取量提升至15点电容量。", "无人机群扩散至目标相邻的1名敌人，对扩散目标抽取10点电容量。", "目标电容量被抽至0时引爆电容核心，造成1格范围100%对甲伤害，目标本回合战斗无法启动技能。"],
		"captions": [["每出售2艘在场舰船", "艾玛皇权等级+1"], ["每出售1艘在场舰船", "艾玛皇权等级+1"]],
	},
	"maller": {
		"name": "暴君级", "t2_name": "渎圣级", "break_type": "T2",
		"tag": "预备", "effect": "自身及【艾玛皇权】等级+2。", "t2_tag": "预备", "t2_effect": "自身及【艾玛皇权】等级+2，触发两次。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "炽热射线", "cap": [30, 50], "skill_text": "超载激光炮朝敌人最多的方向施放炽热射线，持续3秒，对路径上的敌人每0.1秒造成5+10%装甲伤害。",
		"stages": ["伤害提升至10+20%装甲伤害。", "炽热射线增加至3道，覆盖3格区域。", "每击败1名敌人会延长2秒炽热射线持续时间，并提升15%伤害。"],
		"captions": [["自身与艾玛皇权", "等级+2"], ["自身与艾玛皇权+2级", "连续触发2次"]],
	},
	"augoror": {
		"name": "奥格诺级", "t2_name": "守卫级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "预备", "res_effect": "每当你的舰船牌触发【预备】效果时，随机3张舰船牌及艾玛皇权等级+1。", "t2_res_effect": "每当你的舰船牌触发【预备】效果时，己方所有舰船牌及艾玛皇权等级+1。",
		"skill_name": "后勤形态", "cap": [30, 50], "skill_text": "奥格诺级改变为后勤形态，立即恢复友军75+100%装甲伤害的装甲值，每秒恢复友军5点电容值，持续8秒。",
		"stages": ["形态改变时生命值恢复提升至100+150%装甲伤害的装甲值，电容值恢复提升至每秒10点。", "形态改变可持续到回合结束；后勤形态下，每秒恢复友军20+20%装甲伤害的护盾值。", "形态改变时立即恢复距离最近2名友军100%电容量。"],
		"captions": [["友舰触发预备时", "随机3舰与皇权+1级"], ["友舰触发预备时", "全体友舰与皇权+1级"]],
	},
	"coercer": {
		"name": "强制者级", "t2_name": "异端级", "break_type": "T2",
		"tag": "预备", "effect": "你穿戴装备最多的1张舰船牌等级+2，且【艾玛皇权】等级+1", "t2_tag": "预备", "t2_effect": "你穿戴装备最多的1张舰船牌等级+2，且【艾玛皇权】等级+1，触发两次。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "荣誉追击", "cap": [27, 45], "skill_text": "对前方目标进行3次打击，分别造成50+65%对盾伤害和2次65%对甲伤害。",
		"stages": ["技能提升至5次打击，还会瘫痪目标敌人1.5秒。", "技能提升至7次打击，对甲伤害提升至100+150%。", "技能变为2目标2格范围。"],
		"captions": [["装备最多的友舰+2级", "艾玛皇权等级+1"], ["装备最多的友舰+2级", "皇权+1级，触发2次"]],
	},
	"abaddon": {
		"name": "地狱天使级", "t2_name": "", "break_type": "REFIT",
		"tag": "入场", "effect": "【艾玛皇权】等级+2，并且随机触发2张舰船牌的【预备】效果。", "t2_tag": "接敌", "t2_effect": "战斗开始时，跃迁至敌方战场的镜像位置。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "帝国打击", "cap": [36, 60], "skill_text": "标记最远端的敌人并向其突击（期间不可选中），对路径上所有敌人造成100+100%对盾伤害，同时消耗标记额外造成目标敌人15%总生命值的装甲伤害。",
		"stages": ["突击提升至100+200%对盾伤害。", "击败敌人时恢复20点电容值。", "技能连续释放两次。"],
		"captions": [["艾玛皇权等级+2", "随机触发2舰预备"], ["战斗开始时", "跃迁至敌方镜像位置"]],
	},
	"harbinger": {
		"name": "先驱者级", "t2_name": "救赎级", "break_type": "T2",
		"tag": "接敌", "effect": "随机触发2名【艾玛】舰船牌的【预备】效果。", "t2_tag": "接敌", "t2_effect": "随机触发4名【艾玛】舰船牌的【预备】效果。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "神圣反击", "cap": [33, 55], "skill_text": "获得免控以及持续6秒30%额外护盾。2秒后先驱者级对附近1格敌人反击，造成30点对盾伤害。",
		"stages": ["提升至50%额外护盾。", "敌人额外受到1.5秒瘫痪效果。", "反击范围增加1格。"],
		"captions": [["随机选2艘艾玛舰船", "触发其【预备】效果"], ["随机选4艘艾玛舰船", "触发其【预备】效果"]],
	},
	"prophecy": {
		"name": "先知级", "t2_name": "永灭级", "break_type": "T2",
		"tag": "接敌", "effect": "获得自身等级×1%的攻击速度。", "t2_tag": "接敌", "t2_effect": "获得自身等级×2%的攻击速度。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "游骑兵战术", "cap": [33, 55], "skill_text": "先知级每次普攻为自己累积1层游骑兵战术，当达到10/20层时，先知级的技能会获得进化。\n10层进化：若周围2格有敌人，则位移至敌人较少处，向目标发出1次精准射击，造成50+100%对甲伤害。\n20层进化：若周围2格有敌人，则位移至敌人较少处，向目标发出1次精准射击，每次造成100+100%对甲伤害。",
		"stages": ["10层进化伤害提升至100+150%对甲伤害。\n20层进化伤害提升至150+200%对甲伤害。", "30层时，获得额外一次进化：每次普攻增加2点对甲伤害，并附带增加10%额外对盾伤害。", "开战时先知级绕场飞行，获得无限攻击距离，30层进化时普攻获得护盾穿透效果。"],
		"captions": [["攻击速度提升", "自身等级×1%"], ["攻击速度提升", "自身等级×2%"]],
	},
	"thorax": {
		"name": "托勒克斯级", "t2_name": "戴默斯级", "break_type": "T2",
		"tag": "接敌", "effect": "对甲伤害永久提升7点，每次使用战场策略牌对甲伤害永久提升7点", "t2_tag": "接敌", "t2_effect": "对甲伤害永久+14。每使用1张战场策略牌，对甲伤害再永久+14。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "疾速炮击", "cap": [30, 50], "skill_text": "对2格范围内最近的敌方舰船进行快速攻击，5秒内持续射击80次，每次造成10+10%对甲伤害，敌方舰船被击毁后，会立刻寻找下一目标。",
		"stages": ["射击伤害提升至15+15%对甲伤害。", "射击次数提升至100次，期间每击毁一艘敌方舰船，延长射击时间2秒。", "射击次数提升至120次，期间每击毁一艘敌方舰船，射击范围提升2格，最多提升4格。"],
		"captions": [["对甲伤害永久+7", "每用1张策略牌再+7"], ["对甲伤害永久+14", "每用1张策略牌再+14"]],
	},
	"vexor": {
		"name": "狂怒者级", "t2_name": "伊什塔级", "break_type": "T2",
		"tag": "入场", "effect": "获得一张【舰船升级】策略牌。", "t2_tag": "入场", "t2_effect": "获得一张【高级舰船升级】策略牌。",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "无人机齐射", "cap": [30, 50], "skill_text": "发射3架无人机，每艘无人机攻击随机敌方舰船，每架无人机每秒造成15+25%对甲伤害，持续3秒。若多架无人机集火同一目标，则伤害衰减至60%。",
		"stages": ["无人机伤害提升至每秒30+50%对甲伤害。", "无人机集火同一目标时，伤害衰减至90%。", "可发射5架无人机，伤害提升至40+60%对甲伤害，每发射一次无人机，无人机造成的伤害提升10%，且集火目标时不再有衰减。"],
		"captions": [["获得1张策略牌", "【舰船升级】"], ["获得1张策略牌", "【高级舰船升级】"]],
	},
	"exequror": {
		"name": "送葬者级", "t2_name": "奥内罗斯级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "敌方舰船对己方舰船装甲造成有效伤害时，送葬者级对自身周围1格的敌方舰船造成10%装甲值的对甲伤害。", "t2_res_effect": "友舰装甲受损时，对周围1格敌舰造成自身装甲值10%的对甲伤害。造成伤害时，额外修复自身装甲，修复量为50+100%对甲伤害。",
		"skill_name": "远程装甲回复装置", "cap": [30, 50], "skill_text": "激活远程装甲回复装置，5秒内每秒回复战场上所剩装甲值最低的三艘己方舰船50+70%对甲伤害的装甲值，回复链路若被敌人碰到，每秒将对敌人造成50+70%对甲伤害。效果可叠加。若敌方舰船离开链路，伤害仍将持续3秒.",
		"stages": ["链路造成的伤害提升到50+100%对甲伤害，对己方舰船装甲值回复提升到50+100%对甲伤害。", "可回复战场上5艘所剩装甲值最低的己方舰船", "回复链路生效期间，可提升被回复装甲值的己方舰船40%攻速，降低被链路影响到敌方舰船40%攻速。"],
		"captions": [["友舰受甲伤时反击", "邻敌受装甲值10%甲伤"], ["反击邻敌，造成伤害时", "修甲量为50+100%甲伤"]],
	},
	"brutix": {
		"name": "布鲁提克斯级", "t2_name": "阿斯塔特级", "break_type": "T2",
		"tag": "预备", "effect": "获得一张【电容管理】策略牌", "t2_tag": "预备", "t2_effect": "获得一张【高级电容管理】策略牌",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "交替射击", "cap": [33, 55], "skill_text": "先集火距离自己最近的敌方舰船，对其造成50+100%对甲伤害，3秒后，对该敌方舰船进行覆盖射击，造成目标1格范围内敌方舰船100+100%对甲伤害。",
		"stages": ["集火射击伤害提升至100+120%对甲伤害，覆盖射击伤害提升至100+150%对甲伤害。", "若敌方舰船在覆盖设计未发射之前移动出覆盖射击范围，则覆盖射击范围将跟随该目标移动，到位后立即发射覆盖射击，造成100+150对甲伤害，并造成1格范围内敌方舰船2秒瘫痪。", "瘫痪时间延长至4秒。"],
		"captions": [["获得1张策略牌", "【电容管理】"], ["获得1张策略牌", "【高级电容管理】"]],
	},
	"myrmidon": {
		"name": "弥尔米顿级", "t2_name": "曙光女神级", "break_type": "T2",
		"tag": "入场", "effect": "自身等级+2并获得1张【舰船遴选】策略牌", "t2_tag": "入场", "t2_effect": "自身等级+4并获得1张【高级舰船遴选】策略牌",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "防护力场", "cap": [33, 55], "skill_text": "张开覆盖周围两格的防护力场，对范围内自身和己方舰船提供【电子战免疫】效果，并获得200点临时装甲值，持续5秒。",
		"stages": ["临时装甲值提升至300点", "在力场持续期间，范围内自身及己方舰船免疫瘫痪。", "电子战免疫及瘫痪免疫范围提升至全体己方舰船。"],
		"captions": [["自身等级+2", "获得【舰船遴选】"], ["自身等级+4", "获得【高级舰船遴选】"]],
	},
	"dominix": {
		"name": "多米尼克斯级", "t2_name": "罪恶级", "break_type": "T2",
		"tag": "突击", "effect": "获得10级临时等级", "t2_tag": "突击", "t2_effect": "获得20级临时等级",
		"res_kw": "", "res_effect": "", "t2_res_effect": "",
		"skill_name": "加强型无人机", "cap": [36, 60], "skill_text": "发射一架加强型无人机，获取与己方最高等级舰船一半的临时等级。自身突入敌方舰船最多的地方，对一格范围内的敌方舰船造成50+70%对甲伤害，并瘫痪敌方舰船1秒。",
		"stages": ["突入造成的伤害提升至50+100%对甲伤害，并获得250点临时装甲值。", "瘫痪敌方舰船的时间延长到2秒。", "加强型无人机可获得多米尼克斯1/3的等级充作临时等级（向下取整，不包括临时等级）"],
		"captions": [["自身获得", "10级临时等级"], ["自身获得", "20级临时等级"]],
	},
	"megathron": {
		"name": "万王宝座级", "t2_name": "克洛诺斯级", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "己方舰船每【合流】3次，随机获得1张【策略牌】。", "t2_res_effect": "己方舰船每【合流】3次，随机获得1张【高级策略牌】。",
		"skill_name": "主炮射击", "cap": [36, 60], "skill_text": "船中央汇集能量，朝着2格内最近的敌人发射主炮，对敌方舰船造成100+150%对甲伤害，并降低敌方舰船70%护盾值、装甲值回复效果。",
		"stages": ["主炮伤害提升至150+150%对甲伤害，并让敌方舰船瘫痪1秒。", "主炮将造成持续伤害，首次受到伤害后，后续每秒造成50+100%对甲伤害，持续3秒。", "主炮伤害提升至200+300%对甲伤害，持续伤害提升至每秒100+100%对甲伤害，持续5秒，瘫痪时间延长至2秒。"],
		"captions": [["友舰每合流3次", "随机获得1张策略牌"], ["友舰每合流3次", "随机获1张高级策略牌"]],
	},
	"hyperion": {
		"name": "亥伯龙神级", "t2_name": "亥伯龙神级海军型", "break_type": "T2",
		"tag": "", "effect": "", "t2_tag": "", "t2_effect": "",
		"res_kw": "谐波", "res_effect": "亥伯龙神级在场时，每隔10秒己方舰船获得持续1秒的电子战、瘫痪免疫。", "t2_res_effect": "亥伯龙神级在场时，每隔10秒己方舰船获得持续3秒的电子战、瘫痪免疫。",
		"skill_name": "战场核心", "cap": [36, 60], "skill_text": "亥伯龙神强化自身，提升自身50+100%对甲伤害，获得100+150%对甲伤害的临时装甲值，持续5秒",
		"stages": ["伤害提升至70+150%对甲伤害，临时装甲值提升至200+200%对甲伤害", "持续时间延长到7秒", "自身伤害提升至300+300%对甲伤害，临时装甲值提升至300+300%对甲伤害，持续10秒"],
		"captions": [["每10秒全体友舰免疫", "电子战与瘫痪1秒"], ["每10秒全体友舰免疫", "电子战与瘫痪3秒"]],
	},
}

const QUALITY := {1: Color("e79b63"), 2: Color("66edff"), 3: Color("ffd371"), 5: Color("ff5366")}

# The core machine reward shares the cloak's ID and art, but has its own text.
const SAGE_GUARD_COPY := {
	"name": "贤者的庇护", "tag": "濒死满血复活",
	"summary": "首次濒死时立即复活并恢复100%生命值。",
	"desc": "唯一效果：首次濒死时立即复活并恢复100%生命值。",
}

# Fitting diamonds denote function independently of item quality. The combat
# table's broad 通用装备 type includes weapons, armor and electronics alike.
const EQUIPMENT := {
	"eq_mxy4l72z9t2q": {"name": "复合装甲板", "quality": 1, "role": "defense", "summary": "可铸造防御装备"},
	"eq_mxy4lzleyzrf": {"name": "外挂式装甲板", "quality": 2, "role": "defense", "summary": "前15秒格挡50%或70%普攻伤害"},
	"eq_mxy4mvwcidw5": {"name": "停滞抑能立场", "quality": 2, "role": "defense", "summary": "受击减敌攻速20%，满5次瘫痪"},
	"eq_mxy4o0yald1d": {"name": "舰队防御指挥模块", "quality": 2, "role": "defense", "summary": "邻舰获100临时护盾，自身翻倍"},
	"eq_mxy4p8nx3wt9": {"name": "反射装甲增强器", "quality": 2, "role": "defense", "summary": "受击30%无视护盾直击目标装甲"},
	"eq_mxy4c4jfxntg": {"name": "聚能晶簇", "quality": 1, "role": "weapon", "summary": "可铸造对盾装备"},
	"eq_mxy4pljejcqm": {"name": "初级立场增幅器", "quality": 1, "role": "defense", "summary": "可铸造防御装备"},
	"eq_mxy4r2ccgnrb": {"name": "损伤控制模块", "quality": 2, "role": "defense", "summary": "生命高于70%时减伤40%"},
	"eq_mxy4rfssn6ja": {"name": "护盾回充增量器", "quality": 2, "role": "defense", "summary": "生命+15%，恢复与护盾+30%"},
	"eq_mxy4rqugyc8c": {"name": "偏导护盾力场", "quality": 2, "role": "defense", "summary": "护盾+100，开战再加等级×10"},
	"eq_mxy4sb3sphym": {"name": "灼烧反应装甲", "quality": 2, "role": "defense", "summary": "每2秒灼烧邻敌，恢复减半"},
	"eq_mxy4sw5ywtwk": {"name": "电容电芯", "quality": 1, "role": "electronics", "summary": "可铸造功能装备"},
	"eq_mxy4ti5su7ri": {"name": "持续灼烧投射器", "quality": 2, "role": "weapon", "summary": "单次盾伤超8%时点燃3秒"},
	"eq_mxy4up8xl89m": {"name": "电容回充器", "quality": 2, "role": "electronics", "summary": "每秒回复5点电容"},
	"eq_mxy4v68w38nl": {"name": "电容脉冲注入器", "quality": 2, "role": "electronics", "summary": "开战电容+15，眩晕高等级敌舰"},
	"eq_mxy4vqtxkge9": {"name": "大型电容电池组", "quality": 2, "role": "electronics", "summary": "受击回电10，累计100回血20%"},
	"eq_mxy4wn9fnanm": {"name": "速射弹膛", "quality": 1, "role": "weapon", "summary": "可铸造对甲装备"},
	"eq_mxy4x5nyvmlp": {"name": "临界反应堆", "quality": 2, "role": "weapon", "summary": "要害率+20%，受击再加1%"},
	"eq_mxy4xt8bpn15": {"name": "回转稳定器", "quality": 2, "role": "weapon", "summary": "攻击速度+50%"},
	"eq_mxy4y4fanzzc": {"name": "脱壳穿甲弹", "quality": 2, "role": "weapon", "summary": "普攻削甲3点，破甲时追加伤害"},
	"eq_mxy50lyox1vs": {"name": "追踪弹头阵列", "quality": 2, "role": "weapon", "summary": "追击低血量双目标，造成55%甲伤"},
	"eq_mxy51kt3opx8": {"name": "聚能透镜", "quality": 1, "role": "weapon", "summary": "可铸造对甲装备"},
	"eq_mxy5263fg6ak": {"name": "护盾穿透聚焦器", "quality": 2, "role": "weapon", "summary": "护盾穿透+15"},
	"eq_mxy52kut5389": {"name": "冷凝停滞光束", "quality": 2, "role": "weapon", "summary": "普攻减速15%，叠满5层增伤"},
	"eq_mxy53095g5ct": {"name": "相位畸变光束", "quality": 2, "role": "weapon", "summary": "盾伤+20%，耗电触发变形"},
	"eq_mxy57z8jf2n8": {"name": "加达里联合旗帜", "quality": 3, "role": "defense", "summary": "40%伤害转为加达里舰队治疗"},
	"eq_mxy56oq6arip": {"name": "标记投射放大器", "quality": 3, "role": "weapon", "summary": "盾伤+35%，标记目标阵亡时爆炸"},
	"eq_mxy567mww65f": {"name": "舰队生命指挥脉冲", "quality": 3, "role": "defense", "summary": "开战同阵营舰船生命+30%"},
	"eq_mxy55bbp34h9": {"name": "共鸣能量投射器", "quality": 3, "role": "weapon", "summary": "盾伤+25%，开战汲取左右舰盾伤"},
	"eq_mxy547u6fgtj": {"name": "聚能脉冲投射器", "quality": 2, "role": "weapon", "summary": "攻速+30%，普攻附加盾伤"},
	"eq_mxy48328ddi2": {"name": "连射弹道系统", "quality": 2, "role": "weapon", "summary": "开战及每8秒快速普攻4次"},
	"eq_mxy4a9b04la1": {"name": "毁伤弹道系统", "quality": 2, "role": "weapon", "summary": "要害率+30%，要害伤害+60%"},
	"eq_mxy4ark7k219": {"name": "能量抑制弹头", "quality": 2, "role": "weapon", "summary": "压制恢复30%，普攻时提升至70%"},
	"eq_mxy46wmk51qg": {"name": "净化聚能系统", "quality": 2, "role": "weapon", "summary": "每2秒盾伤+10并净化自身"},
	"eq_mxy04ary1omk": {"name": "合金战斗部", "quality": 1, "role": "weapon", "summary": "可铸造对甲装备"},
	"eq_mxy4dgp8yqcx": {"name": "集束能量投射器", "quality": 2, "role": "weapon", "summary": "电容上限-10，施法后盾伤+20%"},
	"eq_mxy4edqc54px": {"name": "自适应护盾增强器", "quality": 2, "role": "defense", "summary": "首次受控获300护盾与15秒免控"},
	"eq_mxy4ezil7w1n": {"name": "无人机装甲维修集群", "quality": 2, "role": "defense", "summary": "受伤时为邻舰修复5%生命"},
	"eq_mxy4g1r3ng0w": {"name": "震荡护盾力场", "quality": 2, "role": "defense", "summary": "开战获等级×15护盾，破盾眩晕"},
	"eq_mxy4gj62aqpv": {"name": "战术火控单元", "quality": 1, "role": "weapon", "summary": "可铸造对甲装备"},
	"eq_mxy4hf311q9k": {"name": "近防反应装甲", "quality": 2, "role": "defense", "summary": "每个邻敌提供10装甲与15%甲伤"},
	"eq_mxy4ibc7lj02": {"name": "紧急隐秘行动装置", "quality": 2, "role": "electronics", "summary": "首次濒死时无敌并隐匿1.5秒"},
	"eq_mxy4jeimx00q": {"name": "单舰火控系统", "quality": 2, "role": "weapon", "summary": "无邻近友舰时增伤25%"},
	"eq_mxy4kfe912vg": {"name": "回波脉冲发生器", "quality": 2, "role": "electronics", "summary": "35%概率重施，每7级再加1%"},
	"eq_my40fmpxuy2h": {"name": "目标标记装置", "quality": 2, "role": "electronics", "summary": "要害率+50%，打出盾伤时要害附加50+50%双伤"},
	"eq_mxy5cwpkcil9": {"name": "压制火控系统", "quality": 3, "role": "weapon", "summary": "15%直击装甲，普攻4次眩晕"},
	"eq_mxy5dht11cxk": {"name": "过载临界链路", "quality": 3, "role": "weapon", "summary": "暴击率+50%，盾伤可暴击"},
	"eq_mxy5dygb2edf": {"name": "结构殉爆核心", "quality": 3, "role": "weapon", "summary": "阵亡对邻敌造成25%最大装甲直击甲伤"},
	"eq_mxy5eczab9zh": {"name": "电容传电阵列", "quality": 3, "role": "electronics", "summary": "电容上限-10，邻舰每秒回电4点"},
	"eq_mxy5eod0a5pe": {"name": "循环护盾发生器", "quality": 3, "role": "defense", "summary": "每4秒获得25%生命护盾"},
	"eq_mxy5g0hurxxf": {"name": "锁定脉冲投射器", "quality": 3, "role": "weapon", "summary": "每4秒对最低血量敌舰造成600%盾伤"},
	"eq_mxy5flb8n4pf": {"name": "侵蚀战斗部", "quality": 3, "role": "weapon", "summary": "普攻汲取2%生命，近战翻倍"},
	"eq_mxy5f2yz1jvi": {"name": "能量回路干扰器", "quality": 3, "role": "electronics", "summary": "命中削减20%最大生命"},
	"eq_mxy5gmpeh2cl": {"name": "汲能脉冲器", "quality": 3, "role": "weapon", "summary": "攻速+50%，吸血+30%，开战扣血50%"},
	"eq_mxy5hblkg0oa": {"name": "短程跃迁核心", "quality": 3, "role": "electronics", "summary": "跃迁后重击300%，眩晕1秒"},
	"eq_mxy5h25oqweb": {"name": "舰队协同链路", "quality": 3, "role": "electronics", "summary": "每3秒按链路数量获得临时等级"},
	"eq_mxy5hxn634b9": {"name": "相位切割光束", "quality": 3, "role": "weapon", "summary": "移速+60%，30%伤害无视护盾直击装甲"},
	"eq_mxy5ih0cv7gg": {"name": "先锋增幅模块", "quality": 3, "role": "weapon", "summary": "每级攻速与伤害+1%，上限50%"},
	"eq_mxy5itp6b4u1": {"name": "自修复装甲", "quality": 3, "role": "defense", "summary": "每秒恢复50+4%最大生命"},
	"eq_mxy5mqdy4zuk": {"name": "知识植入体", "quality": 5, "role": "electronics", "summary": "每轮等级+8%或至少3级，电容上限-2"},
	"eq_mxy5n8gj9mhv": {"name": "轨道打击呼叫", "quality": 5, "role": "weapon", "summary": "每2秒随机轰击2个非自身目标"},
	"eq_mxy5o8af3pmo": {"name": "累积聚能阵列", "quality": 5, "role": "weapon", "summary": "盾伤+30，击毁永久盾伤+5"},
	"eq_mxy5oz160gzh": {"name": "虹吸增幅核心", "quality": 5, "role": "weapon", "summary": "盾伤+100，盾伤吸血+60%"},
	"eq_mxy5pph3hb5o": {"name": "掠能改装件", "quality": 5, "role": "weapon", "summary": "甲伤吸血+30%，半血以下翻倍"},
	"eq_mxy5q6q38hir": {"name": "静默 ECM 干扰器", "quality": 5, "role": "electronics", "summary": "压制最高等级双目标回电5秒"},
	"eq_mxy5rdll9pxt": {"name": "全息诱饵投影仪", "quality": 5, "role": "electronics", "summary": "开战召唤承受350%伤害的复制体"},
	"eq_mxy5r1j1bwp5": {"name": "能量捕获模块", "quality": 5, "role": "electronics", "summary": "击毁获1能量，5次解锁转换"},
	"eq_mxy5qnl3vgre": {"name": "过载射速增幅器", "quality": 5, "role": "weapon", "summary": "攻速+30%，每获2电容再加1%"},
	"eq_mxy5rq1ldklg": {"name": "残骸捕捉器", "quality": 5, "role": "defense", "summary": "战后装甲永久+400，胜利翻倍"},
	"eq_mxy5z2v0g2kr": {"name": "电荷屏障", "quality": 5, "role": "defense", "summary": "获100+50%盾伤护盾，替导流器承担伤害"},
	"eq_mxy5zndoqref": {"name": "自律火控核心", "quality": 5, "role": "weapon", "summary": "攻速固定0.4，伤害+60%，免疫减益"},
	"eq_mxy6041zo4i9": {"name": "皇权核心节点", "quality": 5, "role": "electronics", "summary": "参与皇权分配，持续回电与修复"},
	"eq_mxy60gwd8g5z": {"name": "克隆投射器", "quality": 5, "role": "electronics", "summary": "普攻30%概率生成2秒分身"},
	"eq_mxy60shoydmu": {"name": "堡垒装甲核心", "quality": 5, "role": "defense", "summary": "单次受伤上限为最大生命的15%"},
	"eq_mxy636vdc38j": {"name": "聚变增幅核心", "quality": 5, "role": "weapon", "summary": "甲伤+30，击毁永久甲伤+5"},
	"eq_mxy5yi6tb1dy": {"name": "电荷导流器", "quality": 5, "role": "electronics", "summary": "攻速+100%，伤害转移至电荷屏障"},
	"eq_amarr_royal_armor": {"name": "卫戍装甲", "quality": 3, "role": "defense", "summary": "吸血+20%，技能后免控（艾玛专属）"},
	"eq_amarr_royal_gun": {"name": "裁决火控", "quality": 3, "role": "weapon", "summary": "双伤+20%，电容上限-20，技能斩杀残血"},
	"eq_amarr_royal_emblem": {"name": "豁免徽章", "quality": 3, "role": "electronics", "summary": "不参与艾玛皇权等级分配"},
	"eq_amarr_royal_shield": {"name": "合金护盾", "quality": 3, "role": "defense", "summary": "盾甲+20，减伤20%（艾玛专属）"},
	"eq_amarr_royal_moon": {"name": "皇室之力", "quality": 3, "role": "weapon", "summary": "生命上限+15%，两连技能后额外施法"},
}


static func canonical_id(id: String) -> String:
	return "condor" if id == "merlin" else id


static func ship(id: String) -> Dictionary:
	return SHIPS.get(canonical_id(id), {})


static func refitted(data: Dictionary) -> bool:
	return data.get("break_type", "") == "REFIT" and bool(data.get("tech_upgraded", false))


static func upgraded(data: Dictionary) -> bool:
	return bool(data.get("t2", false)) or refitted(data)


static func title(data: Dictionary) -> String:
	var label := str(data.get("t2_name", "")).strip_edges()
	if label.is_empty(): label = str(ship(data.id).get("t2_name", ""))
	return label if bool(data.get("t2", false)) and not label.is_empty() else str(data.name)


static func captions(data: Dictionary) -> Array[String]:
	var rows: Array = ship(data.id).captions[int(upgraded(data))]
	return [rows[0], rows[1]]


static func protocols(data: Dictionary) -> Dictionary:
	var row := ship(data.id)
	var prefix := "t2_" if upgraded(data) else ""
	var tag := str(row.get(prefix + "tag", ""))
	var effect := str(row.get(prefix + "effect", ""))
	var res := str(row.get("res_kw", ""))
	var listener := str(row.get(prefix + "res_effect", ""))
	if refitted(data):
		effect += str(row.effect)
	if upgraded(data) and data.id in SKILL_UPGRADES:
		effect += "\n【技能升级】" + str(Design.get_ship(data.id).upgrade_text)
	# A supplied scenario protocol takes precedence over the catalog slot.
	if data.has("effect") and not upgraded(data):
		tag = str(data.get("trigger", tag))
		effect = str(data.effect).trim_prefix(tag + "：").trim_prefix("【" + tag + "】").strip_edges()
	return {"tag": tag, "effect": effect, "res_kw": res, "listener": listener}


static func equipment_role(item: Dictionary) -> String:
	if item.is_empty():
		return ""
	for field: String in ["role", "slot"]:
		match str(item.get(field, "")).strip_edges().to_lower():
			"weapon", "weapons", "offense", "武器", "输出":
				return "weapon"
			"defense", "defence", "armor", "shield", "防御", "装甲", "护盾":
				return "defense"
			"electronics", "electronic", "utility", "电子", "电子战", "功能":
				return "electronics"
	var id := str(item.get("id", ""))
	if EQUIPMENT.has(id):
		return EQUIPMENT[id].role
	match str(item.get("type", "")):
		"对盾装备", "对甲装备", "武器装备", "weapon":
			return "weapon"
		"防御装备", "defense":
			return "defense"
	return "electronics"


static func is_sage_guard(item: Dictionary) -> bool:
	if bool(item.get("sage_guard", false)) or item.get("name", "") == SAGE_GUARD_COPY.name:
		return true
	return item.get("id", "") == "eq_mxy4ibc7lj02" and item.get("desc", "") in [SAGE_GUARD_COPY.desc, SAGE_GUARD_COPY.summary]


static func custom_equipment_copy(item: Dictionary) -> bool:
	var base := EquipmentTable.find(str(item.get("id", "")))
	if base.is_empty():
		return false
	for field: String in ["name", "desc"]:
		if not str(item.get(field, "")).is_empty() and item[field] != base.get(field, ""):
			return true
	return false


static func equipment(slot: Variant) -> Dictionary:
	var id := str(slot.get("id", "")) if slot is Dictionary else str(slot)
	var entry: Dictionary = EQUIPMENT.get(id, {})
	if not slot is Dictionary:
		return entry
	if entry.is_empty() and not is_sage_guard(slot) and not slot.has("name") and not slot.has("role") and not slot.has("slot"):
		return {}
	# Explicit forged copy takes precedence. Full Tier V descriptions are
	# measured by the dossier, while compact ID-only records use catalog copy.
	var item: Dictionary = slot.duplicate()
	if is_sage_guard(item):
		item.merge(SAGE_GUARD_COPY, true)
	item.name = str(item.get("name", entry.get("name", id)))
	item.quality = int(item.get("quality", entry.get("quality", 1)))
	item.role = equipment_role(item)
	var summary := str(item.get("summary", "")).strip_edges()
	if summary.is_empty() and (item.quality == 5 or custom_equipment_copy(item)):
		summary = str(item.get("desc", "")).strip_edges()
	item.summary = summary if not summary.is_empty() else str(entry.get("summary", item.get("desc", "")))
	return item


static func loadout(data: Dictionary) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for slot in data.get("equips", []):
		var item := equipment(slot)
		if not item.is_empty():
			items.append(item)
		if items.size() == 3:
			break
	return items


# Only unconditional fitting modifiers apply here. Combat events (including
# temporary barriers) belong to the selected ship's live gauges.
static func telemetry(data: Dictionary, mounted: Array) -> Dictionary:
	var lv := maxi(1, int(data.get("level", 1))) + maxi(0, int(data.get("temp_level", 0)))
	var mods := {}
	for item in mounted:
		for k in ["shield_dmg_flat", "armor_dmg_flat", "shield_dmg_pct", "armor_dmg_pct",
				"hp_pct", "shield_flat", "armor_flat", "cap_init", "cap_delta", "atk_speed",
				"move_speed", "damage"]:
			if item.has(k):
				mods[k] = mods.get(k, 0.) + item[k]
		if item.has("fixed_speed"):
			mods.fixed_speed = item.fixed_speed
		if item.has("speed_and_damage_per_level"):
			var gain := minf(item.limit, lv * item.speed_and_damage_per_level)
			mods.damage = mods.get("damage", 0.) + gain
			mods.atk_speed = mods.get("atk_speed", 0.) + gain
		if item.has("above_armor") and data.get("salvage_armor", 0) > item.above_armor:
			mods.hp_pct = mods.get("hp_pct", 0.) + item.bonus_hp

	var atk := 0.
	var shield_base := float(data.get("dmg_shield", data.get("atk", 0.)))
	var armor_base := float(data.get("dmg_armor", data.get("atk_armor", data.get("atk", 0.))))
	var growth := 1. + .05 * (lv - 1)
	if data.has("dmg_shield") and shield_base > 0. and data.get("module_power", 0) > 0:
		growth *= maxf(shield_base + data.module_power, data.get("atk", 0)) / shield_base
	var hull := roundi(float(data.get("hull", 0)) * (1. + .10 * (lv - 1)))
	var shield := float(data.get("shield", 0)) * (1. + .10 * (lv - 1))
	var armor := float(data.get("armor", 0)) * (1. + .10 * (lv - 1))
	for key in ["perm_bonus", "equip_bonus"]:
		var buff: Variant = data.get(key, 0.)
		if buff is Dictionary:
			atk += float(buff.get("atk", 0))
			armor += float(buff.get("armor", 0))
			shield += float(buff.get("shield", 0))
		else:
			atk += float(buff)
	var attacks: Array[float] = []
	for layer in ["shield", "armor"]:
		var flat := float(mods.get(layer + "_dmg_flat", 0.))
		flat += float(data.get("perm_" + layer + "_dmg", 0.)) + float(data.get("temp_" + layer + "_dmg", 0.))
		var percent := 1. + float(mods.get(layer + "_dmg_pct", 0.))
		var base := shield_base if layer == "shield" else armor_base
		attacks.append((base * growth + atk + flat) * percent * (1. + float(mods.get("damage", 0.))))
	var hp := 1. + float(mods.get("hp_pct", 0.))
	shield = shield * hp + float(mods.get("shield_flat", 0.))
	armor = armor * hp + float(mods.get("armor_flat", 0.)) + float(data.get("perm_armor", 0)) + float(data.get("salvage_armor", 0))
	var speed_gain := float(data.get("perm_atk_speed", 0.)) + float(data.get("temp_atk_speed", 0.))
	var cycle := float(data.get("atk_interval", 1.)) / maxf(.1, 1. + speed_gain + float(mods.get("atk_speed", 0.)))
	if mods.has("fixed_speed"):
		cycle = 1. / mods.fixed_speed
	var cap: Array = ship(data.id).get("cap", [0, 0])
	var max_cap := maxi(10, int(cap[1]) + int(data.get("perm_cap_delta", 0)) + int(data.get("temp_cap_delta", 0)) + int(mods.get("cap_delta", 0)))
	if data.id == "scythe" and lv >= 100:
		max_cap = maxi(10, max_cap - 20)
	var initial := mini(max_cap, int(cap[0]) + int(mods.get("cap_init", 0)))
	if data.id == "scythe" and lv >= 10:
		initial = max_cap
	return {"level": lv, "atk": attacks[0], "atk_armor": attacks[1], "shield": roundi(shield),
			"armor": roundi(armor), "hull": hull, "hp": roundi(shield) + roundi(armor) + hull,
			"dps": snappedf((attacks[0] + attacks[1]) / maxf(.05, cycle), .01),
			"cycle": cycle, "speed": float(data.get("speed", 0)) * (1. + float(mods.get("move_speed", 0.))),
			"cap_init": initial, "cap_max": max_cap}
