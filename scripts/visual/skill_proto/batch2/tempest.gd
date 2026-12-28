extends "geometry.gd"


const BREECH := preload("tempest_breech.gdshader")
const MUZZLE := preload("tempest_muzzle.gdshader")
const TRACER := preload("tempest_tracer.gdshader")
const CORDITE := preload("tempest_cordite.gdshader")
const FIRE := [.45,.765,1.055,1.32,1.57,1.80,2.01]
const FLIGHT := .19
const BRASS := Color(1,.28,.038)
var mounts: Array[Vector3] = []
var dents: Array[Vector3] = []


func arrange() -> void:
	place("tempest",Vector3(-7.15,0,0),6.6)
	place("brutix",Vector3(7.25,.06,.18),4.55,Vector3(-1,0,-.55))
	f.frame_camera(Vector3(-.9,.1,0),20.5,-26.,25.)
	for side in [1.,-1.]:
		mounts.append(f.hardpoint(Vector3(.41,.16*side,.9))+Z*.035+Y*.035)
	for i in FIRE.size():
		dents.append(contact(0,Vector3(-1.55+r(i)*1.18,.1+r(i+51)*.65,.3+r(i+25)*.67))+f.view.basis.z*.07)


func draw(t: float) -> void:
	if f.live:
		for i in dents.size():
			dents[i] = contact(0,Vector3(-1.55+r(i)*1.18,.1+r(i+51)*.65,.3+r(i+25)*.67))+eye.z*.07
	var kicks := [0.,0.]
	for i in FIRE.size():
		var dt: float = t-FIRE[i]
		if dt >= 0.:
			kicks[i%2] = maxf(kicks[i%2],gate(dt,-.02,.035,.057,.22))
	var recoil := maxf(kicks[0],kicks[1])*.092
	models[0].position -= X*recoil
	var hot := gate(t,.04,.41,2.19,3.47)
	var tips: Array[Vector3] = []
	use(BREECH)
	for j in 2:
		var a := mounts[j]-X*recoil
		var dir := X.rotated(Z,(1.-smoothstep(0.,.43,t))*(.24-j*.51))
		if f.live: dir = a.direction_to(f.enemies[0]).rotated(Z,(1.-smoothstep(0.,.43,t))*(.24-j*.51))
		var tip: Vector3 = a+dir*(1.93-kicks[j]*.42)
		tips.append(tip)
		var heat: float = hot*(.45+.55*kicks[j])
		_barrel(a,tip-dir*.32,.059,heat*.45)
		_barrel(tip-dir*.33,tip,.084,heat)
	use(CORDITE,-2)
	for i in FIRE.size():
		for j in 3:
			var age: float = t-FIRE[i]-j*.05
			if age <= 0. or age >= 1.38:
				continue
			var id := i+j*FIRE.size()
			var p := mounts[i%2]+X*(1.7-age*.88)+Y*age*(.72+r(id)*.64)
			p += Field.radial(id)*(.16+age*.42)
			var scale := .52+age*.99
			panel(p,eye.x*scale,eye.y*scale*.73,Color(.29,.32,.36),gate(age,0.,.16,.33,1.38),id*8.)
		var hit: float = t-FIRE[i]-FLIGHT
		if hit <= 0.:
			continue
		var heat := gate(hit,.0,.12,.66,2.78)*(1.-smoothstep(2.8,3.5,t))
		var spot := dents[i]+eye.z*.04
		var lift := spot+Y*hit*.73+X*hit*.29
		panel(lift,eye.x*(.21+hit*.34),eye.y*(.33+hit*.43),Color(.21,.18,.17),heat*.79,71.+i)
		panel(spot,eye.x*.32,eye.y*.184,BRASS,heat,-1.-i)
	use(MUZZLE,2)
	for i in FIRE.size():
		var age: float = t-FIRE[i]
		if age < 0.:
			continue
		if age < .222:
			var p := tips[i%2]+X*.06
			var blast := pow(1.-age/.222,1.6)
			var wide := .86+minf(age,.19)*7.5
			var axis := eye.x.rotated(eye.z,.21)
			panel(p,axis*wide*1.38,eye.z.cross(axis)*wide*1.38,WHITE,blast*5.)
			f.flash(p+Z*.32,Color("ffb05a"),blast*8.,4.8)
		var hit := age-FLIGHT
		if hit < 0.:
			continue
		var shock := 1.-smoothstep(0.,.22,hit)
		var heat := (1.-smoothstep(2.26,3.46,t))*(.45+exp(-hit*2.7))
		var size := .45+shock*1.42
		panel(dents[i],eye.x*size,eye.y*size*.76,WHITE if shock>.25 else BRASS,shock*6.+heat,1.)
		f.flash(dents[i]+Y*.28,Color("ff8e3a"),shock*6.+heat*.76,2.45)
		if hit < .18:
			models[1].position += X*.12*sin(hit*32.)*shock
	use(TRACER,3)
	for j in 2:
		for k in 19:
			var u := fposmod(t*1.15+r(k+j*82),1.)
			var p := tips[j]+(Field.radial(k+j*31)*.58+Y*.82-X*.34)*u
			strip(p,p+Y*.048,.018,.002,BRASS,hot*(1.-u)*3.)
	for i in FIRE.size():
		var age: float = t-FIRE[i]
		if age < 0.:
			continue
		var src := mounts[i%2]+X*1.93
		var dst := dents[i]
		var dir := src.direction_to(dst)
		var nose := src.lerp(dst,minf(age/FLIGHT,1.))
		var tail := nose-dir*minf(src.distance_to(nose),3.58)
		var life := 1.-smoothstep(FLIGHT,FLIGHT+.045,age)
		if life > 0. and nose != tail:
			strip(tail,nose,.035,.138,BRASS,3.5*life,1.)
			strip(nose-dir*.61,nose,.069,.033,WHITE,7.*life,1.)
			# The shock profile lives entirely inside this soft volume.
			strip(nose+dir*.09,tail,.96,.96,Color(1.,.82,.65),life,2.+i)
			for k in 11:
				var id := i*17+k
				var u := .23+.68*r(id)
				var puff := nose.lerp(tail,u)+Field.radial(id+84)*u*.61
				var span := .16+u*.61
				panel(puff,eye.x*span,eye.y*span*.76,Color(.93,.81,.69),life*.23,-19.-id)
		if age < .42:
			_gas_ring(src,dir,age,i)
		if age >= FLIGHT:
			_ricochet(i,age-FLIGHT)


func _barrel(a: Vector3, b: Vector3, radius: float, heat: float) -> void:
	var axis := a.direction_to(b)
	var up := Z.cross(axis)
	for k in 16:
		var h := up.rotated(axis,k*TAU/16.)*radius
		var j := h.rotated(axis,TAU/16.)
		# Continuous azimuth across the tube, including the wrap.
		quad(a+h,b+h,b+j,a+j,WHITE,heat,0.,k/16.,(k+1)/16.)


func _gas_ring(src: Vector3, dir: Vector3, age: float, shot: int) -> void:
	var fade := gate(age,.018,.061,.09,.42)
	var center := src+dir*(.43+1.7*(1.-exp(-age*9.)))
	var radius := .13+sqrt(age)*1.23
	for k in 18:
		var id := shot*19+k
		var radial := Y.rotated(dir,k*TAU/18.+age*1.6)
		var p := center+radial*radius*(.87+.26*r(id))+dir*(r(id+5)-.5)*.38
		var size := (.19+age*.89)*(.67+r(id+7)*.64)
		panel(p,eye.x*size,eye.y*size,Color(.87,.79,.71),fade*(.061+.23*r(id+1)),-1.-id)


func _ricochet(i: int, age: float) -> void:
	for k in 69:
		var id := i*79+k
		var u := age/(.24+r(id)*1.03)
		if u >= 1.:
			continue
		var v := Field.radial(id)
		v.x = -.51-absf(v.x)*1.68
		v.y += .63 if k%3 else -.91
		var p := dents[i]+v*(.4+r(id+53)*1.33)*(1.-pow(1.-u,3.))-Y*u*u*.96
		var span := .014+pow(1.-u,3.)*(.22+r(id+16)*1.05)
		var w := .009+r(id+6)*.024
		strip(p-(v-Y*u*u)*span,p,w*.07,w,BRASS,4.6*(1.-u))
		if k%6 == 0:
			strip(p,p+Z*w*2.+Y*w*4.,w*1.56,.002,Color(.89,.64,.31),2.4*(1.-u))
