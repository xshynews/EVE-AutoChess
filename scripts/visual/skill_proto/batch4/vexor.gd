extends RefCounted

const Field := preload("../field.gd")
const Drone := preload("../drone.gd")
const LAUNCH := [.08, .205, .33]
const FLIGHT := .169
const FIRE_MS := [
	[710, 773, 860, 987, 1089, 1203, 1346, 1445, 1553, 1647, 1745, 1830, 1898, 2064,
		2198, 2320, 2421, 2528, 2618, 2744, 2859, 2967, 3094, 3201, 3310, 3449, 3519, 3650],
	[826, 900, 1017, 1130, 1274, 1369, 1475, 1624, 1708, 1798, 1987, 2108, 2242, 2347,
		2448, 2589, 2704, 2815, 2893, 3009, 3175, 3274, 3352, 3419, 3557, 3621, 3711],
	[946, 1043, 1160, 1226, 1301, 1406, 1507, 1577, 1671, 1769, 1866, 1945, 2023, 2150,
		2282, 2382, 2486, 2565, 2661, 2779, 2920, 3049, 3135, 3245, 3375, 3488, 3580, 3676, 3742, 3805],
]
const WING := preload("vexor.gdshader")
const TEAL := Color("3effcd")
const LIME := Color("ceff74")
var drones: Array[Drone] = []
var quarry: Array[Vector3] = []
var bay: Vector3


func arrange(f: Field) -> void:
	f.ship(&"vexor", Vector3(-5.92, 0, 0), 2.7, Vector3.RIGHT, true)
	bay = f.hardpoint(Vector3(.62, .55, .27))
	f.ship(&"ferox", Vector3(4.69, 0, -2.65), 1.93, Vector3.LEFT)
	f.ship(&"drake", Vector3(6.48, -.16, .08), 2.22, Vector3.LEFT)
	f.ship(&"rifter", Vector3(4.84, -.06, 2.69), 1.73, Vector3.LEFT)
	# Draw without replacement, using a local seed for reproducible frame captures.
	var rng := RandomNumberGenerator.new()
	rng.seed = 491
	var choices := f.enemies.duplicate()
	for i in 3:
		quarry.append(choices.pop_at(rng.randi_range(0, choices.size() - 1)))
		var unit := Drone.new("garmur", 1.46, Color("a3eab6"), TEAL)
		unit.route(func(t: float) -> Vector3: return _path(i,t-LAUNCH[i]), LAUNCH[i], LAUNCH[i]+4.26)
		f.fleet.add_child(unit)
		drones.append(unit)
	f.frame_camera(Vector3(0, -.13, .26), 15.61, -8, 37)


func _orbit(age: float, i: int) -> Vector3:
	var clock := age-.89
	var a := -PI*.5+clock*(3.14+.218*i)+.16*sin(clock*3.7+i)
	var side := -1. if i == 0 else 1.
	return quarry[i]+Vector3(-3.11+.92*cos(a), .86+.46*sin(1.36*a+.9*i), side*.91*sin(a))


func _path(i: int, age: float) -> Vector3:
	if age < .89:
		var fan := Vector3(3.2, .59+1.17*i, 2.85*(1.-i))
		return Drone.transfer(bay,bay+fan,_orbit.bind(i),.89,.89,maxf(0.,age/.89))
	if age > 3.61:
		var approach := Vector3(2.8, 1.7-.74*i, 2.11*(1.-i))
		return Drone.transfer(bay,bay+approach,_orbit.bind(i),3.61,-.65,maxf(0.,(4.26-age)/.65))
	return _orbit(age,i)


func draw(f: Field, t: float) -> void:
	if f.live: quarry.assign(f.enemies)
	f.flash(bay, TEAL, f.window(t, 0., .19, .54, 1.04), 2.3)
	for i in 3:
		var unit := drones[i]
		unit.fly(f,t,.29)
		if not unit.visible:
			continue
		var live := f.window(t-LAUNCH[i],0.,.2,3.92,4.26)
		f.layer(WING, f.ground(unit.position), f.HORIZONTAL, Vector3(.85,.45,1), .24*live)
		for j: int in FIRE_MS[i].size():
			var fire: float = FIRE_MS[i][j]*.001
			var u := (t-fire)/FLIGHT
			if u < 0.:
				break
			if u > 2.2:
				continue
			var key := i*32+j
			var target := quarry[i]+Vector3(-.38,.145,0)+f.radial(key)*.149
			if u < 1.:
				var side := 1.-2.*(j%2)
				var a := unit.port(unit.pose_at(fire),side)
				var b := a.lerp(target,u)
				f.flare(unit.port(unit.transform,side),.51,LIME,1.85*exp(-u*6.))
				f.segment(a.lerp(target,maxf(0.,u-.4)),b,.083,TEAL,2.14)
				f.flare(b,.34,LIME,1.46,.08)
			else:
				f.flare(target,.93,TEAL,1.83*exp((1.-u)*3.7))
				f.burst(target,(u-1.)*.86,LIME,10,.89,key,Vector3.UP*.29)
