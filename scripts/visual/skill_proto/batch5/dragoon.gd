extends RefCounted

const Field := preload("../field.gd")
const Spall := preload("../spall.gd")
const FRONT := preload("dragoon_front.gdshader")
const SKID := preload("dragoon.gdshader")
const BRASS := Color("ffae2c")
const WHITE := Color("fff2bf")
const LAUNCH := .32
const HIT := .59
const CRASH := 1.355
const START := 1.43
const RADIUS := 1.28
const CONTACT := 6.28
const STOP := CONTACT - RADIUS - .09
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
var victim: Node3D
var rest: Vector3
var anvil: Node3D
var idle: Vector3
var front: MeshInstance3D
var release_point := X*(START-RADIUS)
var shards := Spall.new()


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(1.08, .06, 0), 17.83, -16., 32.)
	f.ship(&"dragoon", X*-5.12, 4.45, X, true)
	f.ship(&"caracal", X*START, 2.*RADIUS, -X)
	victim = f.fleet.get_child(-1)
	rest = victim.position
	f.ship(&"brutix", X*(CONTACT+1.85), 3.7, -X)
	anvil = f.fleet.get_child(-1)
	idle = anvil.position
	f.ship(&"vexor", Vector3(6.83, 0, -3.14), 2.95, Vector3(-1, 0, .26))
	var cap := QuadMesh.new()
	cap.subdivide_width = 52
	cap.subdivide_depth = 36
	front = f._instance(cap, FRONT)
	front.reparent(f.fleet, false)
	front.extra_cull_margin = 3.
	shards.build(f, 38, Vector3(2.76,3.55,3.94), BRASS, Color("b8cdde"))


func _wave(f: Field, t: float) -> void:
	var charge := Field.window(t,.025,.3,.34,.49)
	f.flare(f.muzzle,1.77,WHITE,2.67*charge)
	f.flash(f.muzzle,BRASS,4.1*charge,3.4)
	var power := Field.window(t,LAUNCH-.02,LAUNCH+.055,HIT,HIT+.17)
	front.visible = power > .001
	if not front.visible:
		return
	var u := clampf((t-LAUNCH)/(HIT-LAUNCH),0.,1.)
	var release := smoothstep(HIT,HIT+.17,t)
	var nose := f.muzzle.lerp(release_point,u) + X*release*.71
	var width := .36+1.58*sqrt(u)+release*.82
	front.position = nose
	if f.live: front.basis = f.combat.shot_frame()
	front.scale = Vector3(width*.55,width*.68,width)
	front.material_override.set_shader_parameter("gain",power)
	front.material_override.set_shader_parameter("phase",u+release)
	f.flash(nose,BRASS,power*3.5,2.7)
	# A free pressure crest and a shedding lip, never connected to the prow.
	for i in 2:
		var arc := PackedVector3Array()
		for j in 45:
			var z := j/22.-1.
			arc.append(nose+width*Vector3(-.55*z*z-.15*i,0.,z))
		f.ribbon(arc,.081 if i == 0 else .045,WHITE if i == 0 else BRASS,power*1.96,.49,.49)
	for i in 26:
		var s := Field.radial(i+38)
		var p := nose+width*Vector3(-.55*(s.y*s.y+s.z*s.z),s.y*.68,s.z)
		f.segment(p-X*(.14+.68*Field.rand01(i)),p,.032,BRASS,power)


func _skid(f: Field, distance: float, hit: float) -> void:
	var skid := Field.window(hit,0.,.073,CRASH-HIT,1.5)
	if skid <= .001:
		return
	var a := release_point
	var b := f.combat.target() if f.live else X*(START+distance+.54)
	var forward := a.direction_to(b)
	if forward.is_zero_approx(): return
	var across := forward.cross(Y).normalized()
	var plane := Basis(forward,-across,Y)
	f.layer(SKID,Field.ground((a+b)*.5),plane,Vector3(b.distance_to(a)*.5,1.44,1.),skid*.73)
	for side: float in [-1.,1.]:
		var tip := b-forward*1.08+across*.55*side-Y*.26
		f.segment(tip-forward*distance,tip,.118,BRASS,skid*.96)
		f.flash(tip,BRASS,skid*2.,1.65)
		for i in 23:
			var age := fposmod(hit*2.73+Field.rand01(i),1.)
			var v := Vector3(-.66-1.84*Field.rand01(i+45),Field.rand01(i+4)-.49,side*.74*Field.rand01(i+6))
			var p := tip+v*age
			f.segment(p+v*.14,p,.023+.037*Field.rand01(i+113),BRASS,skid*(1.-age)*1.64)


func draw(f: Field, t: float) -> void:
	if f.live:
		if f.combat.movement.is_empty(): release_point = f.combat.contact(0)
		else: release_point = f.combat.origin()
	var hit := t-HIT
	var age := t-CRASH
	var u := clampf(hit/(CRASH-HIT),0.,1.)
	# Retain speed right to contact. Both recoil offsets increase separation.
	var distance := (STOP-START)*u*(1.39-.39*u)-.43*smoothstep(.0,.23,age)
	victim.position = rest+X*distance
	anvil.position = idle+X*.38*Field.window(age,0.,.14,.22,.66)
	_wave(f,t)
	var strike := release_point
	f.flare(strike,2.71,WHITE,Field.window(hit,-.021,.0,.03,.19)*3.1)
	f.burst(strike,hit/.46,BRASS,55,2.15,8,X*.36)
	if f.live and f.combat.movement.is_empty(): return
	if f.live: distance = f.combat.origin().distance_to(f.combat.target())
	_skid(f,distance,hit)
	var p := f.combat.destination() if f.live else X*(CONTACT-.04)
	shards.draw(f,p,age,1.15)
	if age < 0.:
		return
	var impact := exp(-age*7.4)
	f.flare(p,3.05,WHITE,3.74*impact,1.16)
	f.flash(p+Y*.58,BRASS,10.*impact,4.6)
	f.burst(p,age/.83,BRASS,76,3.81,5,Y*.28)
	f.burst(p,age/.47,WHITE,44,2.83,9)
	for i in 3:
		var wave := (age-.066*i)/.76
		if wave <= 0. or wave >= 1.:
			continue
		var r := 4.08*(1.-pow(1.-wave,3.))
		f.ring(p,r,BRASS,(1.-wave)*1.13,1,.17*i)
		f.ring(p,r*.82,WHITE,1.15*pow(1.-wave,2.),7,.3*i,Field.TRANSVERSE)
