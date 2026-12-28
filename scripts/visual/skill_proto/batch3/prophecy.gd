extends "shot.gd"

const Jump := preload("../jump_in/arrival.gd")
const GHOST := preload("prophecy_echo.gdshader")
const OPTIC := preload("prophecy_lock.gdshader")
const LANCE := preload("prophecy_lance.gdshader")
const START := Vector3(-2.63,0,1.54)
var flank := Vector3(-6.92,0,-2.36)
const TARGET := Vector3(6.32,0,.55)
const AMBER := Color("ffb937")
const WHITE := Color("fff3c4")
const BLINK := 1.45
const FIRE := 1.8
var jump := Jump.new()
var echoes: Array[MeshInstance3D] = []
var socket: Vector3
var hit: Vector3


func arrange() -> void:
	place("prophecy",START,3.93,(TARGET-flank).normalized())
	place("ferox",TARGET,3.85,Vector3(-1,0,.24))
	place("stabber",Vector3(1.74,0,3.52),2.04,Vector3(-1,0,-.3))
	place("slasher",Vector3(3.8,0,-2.13),1.61,Vector3(-1,0,.41))
	f.frame_camera(Vector3(-.28,.06,.05),17.82,12.,33.)
	for part: MeshInstance3D in parts(hulls[0]):
		var echo := attach(part.mesh,GHOST)
		echo.transform = f.part_transform(part)
		echoes.append(echo)
		if f.live: f.combat.track_material(echo.material_override)
	f.fleet.add_child(jump)
	socket = deck(0,Vector3(1,.34,.42))+flank-START
	hit = deck(1,Vector3(-.46,.86,.76))+Y*.04


func draw(t: float) -> void:
	if f.live:
		flank = START if f.combat.movement.is_empty() else f.combat.destination()
	if f.live:
		hit = f.combat.contact(0,Vector3(-.46,.86,.76))
		socket = f.muzzle + f.combat.point(f.combat.first.source_id)-START
	var phase := f.window(t,.05,.45,1.11,1.43)
	for i in 20:
		var charge := smoothstep(i*.046,i*.046+.09,t)
		var dir := X.rotated(Y,i*TAU/20.+t*.48)
		var tangent := dir.cross(Y)
		var p := START+dir*(2.42-.28*smoothstep(.98,1.19,t))-Y*.49
		for signum in [-1.,1.]:
			f.segment(p+tangent*.11*signum,p-dir*.082,.021,AMBER,phase*(.19+charge*2.6),.52)
		f.flare(p,.27,AMBER,phase*charge*(.31+.63*sin(t*13.+i*.3)*sin(t*13.+i*.3)),.09)
	var echo := f.window(t,1.08,1.22,1.32,2.12)
	for part in echoes:
		part.visible = echo > .001
		part.material_override.set_shader_parameter("gain",echo)
		part.material_override.set_shader_parameter("clock",t)
	# A single solid model changes location only in the dark interval.
	hulls[0].visible = t < 1.21 or t >= BLINK
	hulls[0].position = rest[0]+(flank-START if t >= BLINK else Vector3.ZERO)
	var transit := f.window(t,1.16,1.26,1.43,1.95)
	if transit > .001:
		for i in 24:
			var offset := X*(f.rand01(i)*2.75-1.52)+Y*(f.rand01(i+18)-.46)
			var u := smoothstep(1.17,1.38+i*.003,t)
			var tail := smoothstep(1.31,1.62+i*.014,t)
			f.segment(START.lerp(flank,tail)+offset,START.lerp(flank,u)+offset*.62,.019,AMBER,transit*.83)
		f.flare(START,1.6,AMBER,transit,.64)
	var dt := t-BLINK
	jump.visible = dt >= -.54 and dt+Jump.IMPACT < Jump.END
	if jump.visible:
		var play := Jump.IMPACT*(1.+dt/.54) if dt < 0. else Jump.IMPACT+dt
		jump.sample_at(f.view,flank,3.93,play)
	var s := t-FIRE
	var lock := f.window(s,-.33,-.13,.05,.46)
	var radius := 2.19-1.02*smoothstep(-.33,-.028,s)+.45*smoothstep(.01,.36,s)
	if lock > .001:
		f.layer(OPTIC,hit+f.view.basis.z*.26,f.view.basis,Vector3.ONE*radius,lock)
	var energy := f.window(s,-.29,-.015,.08,.46)
	var shot := f.window(s,-.018,0.,.11,.37)
	f.flare(socket,2.48,WHITE,energy*2.04,1.4)
	f.flash(socket+Y*.16,AMBER,energy*3.,3.)
	if shot > 0.:
		f.layer(LANCE,(hit+socket)*.5,along(socket,hit),Vector3(socket.distance_to(hit)*.5,.74,1.),shot)
		f.segment(hit,hit+(hit-socket).normalized()*1.52,.032,WHITE,shot*.83,1.)
	var melt := f.window(s,-.005,.024,.11,.87)
	f.flash(hit+Y*.19,AMBER,4.4*melt,3.6)
	f.flare(hit,2.42,AMBER,2.8*melt,1.36)
	f.burst(hit,s*1.37,WHITE,74,2.04,42,(hit-socket).normalized()*.61)
	for i in 73:
		var age := s/(.57+f.rand01(i+5))
		if age <= 0. or age >= 1.:
			continue
		var v := (f.radial(i)*1.74+X*.78+Y*.72)*(1.-pow(1.-age,3.))
		var p := hit+v-Y*age*age*1.89
		f.segment(p-(v-Y*3.*age*age)*.088,p,.04,Color("ff681c"),(1.-age)*2.6)
