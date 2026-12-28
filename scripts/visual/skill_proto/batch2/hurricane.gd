extends "geometry.gd"


const RAIL := preload("hurricane_cavitation.gdshader")
const SPALL := preload("hurricane_spall.gdshader")
const RIM := preload("hurricane_rim.gdshader")
const RANGE_UNITS := 19.8
const FLIGHT := .155
const RELEASE := .50
const STAGGER := .021
const ICE := Color(.21,.6,1.)
const SILVER := Color(.78,.89,1.)
const COPPER := Color(1.,.204,.026)
var plating: Array[ShaderMaterial] = []
var exits: Array[Vector3] = []


func arrange() -> void:
	place("hurricane",Vector3(-8.9,0,0),5.7)
	place("drake",Vector3(1.75,.07,.1),3.56,Vector3(-.54,0,1))
	place("brutix",Vector3(5.57,-.04,-.1),3.34,Vector3(-.5,0,-1))
	place("megathron",Vector3(9.44,0,.02),4.45,Vector3(-.38,0,1))
	f.frame_camera(Vector3(-2.16,.12,0),20.9,-32.,30.)
	if f.live:
		while models.size() <= f.combat.ids.size(): place(&"", Vector3.ZERO, 1.)
	for i in (f.combat.ids.size() if f.live else 3):
		var mat := ShaderMaterial.new()
		mat.shader = RIM
		plating.append(mat)
		f.skin(models[i+1], mat)
		exits.append(contact(i,Vector3(1.66,.07,.0))+X*.03)


func draw(t: float) -> void:
	var kick := gate(t,.49,.56,.61,.93)
	models[0].position -= X*kick*.15
	var start := f.muzzle if f.live else Vector3(f.muzzle.x-.61,0,0)
	var axis := X
	var reach := RANGE_UNITS
	if f.live:
		axis = start.direction_to(f.enemies.back())
		reach = start.distance_to(f.enemies.back())+2.
		for i in exits.size(): exits[i] = contact(i,Vector3(1.66,.07,.0))+axis*.03
	var pulse := gate(t,.49,.51,.56,.75)
	var burn := gate(t,.5,.54,.63,.97)
	f.flash(start+Y*.59,Color("bcdbff"),pulse*5.,3.25)
	use(RAIL,1)
	if burn > 0.:
		panel(f.muzzle-X*kick*.15,eye.x*.84,eye.y*.66,ICE,burn*1.32,4.)
	for lane in 4:
		var offset := Vector3(.0,(lane-1.5)*.128,(1.5-lane)*.137)
		var origin := start+offset
		var age := t-RELEASE-lane*STAGGER
		var lock := gate(t,.035+lane*.041,.37+lane*.04,.5,.58)
		var head := clampf(age/FLIGHT,0.,1.)
		var end := origin+axis*reach*head
		strip(origin,origin+axis*reach*smoothstep(.06,.44,t),.013,.009,ICE,lock*.81)
		if age < .0:
			continue
		if age < .36:
			var burst := exp(-age*23.)
			panel(origin,eye.x*(1.24+age),eye.y*1.48,ICE,burst*4.3,4.)
		if head <= 0.:
			continue
		var intensity := 1.-smoothstep(.11,.49,age)
		if intensity > 0.:
			strip(origin,end,.024,.021,SILVER,intensity*.87,1.)
			strip(origin,end,.122,.087,ICE,intensity*.19)
		if head < .999:
			strip(end-axis*minf(2.6,reach*head),end,.012,.042,WHITE,5.,1.)
			panel(end,eye.x*.67,eye.y*.51,SILVER,3.6,4.)
		_ion_trail(origin,end,lane,age)
	for i in exits.size():
		var dt := t-RELEASE-(exits[i]-start).dot(axis)*FLIGHT/reach
		for lane in 4:
			var age := dt-lane*STAGGER
			if age < 0. or age > .73:
				continue
			var p := exits[i]+Y*(lane-1.5)*.115
			var id := lane+i*4
			var drift := Field.radial(id)*(.23+age*.85)
			var back := p-X*(2.06+1.04*r(id+21)+age*1.44)+drift
			var gain := gate(age,-.01,.04,.09,.73)
			var width := .76+age+.23*r(id+17)
			strip(back,p,width,width,ICE,gain*.42,5.+id)
	use(SPALL,3)
	for i in exits.size():
		var age := t-RELEASE-(exits[i]-start).dot(axis)*FLIGHT/reach
		var shock := gate(age,-.018,.027,.08,.35)
		plating[i].set_shader_parameter("hit",shock*.24)
		if age >= 0.:
			models[i+1].position += shock*(Z*.044*sin(age*110.)+X*.105)
			_eject(i,age,shock)


func _ion_trail(origin: Vector3, end: Vector3, lane: int, age: float) -> void:
	var gain := gate(age,.0,.08,.45,2.52)*(.36+.64*exp(-age*1.96))
	if gain <= 0.:
		return
	# Phase follows the slug. The pressure tube unwinds in its wake.
	var points := PackedVector3Array()
	var span := origin.distance_to(end)
	# On the release tick the tiny flight distance can round to zero.
	if span < .00001: return
	var direction := origin.direction_to(end)
	var twist := 1.65+r(lane)*.71
	for j in 110:
		var u := j/109.
		var x := span*u
		var drift := maxf(0.,age-x*FLIGHT/RANGE_UNITS)
		var phase := x*twist+lane*2.41+sin(x*1.31+lane)-drift*3.7
		var radius := (.021+sqrt(drift)*.38)*(.84+.37*cos(1.3*x+lane))
		var curl := Y.rotated(direction,phase)*radius
		var lift := Y*drift*(.26+.17*sin(1.19*x+lane+age))
		points.append(origin+direction*x+curl+lift)
	path(points,.19+age*.21,.11+age*.13,ICE,gain*.69,3.+lane*.13)
	if age < .62:
		var tail := end-direction*minf(4.7,span)
		strip(tail,end,.65,.65,ICE,.64*(1.-smoothstep(.1,.62,age)),5.+lane)


func _eject(i: int, age: float, shock: float) -> void:
	var p := exits[i]+models[i+1].position-rest[i+1]
	f.flash(p+Y*.33+X*.34,Color("ff943f"),shock*4.2,2.44)
	for lane in 4:
		var dt := age-lane*STAGGER
		if dt < 0. or dt >= 1.91:
			continue
		var hole := p+Vector3(.04,(lane-1.5)*.108,(1.5-lane)*.113)
		var flare := 8.*exp(-dt*26.)+.46*exp(-dt*4.8)
		panel(hole,eye.x*.98,eye.y*.85,COPPER,flare,1.)
		for k in 28:
			var id := 157*i+lane*31+k
			var u := dt/(.33+r(id+62)*1.58)
			if u >= 1.:
				continue
			var dir := X+Y.rotated(X,k*2.4+lane)*(.13+r(id+36)*.91)
			var speed := .72+r(id+11)*3.43
			var travel := speed*(1.-exp(-dt*6.4))
			var tail := minf(travel,.017+(.19+r(id+103)*1.03)*exp(-dt*4.21))
			var end := hole+dir*travel-Y*u*u*1.48
			var width := .012+r(id+91)*.032
			strip(end-(dir-Y*u*u)*tail,end,width*.09,width,COPPER,(1.-u)*5.35)
