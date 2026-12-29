extends RefCounted

## 星舰万象棋 · P3 联机对局纯逻辑（房主权威 + 镜像对手 MVP）。
## [WHY] 单独文件便于无头单测；不注册 class_name / autoload（热更 pck 规则）。

const MAX_SEATS := 6


static func pair_offset(round_no: int) -> int:
	return 1 + ((maxi(1, round_no) - 1) % (MAX_SEATS - 1))


## 房主给真人 seat 选本轮镜像对手：按回合轮转偏移，跳过自己与已淘汰席位。
static func pick_opponent_slot(seat: int, round_no: int, alive: Array) -> int:
	var start := pair_offset(round_no)
	for k in range(MAX_SEATS - 1):
		var off := ((start - 1 + k) % (MAX_SEATS - 1)) + 1
		var s := (seat + off) % MAX_SEATS
		if s != seat and s < alive.size() and bool(alive[s]):
			return s
	return (seat + 1) % MAX_SEATS


## 房主全局席位 → 客户端本地席位（本地 0 = 自己；本地 my_slot = 房主；其余不变）。
static func host_to_local(host_slot: int, my_slot: int) -> int:
	if host_slot == my_slot:
		return 0
	if host_slot == 0:
		return my_slot
	return host_slot


static func local_to_host(local_slot: int, my_slot: int) -> int:
	if local_slot == 0:
		return my_slot
	if local_slot == my_slot:
		return 0
	return local_slot


static func map_host_lives(host_lives: Array, my_slot: int) -> Array:
	var out: Array = []
	for local in MAX_SEATS:
		var h := local_to_host(local, my_slot)
		out.append(int(host_lives[h]) if h < host_lives.size() else 0)
	return out


static func alive_flags(lives: Array) -> Array:
	var out: Array = []
	for i in MAX_SEATS:
		out.append(i < lives.size() and int(lives[i]) > 0)
	return out


## 真人席位在 0..human_count-1（房主 0，其后按 room.members 加入顺序），其余为 AI 空位。
static func human_alive_count(lives: Array, human_count: int) -> int:
	var n := 0
	for i in mini(human_count, lives.size()):
		if int(lives[i]) > 0:
			n += 1
	return n


static func ai_slot_range(human_count: int) -> Array:
	var out: Array = []
	for i in range(maxi(1, mini(human_count, MAX_SEATS)), MAX_SEATS):
		out.append(i)
	return out
