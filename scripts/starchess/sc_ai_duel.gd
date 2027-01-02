extends RefCounted

## 未与玩家交手的 AI 席位之间的后台对局。
## 不播放战斗，只按双方阵容强度做确定性结算，让 AI 也会互相消耗、淘汰。
const AI := preload("res://scripts/starchess/sc_ai_strategist.gd")


static func power(seat: Dictionary) -> float:
	var units: Array = seat.get("units", [])
	var view: Dictionary = AI._scout(seat)
	var total := 0.0
	for u: Dictionary in units:
		total += float(AI._value(u, view))
	var home: String = AI._home(seat)
	for support: Dictionary in seat.get("supports", []):
		var effect: Dictionary = support.get("effect", {})
		var score: float = AI._draft_score(seat, effect, home)
		if score > -100.0:
			total += maxf(0.0, score) * 0.75
	total += float(seat.get("level", 1)) * 30.0
	return maxf(total, 1.0)


## 返回胜者、败者与胜方存活数；同种子/回合/席位结果可复现。
static func duel(a: Dictionary, b: Dictionary, round_no: int, seed_value: int) -> Dictionary:
	var power_a: float = power(a)
	var power_b: float = power(b)
	var seat_a: int = int(a.get("seat", 0))
	var seat_b: int = int(b.get("seat", 0))
	var lo: int = mini(seat_a, seat_b)
	var hi: int = maxi(seat_a, seat_b)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, round_no, 0x41494455, lo * 131 + hi])
	var roll_a: float = power_a * rng.randf_range(0.88, 1.12)
	var roll_b: float = power_b * rng.randf_range(0.88, 1.12)
	var a_wins: bool = roll_a > roll_b or (is_equal_approx(roll_a, roll_b) and seat_a < seat_b)
	var winner: Dictionary = a if a_wins else b
	var loser: Dictionary = b if a_wins else a
	var winning_roll: float = roll_a if a_wins else roll_b
	var total_roll: float = roll_a + roll_b
	var winner_units: int = maxi(1, mini(6, (winner.get("units", []) as Array).size()))
	var ratio: float = winning_roll / maxf(0.001, total_roll)
	var survivors: int = clampi(roundi(ratio * 4.0), 1, winner_units)
	return {
		"winner_seat": int(winner.get("seat", 0)),
		"loser_seat": int(loser.get("seat", 0)),
		"survivors": survivors,
		"draw": false,
		"power_a": power_a,
		"power_b": power_b,
	}
