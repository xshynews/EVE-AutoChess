extends "shot.gd"

const Drone := preload("../drone.gd")
const REACTOR := preload("armageddon_reactor.gdshader")
const BRASS := Color("ffac32")
const PLASMA := Color("69eeff")
const ION := Color("2879ff")
var prey := Vector3(6.34,0,0)
const COUNT := 8
# Each extraction starts on the victim. FLIGHT is the time to the collector.
# The selected pulses in DRAIN_MS continue from that drone to the reactor.
const FIRE_MS := [
	[1100, 1301, 1477, 1621, 1914, 2034, 2360, 2493, 2753, 2972, 3125, 3236],
	[1273, 1532, 1780, 2008, 2203, 2394, 2553, 2724, 2937],
	[1070, 1177, 1356, 1508, 1750, 1987, 2233, 2453, 2588, 2889, 3076, 3215],
	[1213, 1376, 1561, 1832, 2082, 2294, 2529, 2696, 2859],
	[1141, 1248, 1400, 1680, 1812, 1935, 2137, 2326, 2511, 2632, 2834, 3006, 3153],
	[1427, 1654, 1889, 2104, 2261, 2475, 2772, 2917, 3102],
	[1325, 1588, 1708, 1864, 2064, 2414, 2660, 2793, 3056, 3187],
	[1458, 1729, 1960, 2169, 2434, 2606, 2811, 3035],
]
const DRAIN_MS := [1177, 1400, 1729, 1960, 2294, 2553, 2772, 3035, 3236]
const FLIGHT := .105
const RETURN_TIME := .215
# Paired catapults, then a gap before the last three. Also read by the V3 mixer.
const LAUNCH := [.230, .269, .354, .386, .439, .547, .583, .631]
const JOIN := [1.13, 1.32, 1.26, 1.39, 1.43, 1.71, 1.42, 1.54]
# Slope of the eased Bezier parameter at each orbit handoff.
const ARRIVAL_RATE := [.70, .57, .58, .68, .66, .91, .84, .80]
const PEEL := [3.38, 3.12, 3.55, 3.15, 3.24, 3.21, 3.63, 3.35]
# First control points relative to the bay. Separate high and low approaches.
const FAN := [
	Vector3(3.6, 4.1, 2.8), Vector3(2.8, -.4, 5.8), Vector3(8.48, .55, 4.6),
	Vector3(5.84, 4.82, 6.94), Vector3(5.23, -.55, -8.26), Vector3(2.41, .19, -4.59),
	Vector3(2.8, 4.3, 5.1), Vector3(5.1, 3.2, -1.8),
]
# Accelerate clear of the next wing as the orbit winds down.
const EXIT := [
	Vector3(-1.6, 4.4, 4.2), Vector3(-6.3, 6.7, -1.1), Vector3(-5.4, 2.3, 4.1),
	Vector3(-1.3, 6.2, -5.5), Vector3(-6.2, 3.5, 10.2), Vector3(-2.8, 3.4, -6.7),
	Vector3(-4.1, 7.2, 5.2), Vector3(-.8, 2., 2.2),
]
var entry_handles := PackedVector3Array()
var entries := PackedVector3Array()
var drones: Array[Drone] = []
var bites: Array[Vector3] = []
var relays: Dictionary[int, int] = {}
var bay: Vector3
var spine: Vector3
var reactor := ShaderMaterial.new()


func arrange() -> void:
	place("armageddon",Vector3(-6.87,0,0),6.7)
	place("drake",prey,3.72,Vector3(-1,0,.36))
	f.frame_camera(Vector3(.97,.42,0),21.2,9.,28.)
	bay = deck(0,Vector3(.32,.42,1))
	spine = deck(0,Vector3(-.13,1,.32))+Y*.05
	reactor.shader = REACTOR
	f.skin(hulls[0], reactor)
	reactor.set_shader_parameter("center",f.caster)
	for i in COUNT:
		var unit := Drone.new("dramiel", 2.08, Color("ffbd64"), BRASS)
		f.fleet.add_child(unit)
		unit.route(func(t: float) -> Vector3: return _flight(i,t), LAUNCH[i], PEEL[i]+.75, .16)
		drones.append(unit)
		for ms: int in FIRE_MS[i]:
			if ms in DRAIN_MS:
				relays[ms] = i
		var a := TAU*i/COUNT
		bites.append(deck(1,Vector3(.71*cos(a),.96,.76*sin(a)))+Y*.08)
		# Match the incoming velocity to the turn once, outside the trail sampler.
		var join: float = JOIN[i]
		var tangent := (_orbit(i,join+.01)-_orbit(i,join-.01))/.02
		entries.append(_orbit(i,join))
		entry_handles.append(entries[i]-tangent*(join-LAUNCH[i])/(3.*ARRIVAL_RATE[i]))


func _orbit(i: int, t: float) -> Vector3:
	# Absolute time keeps the wings, ribbon history and replays on the same path.
	# The radial sweep is independent of gun timing.
	var phase := i*2.39996
	var clock := t-2.2
	var pace := 2.09+.26*cos(phase)
	var sweep := t*(2.48+.39*sin(phase))+phase
	var a := TAU*i/COUNT+.67+pace*clock+.29*sin(sweep)+.13*cos(phase+clock*4.1)
	var attack := .5+.5*cos(clock*(3.17+.28*sin(phase))+phase)
	var weave := sin(4.52*t+phase+.67*sin(sweep))
	var radius := 4.32+.39*cos(phase)+.48*weave-.81*attack
	var lift := 1.45+1.46*sin(a+phase*.51)+.67*cos(sweep)-.65*attack
	return prey + Vector3(radius*cos(a),lift,-radius*(.84+.1*sin(phase))*sin(a))


func _flight(i: int, t: float) -> Vector3:
	var launch: float = LAUNCH[i]
	var join: float = JOIN[i]
	if t < join:
		var u := clampf((t-launch)/(join-launch),0.,1.)
		var rate: float = ARRIVAL_RATE[i]
		u *= .32+u*((2.36-rate)-(1.68-rate)*u)
		return bay.bezier_interpolate(bay+FAN[i],entry_handles[i],entries[i],u)
	var peel := maxf(0.,t-PEEL[i])
	return _orbit(i,t-peel*peel*.52)+EXIT[i]*peel*peel


# The entire conduit stays attached. Only the brighter part of the current
# moves, always from the depleted end to the receiving end.
func _conduit(a: Vector3, b: Vector3, bend: Vector3, flow: float, power: float) -> void:
	if power < .002:
		return
	var path := PackedVector3Array()
	var crest := PackedVector3Array()
	for j in 33:
		var u := j/32.
		path.append(a.lerp(b,u)+bend*sin(PI*u))
	f.ribbon(path,.205,ION,.56*power,1.,.56)
	f.ribbon(path,.054,PLASMA,.84*power,.76,1.)
	if flow > 0. and flow < 1.:
		var low := maxf(0.,flow*1.39-.39)
		var high := minf(1.,flow*1.39)
		for j in 13:
			var v := lerpf(low,high,j/12.)
			crest.append(a.lerp(b,v)+bend*sin(PI*v))
		f.ribbon(crest,.156,PLASMA,2.15*power,.04,1.)


func _surge(_t: float) -> void:
	# Mothership energy-return conduit & reactor flash removed per user feedback.
	if reactor != null:
		reactor.set_shader_parameter("gain", 0.)


func _collector(i: int) -> Vector3:
	var unit := drones[i]
	return unit.port(unit.transform,1. if i%2 else -1.)


func draw(t: float) -> void:
	if f.live:
		var shift := f.combat.target()-prey
		prey += shift
		for i in COUNT:
			entries[i] += shift
			entry_handles[i] += shift
			var a := TAU*i/COUNT
			bites[i] = deck(1,Vector3(.71*cos(a),.96,.76*sin(a)))+Y*.08
	var charge := f.window(t,.02,.22,.62,.98)
	f.flare(bay,1.76,BRASS,charge*2.)
	f.flash(bay+Z*.15,BRASS,charge*2.,2.2)
	for i in COUNT:
		var boost := 1.-smoothstep(.12,.5,t-LAUNCH[i])+smoothstep(0.,.21,t-PEEL[i])
		drones[i].fly(f,t,.233+.071*boost,1.+.6*boost)
		for ms: int in FIRE_MS[i]:
			var age := t-ms*.001
			if age < 0.:
				break
			if age < FLIGHT+.085:
				_siphon(i,age,ms in DRAIN_MS)
	_surge(t)


func _siphon(i: int, age: float, relay: bool) -> void:
	var live := f.window(age,0.,.024,FLIGHT,FLIGHT+.085)
	var power := live*(1.26 if relay else .78)
	var bend := Vector3(0,.36+.16*sin(i*2.1),.39*cos(i*2.4))
	var port := _collector(i)
	_conduit(bites[i],port,bend,age/FLIGHT,power)
	f.flare(bites[i],.74,ION,power*1.4,.06)
	var intake := power*exp(-absf(age-FLIGHT)*30.)
	f.flare(port,.95,PLASMA,intake*2.1,.12)
	f.flash(port+Y*.15,ION,intake,1.45)
