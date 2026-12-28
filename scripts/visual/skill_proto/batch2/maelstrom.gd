extends "geometry.gd"


const FLAK := preload("maelstrom_flak.gdshader")
const CARBON := preload("maelstrom_carbon.gdshader")
const CRACK := preload("maelstrom_fracture.gdshader")
const RUST := Color(1.,.087,.013)
const THERMITE := Color(1.,.47,.12)
const HOT := Color(1.,.91,.62)
# Fixed random draw for repeatable condensed playback.
const STRIKES := [.54,1.115,1.83,2.26,2.66]
var strikes := STRIKES
var extra := 0.
var vents: Array[Vector3] = []
var hits: Array[Vector3] = []


func arrange() -> void:
	place("maelstrom",Vector3(-7.5,0,.5),5.55)
	place("hurricane",Vector3(2.15,.05,-3.15),3.2,Vector3(-1,0,.3))
	place("harbinger",Vector3(7.28,0,4.1),3.42,Vector3(-1,0,-.25))
	place("brutix",Vector3(2.17,.16,2.42),3.05,Vector3(-1,0,-.27))
	place("drake",Vector3(7.29,0,-3.82),3.26,Vector3(-1,0,.3))
	place("hyperion",Vector3(5.87,.03,.19),3.82,Vector3(-1,0,-.15))
	f.frame_camera(Vector3(-.93,.55,.32),21.3,-22.,39.)
	for i in 5:
		vents.append(f.hardpoint(Vector3(-.57+i*.26,.71,.28)))
		hits.append(contact(i,Vector3(0,.59,.08))+Y*.24)


func draw(t: float) -> void:
	if f.live:
		extra = f.combat.length-4.2
		strikes = []
		hits.clear()
		f.enemies.clear()
		for event: Dictionary in f.combat.shots.values():
			strikes.append(event.elapsed+event.flight)
			f.enemies.append(f.combat.point(event.target_id))
			hits.append(f.combat.contact(event.index,Vector3(0,.59,.08))+Y*.24)
	use(CRACK,-3)
	for i in strikes.size():
		var age: float = t-strikes[i]
		if age >= 0.:
			_cracks(i,age)
	use(CARBON)
	for i in strikes.size():
		var age: float = t-strikes[i]
		if age >= 0.:
			_cinders(i,age)
	use(FLAK,2)
	for i in 5:
		var jitter := r(floor(t*24.)+i*19)
		var hot := gate(t,0.,.18,2.72+extra,3.14+extra)*jitter
		f.flash(vents[i]+Y*.23,Color("ff8c4b"),hot*2.3,1.7)
		for k in 11:
			var u := fposmod(t*3.+r(k*5+i),1.)
			var p := vents[i]+(Field.radial(k+17*i)*.39+Y*.79)*u
			strip(p,p+Y*.096,.021,.001,THERMITE,hot*3.6*(1.-u))
	for i in strikes.size(): _strike(i,t-strikes[i])


func _cracks(i: int, age: float) -> void:
	var base := Field.ground(f.enemies[i])
	var gain := gate(age,-.04,.24,2.46,3.72)*(1.-smoothstep(3.31,4.2,time-extra))
	var radius := 2.91*smoothstep(-.12,.36,age)
	panel(base,X*radius,Z*radius*.89,WHITE,gain,i*7.41)


func _cinders(i: int, age: float) -> void:
	var fade := (1.-smoothstep(.92,3.12,age))*(1.-smoothstep(3.61,4.23,time-extra))
	if f.live:
		# Rapid shells each layer 26 smoke sprites over the receiver.
		fade *= .35 * (1.-smoothstep(.22,.82,age))
	if fade <= .0:
		return
	# Draw the sooty outer lobes first. Younger billows break through the core.
	for k in 26:
		var id := i*89+k
		var shell := k < 16
		var dt := age-r(id+12)*(.044 if shell else .105)
		if dt <= 0.:
			continue
		var dir := Field.radial(id).rotated(Y,dt*(.46+.28*r(id+6)))
		var expansion := 1.-exp(-dt*(7.+r(id+42)*4.))
		var spread := (1.14+1.38*r(id+16)) if shell else (.31+1.11*r(id+16))
		if f.live: spread *= .51
		var center := hits[i]+dir*spread*expansion
		center += Y*dt*(.81+r(id+8)*.94)+X*dt*dt*.16
		var size := (.82+.73*r(id+41))*(.32+.78*expansion+dt*.12)
		var cooling := dt*(.89+.58*r(id+5)) + (.47 if shell else .04)
		var smoke := Color(1.,1.,1.,minf(cooling,1.))
		var density := fade*smoothstep(0.,.052,dt)*(1.-smoothstep(.43,1.73,age)*.76)
		panel(center,eye.x*size,eye.y*size*(.91+dt*.16),smoke,density,id)


func _incoming(i: int, age: float) -> void:
	# Keep the tail at the insertion altitude as the shell accelerates.
	# The wake then burns down toward the actual deck contact.
	var p := hits[i]
	var sky := Vector3(-2.65-1.87*r(i),8.86,.96*r(i+5)-.75)
	var u := clampf(1.+age/.31,0.,1.)
	var tip := p+sky*(1.-u*(.66+.34*u))
	var tail := p+sky*(1.-smoothstep(-.085,.16,age))
	var power := gate(age,-.31,-.246,-.005,.153)
	strip(tail,tip,.019,.193,RUST,power*1.74)
	strip(tail,tip,.008,.087,HOT,power*3.46)
	for k in 7:
		var id := i*13+k
		var offset := (X*cos(k*2.4)+Z*sin(k*2.4))*(.19+.29*r(id))
		var hi := tail+offset
		var lo := tip+offset*.23
		var s := fposmod(time*3.6+r(id+7),1.)
		strip(hi.lerp(lo,s*.79),hi.lerp(lo,.14+.86*s),.006,.031,THERMITE,power*1.92)
	f.flare(tip,.94,HOT,power*2.6,.38)


func _strike(i: int, age: float) -> void:
	var p := hits[i]
	if age < 0.:
		var lock := maxf(gate(age,-.51,-.31,-.1,0.),gate(time,.035*i,.035*i+.1,.34,.47))
		for side in [-1.,1.]:
			var x: Vector3 = X*side
			var z: Vector3 = Z*side
			var c := f.enemies[i]+(x+z)*(.86+.59*(1.-lock))+Y*.25
			strip(c,c-x*.48,.016,.006,THERMITE,lock*1.5)
			strip(c,c-z*.48,.016,.006,THERMITE,lock)
	if age < -.31:
		return
	if age < .16:
		_incoming(i,age)
	if age < 0.:
		return
	var blast := 1.-smoothstep(.035,.31,age)
	var expansion := 1.-exp(-age*9.)
	if age < .69:
		var size := 1.19+2.47*expansion
		if f.live: size *= .60
		# Send the local age separately so overlapping waves cool independently.
		panel(p,eye.x*size,eye.y*size*.93,Color(1.,1.,1.,age),1.-smoothstep(.18,.69,age),1.+i)
		f.flare(p,2.5,HOT,blast*2.9,1.07)
	f.flash(p+eye.z*.26,Color("ff9f52"),blast*17.+1.67*exp(-age),5.3)
	if not f.live:
		models[i+1].position -= Y*sin(age*27.)*.16*blast
	for k in 103:
		var id := i*145+k
		var u := age/(.69+r(id+51)*1.83)
		if u >= 1.:
			continue
		var dir := Field.radial(id)
		var metal := k%4 == 0
		var len := 3.74+2.17*r(id+25) if metal else .78+pow(r(id+25),1.33)*4.11
		var end := p+dir*len*expansion
		end += Y*(.65*u-.96*u*u)+X*u*.43
		var spark := (1.-u*.76)*(1.-smoothstep(3.58,4.2,time-extra))
		var streak := .034+len*exp(-age*(3.91 if metal else 5.3))*(.18+.32*r(k+41))
		var width := (.034 if metal else .017)+r(id+99)*.031
		strip(end-dir*streak,end,width*.08,width,RUST.lerp(THERMITE,blast),spark*(1.48+2.94*r(id)))
		if metal:
			var glint := pow(absf(sin(age*17.+id)),6.)
			var chip := dir.cross(eye.z).normalized().rotated(eye.z,age*14.)
			strip(end-dir*streak*.71,end,.004,.031,HOT,spark*blast*3.2)
			strip(end-chip*.11,end+chip*.08,.049,.012,HOT,spark*(.35+2.8*glint))
