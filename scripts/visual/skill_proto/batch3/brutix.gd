extends "shot.gd"

const DETONATION := preload("brutix_detonation.gdshader")
const Spall := preload("../spall.gd")
const PLASMA := preload("brutix_plasma.gdshader")
const RAIN := preload("brutix_salvo.gdshader")
const MARK := preload("brutix_beacon.gdshader")
const HEAT := preload("brutix_heat.gdshader")
const MINT := Color("55ffd2")
const WHITE := Color("d1fff1")
const FUSE := Color("ff7234")
const TARGET := Vector3(5.66,0,0)
const FIRST_SHOT := .34
const PAIR_STEP := .251
const PORT_DELAY := .038
var muzzles: Array[Vector3] = []
var vents: Array[Vector3] = []
var jacket := ShaderMaterial.new()
var impacts: Array[Vector3] = []
var beacon: Vector3
var fragments := Spall.new()


func arrange() -> void:
	place("brutix",Vector3(-6.55,.13,.21),5.08)
	place("hurricane",TARGET,3.46,Vector3(-1,0,.28))
	place("talwar",TARGET+Vector3(1.05,0,2.24),2.47,-X)
	place("corax",TARGET+Vector3(.67,0,-2.38),2.42,-X)
	f.frame_camera(Vector3(-.41,.71,0),18.73,-17.,31.)
	for side in [-1.,1.]:
		muzzles.append(deck(0,Vector3(.86,.44,.81*side)))
		vents.append(deck(0,Vector3(-.52,.71,.88*side)))
	jacket.shader = HEAT
	jacket.set_shader_parameter("extent",f.extent)
	f.skin(hulls[0], jacket)
	beacon = deck(1,Vector3(-.42,1.,.3))+Y*.06
	fragments.build(f,49,Vector3(5.02,3.71,4.35),FUSE,MINT)
	for i in 17:
		var id := 1+(i*5)%3
		var p := deck(id,Vector3(1.62*f.rand01(i)-.93,1.,f.rand01(i+17)-.46))
		impacts.append(p+Y*.06 if i%4 != 3 else TARGET+f.radial(17+i)*Vector3(2.1,0,1.49))


func _bloom(p: Vector3, age: float, radius: float, seed_id: int) -> void:
	if age < 0. or age >= 1.:
		return
	var size := radius*(.18+1.-pow(1.-age,4.))
	var mat := f.layer(PLASMA,p+Y*.37*age,f.view.basis,Vector3.ONE*size,pow(1.-age,1.68)*(.88 if radius < 1. else .56))
	mat.set_shader_parameter("age",age)
	mat.set_shader_parameter("seed_id",float(seed_id))


func draw(t: float) -> void:
	if f.live:
		beacon = deck(1,Vector3(-.42,1.,.3))+Y*.06
		for i in impacts.size():
			var p := deck(1+(i*5)%f.combat.ids.size(),Vector3(1.62*f.rand01(i)-.93,1.,f.rand01(i+17)-.46))
			impacts[i] = p+Y*.06 if i%4 != 3 else f.combat.target()+f.radial(17+i)*Vector3(2.1,0,1.49)
	var recoil := 0.
	for j in 2:
		var p := muzzles[j]
		for i in 7:
			var age := t-FIRST_SHOT-PAIR_STEP*i-j*PORT_DELAY
			var v := clampf(age/.22,0.,1.)
			var g := f.window(age,-.12,.006,.059,.21)
			recoil = maxf(recoil,g)
			# Each muzzle sheds a short pressure front back over the barrel.
			if age > 0. and age < .25:
				var swell := 1.-exp(-age*12.)
				var lip := p+X*(.48-swell*.61)+Z*(j-.5)*swell*.53
				var plane := f.TRANSVERSE.rotated(Y,(.5-j)*.79)
				f.ring(lip,.19+swell*.99,MINT,1.68*(1.-swell),7,0.,plane)
			f.flare(p,1.28,MINT,g*1.92)
			f.flash(p+Y*.13,MINT,g*1.74,2.)
			var end := beacon+X*(.32*sin(i*4.))+Z*(j-.5)*.34
			if age >= 0. and age < .27:
				var bolt := p.lerp(end,v)
				var tail := p.lerp(end,maxf(v-.39,0.))
				var heat := 1.-smoothstep(.22,.27,age)
				f.segment(tail,bolt,.31,MINT,heat*2.6)
				f.segment(tail.lerp(bolt,.52),bolt,.118,WHITE,heat*3.2,.21)
				f.flare(bolt,1.,MINT,heat*1.68,.26)
			_bloom(end,(age-.22)*2.54,.79,i+10*j)
			f.burst(end,(age-.22)*2.,MINT,19,1.23,i+j*23,-X*.34)
	hulls[0].position = rest[0]-X*recoil*.074
	_cooling(t,hulls[0].position-rest[0])
	var light := f.window(t,.52,.68,3.03,3.95)*(.68+.32*pow(.5+.5*sin(t*17.),3.))
	if light > 0.:
		f.flare(beacon,1.82,FUSE,light*2.7)
		f.flash(beacon+Y*.23,FUSE,light*3.1,2.12)
		f.layer(MARK,beacon+Y*.73,f.view.basis,Vector3(.72,1.05,1.),light)
	for i in impacts.size():
		var dt := t-3.-.057*i
		var p := impacts[i]
		var incoming := Vector3(-.29-.49*f.rand01(i+2),1.,-.18+.42*f.rand01(i))
		if dt > -.49 and dt < .18:
			var a := p+incoming*maxf(0.,-dt*19.)
			var b := a+incoming*(5.83-4.65*smoothstep(.0,.18,dt))
			var hot := f.window(dt,-.49,-.32,.0,.17)
			f.layer(RAIN,(a+b)*.5,along(a,b),Vector3(a.distance_to(b)*.5,.35,1.),hot*.62)
			f.flare(a,.87,MINT,hot*.87,.4)
		var flash := f.window(dt,-.025,.012,.047,.21)
		f.flash(p+Y*.41,MINT,flash*3.7,3.4)
		f.flare(p,1.05,WHITE,flash*1.2,.68)
		f.burst(p,dt/.78,FUSE,24,2.55,i*7,Y*.54)
		f.burst(p,dt/.46,MINT,17,2.12,i*23,Y*.27)
		# Larger shells only at the primary strike and the secondary
		# breaches. Keep the intervening needles and their hot tips visible.
		if i in [0,4,8,12,16]:
			_detonate(p,dt,3.8 if i == 0 or i == 12 else 2.34,i)
	fragments.draw(f,impacts[0],t-3.,1.49)


# Waste heat travels aft after each pair. Vent the shoulders during the
# pause before the orbital strikes, then let their glow subside.
func _cooling(t: float, offset: Vector3) -> void:
	var heat := f.window(t,.13,.57,2.15,3.98)
	var volley := f.window(t,.22,.34,1.91,2.14)
	var bleed := f.window(t,1.74,2.16,2.54,3.41)
	jacket.set_shader_parameter("center",f.caster+offset)
	jacket.set_shader_parameter("heat",heat)
	jacket.set_shader_parameter("pulse",volley)
	jacket.set_shader_parameter("phase",fposmod((t-FIRST_SHOT)/PAIR_STEP,1.))
	if heat < .001:
		return
	for j in 2:
		var side := 2.*j-1.
		var port := vents[j]+offset
		var cycle := fposmod((t-FIRST_SHOT-PORT_DELAY*j)/PAIR_STEP,1.)
		var kick := volley*pow(sin(PI*cycle),2.)
		var glow := heat*.35+kick*.68+bleed
		var tint := MINT.lerp(FUSE,smoothstep(1.34,2.18,t))
		f.flash(port+Y*.35,tint,glow*1.62,2.11)
		f.flare(port,1.24,tint,glow*1.14,.25)
		var axis := Vector3(-.68,.82,.67*side)
		# Diffuse exhaust and incandescent flecks share a diverging wake.
		for k in 24:
			var key := 41*j+k
			var age := fposmod(t*(1.3+f.rand01(key)) + f.rand01(key+87),1.)
			var v := axis+f.radial(70+key)*.63
			var pos := port+v*age*(.86+bleed*.85)
			var life := sin(PI*age)*(1.-age)
			if k < 5:
				f.flare(pos,.31+age*.46,tint,life*(.14*heat+.18*bleed),.0)
			else:
				f.segment(pos-v*.14,pos,.041,tint,life*(heat+bleed)*1.38)


func _detonate(p: Vector3, dt: float, radius: float, id: int) -> void:
	if dt < 0. or dt > 1.26:
		return
	var age := dt/1.26
	var size := radius*(.14+.81*(1.-exp(-dt*9.))+.32*age)
	var center := p+Y*(.15+age*.95)+f.view.basis.z*.31
	var mat := f.layer(DETONATION,center,f.view.basis,Vector3(size,size*.94,1.),1.-smoothstep(.46,1.,age))
	mat.set_shader_parameter("age",age)
	mat.set_shader_parameter("seed_id",float(id))
	mat.render_priority = 1
	var ignition := exp(-dt*14.)
	f.flare(center,2.51,WHITE,ignition*3.8,1.35)
	f.flash(center+Y*.6,MINT,ignition*9.3,4.9)
	var front := radius*1.39*(1.-exp(-dt*5.8))
	var wave := 1.-smoothstep(.11,.73,dt)
	f.ring(p,front,MINT,wave*1.13,1)
	f.ring(p,front*.94,WHITE,wave*.78,7)
	f.burst(p,dt/.88,WHITE,25,radius*1.16,91+id,Y*.56)
