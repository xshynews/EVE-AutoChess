extends "shot.gd"

const ARC := preload("ferox_stretch.gdshader")
const NODE := preload("ferox_outburst.gdshader")
const STUN := preload("ferox_collapse.gdshader")
# res:/texture/fx/lightnings/ from the supplied Serenity ResFiles cache.
# Both DXT5 mip chains are preserved. The 2x2 atlas is also bound by
# res:/dx9/model/turret/structure/doomsday/doomsdaylightning_02_st.black.
# lightning_07d.dds        91/9148f8003911c9ee_64930baf1efa113245213e6b4dece28d
# lightning_atlas_02.dds   ba/ba13f4e13e1aeab1_63637546088b8746a3b6408fa7193ba0
const LIGHTNING := preload("lightning_07d.ctex")
const ATLAS := preload("lightning_atlas_02.ctex")
const ICE := Color("6ee2ff")
const BLUE := Color("416bff")
const FIRST := .66
const STEP := .371
const TRANSIT := .112
# Serenity res:/dx9/model/turret/chain/l/chain_l01_t1_fx_stretch_01a.black
# Firing_CS / StateControlCurve, Translate_Electricity_Forward and
# dest_flare_center_scale. Time and value pairs, sampled linearly here.
const POWER := [Vector2(.7,3),Vector2(.71,3),Vector2(1.0554,1),Vector2(1.3636,1),
	Vector2(1.4526,2.0601),Vector2(1.871,.25),Vector2(1.8777,.8758),Vector2(2.4091,.8758),
	Vector2(2.4651,.4313),Vector2(2.5092,.4281),Vector2(2.5476,0)]
const TRAVEL := [Vector2(.5,-.25),Vector2(.6052,-.0552),Vector2(1.,.25),
	Vector2(2.0413,.25),Vector2(2.3805,.4175),Vector2(2.7868,.5)]
const FLASH := [Vector2(.699,1),Vector2(.701,4),Vector2(.8061,1.3271),Vector2(.9,1)]
# Jump_CS / Brightness and Dest_Flare_Brightness (half-second keys).
const BRIGHTNESS := [29.7054,29.7054,24.,24.,20.,20.]
const DEST := [1.,1.,.75,.75,.5,.5]
var conductors: Array[Vector3] = []
var route: Array[int] = []
var corona: MeshInstance3D
var breech: Vector3


func _curve(keys: Array, time: float) -> float:
	for i in range(1,keys.size()):
		var a: Vector2 = keys[i-1]
		var b: Vector2 = keys[i]
		if time <= b.x:
			return lerpf(a.y,b.y,clampf(inverse_lerp(a.x,b.x,time),0.,1.))
	return keys.back().y


func _offset(i: int, t: float) -> Vector3:
	if f.live: return Vector3.ZERO
	var drift := smoothstep(.95,1.61,t)
	return (Z*.87 if i == 2 else X*.25 if i == 1 else Vector3.ZERO)*drift


func arrange() -> void:
	place("ferox",Vector3(-2.57,0,.45),4.93,Vector3(1,0,-.32))
	place("brutix",Vector3(4.24,0,-2.18),3.17,Vector3(-1,0,.28))
	place("caracal",Vector3(1.44,0,2.76),2.68,Vector3(-1,0,-.31))
	place("rupture",Vector3(6.62,0,2.53),2.61,Vector3(-1,0,.31))
	f.frame_camera(Vector3(1.51,.22,.56),14.64,3.,36.)
	breech = deck(0,Vector3(.79,.44,-.17))
	for i in 3:
		conductors.append(deck(i+1,Vector3(-.31,.87,.32))+Y*.034)
	# Re-evaluate range at each launch. As the wing drifts, the second
	# long leg changes sides and the fourth transfer revisits the first hull.
	var last := -1
	for k in 5:
		var time := .49 if k == 0 else FIRST+.08+STEP*(k-1)
		var origin := f.caster if last < 0 else f.enemies[last]+_offset(last,time)
		var far := 0.
		for i in f.enemies.size():
			var dist := origin.distance_to(f.enemies[i]+_offset(i,time))
			if dist > far and dist <= 3.*f.CELL:
				far = dist
				last = i
		route.append(last)
	corona = attach(SphereMesh.new(),STUN)


func _node(p: Vector3, dt: float, k: int) -> void:
	if dt < 0. or dt >= 1.14:
		return
	var g := (1.-smoothstep(.08,1.14,dt))*float(DEST[mini(k, DEST.size()-1)])
	var size := _curve(FLASH,.7+dt)
	var mat := f.layer(NODE,p,f.view.basis,Vector3.ONE*(1.15+.17*size),g)
	mat.set_shader_parameter("atlas",ATLAS)
	mat.set_shader_parameter("frame",int(dt*18.+k)%4)
	f.flare(p,1.06+.22*size,ICE,g*1.62,.88)
	f.flash(p+Y*.32,BLUE,g*3.7,2.46)
	f.burst(p,dt*1.86,ICE,46,1.63,51+k)
	for i in 9:
		var v := f.radial(i+k*23)
		var points := PackedVector3Array()
		for j in 9:
			points.append(p+v*j*.136+f.radial(i*19+j+floorf(dt*21.))*.125)
		f.ribbon(points,.042,ICE,g*1.14,1.,0.)


func _chain(a: Vector3, b: Vector3, age: float, k: int) -> void:
	if age <= 0. or age > 1.32:
		return
	# Compress Firing_CS's active interval for the board. Keep the leader,
	# the hotter restrike and the stepped tail at their source ratios.
	var play := .7+age*1.4
	var energy := _curve(POWER,play)*float(BRIGHTNESS[mini(k, BRIGHTNESS.size()-1)])/29.7054
	var end := a.lerp(b,minf(age/TRANSIT,1.))
	var axes := along(a,end)
	var m := f.layer(ARC,(a+end)*.5,axes,Vector3(a.distance_to(end)*.5,.93,1.),energy*.82)
	m.set_shader_parameter("bolt",LIGHTNING)
	m.set_shader_parameter("travel",_curve(TRAVEL,play))
	m.set_shader_parameter("leg",float(k))
	var tick := floorf(age*22.)+k*131.
	for i in 7:
		var points := PackedVector3Array()
		var start := .54*f.rand01(tick+i)
		var width := .26+.49*f.rand01(tick+i*31)
		var signum := 1. if i%2 else -1.
		for j in 24:
			var u := j/23.
			var bend := sin(PI*u)*signum*(width+.26*sin(13.*u+tick+i))
			var offset := axes.y*bend+f.radial(tick+24*i+j)*.116
			points.append(a.lerp(end,lerpf(start,minf(1.,start+.52),u))+offset)
		f.ribbon(points,.041,ICE if i%3 else BLUE,energy*.69,.81,.14,.068)


func draw(t: float) -> void:
	if f.live:
		route.clear()
		conductors.clear()
		f.enemies.clear()
		for id in f.combat.ids:
			route.append(f.combat.ids.find(id))
			conductors.append(f.combat.contact(route.size()-1,Vector3(-.31,.87,.32))+Y*.034)
			f.enemies.append(f.combat.point(id))
	if route.is_empty():
		corona.visible = false
		return
	for i in 3:
		hulls[i+1].position = rest[i+1]+_offset(i,t)
	var launch := f.window(t,.03,.46,.52,1.03)
	var a := breech
	var b := conductors[route[0]]
	var u := clampf((t-.49)/.17,0.,1.)
	var slug := a.lerp(b,u)
	f.flare(a,2.18,ICE,launch*2.1)
	f.flash(a+Y*.15,BLUE,launch*3.,2.48)
	for j in 23:
		var dir := f.radial(j)
		var p := a+dir*(1.42-.98*launch)
		f.segment(p,p-dir*.31,.037,ICE,launch*1.45)
	if u > 0.:
		var g := pow(1.-smoothstep(.68,2.72,t),2.61)
		f.segment(a,slug,.19,BLUE,g*1.57,.68)
		for side in [-1.,1.]:
			var shift: Vector3 = Y*.092*side
			f.segment(a+shift,slug+shift,.044,ICE,g*1.8,.77)
		if u < 1.:
			f.segment(slug-.94*a.direction_to(b),slug,.29,Color.WHITE,4.9)
			f.flare(slug,1.32,ICE,2.71)
	var residual := f.window(t,.57,.66,1.71,2.82)
	f.flash(a+Y*.31,BLUE,residual*1.56,2.71)
	f.flare(a,1.39,BLUE,residual*.74)
	_node(b,t-FIRST,0)
	var visits := PackedInt32Array()
	visits.resize(maxi(5, f.enemies.size()))
	visits[route[0]] = 1
	corona.visible = false
	for k in range(1,route.size()):
		var i := route[k]
		var p := conductors[i]+_offset(i,t)
		var age := t-FIRST-.08-STEP*(k-1)
		_chain(b,p,age,k)
		_node(p,age-TRANSIT,k)
		f.flare(p,1.03,ICE,f.window(age,.1,.21,.86,1.37)*.77)
		b = p
		visits[i] += 1
		var dt := age-TRANSIT
		if (visits[i] == 3 or (f.live and f.combat.stunned.has(f.combat.ids[i]))) and dt >= 0. and dt < 1.32:
			var collapse := smoothstep(.65,1.14,dt)
			corona.visible = true
			corona.position = f.enemies[i]+_offset(i,t)
			corona.scale = Vector3(3.93,1.47,2.94)*(1.27-.97*collapse)
			corona.material_override.set_shader_parameter("clock",dt)
			corona.material_override.set_shader_parameter("gain",f.window(dt,0.,.12,.92,1.22))
			f.flare(p,1.88,ICE,f.window(dt,.83,1.,1.05,1.32)*2.26)
