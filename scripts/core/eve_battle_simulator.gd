extends RefCounted
class_name EveBattleSimulator

## EVE 自走棋 —— 战斗模拟器
##
## 把 combat_core（数学）+ destiny_motion（物理）串成一场完整战斗。
## 固定步长推进，可脱离渲染层运行（便于无头回归测试）。
##
## 变更清单（初版）：
##   - 固定 30Hz 步进
##   - 按职责保持战线，分配可达目标，保留已建立的锁定
##   - 锁定流程（锁定时间由扫描分辨率与信号半径决定）
##   - 开火判定（武器射程、吨位差与规避）
##   - 电容管理（激光炮耗电，干涸后停修理）
##   - 战斗日志输出（供 HUD 消费）

signal battle_reset
signal skill_event(event: Dictionary)
const CombatSkills := preload("res://scripts/core/eve_combat_skills.gd")
var skills := CombatSkills.new(self)

signal unit_destroyed(ship: EveShip)
signal shot_fired(attacker: EveShip, target: EveShip, hit: bool, quality: int, damage: float)
signal attack_resolved(event: Dictionary)
signal missile_launched(event: Dictionary)
signal missile_cancelled(flight_id: int)
signal electronic_state_changed(snapshot: Dictionary)
signal electronic_attempted(event: Dictionary)
signal battle_finished(winner_team: int)

const TICK_RATE := 30.0
const FIXED_STEP := 1.0 / TICK_RATE
## ★ 2026-10-10（审查 2#5）：战斗语义 id + `_extra` 键名常量（见 `EveCombatIds`）。
const CIDS := preload("res://scripts/core/eve_combat_ids.gd")
# Visible homing salvos: snapshot application/rolls at launch; apply to current
# HP on arrival. Dead sources do not recall rounds; dead targets cancel rounds.
var _pending_missiles: Array[Dictionary] = []
var _fortress_state: Array = []
var _fortress_idle_since := 0
var _next_flight_id := 0
# Campaign/versus clocks still own the deadline. A long clock must not delay cleanup.
const MAX_TICKS := 30 * 180
# More simultaneous weapons now reach the line. Leave room for one full
# skill wave before the late ramp. Scale oversized guns against lighter targets.
const DAMAGE_SCALE := .64
const BASIC_DPS_FRACTION := .085
const CLASH_SECONDS := 21.0
const CLEANUP_SECONDS := 41.0
const SUDDEN_DEATH_MAX_MULT := 5.0
const OVERTIME_RAMP := 0.4
const SUDDEN_DEATH_HARD_CAP := 20.0
const HARD_STOP_MULT := 3.0
# 星舰万象棋加时赛：固定 15 秒，模拟速度从 1.5× 逐渐加速到 3×，治疗 -75%。
const OVERTIME_SECONDS := 15.0
const OVERTIME_HEAL_MULT := 0.25
const OVERTIME_SPEED_START := 1.5
const OVERTIME_SPEED_END := 3.0


func time_limit_seconds() -> float:
	return float(max_ticks) / TICK_RATE

## 本场的 tick 上限。由 `set_time_limit()` 按节点时限设置；
## 不设时回落到 MAX_TICKS（180 秒），保证旧的调试脚本行为不变。
var max_ticks: int = MAX_TICKS


## 设置本场战斗时限（秒）。由 EveBattleScene 在开打前按节点表调用。
##
## 最短保留十秒供第一波技能结算。
func set_time_limit(seconds: float) -> void:
	max_ticks = maxi(int(10.0 * TICK_RATE), int(seconds * TICK_RATE))


## 新手模式关闭硬判，保留加速收尾。
var no_timeout: bool = false
## 星舰万象棋加时：开启后所有治疗 ×0.25；由战斗场景在正赛归零时打开。
var overtime_mode: bool = false


func set_no_timeout(on: bool) -> void:
	no_timeout = on


func set_overtime(on: bool) -> void:
	overtime_mode = on
	var heal := OVERTIME_HEAL_MULT if on else 1.0
	for ship in ships:
		ship.healing_scale = heal


func healing_multiplier() -> float:
	return OVERTIME_HEAL_MULT if overtime_mode else 1.0


## 加时打满仍未分胜负：按王范规则判平局（双方各扣 3 点由结算层处理）。
func force_draw() -> void:
	if finished:
		return
	_finish(-1)


## 设置敌方思考等级（0~3）。由难度档决定，开打前调用。
func set_ai_level(level: int) -> void:
	ai_level = clampi(level, 0, 3)


func escalation_start() -> float:
	return CLASH_SECONDS


## 武器和技能共用一条曲线。先让第一波技能和后勤完成，再逐步压过持续修理。
func damage_multiplier() -> float:
	var start := escalation_start()
	var end := CLEANUP_SECONDS
	if elapsed <= start:
		return 1.0
	if elapsed < end:
		var t := smoothstep(start, end, elapsed)
		return lerpf(1.0, SUDDEN_DEATH_MAX_MULT, t)
	return minf(SUDDEN_DEATH_MAX_MULT + (elapsed - end) * OVERTIME_RAMP,
			SUDDEN_DEATH_HARD_CAP)


## 战斗日志（HUD 消费）
##
## ★ 2026-10-28（用户：「战斗日志要标注敌方我方的船发生的变化，要做个区分」）：
##   `team` = 这条日志说的是**哪一方的船**（0 我方 / 1 敌方 / -1 不分阵营）。
##   ⛔ 别从文案里反推 —— 两边船名会重名（我方也买茶隼级），只能由写入侧带过来。
class LogEntry:
	var time: float
	var category: StringName   ## fire / damage / break / system / economy
	var text: String
	var team: int
	func _init(p_time: float, p_cat: StringName, p_text: String, p_team: int = -1) -> void:
		time = p_time
		category = p_cat
		text = p_text
		team = p_team

## ★ 2026-10-23：敌方「思考等级」0~3（只影响 team == 1，我方永远按 0 打）。
## 口径见 `EveCampaignTiers.DIFFICULTIES` 的 `ai_level` 注释。
## ⚠️ 它改的是**选目标的打分**，不改任何人的数值 —— 难度来自决策，不来自加成。
var ai_level: int = 0

var ships: Array[EveShip] = []
var elapsed: float = 0.0
var tick: int = 0
var finished: bool = false
var winner_team: int = -1
var log_entries: Array[LogEntry] = []
var _ship_by_id: Dictionary = {}

## ★★ 2026-10-10（审查 #4）：**战斗随机数由模拟器自持**。
##   ⛔ 旧实现用全局 `randf()` —— 它受全局状态 / `randomize()` 影响，
##   同一个种子打不出同一场战斗（`eve_run_state` 与斗地主都用带种子的 RNG，
##   代码注释里也强调"回归要能复现"，唯独命中判定不能复现）。
##   ⇒ 命中判定一律走 `rng.randf()`；`set_seed()` 注入种子即可**完整复现**。
##   ⚠️ 默认**不**在 `setup()` 里 randomize —— 无头自检需要确定性；
##      正式游玩由主控显式调 `randomize_seed()`（见 `eve_battle_scene` 建局处）。
var rng := RandomNumberGenerator.new()

## 时间累加器（秒）—— ★ 2026-10-10（审查 2#1）：**固定步长必须真固定**。
##   旧 `step(dt)` 把 `dt` 切成块、**把切剩的零头当成一个更短的 tick** 直接喂给物理
##   ⇒ 帧率或 `time_scale` 一变，战斗结果就变，无法复现。
##   现在：时间先进累加器，只按整 `FIXED_STEP` 出 tick，零头留到下一次。
var _accum: float = 0.0

## 单次 `step()` 最多补的 tick 数 —— 防"死亡螺旋"（卡一帧后每帧补几十 tick，
## 越补越卡）。超出部分**丢弃**：宁可战斗慢一点，也不要卡成雪球。
const MAX_TICKS_PER_STEP := 12
const _STEP_EPS := 1e-6
const SC_RETARGET_LOCK_SEC := 0.35
const SC_BASIC_WINDUP_SEC := 0.16


class SCPacing:
	var sc_retarget_timer := 0.0
	var sc_basic_windup := 0.0
	var sc_basic_target_id := -1
	var sc_skill_windup := 0.0
	var last_target_id := -1
	var retarget_count := 0
	var first_attack_at := -1.0
	var first_skill_at := -1.0

	func cancel_basic() -> void:
		sc_basic_windup = 0.0
		sc_basic_target_id = -1

	func cancel_windups() -> void:
		cancel_basic()
		sc_skill_windup = 0.0

	func clear_pending() -> void:
		cancel_windups()
		sc_retarget_timer = 0.0


# Retain battle diagnostics through skills.clear() at the finish. Summons join lazily.
var sc_pacing: Dictionary[int, SCPacing] = {}


func sc_pacing_for(ship: EveShip) -> SCPacing:
	if not ship.has_meta(&"sc_pacing"):
		return null
	var pace: SCPacing = sc_pacing.get(ship.id)
	if pace == null:
		pace = SCPacing.new()
		sc_pacing[ship.id] = pace
	return pace


## 索敌/开火的分频调度（借鉴参考实现：不同系统跑不同频率）
const TARGET_REFRESH_TICKS := 5


func setup(own_ships: Array[EveShip], enemy_ships: Array[EveShip]) -> void:
	skills.clear()
	sc_pacing.clear()
	battle_reset.emit()
	_pending_missiles.clear()
	_fortress_state.clear()
	_fortress_idle_since = 0
	_next_flight_id = 0
	ships.clear()
	_ship_by_id.clear()
	log_entries.clear()
	elapsed = 0.0
	tick = 0
	finished = false
	winner_team = -1
	overtime_mode = false
	_accum = 0.0
	_target_switches = 0
	# ★ 2026-10-27：阵型/集火状态也要重置 —— 复用同一个模拟器重开一局时，
	#   上一场的旗舰与集火目标会**静默地留在身上**（新船 id 恰好撞上就串味）。
	_flagship.clear()
	_focus_target.clear()
	_stations.clear()
	# 时限回到默认（180s），由调用方决定是否用 set_time_limit() 收窄。
	# ⚠️ 必须在这里重置而不是依赖新实例 —— 复用同一个模拟器重开一局时，
	#    上一场的时限会静默地留在身上。
	max_ticks = MAX_TICKS

	for s in own_ships:
		ships.append(s)
	for s in enemy_ships:
		ships.append(s)
	for s in ships:
		_ship_by_id[s.id] = s
		# Spread up to twelve opening volleys over half a cycle. Stride
		# seven visits all thirteen offsets before repeating, without RNG.
		s.weapon_timer = s.weapon_cycle * (0.25 + 0.5 * float((s.id * 7) % 13) / 13.0)
		s.last_fire_at = -999.0
		s.recovery_scale = 1.0
		s.healing_scale = 1.0
		s.target_id = -1
		s.locked = false
		s.lock_elapsed = 0.0
	skills = CombatSkills.new(self)
	skills.reset()

	_log(&"system", "战斗开始：%d v %d" % [own_ships.size(), enemy_ships.size()])


## 注入战斗随机种子 ⇒ 同一 `setup()` + 同种子 + 同调用序列 = **逐 tick 同结果**。
## 用于回归、战斗回放与将来的联机同步（只需同步"种子 + 输入"）。
func set_seed(s: int) -> void:
	rng.seed = s


## 让本场战斗随机（正式游玩的默认路径；无头自检**不要**调它）。
func randomize_seed() -> void:
	rng.randomize()


## 推进一帧（**按真实时间**）：时间进累加器，只出整 tick。
##
## ★ 2026-10-10（审查 2#1）：旧实现 `remaining = dt` 再 `minf(FIXED_STEP, remaining)`
##   —— 零头会变成一个更短的 tick 直接进物理 ⇒ 结果随帧率/时间倍率漂移。
##   现在零头留在 `_accum` 里等下一帧凑够，**每次 tick 的 dt 恒等于 `FIXED_STEP`**。
## ⚠️ 单帧 tick 数有上限（`MAX_TICKS_PER_STEP`），超出**丢弃**积压。
func step(dt: float = FIXED_STEP) -> void:
	if finished or dt <= 0.0:
		return
	_accum += dt
	var n := 0
	while _accum + _STEP_EPS >= FIXED_STEP and not finished:
		_advance_one_tick(FIXED_STEP)
		_accum -= FIXED_STEP
		n += 1
		if n >= MAX_TICKS_PER_STEP:
			_accum = 0.0        # 丢弃积压：防"卡一帧 ⇒ 每帧补几十 tick"的死亡螺旋
			break
	if _accum < 0.0:
		_accum = 0.0


## ★★ 2026-10-27：**渲染插值系数**（0..1）—— 给视觉层用来做插值渲染。
##
## ══════════════════════════════════════════════════════════════════
##  为什么必须有它（用户报的「舰船小幅高频抖动、看不清、发糊」）
## ══════════════════════════════════════════════════════════════════
##  仿真跑 **30 Hz**（`TICK_RATE`），渲染跑 60~240 Hz，而视觉层原来
##  `position = body.position` —— 也就是**直接写上一 tick 的位置**。
##  ⇒ 两次 tick 之间的那几帧，画面**完全静止**，然后一帧跳过去。
##
##  实测（`tools/probe_jitter.tscn`，4v4 巡洋，1 世界单位 ≈ 46.5 px）：
##      · 每 tick 位移 ≈ 54~59 m（**2.5~2.7 px**），峰值 85 m（3.97 px）
##      · 60 fps  → **50% 的渲染帧画面完全没动**，动的那帧跳 3.6~6.8 px
##      · 144 fps → **79% 的帧没动**
##      · 240 fps → **88% 的帧没动**
##      · 仿真自身 0% 速度方向反转（**不是物理在振荡，纯粹是呈现层的跳变**）
##  「静止几帧 + 一次跳几像素」被眼睛读成抖动/发糊，在高刷屏上尤其明显。
##
##  本函数返回的就是那个「当前处在两次 tick 之间的哪个位置」：
##      alpha = 0 → 刚走完一次 tick（应显示 `previous_position` 一侧）
##      alpha = 1 → 下一次 tick 即将发生
##  ⚠️ 调用方（`EveBattleArena.sync_ships`）用它做
##     `previous_position.lerp(position, alpha)`，代价是**画面比仿真晚一个 tick**
##     （33 ms），这是固定步长 + 插值渲染的标准取舍，肉眼无感；换来的是连续运动。
##
##  ⚠️⚠️ 战斗结束后**必须返回 1.0**：那时 `step()` 已不再推进、`_accum` 冻在某个
##     残值上，若继续按它插值，画面会永远停在"离最终位置差一点"的地方 ——
##     表现就是「结算那一刻所有船同时往回缩几像素」。
func interp_alpha() -> float:
	if finished:
		return 1.0
	return clampf(_accum / FIXED_STEP, 0.0, 1.0)


## 明确「跑满这段时间」—— **无单帧上限**，仅供无头验收 / 快进使用。
##
## ⚠️ 与 `step()` 的区别只有上限：`step()` 是"每帧最多补 8 tick 跟住真实时间"，
##    本函数是"把这段时间全部跑完"。⛔ 别接到 UI 的每帧循环上。
func run_seconds(seconds: float) -> void:
	if finished or seconds <= 0.0:
		return
	_accum += seconds
	while _accum + _STEP_EPS >= FIXED_STEP and not finished:
		_advance_one_tick(FIXED_STEP)
		_accum -= FIXED_STEP


func _advance_one_tick(dt: float) -> void:
	elapsed += dt
	tick += 1
	# Advance existing locks before any contact or target refresh can start a new one.
	for id: int in sc_pacing:
		var pace := sc_pacing[id]
		if pace.sc_retarget_timer > 0.0:
			pace.sc_retarget_timer = maxf(0.0, pace.sc_retarget_timer - dt)
	skills.before_tick(dt)

	# --- 1. 索敌（分频：每 5 tick） ---
	if tick == 1:
		_plan_stations()
	if (tick - 1) % TARGET_REFRESH_TICKS == 0:
		_refresh_targets()

	# --- 2. 电容 + 修理 ---
	var recovery := 1.0 - .65 * smoothstep(CLASH_SECONDS, CLEANUP_SECONDS, elapsed)
	var heal_cut := healing_multiplier()
	for ship in ships:
		if not ship.alive:
			continue
		ship.recovery_scale = recovery * (1. + float(ship.skill_memory.get("mods",{}).get("recovery",0.)))
		ship.healing_scale = heal_cut
		_update_capacitor(ship, dt)
		var shield_before := float(ship.hp.get(&"shield", 0.0))
		var armor_before := float(ship.hp.get(&"armor", 0.0))
		EveCombatCore.repair(
			ship.hp, ship.max_hp, ship.passive_shield * ship.recovery_factor(&"shield"),
			ship.active_shield * ship.recovery_factor(&"shield"),
			ship.active_armor * ship.recovery_factor(&"armor"),
			ship.cap_dry or ship.skill_effects.has("stun"), dt
		)
		if heal_cut < 0.9999:
			ship.hp[&"shield"] = shield_before + (float(ship.hp[&"shield"]) - shield_before) * heal_cut
			ship.hp[&"armor"] = armor_before + (float(ship.hp[&"armor"]) - armor_before) * heal_cut

	# 全队自修完成后，再按各层剩余比例分配后勤。先修后射，保持同帧顺序。
	_replenish_own_ships(ships, dt)

	_move_fleet(dt)

	# --- 3b. ★ 2026-10-31 电子战：锁定减伤 + 干扰 ---
	#
	# ⚠️ 必须排在「4. 锁定与开火」**之前**：本帧掷中的干扰要立刻让目标这一帧
	#    就开不了火。放到开火之后，被干扰的船会多打出一轮（玩家看到的是
	#    「明明被干扰了还在开火」）。
	# ⚠️ 也必须排在「3. 运动」之后：减伤跟着**当前**锁定关系走，
	#    而锁定关系在 `_refresh_targets`（第 1 步）里刚更新过。
	_ew_step(dt)
	for ship in ships:
		if ship.alive and not ship.skill_effects.has("stun"):
			_update_lock(ship, dt)
	skills.step()

	# --- 4. 开火 ---
	for ship in ships:
		if not ship.alive:
			continue
		if ship.skill_effects.has("stun"):
			continue
		if ship.locked:
			_try_fire(ship, dt)

	_update_missiles()
	# --- 5. 胜负判定 ---
	_check_outcome()


# ------------------------------------------------------------------ 索敌

## 46 轮：**换目标次数**（tick 级累计）—— 防抖的量化指标。
## 用途：`tools/probe_brake_flip.tscn` 判据④。
## 抖动会表现为这个数字巨大（逐帧换目标 ⇒ 3000 帧 × 5 艘 = 1.5 万量级），
## 加了迟滞后应显著下降（目标稳定在几十~几百）。
var _target_switches := 0

# Public grid helper retained for formation previews and formation probes.
const FORMATION_COL_STEP := 8_000.0
const FORMATION_ROW_STEP := 6_000.0
const FORMATION_COLS := 3
const FOCUS_SWITCH_MARGIN := 0.15

enum Line { FRONT, MID, BACK }
var _stations: Dictionary[int, Vector3] = {}
var _flagship: Dictionary = {}
## team → EveShip：本队集火目标（旗舰「点名」的结果）。
## 缺键 / 值为 null = 本队没点名 ⇒ 退回「各自按 `_score_target` 挑」的老逻辑。
var _focus_target: Dictionary = {}

## 本队旗舰（供 HUD / 探针 / 验收读取）。无 ⇒ null。
func flagship_of(team: int) -> EveShip:
	return _flagship.get(team)

## 本队集火目标（供 HUD / 探针 / 验收读取）。无 ⇒ null。
func focus_target_of(team: int) -> EveShip:
	return _focus_target.get(team)


func _refresh_targets() -> void:
	_refresh_command()
	# Keep an acquired lock. Reserve its firing lane before assigning free guns,
	# so losing one target never causes the entire fleet to reshuffle.
	var assigned := {}
	for ship in ships:
		var cur: EveShip = _ship_by_id.get(ship.target_id)
		if ship.alive and cur and cur.alive and _is_valid_target(cur):
			assigned[cur.id] = int(assigned.get(cur.id, 0)) + 1
	for ship in ships:
		if not ship.alive:
			continue
		# Intercept owns the lock until its pulse expires or the taunter is lost.
		if int(ship.skill_memory.get("taunt_until", 0)) > tick:
			var taunter: EveShip = _ship_by_id.get(ship.skill_memory.get("taunt_id", -1))
			if taunter and taunter.alive and _is_valid_target(taunter):
				continue
		var cur: EveShip = _ship_by_id.get(ship.target_id)
		var pulled: EveShip = skills.priority.get(ship.team)
		if pulled and pulled.alive and _is_valid_target(pulled):
			_set_target(ship, pulled)
			continue
		if cur and cur.alive and _is_valid_target(cur):
			if _in_reach(ship, cur):
				continue
			assigned[cur.id] -= 1
		else:
			cur = null
		var best: EveShip = cur
		var best_score := -INF
		for other in ships:
			if not other.alive or other.team == ship.team or not _is_valid_target(other):
				continue
			# Only abandon a living target for a clean, immediately available shot.
			var dist := ship.body.position.distance_to(other.body.position)
			if cur and other != cur and dist > ship.optimal_range:
				continue
			var score := _score_target(ship, other, dist)
			if other.is_focused:
				score += 2.0
			if other == cur:
				score += 6.0
			# Fireteams of two, then look for another opening. Allow concentrated
			# fire against isolated targets, exposed medics and wounded ships.
			score -= 5.0 * maxi(0, int(assigned.get(other.id, 0)) - 1)
			if score > best_score:
				best_score = score
				best = other
		if best:
			assigned[best.id] = int(assigned.get(best.id, 0)) + 1
			_set_target(ship, best)
		else:
			if ship.has_meta(&"sc_pacing"):
				var pace := sc_pacing_for(ship)
				if ship.target_id != -1:
					pace.last_target_id = ship.target_id
				pace.cancel_windups()
			ship.target_id = -1
			ship.locked = false
			ship.lock_elapsed = 0.0


func _in_reach(ship: EveShip, other: EveShip) -> bool:
	if other == null or other.body == null:
		return false
	var dist := ship.body.position.distance_to(other.body.position)
	if ship.weapon_id == CIDS.W_MISSILE:
		return dist <= ship.optimal_range
	return dist <= ship.optimal_range + ship.falloff


# ------------------------------------------------------------ 指挥层（旗舰 / 集火）

## 唯一换目标的落点 —— 锁状态必须**整组**重置，别在调用点各写一份。
##
## ⚠️ `locked = false` + `lock_elapsed = 0` 是必须的：换了目标还留着 `locked`
##    会让船对着新目标**立刻开火**（旧锁定被"继承"过去），
##    等于集火换目标零成本 —— 那会让集火强到破坏平衡。
## ⚠️ 只在**真的换了**的时候计数与记日志（`_target_switches` 是防抖指标，
##    重复设同一个目标是常态，不能算进去，否则那个数字立刻失去意义）。
func _set_target(ship: EveShip, tgt: EveShip) -> void:
	if tgt == null or ship.target_id == tgt.id:
		return
	if tgt.id != -1 and ship.has_meta(&"sc_pacing"):
		var pace := sc_pacing_for(ship)
		var prev_id := pace.last_target_id if pace.last_target_id != -1 else ship.target_id
		if prev_id != -1 and prev_id != tgt.id:
			pace.cancel_windups()
			pace.sc_retarget_timer = SC_RETARGET_LOCK_SEC
			pace.retarget_count += 1
			ship.weapon_timer = maxf(ship.weapon_timer, SC_RETARGET_LOCK_SEC)
		pace.last_target_id = tgt.id
	ship.lock_total = EveCombatCore.lock_duration(ship._extra.get("scan_res", 400.0),
			_effective_signature(tgt))
	ship.target_id = tgt.id
	ship.locked = false
	ship.lock_elapsed = 0.0
	_target_switches += 1
	_log(&"system", "%s 锁定目标：%s" % [ship.ship_name, tgt.ship_name], ship.team)


## 重算「谁领头 + 集火谁」。与索敌同频。
##
## ⚠️ 必须**先算完两队的指挥、再统一指派目标** —— 否则先处理的那一队
##    会按「对方还没点名」的状态挑目标，两队结果不对称（我方先跑就占便宜）。
##    这个函数只写 `_flagship` / `_focus_target`，⛔ 不碰任何 `target_id`。
func _refresh_command() -> void:
	# ⚠️ 先把上一轮的集火目标存下来再清空 —— 迟滞的**记忆**就在它身上。
	#    直接 `clear()` 会让 `_name_focus` 每次都看到 `cur == null`
	#    ⇒ 每轮重新选、迟滞完全失效（全队跟着抖动换目标）。
	var prev: Dictionary = _focus_target.duplicate()
	_flagship.clear()
	_focus_target.clear()
	for team in _team_ids():
		_flagship[team] = _elect_flagship(team)
	for team in _team_ids():
		var flag: EveShip = _flagship.get(team)
		if flag == null:
			continue
		_focus_target[team] = _name_focus(flag, team, prev.get(team))
	# ★ 2026-10-27：把指挥层结果**镜像到盘面语义字段**（视觉层只读 `EveShip`）。
	#   ⚠️ 必须整场重刷一遍（而不是只给新旗舰/新目标置位）—— 否则旧旗舰
	#      卸任后 `is_flagship` 会永久留在身上，盘面上就有两个"指挥舰"。
	for s in ships:
		s.is_flagship = false
		s.is_focused = false
	for team in _team_ids():
		var flag2: EveShip = _flagship.get(team)
		if flag2 != null:
			flag2.is_flagship = true
		var focus2: EveShip = _focus_target.get(team)
		if focus2 != null:
			focus2.is_focused = true


## 本场出现过的队伍 id（排序后返回，保证指挥层的处理顺序**确定**）。
func _team_ids() -> Array:
	var seen := {}
	for s in ships:
		seen[s.team] = true
	var out := seen.keys()
	out.sort()
	return out


## 旗舰选举：**吨位最高**的活船；吨位并列则取 id 最小（结果确定、可复现）。
##
## ⚠️ 用 `ship_class`（吨位档）而不是 `cost`：两者现在同源，但语义上
##    「谁大谁领头」看的是舰级，cost 是经济字段（将来可能被羁绊改成 0 费）。
func _elect_flagship(team: int) -> EveShip:
	var best: EveShip = null
	for s in ships:
		if not s.alive or s.team != team:
			continue
		if best == null:
			best = s
			continue
		if s.ship_class > best.ship_class:
			best = s
		elif s.ship_class == best.ship_class and s.id < best.id:
			best = s
	return best


## Flagship calls are a preference. A live, reachable call stays put.
func _name_focus(flag: EveShip, team: int, cur: EveShip) -> EveShip:
	var pulled: EveShip = skills.priority.get(team)
	if pulled and pulled.alive and _is_valid_target(pulled):
		return pulled
	if cur and cur.alive and _is_valid_target(cur) and _in_reach(flag, cur):
		return cur
	var best: EveShip
	var best_score := -INF
	for other in ships:
		if not other.alive or other.team == team or not _is_valid_target(other):
			continue
		var score := _score_target(flag, other, flag.body.position.distance_to(other.body.position))
		if other == cur:
			score += 4.0
		if score > best_score:
			best_score = score
			best = other
	return best


## Relative grid in metres for callers previewing a flagship formation.
static func formation_slot(flag: EveShip, basis_z: Vector3, index: int,
		cols: int = FORMATION_COLS) -> Vector3:
	var fwd := basis_z
	fwd.y = 0.0
	if fwd.length_squared() <= 1e-12:
		# 退化兜底：朝敌方半场（我方 base 在 -z 侧，故 +z 是"往前"）
		fwd = Vector3(0.0, 0.0, 1.0 if flag.team == 0 else -1.0)
	fwd = fwd.normalized()
	# 右向量 = forward × UP（右手系，Y 向上）
	var right := fwd.cross(Vector3.UP)
	if right.length_squared() <= 1e-12:
		right = Vector3.RIGHT
	right = right.normalized()

	# 槽位序号 → (col, row)：index 0 = 第一排正中，向两侧铺开
	var col := index % cols
	var row := index / cols
	var half := (cols - 1) * 0.5
	var off_side := (float(col) - half) * FORMATION_COL_STEP
	var off_back := float(row + 1) * FORMATION_ROW_STEP
	return flag.body.position - fwd * off_back + right * off_side


## Scores in km-equivalents. A screen draws fire in its own lane, but can't
## force the opposite wing to turn away from a shot it already has.
func _score_target(ship: EveShip, other: EveShip, dist: float) -> float:
	var score := -dist * .001
	score -= absf(ship.body.position.x - other.body.position.x) * .00065
	if dist <= ship.optimal_range + ship.falloff:
		score += 9.0
	if _line(other) == Line.FRONT:
		score += 11.0
	score += 5.0 * (1.0 - other.total_hp() / maxf(1.0, other.total_max_hp()))
	if ship.team == 1 and ai_level >= 1 and other.is_logistics:
		score += 14.0
	if ship.team == 1 and ai_level >= 3:
		score += 5.0 * clampf(other.weapon_damage / maxf(0.1, other.weapon_cycle) / 100.0, 0., 1.)
	return score


## 目标是否合法（基础筛选，避免极端不合理的追猎）
func _is_valid_target(other: EveShip) -> bool:
	return not other.skill_effects.has("untargetable")


func _lost_target(ship: EveShip) -> void:
	ship.locked = false
	if ship.has_meta(&"sc_pacing"):
		# Keep the old id until the next targeting pass can compare its replacement.
		sc_pacing_for(ship).cancel_windups()
	else:
		ship.target_id = -1


func _update_lock(ship: EveShip, dt: float) -> void:
	if ship.locked:
		return
	var target: EveShip = _ship_by_id.get(ship.target_id)
	if target == null or not target.alive:
		_lost_target(ship)
		return
	ship.lock_elapsed += dt * (1.0 + smoothstep(CLASH_SECONDS, CLEANUP_SECONDS, elapsed))
	if ship.lock_elapsed >= ship.lock_total:
		ship.locked = true


# ------------------------------------------------------------------ 电子战

## ★★ 2026-10-31（用户定案）：电子战 = **锁定减伤 + 干扰**，每 tick 重算。
##
##   ① 减伤（写 `outgoing_mult`）：电子船**正锁定的那一艘**输出 ×(1 − reduce)。
##      多艘电子船锁同一个目标 ⇒ 取**最强**（`minf`），不是连乘 ——
##      6 艘叠乘会把目标削到 0 输出，那是秒杀，不是用户要的「减伤」。
##   ② 干扰（写 `jam_disabled`）：每 `JAM_CYCLE` 秒独立掷一次 `jam_chance`，
##      命中 ⇒ 目标 `JAM_DURATION` 秒不能开火。**概率按船独立掷**，
##      所以多艘电子船压同一目标时等效概率近似相加 —— 用户说的「可叠加」。
##
## ⚠️ 为什么干扰不是「每发都掷」：护卫开火间隔 0.6 秒，6 艘电子船每发各掷
##    5~10% ⇒ 目标每秒被掷十几次，几乎永久哑火。5 秒一个周期 ≈ EVE 里
##    一架 ECM 的锁定周期，也是「玩家能看懂发生了什么」的最短尺度。
##
## ⚠️ `outgoing_mult` 每帧从 1.0 重算，⛔ 不要累乘 —— 锁定关系每 5 tick 就可能换
##    （换目标 / 目标被打死），累乘会让旧目标的减伤永远消不掉。
func _ew_step(dt: float) -> void:
	var attempts: Array[Dictionary] = []
	# ① 复位到「没有电子战影响」
	for ship in ships:
		ship.outgoing_mult = 1.0

	# ② 逐艘电子船：给它的锁定目标挂减伤，并掷干扰
	for ship in ships:
		if not ship.alive or not ship.is_ew or ship.skill_effects.has("stun"):
			continue
		var tgt: EveShip = _ship_by_id.get(ship.target_id)
		if tgt == null or not tgt.alive:
			# 目标没了就补半个周期，避免换到新目标时立刻掷一次（白送一次判定）
			ship.jam_timer = maxf(ship.jam_timer, EveShip.JAM_CYCLE * 0.5)
			continue
		if not _is_valid_target(tgt) or CombatSkills.blocks_debuff(tgt, "ew"):
			continue
		if ship.ew_lock_reduce > 0.0:
			tgt.outgoing_mult = minf(tgt.outgoing_mult, 1.0 - ship.ew_lock_reduce)
		if ship.jam_chance > 0.0:
			ship.jam_timer -= dt
			if ship.jam_timer <= 0.0:
				ship.jam_timer += EveShip.JAM_CYCLE
				var success := rng.randf() < ship.jam_chance
				var was_free := tgt.jam_disabled <= 0.0
				if success:
					# ⚠️ 只在「从没被干扰」时记一条：连续干扰每 5 秒一次，
					#    每次都记会把 120 行的日志挤满，反而盖掉真正要紧的战报。
					#    判据必须在赋值**之前**读。
					tgt.jam_disabled = maxf(tgt.jam_disabled, EveShip.JAM_DURATION)
					if was_free:
						_log(&"system", "%s 干扰 %s · %.0f 秒无法开火"
								% [ship.ship_name, tgt.ship_name, EveShip.JAM_DURATION],
								tgt.team)
				# Reuse the real roll. Presentation never draws from the battle RNG.
				attempts.append({"source_id": ship.id, "target_id": tgt.id,
					"success": success, "refreshed": success and not was_free, "time": elapsed,
					"visual_seed": (ship.id * 73856093) ^ (tgt.id * 19349663) ^ (tick * 83492791)})

	# ③ 递减禁火倒计时（放最后：本帧刚命中的那艘也从**下一帧**开始扣）
	for ship in ships:
		if ship.jam_disabled > 0.0:
			ship.jam_disabled = maxf(0.0, ship.jam_disabled - dt)
	electronic_state_changed.emit(electronic_snapshot())
	for event in attempts:
		event.make_read_only()
		electronic_attempted.emit(event)


## Read-only current relationships and remaining jam state. Includes every
## source; the renderer merges target layers using the same strongest-wins rule.
func electronic_snapshot() -> Dictionary:
	var relations: Array[Dictionary] = []
	var jams: Array[Dictionary] = []
	for ship in ships:
		if not ship.alive: continue
		if ship.jam_disabled > 0.0:
			jams.append({"target_id": ship.id, "remaining": ship.jam_disabled})
		if ship.skill_effects.has("stun"):
			jams.append({"target_id":ship.id, "remaining":ship.skill_effects.stun.until-elapsed})
			continue
		if not ship.is_ew or ship.ew_lock_reduce <= 0.0: continue
		var target: EveShip = _ship_by_id.get(ship.target_id)
		if target != null and target.alive and target.outgoing_mult < 1.0:
			relations.append({"source_id": ship.id, "target_id": target.id,
				"strength": ship.ew_lock_reduce})
	for relation in relations: relation.make_read_only()
	for jam in jams: jam.make_read_only()
	relations.make_read_only()
	jams.make_read_only()
	var snapshot := {"time": elapsed, "relations": relations, "jams": jams}
	snapshot.make_read_only()
	return snapshot


# ------------------------------------------------------------------ 开火

func _try_fire(ship: EveShip, dt: float) -> void:
	var target: EveShip = _ship_by_id.get(ship.target_id)
	if target == null or not target.alive:
		_lost_target(ship)
		return

	# 电容不足无法开火
	if ship.cap_max > 0.0 and ship.cap_dry:
		return

	var pace := sc_pacing_for(ship)
	if (ship.skill_disabled() or ship.skill_memory.has("drone_only") or ship.skill_effects.has("disarm")
			or not _is_valid_target(target) or (pace and not ship.alive)):
		if pace: pace.cancel_basic()
		return

	# Ready weapons wait at zero for range. No phantom shots, stacks, or banked volleys.
	# The last volleys also accelerate, so low-damage support duels finish
	# without waiting several seconds between turns.
	var tempo := 1.0 if ship.has_meta(&"sc_v21") else 1.0 + .65 * smoothstep(CLASH_SECONDS, CLEANUP_SECONDS, elapsed)
	ship.weapon_timer = maxf(0.0, ship.weapon_timer - dt * tempo)
	# A full capacitor takes priority. Resume any unfinished basic after launch.
	if pace and (pace.sc_retarget_timer > _STEP_EPS or pace.sc_skill_windup > _STEP_EPS):
		return
	var releasing := pace != null and pace.sc_basic_target_id != -1
	if releasing:
		pace.sc_basic_windup = maxf(0.0, pace.sc_basic_windup - dt)
		if pace.sc_basic_windup > _STEP_EPS:
			return
		var pending_id := pace.sc_basic_target_id
		pace.cancel_basic()
		if pending_id != target.id:
			return
	if ship.weapon_timer <= _STEP_EPS and _in_reach(ship, target):
		if ship.weapon_id == CIDS.W_LASER and skills.is_blink_displacing(ship):
			return
		var effective_cycle := maxf(0.1, ship.weapon_cycle / skills.attack_speed(ship))
		if pace and not releasing:
			pace.sc_basic_windup = minf(SC_BASIC_WINDUP_SEC, maxf(0.06, effective_cycle * 0.25))
			pace.sc_basic_target_id = target.id
			return
		ship.weapon_timer = effective_cycle
		_fire_once(ship, target)


func _fire_once(ship: EveShip, target: EveShip) -> void:
	var pace := sc_pacing_for(ship)
	if pace and pace.first_attack_at < 0.0:
		pace.first_attack_at = elapsed
	ship.last_fire_at = elapsed
	if skills.on_attack(ship): return
	if ship.has_meta(&"sc_v21"):
		var scale := damage_multiplier() * ship.outgoing_mult * target.incoming_mult
		if ship.weapon_id == CIDS.W_MISSILE:
			_launch_missile(ship, target, ship.body.position.distance_to(target.body.position), scale, true, EveCombatCore.HitQuality.HIT, 0.)
		else:
			_resolve_hit(ship, target, EveCombatCore.HitQuality.HIT, scale, ship.weapon_profile, 0., 0., 0, 0, true)
		return
	var motion := EveCombatCore.relative_motion(
		ship.body.position, ship.body.velocity,
		target.body.position, target.body.velocity
	)
	var distance: float = motion["distance"]
	var angular: float = motion["angular"]

	var multiplier := 0.0
	var hit := false
	var quality := EveCombatCore.HitQuality.MISS

	# ★ 2026-10-10（审查 2#5）：判据走 `ship.weapon_id`（稳定 id），
	#   不再拿 `_extra` 里的中文比 —— 拼错一个字不会报错，只会静默变成炮塔逻辑。
	if ship.weapon_id == CIDS.W_MISSILE:
		# 导弹必中，但伤害受爆炸半径/速度与目标信号/速度衰减
		var dmg_factor := EveCombatCore.missile_application(
			float(ship._extra.get(CIDS.X_EXPLOSION_RADIUS, 50.0)),
			float(ship._extra.get(CIDS.X_EXPLOSION_VELOCITY, 3000.0)),
			1.0,
			_effective_signature(target),
			target.body.velocity.length()
		)
		multiplier = dmg_factor
		hit = dmg_factor > 0.01
		quality = EveCombatCore.HitQuality.HIT
	else:
		# 炮塔：射程 x 追踪
		# 2026-10-27：把吨位差与目标阵型传进去（用户定案的命中率矩阵）
		var gap := ship.cost - target.cost
		var tgt_orbit := target.stance == EveCombatCore.Stance.ORBIT
		var app := EveCombatCore.turret_chance_to_hit(
			ship.optimal_range, ship.falloff, ship.tracking,
			ship.signature_resolution, _effective_signature(target),
			distance, angular, gap, tgt_orbit
		)
		var roll := rng.randf()
		var result := EveCombatCore.turret_hit_quality(float(app["chance"]), roll)
		hit = result["hit"]
		quality = result["quality"]
		multiplier = float(result["multiplier"])

	if not hit and ship.weapon_id != CIDS.W_MISSILE:
		_publish_attack(ship, target, false, EveCombatCore.HitQuality.MISS, 0.0)
		shot_fired.emit(ship, target, false, EveCombatCore.HitQuality.MISS, 0.0)
		return

	# Apply the size penalty to base damage, preserving crits, attack speed and escalation.
	var budget := target.total_max_hp() * BASIC_DPS_FRACTION * ship.attack_interval
	var volley := ship.weapon_damage
	if budget > 0.0 and volley > budget:
		# Diminishing application against light targets, while higher-star guns still benefit.
		volley = budget + (volley - budget) * .18
	# Ranging volleys lead into full broadside strength during the first wave.
	var opening := lerpf(.7, 1., smoothstep(0., 5., elapsed))
	var raw_damage := volley * multiplier * opening * damage_multiplier()
	# ★ 2026-10-31 电子战：**输出侧**倍率。被电子船锁定的船打人不疼。
	#   ⚠️ 放在受击侧 `incoming_mult` 之前：两者是不同来源的独立乘数
	#      （电子战削「谁打的」，壁垒改「谁挨的」），顺序不影响结果，
	#      但读代码的人要能分清 —— ⛔ 别合并成一个字段。
	raw_damage *= ship.outgoing_mult
	# ★ 2026-10-31（玩家反馈：「2 个小护卫能 6 秒干掉满血战列」）：
	#   **吨位压制** —— 小口径打大吨位的伤害折扣。命中率不动（护卫打谁都是 100%，
	#   这是对的），削的是「打进装甲之后还剩多少」。说明与取值口径见
	#   `EveCombatCore.CLASS_PENETRATION` 的顶注。
	#   ⚠️ 位置在 `incoming_mult` 之前：两者一个按「谁打的」、一个按「谁挨的」，
	#     顺序不影响结果，但分成两行写是为了让下一处改动找得到落点。
	raw_damage *= EveCombatCore.class_penetration(ship.cost, target.cost)
	# ★ 2026-11-01：装甲墙（炼狱 BOSS）—— 按玩家舰队的同势力专注度，倍率 0.15~1.0 **连续**。
	#   与抗性分开乘：抗性按伤害类型逐层算，装甲墙是整船的机制折扣。
	#   ⚠️ 2026-10-24 起这里曾是 0.1 的二元开关，已被用户否掉（没有中间态）。
	raw_damage *= target.incoming_mult
	# ★ 2026-10-29（用户定案）：**每发独立掷一次穿盾**。
	#   掷中 ⇒ 这一发跳过护盾直接落装甲（甲抗战列因此能"硬啃"）。
	#   ⚠️ 只有护盾还在时才掷 —— 盾已经破了，掷不掷结果一样，
	#      白白消耗随机数会让同一颗种子下的战报跟以前对不上。
	var pierced := 0.0
	if hit and ship.shield_pierce > 0.0 and float(target.hp.get(&"shield", 0.0)) > 0.0:
		if rng.randf() < ship.shield_pierce:
			pierced = 1.0
	if ship.cap_max > 0.0:
		ship.cap = maxf(0.0, ship.cap - ship.cap_use * 0.35)
	if ship.weapon_id == CIDS.W_MISSILE:
		_launch_missile(ship, target, distance, raw_damage, hit, quality, pierced)
		return
	_resolve_hit(ship, target, quality, raw_damage, ship.weapon_profile, ship.armor_pierce, pierced)


func _launch_missile(ship: EveShip, target: EveShip, distance: float, raw_damage: float, hit: bool, quality: int, pierced: float) -> void:
	_next_flight_id += 1
	var duration := EveCombatCore.missile_flight_duration(distance)
	var flight := {"id": _next_flight_id, "source": ship, "target": target,
		"arrive": elapsed + duration, "damage": raw_damage, "hit": hit,
		"quality": quality, "pierced": pierced, "profile": ship.weapon_profile.duplicate(),
		"armor_pierce": ship.armor_pierce}
	_pending_missiles.append(flight)
	missile_launched.emit({"flight_id": _next_flight_id, "source_id": ship.id,
		"target_id": target.id, "from": ship.body.position, "to": target.body.position,
		"duration": duration, "tier": ship.cost, "star": ship.star,
		"logistics": ship.is_logistics, "hit": hit,"pierced":pierced>0.5,
		"visual_seed": tick * 7919 + ship.id * 179 + _next_flight_id})


func _update_missiles() -> void:
	# Stable launch order determines same-tick impacts; presentation uses no RNG.
	var remaining: Array[Dictionary] = []
	for flight in _pending_missiles:
		var target: EveShip = flight.target
		if not target.alive:
			missile_cancelled.emit(int(flight.id))
			continue
		if elapsed + _STEP_EPS < float(flight.arrive):
			remaining.append(flight)
			continue
		var source: EveShip = flight.source
		if not bool(flight.hit):
			_publish_attack(source, target, false, EveCombatCore.HitQuality.MISS, 0.0,
				{}, false, int(flight.id))
			shot_fired.emit(source, target, false, EveCombatCore.HitQuality.MISS, 0.0)
			continue
		_resolve_hit(source, target, int(flight.quality), float(flight.damage),
			flight.profile, float(flight.armor_pierce), float(flight.pierced), int(flight.id), 0, true)
	_pending_missiles = remaining


func _resolve_hit(ship: EveShip, target: EveShip, quality: int, raw_damage: float,
		profile: PackedFloat32Array, armor_pierce: float, pierced: float, flight_id: int = 0,
		skill_serial: int = 0, volley := false, damage_origin: StringName = &"secondary",
		skill_key: StringName = &"") -> float:
	if not target.alive or target.total_hp() <= 0.0 or not _is_valid_target(target):
		if flight_id: missile_cancelled.emit(flight_id)
		return 0.
	var channels := {}
	if ship.has_meta(&"sc_v21"):
		if target.skill_memory.has("redirect_id") and not target.skill_memory.has("_devour_direct"):
			var protector: EveShip = _ship_by_id.get(target.skill_memory.redirect_id)
			if protector == null or not protector.alive:
				target.skill_memory.erase("redirect_id")
			elif _is_valid_target(protector) and not protector.skill_memory.has("redirect_id"):
				raw_damage *= protector.incoming_mult / maxf(.0001, target.incoming_mult)
				target = protector
		if volley:
			if skills.basic_pierces_shield(ship): pierced = 1.
			channels = skills.basic_channels(ship, target)
			raw_damage *= channels.reference
			if channels.critical: quality = EveCombatCore.HitQuality.WRECKING
	else:
		raw_damage *= DAMAGE_SCALE
	raw_damage = skills.modify_damage(ship, target, raw_damage, quality, skill_serial == 0)
	var result := skills.apply_damage(target, raw_damage, profile, armor_pierce, pierced, ship, channels)
	if skill_serial != 0 and ship.has_meta(&"sc_v21"):
		CombatSkills.Gear.resolve_execute(ship, target, result, damage_origin)
	var applied := float(result["applied"])
	# ★ 2026-10-30：把「这一发穿了盾没有」记在被击中的船上，供播报条用
	#   （`shot_fired` 的信号签名保持不变 —— 改签名会牵动敌方/联机两条链路）。
	target.last_hit_pierced = pierced > 0.5

	ship.damage_dealt += applied
	target.damage_taken += applied

	# MatchSkills may consume a lethal hit with a revive inside on_damage.
	if target.has_meta(&"sc_pacing") and target.total_hp() <= 0.0:
		sc_pacing_for(target).clear_pending()
	skills.on_damage(ship, target, applied, skill_serial == 0)
	_publish_attack(ship, target, true, quality, applied, result, pierced > 0.5, flight_id,
		skill_serial, damage_origin, skill_key)
	if skill_serial == 0:
		shot_fired.emit(ship, target, true, quality, applied)
	_log(&"fire", "%s → %s  %s  %.0f 伤害" % [
		ship.ship_name, target.ship_name, _quality_text(quality), applied
	], target.team)

	# 破层事件
	for layer in result["breaks"]:
		_log(&"break", "%s 的%s被击穿" % [target.ship_name, _layer_text(layer)], target.team)

	if target.alive and target.total_hp() <= 0.0:
		target.alive = false
		ship.kills += 1
		_log(&"damage", "%s 击毁 %s" % [ship.ship_name,target.ship_name], ship.team)
		_log(&"damage", "%s 已被摧毁" % target.ship_name, target.team)
		unit_destroyed.emit(target)
	return applied


## Snapshot the resolved result for weapon, receiver, HUD and audio consumers.
func _publish_attack(source: EveShip, target: EveShip, hit: bool, quality: int,
		damage: float, result: Dictionary = {}, pierced: bool = false, flight_id: int = 0,
		skill_serial: int = 0, damage_origin: StringName = &"secondary", skill_key: StringName = &"") -> void:
	# Presentation snapshots never consume the simulator RNG or resolve damage.
	var layers: Dictionary = result.get("applied_by_layer", {})
	var contact: StringName = &"shield" if target.hp.shield > 0.0 else &"armor"
	for layer in EveCombatCore.PIERCING_ORDER if pierced else EveCombatCore.LAYERS:
		if float(layers.get(layer, 0.0)) > 0.0:
			contact = layer
			break
	attack_resolved.emit({
		"flight_id": flight_id, "skill_serial": skill_serial,
		"damage_origin": &"basic" if skill_serial == 0 else damage_origin, "skill_key": skill_key,
		"source_id": source.id, "target_id": target.id,
		"source_team":source.team,"target_name":target.ship_name,
		"weapon": source.weapon_id, "tier": source.cost, "star": source.star,
		"logistics": source.is_logistics, "from": source.body.position,
		"to": target.body.position, "hit": hit, "quality": quality, "damage": damage,
		# HUDs need an explicit kill marker. Piercing can break armor while shield remains.
		"lethal": hit and target.total_hp() <= 0.0,
		"layer": contact, "pierced": pierced, "layers": layers.duplicate(),
		"breaks": (result.get("breaks", []) as Array).duplicate(),
		"time": elapsed, "visual_seed": tick * 7919 + source.id * 179 + target.id,
	})


func _effective_signature(target: EveShip) -> float:
	var sig := float(target._extra.get(CIDS.X_SIGNATURE, 40.0))
	return maxf(1.0, sig)


# ------------------------------------------------------------------ 运动

func _line(ship: EveShip) -> Line:
	if ship.is_logistics_unit() or ship.is_ew:
		return Line.BACK
	if ship.role_id == CIDS.R_DEFENSE or ship.range_cells == 1:
		return Line.FRONT
	return Line.MID


## Capture deployment on tick one: some consumers place ships after setup().
## Automatically stratifies each fleet into distinct Front / Mid / Back Z-echelons strictly by
## active hull tonnages on the field (1c Frigate -> 2c Destroyer -> 3c Cruiser -> 4c Battlecruiser -> 5c Battleship),
## anchoring the lightest active tonnage near the engagement line so full-cell gaps separate every tonnage row.
func _plan_stations() -> void:
	if ships.is_empty():
		return
	var tier_set := {}
	for s in ships:
		tier_set[clampi(s.range_cells, 1, 5)] = true
	var active_tiers: Array[int] = []
	for t_key in tier_set.keys():
		active_tiers.append(int(t_key))
	active_tiers.sort()

	var min_tier: int = active_tiers[0]
	var n_tiers: int = active_tiers.size()
	var base_front: float = 2000.0 + 150.0 * float(min_tier - 1)
	var row_gap: float = 0.0
	if n_tiers == 2:
		row_gap = 8600.0
	elif n_tiers == 3:
		row_gap = 7500.0
	elif n_tiers >= 4:
		row_gap = 4700.0

	var tier_rank := {}
	for idx in n_tiers:
		tier_rank[active_tiers[idx]] = idx

	var depths := {}
	var ranks := {}
	for s in ships:
		var tier := clampi(s.range_cells, 1, 5)
		var depth := base_front
		var band := 0
		if n_tiers == 1:
			match _line(s):
				Line.FRONT:
					depth = base_front + 1200.0
					band = 0
				Line.MID:
					depth = base_front + 8200.0
					band = 1
				Line.BACK:
					depth = base_front + 10600.0
					band = 2
		else:
			var echelon := int(tier_rank[tier])
			depth = base_front + float(echelon) * row_gap
			if s.is_logistics_unit() or s.is_ew:
				depth += 2600.0 if tier == 1 else 450.0
			elif s.role_id == CIDS.R_DEFENSE:
				depth -= 250.0
			else:
				depth += 250.0
			band = echelon * 2 + (1 if (tier == 1 and (s.is_logistics_unit() or s.is_ew)) else 0)
		depths[s.id] = depth
		var rank: Array = ranks.get_or_add(Vector2i(s.team, band), [])
		rank.append(s)

	for rank: Array in ranks.values():
		rank.sort_custom(func(a: EveShip, b: EveShip):
			if a.body.position.x == b.body.position.x:
				return a.id < b.id
			return a.body.position.x < b.body.position.x)
		var last_x := -INF
		var drift := 0.
		for s: EveShip in rank:
			var x := maxf(s.body.position.x, last_x + 5200.)
			drift += x - s.body.position.x
			last_x = x
			var depth := float(depths[s.id])
			_stations[s.id] = Vector3(x, 0., depth * (1 - 2*s.team))
		for s: EveShip in rank:
			_stations[s.id].x -= drift / rank.size()


func _firing_position(s: EveShip, target: EveShip) -> Vector3:
	var slot := _stations[s.id]
	if not target or not target.alive:
		return s.body.position
	var enemy := target.body.position
	var reach := s.optimal_range * .94
	# Fast attack frigates take a flank and commit to a short dive.
	if s.stance == EveCombatCore.Stance.ORBIT and _line(s) == Line.FRONT:
		var side := -1.0 if slot.x < enemy.x else 1.0
		slot.x = enemy.x + side * 3300.
		slot.z = enemy.z + (1 - 2*s.team) * 1800.
	# Stay close enough for the actual ability during its windup and channel.
	reach = minf(reach, skills.approach_range(s))
	# Project the station to the edge of the firing circle. Long guns hold
	# their lanes. Short guns can cross mid-board to finish a stranded target.
	# Once cleanup starts, hold ground already won instead of retreating
	# to the original slot and pulling short-range opponents across the board.
	var commit := smoothstep(CLASH_SECONDS, CLASH_SECONDS + 5., elapsed)
	slot = slot.lerp(s.body.position, commit)
	return enemy + (slot - enemy).limit_length(reach)


func _move_fleet(dt: float) -> void:
	var orders: Dictionary[int, Vector3] = {}
	var holding: Dictionary[int, bool] = {}
	for s in ships:
		if not s.alive or skills.motion(s, dt):
			continue
		var target: EveShip = _ship_by_id.get(s.target_id)
		if _enemy_in_fire_position(s, target):
			# Once the current target is in range, hold this spot and fight; don't keep
			# sliding to the old station edge while shots are already available.
			orders[s.id] = s.body.position
			holding[s.id] = true
		else:
			orders[s.id] = _firing_position(s, target)
	# Steer around ships blocking the straight route instead of ramming through.
	for id: int in orders.keys():
		if holding.has(id):
			continue
		var s: EveShip = _ship_by_id.get(id)
		if s != null:
			orders[id] = _avoid_blocking_ships(s, orders[id])
	# Keep skill displacements authoritative. Separate neighbouring stations
	# using the same snapshot on both sides, including exact spawn overlaps.
	# A ship that is already holding and firing is never pushed backwards.
	for i in ships.size():
		var a := ships[i]
		if not a.alive:
			continue
		for j in range(i + 1, ships.size()):
			var b := ships[j]
			if not b.alive:
				continue
			var diff := a.body.position - b.body.position
			var gap := 2400. + 300. * (a.cost + b.cost)
			if diff.length_squared() >= gap * gap:
				continue
			var dir := diff.normalized() if diff.length_squared() > 1. else Vector3.RIGHT
			# A forward-moving ship deployed behind a longer-range echelon must slide past it.
			# Pure radial avoidance strands both on the wrong side of the line.
			if a.team == b.team and absf(_stations[a.id].z - _stations[b.id].z) > 1000.:
				var order := (_stations[a.id] - _stations[b.id]).normalized()
				if dir.dot(order) < 0.:
					dir = Vector3.LEFT if diff.x < 0. else Vector3.RIGHT
			var push := dir * (gap - diff.length()) * 1.6
			if orders.has(a.id) and not holding.has(a.id):
				orders[a.id] += push
			if orders.has(b.id) and not holding.has(b.id):
				orders[b.id] -= push
	var entry := 1. - smoothstep(1.0, 2.5, elapsed)
	var finish := smoothstep(escalation_start(), CLEANUP_SECONDS, elapsed)
	for s in ships:
		if orders.has(s.id):
			var boost := 1.35 + entry * (0.5 + .72 * s.cost) + finish * 1.5
			boost *= 1. - float(s.skill_effects.get("move_slow",{}).get("value",0.))
			EveDestinyMotion.fly_to_station(s.body, orders[s.id], boost, dt)
	for s in ships:
		if not s.alive:
			continue
		var target: EveShip = _ship_by_id.get(s.target_id)
		if target and target.alive:
			var dir := target.body.position - s.body.position
			dir.y = 0.
			s.body.aim_dir = dir.normalized()


## True when the ship's current target (or any enemy if untargeted) is inside
## effective engagement reach. Prevents holding still while pinned on an out-of-range target.
func _enemy_in_fire_position(s: EveShip, target: EveShip = null) -> bool:
	var reach := minf(s.optimal_range * .94, skills.approach_range(s))
	if reach <= 0.0:
		return false
	if target != null and target.alive and target.body != null:
		return s.body.position.distance_squared_to(target.body.position) <= reach * reach
	for other in ships:
		if other == null or not other.alive or other.team == s.team or other.body == null:
			continue
		if s.body.position.distance_squared_to(other.body.position) <= reach * reach:
			return true
	return false


## Offset a movement destination sideways when another ship stands in the
## straight corridor ahead, so the mover curves around it.
func _avoid_blocking_ships(s: EveShip, destination: Vector3) -> Vector3:
	var from := s.body.position
	var delta := destination - from
	delta.y = 0.
	var total := delta.length()
	if total < 400.0:
		return destination
	var fwd := delta / total
	var right := Vector3(-fwd.z, 0., fwd.x)
	var best_along := INF
	var shift := 0.0
	for other in ships:
		if other == s or other == null or not other.alive or other.body == null:
			continue
		var rel := other.body.position - from
		rel.y = 0.
		var along := rel.dot(fwd)
		if along < 0.0 or along > total + 800.0 or along >= best_along:
			continue
		var lateral := rel.dot(right)
		var clearance := maxf(1500.0, s.body.radius + other.body.radius + 1100.0)
		if absf(lateral) >= clearance:
			continue
		var side := signf(lateral)
		if absf(side) < 0.01:
			side = 1.0 if ((s.id + other.id) & 1) == 0 else -1.0
		best_along = along
		shift = clampf(lateral + side * clearance, -clearance * 2.5, clearance * 2.5)
	if absf(shift) <= 0.01:
		return destination
	return from + delta + right * shift



# ------------------------------------------------------------------ 电容

func _update_capacitor(ship: EveShip, dt: float) -> void:
	if ship.has_meta(&"sc_v21"): return
	# 开火时会额外耗电（已在开火时扣），这里跑回充与干涸状态机
	var result := EveCombatCore.update_capacitor(
		ship.cap, ship.cap_max, ship.cap_regen,
		ship.cap_use * 0.5, ship.cap_dry, dt
	)
	ship.cap = float(result["cap"])
	var was_dry := ship.cap_dry
	ship.cap_dry = bool(result["cap_dry"])
	if ship.cap_dry != was_dry:
		if ship.cap_dry:
			_log(&"system", "%s 电容干涸，主动修理停止" % ship.ship_name, ship.team)
		else:
			_log(&"system", "%s 电容已恢复" % ship.ship_name, ship.team)


# ------------------------------------------------------------------ ★ 后勤

## 每个后勤周期分别为盾、甲选择最多一个目标。只使用模拟时间。
func _replenish_own_ships(ships_arr: Array, dt: float) -> void:
	# 只收集「能当后勤的活船」，先做完一轮再动手 —— 免得遍历中改状态。
	var medics: Array = []
	for s in ships_arr:
		if s.alive and s.is_logistics_unit() and not s.skill_disabled():
			medics.append(s)
	if medics.is_empty():
		return
	for m in medics:
		m.logistics_timer -= dt
		if m.logistics_timer > 0.0:
			continue
		# 倒计时到点：**先重置再找目标**（找不到目标也不该把计时器留成负数，
		# 否则下一帧立刻再触发一次，节流形同虚设）。
		m.logistics_timer = m.logistics_cycle
		var t := _pick_repair_target(m, ships_arr)
		# ⚠️ 显式标注 float：`m` 来自无类型 Array ⇒ 它的方法返回 Variant，
		#    `:=` 推断会报 "Cannot infer the type"（踩过）。
		# ⛔ 这里**不能** `continue`：主修那层全队满血时，衍生层那一笔照样该出手
		#    （两支维修器是并行的，不是主修失败就整体作废）。
		if t != null:
			var gained: float = m.repair_ally(t)
			if gained > 0.0:
				_log(&"repair", "%s → %s %s +%d" % [
						m.ship_name, t.ship_name, _layer_text(m.logistics_layer),
						int(roundf(gained))], m.team)
		# ★ 2026-10-28：**紧跟着补一笔另一层**（护盾 ↔ 装甲，量 = 主修 × 3/7）。
		#   · 独立挑目标：那一层里最缺的友军，可以和上面那一笔是同一个人，也可以是别人
		#     —— 用户口径是「一层修盾、一层修甲」两条线并行，不是同一艘修两次。
		var t2 := _pick_repair_target(m, ships_arr, m.logistics_layer_secondary)
		if t2 == null:
			continue
		var gained2: float = m.repair_ally_secondary(t2)
		if gained2 > 0.0:
			_log(&"repair", "%s → %s %s +%d" % [
					m.ship_name, t2.ship_name, _layer_text(m.logistics_layer_secondary),
					int(roundf(gained2))], m.team)


## 选择指定层剩余百分比最低的存活友军，含自己。满血时跳过。
func _pick_repair_target(medic: EveShip, ships_arr: Array,
		layer_override: StringName = &"") -> EveShip:
	var layer: StringName = medic.logistics_layer if layer_override.is_empty() else layer_override
	if layer.is_empty():
		return null
	var best: EveShip = null
	var best_frac := 1.0
	for s in ships_arr:
		# ⛔ 只排除「死的 / 敌方的」，**不再排除自己**（见上方说明）。
		if not s.alive:
			continue
		if s.team != medic.team:
			continue
		var cap := float(s.max_hp.get(layer, 0.0))
		if cap <= 0.0:
			continue
		var frac := clampf(float(s.hp.get(layer, 0.0)) / cap, 0.0, 1.0)
		if frac >= 0.999:
			continue                       # 满血不修（别浪费修理周期）
		if frac < best_frac:
			best_frac = frac
			best = s
	return best


# ------------------------------------------------------------------ 结算

func _alive_counts() -> Vector2i:
	var counts := Vector2i.ZERO
	for s in ships:
		if not s.alive:
			continue
		if s.team == 0:
			counts.x += 1
		else:
			counts.y += 1
	return counts


const POSTHUMOUS_ACTIONS := ["reflect", "detonation", "death", "spread"]


func _resolve_posthumous_batch() -> bool:
	# Late hits can queue return damage after CombatSkills._ongoing has run.
	# Keep the normal contact order and reflection guard without advancing timers.
	var resolved := false
	for entry: Dictionary in skills._pending.duplicate():
		if entry.action not in POSTHUMOUS_ACTIONS or entry.at > elapsed + CombatSkills.EPS:
			continue
		if entry.has("target") and not entry.target.alive:
			continue
		skills._pending.erase(entry)
		skills._resolve_pending_damage(entry)
		resolved = true
	return resolved


func _check_outcome() -> void:
	var counts := _alive_counts()
	# Recount after each wave of deaths, revivals and summons. Defer any
	# longer chain to the next tick instead of clearing it with _finish.
	var batches_left: int = ships.size() + 1
	while counts.x == 0 or counts.y == 0:
		if skills._pending.is_empty() or counts == Vector2i.ZERO: break
		if batches_left == 0: return
		if not _resolve_posthumous_batch(): break
		batches_left -= 1
		counts = _alive_counts()

	var own_alive: int = counts.x
	var enemy_alive: int = counts.y
	if own_alive == 0 or enemy_alive == 0:
		for flight in _pending_missiles:
			if flight.target.alive:
				return # Already-launched rounds can produce a posthumous kill/draw.
	if own_alive == 0 and enemy_alive == 0:
		_finish(-1)
	elif enemy_alive == 0:
		_finish(0)
	elif own_alive == 0:
		_finish(1)
	elif _inert_motherhive_duel():
		_finish_by_hp()
	elif _inert_fortress_duel(own_alive, enemy_alive):
		_finish(-1)
	elif not no_timeout and elapsed + _STEP_EPS >= time_limit_seconds() * HARD_STOP_MULT:
		# ★ 2026-10-01（第二次改）：**取消超时判负**。
		#
		#   用户原话：「自走棋就该在时限内战斗，直到被击毁」
		#             「这个因素必须排除，这不对，非常不符合自走棋直觉」
		#   ⇒ 战斗只以**一方全灭**结束（上面三条分支）。收敛由火力渐增保证。
		#
		#   这里只剩**安全网**：真到了 3 倍时限还分不出（理论上不可能，
		#   那时伤害已经 20 倍），才按剩余血量强制收尾。
		#
		# ⚠️ 判定用 `elapsed`（秒），**不用 tick** —— tick 按帧累加，
		#    帧率一变就和顶条对不上（这正是本次修的那个 bug）。
		#
		# ★ 2026-11-07（新手模式）：`no_timeout` 时这道安全网**整个不生效**
		#   —— 用户口径是「只有战场上分出胜负才会结束」。此时收敛仍由
		#   火力渐增保证（`damage_multiplier` 超时后继续涨到 20 倍封顶），
		#   所以不会出现"永远打不完"。
		_log(&"system", "僵持过久 —— 按剩余战力判定收场")
		_finish_by_hp()


func _finish_by_hp() -> void:
	var own_hp := _total_hp_of_team(0)
	var foe_hp := _total_hp_of_team(1)
	_finish(-1 if own_hp == foe_hp else (0 if own_hp > foe_hp else 1))


## Mirror copies are hives too. Intercept and armor can move, taunt or slow
## enemies, but none of those actions can damage another unarmed hive.
func _inert_motherhive_duel() -> bool:
	if tick != 1: return false
	for ship in ships:
		var m := ship.skill_memory
		if not ship.alive or not ship.has_meta(&"sc_motherhive") or not m.get("drone_only", false): return false
		if ship.skill_cap_max > 0. or not m.get("silenced", false) or not _inert_loadout(ship): return false
		if not m.get("equipment", []).is_empty() or not ship.skill_barriers.is_empty(): return false
		for effect in ship.skill_effects:
			if effect != "move_slow": return false
	if "seats" in skills:
		for seat: Dictionary in skills.get("seats"):
			if not seat.get("supports", []).is_empty(): return false
	return _no_pending_combat()


## Fortress motion is permanently disabled. Wait for both locks and ready
## weapons, then require three unchanged seconds outside both firing ranges.
func _inert_fortress_duel(own_alive: int, enemy_alive: int) -> bool:
	if own_alive != 1 or enemy_alive != 1:
		_fortress_state.clear()
		return false
	var state: Array = []
	for ship in ships:
		if not ship.alive: continue
		if not _stranded_fortress(ship):
			_fortress_state.clear()
			return false
		state.append_array([ship.id, ship.body.position, ship.skill_cap, ship.total_hp(), ship.damage_taken, ship.skill_casts])
	if not _no_pending_combat():
		_fortress_state.clear()
		return false
	if state != _fortress_state:
		_fortress_state = state
		_fortress_idle_since = tick
	return tick - _fortress_idle_since >= 3 * TICK_RATE


func _stranded_fortress(ship: EveShip) -> bool:
	var m := ship.skill_memory
	if ship.ship_key != &"tempest" or not m.has("fortress") or not ship.has_meta(&"sc_v21"): return false
	if not ship.locked or ship.weapon_timer > _STEP_EPS: return false
	var target: EveShip = _ship_by_id.get(ship.target_id)
	if not target or not target.alive or target.team == ship.team or _in_reach(ship, target): return false
	if ship.skill_cap + CombatSkills.EPS >= ship.skill_cap_max: return false
	if m.get("aura_cap", 0.) > 0. or m.get("mods", {}).get("cap_regen", 0.) > 0.: return false
	for effect in ship.skill_effects:
		if effect != "immune": return false
	return _inert_loadout(ship) and not _fortress_has_pending_effects(ship, target)


## Passive defenses and on-hit effects cannot restart a stranded duel.
## Gear.tick can fire beyond weapon range at intervals longer than the idle window.
func _fortress_has_pending_effects(ship: EveShip, target: EveShip) -> bool:
	var m := ship.skill_memory
	for gear: Dictionary in m.get("equipment", []):
		if gear.has("opening_attacks") or gear.has("weakest_shield_ratio") or gear.has("orbital_targets"): return true
		if gear.has("burn_flat") and ship.body.position.distance_to(target.body.position) <= CombatSkills.CELL: return true
		if gear.get("aura_cap_regen", 0.) > 0. or gear.get("level_per_link", 0) > 0: return true
		if gear.has("heal_flat") and ship.total_hp() < ship.total_max_hp(): return true
	# Continuous support healing already resets the unchanged-HP timer.
	if "seats" in skills:
		var seat: Dictionary = skills.get("seats")[ship.team]
		for card: Dictionary in seat.get("supports", []):
			var effect: Dictionary = card.get("effect", {})
			match effect.get("kind", ""):
				"prism":
					if seat.get("amarr_royalty", 0) > 0: return true
				"guardian":
					if effect.get("active", false): return true
				"ascension":
					if m.has("ascend_at") and effect.get("stacks", 0) < effect.get("limit", 0): return true
	return false


func _inert_loadout(ship: EveShip) -> bool:
	var m := ship.skill_memory
	if ship.is_ew or m.has("expires") or m.has("global_ash") or m.has("armor_strips"): return false
	if ship.is_logistics_unit() or ship.passive_shield > 0. or ship.active_shield > 0. or ship.active_armor > 0.: return false
	return not m.get("tender", false) or ship.total_hp() == ship.total_max_hp()


func _no_pending_combat() -> bool:
	if not _pending_missiles.is_empty(): return false
	if not skills.casts.is_empty() or not skills._pending.is_empty() or not skills._burns.is_empty(): return false
	if not skills._fields.is_empty() or not skills._moves.is_empty(): return false
	if "drains" in skills and not skills.get("drains").is_empty(): return false
	return true


func _total_hp_of_team(team: int) -> float:
	var total := 0.0
	for s in ships:
		if s.alive and s.team == team:
			total += s.total_hp()
	return total


## The campaign HUD clock can expire between ticks. Cancel outstanding
## casts and missiles and publish the result exactly once, like a normal win.
func forfeit_timeout() -> void:
	_finish(1)


func _finish(team: int) -> void:
	if finished:
		return
	finished = true
	skills.clear()
	for flight in _pending_missiles:
		missile_cancelled.emit(int(flight.id))
	_pending_missiles.clear()
	winner_team = team
	var text := "平局"
	if team == 0:
		text = "己方胜利"
	elif team == 1:
		text = "己方战败"
	_log(&"system", "战斗结束：%s（用时 %.1fs）" % [text, elapsed])
	battle_finished.emit(team)


# ------------------------------------------------------------------ 工具

## `team`：这条日志说的是哪一方的船（0 我方 / 1 敌方 / -1 不分阵营）。
## 见 `LogEntry.team` 的注释 —— 战斗日志窗靠它做左右阵营区分。
func _log(category: StringName, text: String, team: int = -1) -> void:
	log_entries.append(LogEntry.new(elapsed, category, text, team))
	# 限制日志长度，避免长局内存膨胀
	if log_entries.size() > 2000:
		log_entries = log_entries.slice(log_entries.size() - 1500)


static func _quality_text(q: int) -> String:
	match q:
		EveCombatCore.HitQuality.WRECKING: return "毁灭打击"
		EveCombatCore.HitQuality.SMASHING: return "重创"
		EveCombatCore.HitQuality.PENETRATING: return "穿透"
		EveCombatCore.HitQuality.HIT: return "命中"
		EveCombatCore.HitQuality.LIGHT: return "轻伤"
		EveCombatCore.HitQuality.BARELY: return "擦过"
		_: return "未命中"


static func _layer_text(layer: StringName) -> String:
	match layer:
		&"shield": return "护盾"
		&"armor": return "装甲"
		&"hull": return "结构"
		_: return ""


## 战斗统计（供结算面板）
func statistics() -> Dictionary:
	var total_dealt := 0.0
	for s in ships:
		total_dealt += s.damage_dealt
	return {
		"duration": elapsed,
		"ticks": tick,
		"winner": winner_team,
		"total_damage": total_dealt,
		"log_count": log_entries.size(),
	}
