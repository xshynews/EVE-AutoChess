extends "geometry.gd"

const COIL := preload("megathron_singularity.gdshader")
const PLASMA := preload("megathron_plasma.gdshader")
const RESIDUE := preload("megathron_residue.gdshader")
const MINT := Color(.021,1.,.34)
const ICE := Color(.64,1.,.84)
const GOLD := Color(1.,.37,.034)
const FIRE := .95
const HIT := 1.2
const HEADING := Vector3(-.42,0,-1)
var bay: Vector3
var impact: Vector3
var coating := ShaderMaterial.new()


func arrange() -> void:
	# Keep the centers just inside two cells. Sample both endpoints on the GLBs.
	place("megathron",Vector3(-2.54,0,0),4.84)
	place("drake",Vector3(2.45,0,.1),3.9,HEADING)
	f.frame_camera(Vector3(-.6,.2,0),9.94,-20.,26.)
	bay = f.hardpoint(Vector3(-.04,.86,0))+Y*.24
	bay.z = f.caster.z
	impact = contact(0,Vector3(-.78,.37,.1))
	coating.shader = RESIDUE
	coating.render_priority = -1
	f.skin(models[1], coating)


func draw(t: float) -> void:
	if f.live: impact = contact(0,Vector3(-.78,.37,.1))
	var recoil := X*.17*gate(t,FIRE,1.035,1.1,1.52)
	var shove := X*.19*gate(t,HIT,1.29,1.37,1.94)
	models[0].position -= recoil
	models[1].position += shove
	var source := bay-recoil
	var hit := impact+shove
	var axis := source.direction_to(hit)
	var age := t-HIT
	var charge := gate(t,.04,.76,FIRE,1.12)
	var blast := gate(t,FIRE,1.04,HIT+.035,HIT+.29)
	var seal := gate(age,.035,.34,1.78,2.37)
	coating.set_shader_parameter("age",age)
	coating.set_shader_parameter("hit",hit)
	coating.set_shader_parameter("gain",seal)

	var reach := clampf((t-FIRE)/(HIT-FIRE),0.,1.)
	var head := source.lerp(hit,reach)
	var tail := source.lerp(hit,smoothstep(.05,.3,age))
	if blast > .001:
		use(PLASMA)
		strip(tail,head,.31,.39,WHITE,blast)
	use(COIL,1)
	if charge > .001:
		_compress(source,axis,charge)
	if blast > .001:
		_lance(tail,head,axis,blast)
	if t >= FIRE and t < FIRE+.64:
		_recoil(source,axis,t-FIRE)
	if age > 0. and age < 1.16:
		_melt(hit,axis,age)
	if seal > .001:
		_seal(f.enemies[0]+shove,seal)


func _compress(center: Vector3, axis: Vector3, power: float) -> void:
	var up := Z.cross(axis).normalized()
	var squeeze := smoothstep(.72,1.04,time)
	var size := .27+.48*power-.23*squeeze
	panel(center,eye.x*size,eye.y*size,MINT,power*1.65,1.)
	f.flash(center+Y*.24,MINT,power*3.2,2.35)
	# Successive turns race forward along the keel. Keep the central bore open.
	var spin := time*6.+time*time*5.
	for k in 3:
		var u := fposmod(time*1.52+k/3.,1.)
		var origin := center-axis*1.88*(1.-u)
		var radius := (1.21-.54*u)*(1.-.48*squeeze)
		var gain := power*sin(PI*u)
		for side in 2:
			var turn := PackedVector3Array()
			for j in 25:
				var a := spin+side*PI+j*.114
				turn.append(origin+up.rotated(axis,a)*radius+axis*(j*.008))
			path(turn,.014,.071,MINT,gain*1.74)
			path(turn,.005,.028,ICE,gain)
	for k in 8:
		var pts := PackedVector3Array()
		for j in 33:
			var u := j/32.
			var phi := TAU*k/8.+u*4.7-spin
			var radius := (1.37+.46*r(k)-.67*squeeze)*(1.-u)+.082
			var p := center+axis*(1.-u)*(-1.96 if k%2 else 1.51)
			pts.append(p+up.rotated(axis,phi)*radius)
		path(pts,.012,.06,MINT if k%3 else ICE,power*1.33)
	for k in 38:
		var u := fposmod(time*(1.36+r(k+5))+r(k),1.)
		var v := up.rotated(axis,k*2.4+u*1.44)*(1.32+r(k+11))+axis*(r(k+3)*4.-2.)
		var p := center+v*(1.-u)
		strip(p+(v-axis.cross(v)*(1.-u))*.16,p,.003,.034,ICE,power*sin(PI*u)*1.67)


func _recoil(source: Vector3, axis: Vector3, age: float) -> void:
	var side := axis.cross(Y).normalized()
	var plane := Basis(side,axis.cross(side),axis)
	for k in 3:
		var u := (age-.084*k)/.46
		if u < 0. or u >= 1.:
			continue
		var radius := .34+(1.93-.23*k)*(1.-exp(-u*3.6))
		var origin := source+axis*(.61+.33*k-u*1.75)
		f.ring(origin,radius,MINT,2.75*(1.-u),7,0.,plane)
		f.ring(origin,radius*.92,ICE,1.48*(1.-u),1,0.,plane)
	var flare := exp(-age*7.)
	f.flare(source,2.14,MINT,flare*3.2,.64)
	f.flash(source+axis*1.26+Y*.32,MINT,flare*6.,2.78)


func _lance(tail: Vector3, head: Vector3, axis: Vector3, power: float) -> void:
	# Keep a constant winding pitch as the tip travels, then peel off the tail.
	var up := axis.cross(Z).cross(axis).normalized()
	for k in 2:
		var strand := PackedVector3Array()
		for j in 65:
			var u := j/64.
			var p := tail.lerp(head,u)
			var phi := (p-bay).dot(axis)*4.18-time*21.+PI*k
			var radius := (.058+.376*sin(u*PI))*power
			strand.append(p+up.rotated(axis,phi)*radius)
		path(strand,.068,.103,MINT,power*1.74)
		path(strand,.012,.033,ICE,power*.75)
	panel(head,eye.x*.49,eye.y*.49,ICE,power,1.)
	f.flash(head+Y*.17,MINT,power*3.2,1.84)


func _melt(hit: Vector3, axis: Vector3, age: float) -> void:
	var flash := exp(-age*6.)
	var edge := hit-axis*.06+Y*.055
	f.flash(edge+Y*.27,GOLD,flash*8.,2.76)
	f.flare(edge,2.12,GOLD,flash*3.1,.83)
	panel(edge,eye.x*.85,eye.y*.85,GOLD,flash*1.73,1.)
	# A shearing pressure front and needle-like jets continue downrange.
	if age < .44:
		var sweep := 1.-exp(-age*10.)
		var lateral := eye.z.cross(axis).normalized()
		var fan := PackedVector3Array()
		for k in 49:
			var a := (k/24.-1.)*1.28
			var dir := (axis*cos(a)+lateral*sin(a)).normalized()
			var p := edge+dir*sweep*(2.43+.11*sin(a*16.))
			fan.append(p)
			var tip := edge+dir*(1.32+2.32*r(k+47))*sweep
			strip(tip-dir*(.27+1.27*r(k))*sweep,tip,.041,.003,GOLD,flash*2.86)
		path(fan,.038,.018,Color(1.,.64,.16),flash*2.71)
	for k in 86:
		var u := age/(.26+.89*r(k+73))
		if u >= 1.:
			continue
		var v := Field.radial(k+37)
		# Eject a sheet of molten metal across the impact plane, away from the gun.
		v = v.slide(axis)*(1.21+2.14*r(k))+Y*1.04+axis*(2.86*r(k+8)-.84)
		var tip := edge+v*(1.-exp(-age*5.))-Y*2.23*u*u
		var tangent := v*5.*exp(-age*5.)-Y*4.46*u*u/age
		var size := (.042+.077*r(k+51))*(1.-u*u)
		var tint := Color(1.,.084,.004).lerp(Color(1.,.89,.32),(1.-u)*r(k+31))
		strip(tip-tangent*.067,tip,.003,size*.62,tint,2.06*(1.-u))
		panel(tip,eye.x*size,eye.y*size,tint,3.2*(1.-u),2.)


func _seal(center: Vector3, power: float) -> void:
	# Two broken, counter-rotating bands clamp down around the damaged armor.
	var along := HEADING.normalized()
	var across := along.cross(Y)
	for side: float in [-1.,1.]:
		for k in 3:
			var pts := PackedVector3Array()
			for j in 21:
				var a := TAU*(k+j/26.)/3.+side*time*1.23
				var p := center+along*(2.06*cos(a))+across*(.97*sin(a))
				pts.append(p+Y*side*(.28+.18*sin(2.*a)))
			var tint := Color(.46,.036,1.) if side > 0. else Color(.135,.21,.88)
			path(pts,.017,.059,tint,power*1.45)
