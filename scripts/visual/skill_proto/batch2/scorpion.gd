extends "geometry.gd"


const JET := preload("scorpion_jet.gdshader")
const DEFLECTION := preload("scorpion_deflect.gdshader")
const ICE := Color(.09,.69,1.)
const UV_EDGE := Color(.53,.082,1.)
const SLOPE := .577350269 # tan(30 degrees)
var origin: Vector3
var sheet: MeshInstance3D
var spread := Basis.IDENTITY
var sheet_material: ShaderMaterial
var dishes: Array[Vector3] = []


func arrange() -> void:
	place("scorpion",Vector3(-6.15,0,0),5.55)
	place("hyperion",Vector3(4.75,.16,0),3.9,Vector3(-1,0,.19))
	place("drake",Vector3(4.7,.23,-3.8),3.36,Vector3(-1,0,.68))
	place("hurricane",Vector3(4.1,.08,3.55),3.5,Vector3(-1,0,-.75))
	f.frame_camera(Vector3(-.94,.08,0),17.15,-13.,49.)
	origin = f.hardpoint(Vector3(.9,.45,0))+Y*.13
	if f.live: origin = f.muzzle
	else: origin.z = 0.
	for side in [-1.,1.]:
		dishes.append(f.hardpoint(Vector3(.65,.65,side*.64)))
	# Build the five grids once. Their displacements and flow are entirely GPU driven.
	use(JET)
	sheet = f.fleet.get_child(-1)
	for layer in range(-2,3):
		_sheet(layer)
	finish()
	sheet_material = materials[JET]
	surfaces.erase(JET)
	materials.erase(JET)


func draw(t: float) -> void:
	if f.live:
		var reach := origin.distance_to(f.enemies[0])
		for p in f.enemies: reach = maxf(reach,origin.distance_to(p))
		var scale := (reach+2.)/12.
		spread = f.combat.shot_frame()*Basis.from_scale(Vector3(scale,1.,scale))
		sheet.transform = Transform3D(spread,origin-spread*origin)
	var spray := gate(t,.55,.76,2.15,3.2)
	sheet_material.set_shader_parameter("clock",t)
	# Five additive sheets share one field's radiance in combat.
	sheet_material.set_shader_parameter("gain",spray*.83 / (5. if f.live else 1.))
	use(DEFLECTION,2)
	var charge := gate(t,.02,.49,2.1,2.18)
	for dish in dishes:
		_arc(dish,origin,charge,21.+dish.z)
		panel(dish,eye.x*.74,eye.y*.92,ICE,charge*.84,2.)
	for side in [-1.,1.]:
		var limit := origin+spread*Vector3(1,0,side*SLOPE)*10.65*smoothstep(.04,.5,t)
		strip(origin,limit,.012,.006,ICE,gate(t,.02,.42,.58,1.2)*.95)
		for k in 8:
			_shear(t,k,side,spray)
	panel(origin,eye.x*1.54,eye.y*2.26,ICE,charge*1.81,2.)
	f.flash(origin+Y*.65,Color("599aff"),6.8*charge,4.55)
	for i in f.enemies.size():
		_deflect(i,t)
	for i in 174:
		var u := fposmod(t*(.37+.52*r(i+97))+r(i),1.)
		var v := r(i+234)*2.-1.
		var dir := spread*Vector3(1.,0,v*SLOPE)
		var p := origin+dir*u*12.+Y*sin(u*17.+i)*u*.69
		var life := gate(t,.55+u*.38,.69+u*.38,2.09+u*.33,2.25+u*1.35)
		var len := (.08+r(i+52)*.96)*(.12+.88*spray)
		strip(p-dir*len,p,.001,.009+r(i+231)*.015,ICE.lerp(UV_EDGE,absf(v)),life*(1.-u)*1.62)


func _sheet(layer: int) -> void:
	# Each pleated sheet has its own phase and transverse displacement.
	for i in 48:
		var u := i/48.
		var v := (i+1)/48.
		for j in 16:
			var a := j/16.
			var b := (j+1)/16.
			var start := origin+X*(12.*u)
			var stop := origin+X*(12.*v)
			var left := Z*12.*SLOPE*(2.*a-1.)
			var right := Z*12.*SLOPE*(2.*b-1.)
			vertex(start+left*u,u,a,WHITE,1.,layer)
			vertex(start+right*u,u,b,WHITE,1.,layer)
			vertex(stop+left*v,v,a,WHITE,1.,layer)
			vertex(stop+left*v,v,a,WHITE,1.,layer)
			vertex(start+right*u,u,b,WHITE,1.,layer)
			vertex(stop+right*v,v,b,WHITE,1.,layer)


func _shear(t: float, k: int, side: float, spray: float) -> void:
	var pts := PackedVector3Array()
	var u := fposmod(t*.71+r(k),1.)
	var start := maxf(0.,maxf((t-2.10)*.86,u-.47))
	var end := minf((t-.55)*2.6,u)
	if end <= start:
		return
	for j in 31:
		var d := lerpf(start,end,j/30.)
		var phi := d*23.-t*12.+k
		pts.append(origin+spread*Vector3(11.6,cos(phi)*.65,side*(5.78+.47*sin(phi)+.46*r(k)))*d)
	path(pts,.009,.089,UV_EDGE,spray*sin(u*PI)*1.32,1.)


func _arc(a: Vector3, b: Vector3, gain: float, seed_id: float) -> void:
	var pts := PackedVector3Array()
	for j in 18:
		var u := j/17.
		pts.append(a.lerp(b,u)+Field.radial(j+floor(time*19.)*33.+seed_id)*sin(u*PI)*.22)
	path(pts,.055,.009,ICE,gain*2.65)
	path(pts,.14,.05,UV_EDGE,gain*.38)


func _deflect(i: int, t: float) -> void:
	var p := f.enemies[i]
	var dir := origin.direction_to(p)
	var side := dir.cross(Y).normalized()
	var hit := .82+i*.063
	var gain := gate(t,hit,hit+.12,2.41+i*.04,3.26)*(1. if i == 0 else .48)
	if gain < .001:
		return
	var anchor := f.combat.contact(i) if f.live else p-dir*(1.88 if i == 0 else 1.23)+Y*.22
	f.flash(anchor+Y*.46,Color("89dfff"),gain*7.,3.6)
	panel(anchor,eye.x*1.81,eye.y*2.17,ICE,gain*1.41,2.)
	for s in [-1.,1.]:
		for k in 7:
			var phi := k*.44+t*2.7
			var points := PackedVector3Array()
			for j in 36:
				var u := j/35.
				var span := sqrt(u)*(1.73+.49*sin(phi)+.18*sin(u*(11.+r(k)*5.)-t*7.+k*.63))
				var q: Vector3 = anchor+dir*((4.2+r(k)*1.65)*u-.09*k)+s*side*span
				q.y += .48*cos(phi+u*4.)+.22*sin(u*16.-7.*t)
				points.append(q)
			path(points,.14,.32,ICE if k<4 else UV_EDGE,gain*(.21 if f.live else .71),1.)
		var pulse := pow(.5+.5*sin(24.*t+5.*i+s),2.)
		_arc(p+Y*.63,anchor+dir*2.51+side*s*1.76,gain*pulse,i+s)
