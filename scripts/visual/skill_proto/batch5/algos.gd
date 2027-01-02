extends RefCounted

const Field := preload("../field.gd")
const MEND := preload("algos.gdshader")
const Drone := preload("../drone.gd")
const JADE := Color("42ffb2")
const HONEY := Color("ff9b32")
var ally := Vector3(-.38,-.22,1.12)
var hostile := Vector3(6.63,0,-.5)
const WHITE := Color("edf9ff")
const SUPPORT_START := .85
const FIRE_MS := [
	[925, 1230, 1538, 1848, 2116, 2478, 2782, 3067, 3356, 3665, 3989, 4306, 4538, 4670, 4946, 5183,
		5471, 5815, 6129, 6440, 6744, 7050, 7374, 7701, 8004, 8368, 8714, 8967, 9204, 9548, 9870, 10139],
	[1055, 1408, 1698, 1967, 2303, 2653, 2952, 3201, 3522, 3829, 4125, 4423, 4824, 5065, 5325,
		5649, 5963, 6257, 6582, 6916, 7204, 7530, 7867, 8185, 8527, 8843, 9088, 9370, 9702, 10010, 10258],
]
const FLIGHT := .23
var drone := Drone.new("pursuer",2.73,WHITE,JADE)
var intruder: Node3D
var rest: Vector3
var mend := ShaderMaterial.new()
var emitter: Vector3


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(0., .3, 0), 14.65, -11, 30)
	f.ship(&"algos", Vector3(-5.82, 0, -.43), 3.69, Vector3.RIGHT, true)
	emitter = f.hardpoint(Vector3(.29,.88,.22))
	f.ship(&"megathron", ally, 5.54, Vector3(.96,0,-.23))
	mend.shader = MEND
	var flagship := f.fleet.get_child(-1)
	f.skin(flagship, mend)
	f.ship(&"omen", hostile, 3.34, Vector3(-1,0,.23))
	intruder = f.fleet.get_child(-1)
	rest = intruder.position
	f.fleet.add_child(drone)
	drone.route(_flight,.07,11.54,.22)


func _orbit(t: float) -> Vector3:
	var theta := (t-.85)*1.59-PI*.5
	return ally+Vector3(1.77*cos(theta),1.93-.32*sin(theta*2.),1.26*sin(theta)-.74)


func _flight(t: float) -> Vector3:
	if t < .85:
		return Drone.transfer(emitter,emitter+Vector3(1.53,2.67,-1.3),_orbit,.85,.78,maxf(0.,(t-.07)/.78))
	if t > 10.74:
		return Drone.transfer(emitter,emitter+Vector3(2.05,1.81,1.05),_orbit,10.74,-.8,maxf(0.,(11.54-t)/.8))
	return _orbit(t)


func _enemy_delta(time: float) -> Vector3:
	return Vector3(-1.48,0,.56)*smoothstep(.16,8.7,time)


func draw(f: Field, t: float) -> void:
	if f.live:
		ally = f.combat.target()
		hostile = f.combat.target(f.combat.ids.size() - 1)
	var active := f.window(t,.75,.94,10.54,10.75)
	intruder.position = rest + _enemy_delta(t)
	drone.fly(f,t,.32)
	var cycle := fposmod(t-SUPPORT_START,1.)
	var pulse := f.window(cycle,.03,.17,.38,.72)*active
	var weld := ally+Vector3(1.23*cos(t*1.52+.4),.37,.21+.36*sin(t*1.52))
	mend.set_shader_parameter("focus", weld)
	mend.set_shader_parameter("clock", t)
	mend.set_shader_parameter("gain", active*.56+pulse*.64)
	if active <= 0.:
		return
	var belly := drone.transform*Vector3(.01,-.096,0)
	f.segment(belly, weld, .24, JADE, active*.86+pulse*.83, .65)
	for i in 3:
		var braid := PackedVector3Array()
		for j in 19:
			var u := j/18.
			var h := i*TAU/3.+t*4.-u*5.
			braid.append(belly.lerp(weld,u)+Vector3(cos(h),0,sin(h))*(sin(u*PI)*.19))
		f.ribbon(braid, .039, JADE, active*.66, .61)
	f.flare(weld, 1.87, JADE, active*1.1+pulse*2.5, .42)
	f.flash(weld, JADE, active*1.55+pulse*1.93, 2.45)
	f.ring(f.ground(ally), 2.31+cycle*.73, JADE, active*.42*sin(cycle*PI), 6)
	for i in 22:
		var rise := fposmod(t*.84+f.rand01(i),1.)
		var p := ally + Vector3(f.rand01(4*i)*3.8-1.9, .01+rise*1.17, f.rand01(i*17)*1.35)
		f.segment(p-Vector3.UP*.14,p,.037,JADE,sin(rise*PI)*.9*active)
	# Repairs pulse once a second. Support fire crosses pulse boundaries freely.
	if f.live and not f.combat.is_active(f.combat.ids.back()): return
	for i in FIRE_MS.size():
		var side := 1.-2.*i
		for j: int in FIRE_MS[i].size():
			var fire: float = FIRE_MS[i][j]*.001
			var u := (t-fire)/FLIGHT
			if u < 0.:
				break
			if u > 2.:
				continue
			var mark := hostile+Vector3(-.96+.21*sin(j),.13,.27*side)
			var aim := mark if f.live else mark+_enemy_delta(fire+FLIGHT)
			if u <= 1.44:
				var origin := drone.port(drone.pose_at(fire),side)
				var leading := origin.lerp(aim,minf(u,1.))
				var trailing := origin.lerp(aim,clampf(u-.44,0.,1.))
				var energy := active*(1.-smoothstep(1.,1.44,u))
				f.flare(drone.port(drone.transform,side),.75,HONEY,2.46*active*exp(-u*6.))
				f.segment(trailing,leading,.108,HONEY,2.55*energy)
				f.segment(trailing,leading,.037,WHITE,2.4*energy)
				f.flare(leading,.62,HONEY,energy*1.6)
			if u >= 1.:
				var hit := active*exp(-(u-1.)*4.8)
				var contact := mark if f.live else mark+_enemy_delta(t)
				f.burst(aim,u-1.,HONEY,14,1.33,32+j*2+i)
				f.flare(contact,1.18,HONEY,2.92*hit)
				f.flash(contact,HONEY,2.64*hit,2.42)
