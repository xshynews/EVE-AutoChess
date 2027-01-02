extends "res://scripts/visual/skill_proto/batch_field.gd"

const SHIPS := ["abaddon","scythe","dominix","exequror","augoror","rokh"]
const LENGTHS := [3.4,3.4,3.6,3.8,3.4,3.8]
var imperial_exit := Vector3(11.25,0,.18)
const SEAL_BREAK := 1.008
const SHARD_STEP := .056
var mouth := Vector3(-2.06,.08,0)
var hive := Vector3(3.2,0.,0.)
var hive_entry := hive-Vector3.RIGHT*1.18
const HIVE_ARRIVAL := 1.15
const Drone := preload("res://scripts/visual/skill_proto/drone.gd")
const FLIGHT := .16
# Separate feeds on the heavy drone. The V3 renderer reads the same releases.
const FIRE_MS := [
	[940, 1047, 1204, 1298, 1454, 1565, 1699, 1837, 1979, 2133, 2275, 2417, 2559, 2682, 2831, 2939, 3061, 3175],
	[999, 1128, 1249, 1378, 1503, 1631, 1762, 1892, 2063, 2218, 2363, 2503, 2607, 2749, 2878, 3007, 3127],
]
var salvo := Vector3(4.9,.0,0.)
const EMP_IMPACTS_MS := [1184, 1348, 1512, 1676, 1840]

var skill := -1
var playing := true
var drone: Drone
var contact_vertex: Vector3


func _ready() -> void:
	if live: return
	build_field()
	select_skill(0)


func select_skill(index: int) -> void:
	if index != skill:
		skill = index
		for child in fleet.get_children():
			fleet.remove_child(child)
			child.queue_free()
		hulls.clear()
		enemies.clear()
		mounts.clear()
		_stage()
	t = 0.
	playing = true
	advance(0.)


func _stage() -> void:
	match skill:
		0:
			place(SHIPS[skill],Vector3(-9.55,0,0),6.35,Vector3.RIGHT)
			place("brutix",Vector3(-3.92,.15,-.14),3.28,Vector3(-1,0,.1))
			place("drake",Vector3(.77,-.06,.21),3.62,Vector3(-1,0,-.18))
			place("hyperion",Vector3(5.65,.13,.1),4.0,Vector3.LEFT)
			frame_camera(Vector3(-.6,-.19,0),25.15,-31.,35.)
		1:
			place(SHIPS[skill],Vector3(-8.36,0,0),5.88,Vector3.RIGHT)
			place("megathron",Vector3(8.55,.08,0.),4.58,Vector3.LEFT)
			place("drake",Vector3(1.84,-.06,5.35),3.29,Vector3(-1,0,-.43))
			place("brutix",Vector3(-1.48,.1,-7.5),3.28,Vector3(-1,0,.53))
			for flank in [-.62,.62]:
				mounts.append(hardpoint(Vector3(-.26,.76,flank)))
			frame_camera(Vector3(-.92,.25,0),23.,-23.,34.)
		2:
			place(SHIPS[skill],Vector3(-7.42,0,0),4.78,Vector3.RIGHT)
			place("hurricane",hive+Vector3(-.2,.03,-2.44),2.78,Vector3.LEFT)
			place("caracal",hive+Vector3(2.48,.1,.0),2.82,Vector3.FORWARD)
			place("harbinger",hive+Vector3(.14,.0,2.47),2.73,Vector3.LEFT)
			mounts.append(hardpoint(Vector3(-.19,1.,-.12)))
			drone = Drone.new("thunderchild",3.43,Color("bedadc"),JADE)
			drone.route(_flight,.19,3.96,.21)
			fleet.add_child(drone)
			frame_camera(Vector3(-1.61,.32,0),18.79,-26.,39.)
		3:
			place(SHIPS[skill],Vector3(-7.82,0.,0.),5.95,Vector3.RIGHT)
			place("hurricane",Vector3(-3.13,.3,-6.13) if board_preview else Vector3(4.,.3,-6.13),4.07,Vector3(1,0,.09))
			place("hyperion",Vector3(-2.19,.05,0.) if board_preview else Vector3(8.18,.05,0.),4.27,Vector3.RIGHT)
			place("drake",Vector3(-3.31,.12,5.18) if board_preview else Vector3(3.64,.12,5.18),3.96,Vector3(1,0,-.07))
			place("brutix",Vector3(.25,.0,3.35),3.42,Vector3(-.26,0.,-1.))
			if not live: contact_vertex = _dorsal(hulls[4])
			for flank in [-.42,0.,.42]:
				mounts.append(hardpoint(Vector3(.34,.92,flank)))
			frame_camera(Vector3(-.86,.3,0),22.2,-19.,38.)
		4:
			place(SHIPS[skill],Vector3(-1.,0.,0.),5.48,Vector3.RIGHT)
			place("omen",caster+Vector3(-5.18,.0,-4.22),3.84,Vector3(1,0,.17))
			place("prophecy",caster+Vector3(4.18,.06,-7.12),3.78,Vector3(1,0,-.28))
			place("harbinger",caster+Vector3(7.7,-.12,.59),4.08,Vector3.RIGHT)
			place("maller",caster+Vector3(1.4,-.04,5.67),3.69,Vector3(1.,0,.32))
			for s in [-.37,.37]:
				mounts.append(hardpoint(Vector3(-.93,.1,s)))
			frame_camera(Vector3(-.58,.05,.12),22.5,-22.,39.)
		5:
			place(SHIPS[skill],Vector3(-8.24,0.,0.),7.04,Vector3.RIGHT)
			place("hurricane",salvo+Vector3(1.99,0.,-2.95),3.55,Vector3.LEFT)
			place("brutix",salvo+Vector3(-2.12,.12,-2.51),3.27,Vector3(-1.,0,.25))
			place("hyperion",salvo+Vector3(.14,.04,-.03),3.66,Vector3.LEFT)
			place("drake",salvo+Vector3(2.43,.13,2.89),3.41,Vector3(-1.,0,-.3))
			place("megathron",salvo+Vector3(-2.13,-.05,2.63),3.58,Vector3.LEFT)
			for i in 5:
				mounts.append(hardpoint(Vector3(-.66+.279*i,.94,.12)))
			frame_camera(Vector3(-1.26,.76,0.),23.,-23.,35.)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match event.keycode:
		KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6:
			select_skill(event.keycode-KEY_1)
		KEY_SPACE:
			select_skill(skill)
		KEY_R:
			t = 0.
			playing = false
			advance(0.)


func _process(delta: float) -> void:
	if playing:
		advance(delta)
		if t > LENGTHS[skill]+.6:
			select_skill(skill)


func advance(delta: float) -> void:
	if live:
		imperial_exit = combat.destination()
		mouth = combat.destination() if not combat.movement.is_empty() else muzzle + Vector3.RIGHT*2.
		hive = combat.destination()
		hive_entry = hive
		salvo = to_local(combat.first.to / Binding.METRES)
	t += delta
	begin_shot()
	match skill:
		0: _imperial_strike()
		1: _wormhole()
		2: _enhanced_drone()
		3: _repair()
		4: _logistics()
		5: _barrage()
	end_shot([0,0,0,3,4,0][skill])


func _imperial_strike() -> void:
	follow(Vector3(6.3,.12,0),6.57,smoothstep(1.08,2.13,t))
	blink(hulls[0],imperial_exit,.65,.9,AMBER,GOLD,0,.0)
	var target := combat.target() if live else enemies[2]
	var impact := target+Vector3(.0,.74,.22)
	var mark := window(t,.01,.33,.92,1.025)
	var radius := 2.39+.68*(1.-smoothstep(.05,.37,t))
	ring(ground(target),radius,GOLD,mark*.66,3,t*.06)
	_transit_edges()
	flash(target+Vector3.UP*1.36,AMBER,mark*2.1,3.8)
	overlay(hulls[0],caster,GOLD,window(t,.0,.48,.64,.69),1.-t*1.57,false)
	for i: int in range(1,combat.ids.size()) if live else range(2):
		var p := combat.target(i) if live else enemies[i]
		var age := t-.89-i*.079
		if age < 0.:
			continue
		var u := clampf(age/.74,.0,1.)
		var hit := exp(-age*3.52)
		var contact := p+Vector3.UP*.47
		shield(p,Vector3(2.01,1.24,1.25),SKY,1.18*hit,u,1.2,i)
		ring(p,.3+sqrt(u)*2.16,FROST,1.35*(1.-u),1,0.,TRANSVERSE)
		flare(contact,2.67,AMBER,hit*1.41)
		flash(contact+Vector3.UP*.59,GOLD,hit*4.,3.8)
		burst(contact,age/.8,AMBER,39,2.92,i,Vector3.RIGHT*.5)
		for k in 3:
			var end := contact+Vector3((k-1.)*1.54,.37,1.12)
			fork(contact,end,k+4*i,.061,FROST,hit)
	motes(target,AMBER,window(t,1.16,1.46,2.31,3.37),Vector3(2.43,2.51,1.72),37,63)
	var age := t-SEAL_BREAK
	if age < 0.:
		return
	var fire := exp(-age*4.53)
	flare(impact,5.28,GOLD,fire*2.22,0.)
	flash(impact+Vector3.UP*1.13,AMBER,9.*fire,6.)
	ring(target,.52+4.92*(1.-exp(-age*4.6)),GOLD,2.31*exp(-age*3.07),1)
	ring(ground(target),.38+4.89*(1.-exp(-age*3.03)),AMBER,1.95*exp(-age*2.69),1)
	shield(target,Vector3(2.32,1.42,1.34),GOLD,fire*.93,age*2.,.42,0)
	for j in 3:
		var split := age-j*SHARD_STEP
		burst(impact,split/.92,AMBER if j else GOLD,38,4.93-j*.52,23+j)
	var scorch := layer(ASH,ground(target),HORIZONTAL,Vector3.ONE*2.71,.55*window(age,.0,.2,.58,2.4))
	scorch.set_shader_parameter("ignition",fire)


func _transit_edges() -> void:
	# Carry two arcing edges with the transit, leaving a narrow lane
	# through which the two blue shield breaks remain visible.
	var rush := window(t,.64,.71,.894,SEAL_BREAK)
	if rush > .001:
		var head := clampf((t-.65)/.25,0.,1.)
		for s: float in [-1.,1.]:
			var path := PackedVector3Array()
			for k in 21:
				var u := head*k*.05
				var lift := sin(PI*u)
				path.append(caster.lerp(imperial_exit,u)+Vector3(0,.56+lift*.98,s*lift*2.36))
			ribbon(path,.158,AMBER,rush*1.61,.05)
			flare(path[-1],1.98,GOLD,rush*1.63)


func _wormhole() -> void:
	follow(Vector3(-3.06,.0,0),4.78,smoothstep(1.4,2.62,t))
	var far := enemies[0]
	if live and not combat.movement.is_empty():
		far = combat.origin()
		hulls[1].origin = far
	var open := window(t,.0,.68,1.54,2.38)
	var snap := window(t,.69,.79,1.5,2.12)
	var tunnel := window(t,.17,.75,1.47,2.06)
	var spin := t*.53
	overlay(hulls[0],caster,LILAC,.74*open,fposmod(t*1.22,1.),false)
	for i in 2:
		var side := 1. if i else -1.
		var a := mounts[i]
		var b := a+Vector3(1.33,1.64,1.42*side)
		var d := muzzle+Vector3(.29,.52,side*open*1.12)
		var c := d+Vector3(-.32,.78,side*.68)
		var u := fposmod(t*1.91+i*.5,1.)
		curve(a,b,c,d,.0,1.,.056,VIOLET,.89*open,.62)
		curve(a,b,c,d,maxf(.0,u-.28),u,.085,ION,open)
		flare(d,.78,LILAC,open)
		flash(a+Vector3.UP*.81,VIOLET,open*2.4,3.9)
	sigil(muzzle+Vector3.RIGHT*.28,1.67*open,LILAC,open*.61,4,spin,TRANSVERSE)
	sigil(muzzle+Vector3.RIGHT*.52,1.29*open,ION,open*.48,5,-spin,TRANSVERSE)
	for j in 2:
		var p := far if j else mouth
		var dir := -1. if j else 1.
		var axes := view.basis.rotated(Vector3.UP,dir*.51)
		var radius := (.74+1.07*open+.86*snap)*open
		if j == 0:
			radius *= 1.-.49*smoothstep(1.42,1.74,t)
		if radius > .01:
			var gate := p-axes.z*.44
			var lens := layer(LENS,gate,axes,Vector3.ONE*radius*1.6,.93*snap)
			lens.render_priority = -8
			lens.set_shader_parameter("spin",dir)
			var mat := layer(VORTEX,gate,axes,Vector3.ONE*radius*1.6,open*(.34+snap*.53))
			mat.set_shader_parameter("spin",dir)
			sigil(gate,radius*1.13,LILAC,open*.62,4,dir*spin,axes)
			sigil(gate,radius*.71,ION,open*.48,5,-dir*spin,axes)
			flash(p+Vector3.UP*1.68,VIOLET,open*3.33,5.4)
		for k in 68:
			var u := fposmod(rand01(k)+t*.88,1.)
			var ang := dir*(u*3.13+k*2.4)
			var r := radius*(1.-u*.7)+2.9*(1.-u)
			var v := axes*Vector3(cos(ang),sin(ang),.21*sin(ang*3.))
			var at := p+v*r
			var dust := sin(PI*u)*window(t,.2,.6,1.91,2.98)
			segment(at,at+(axes.z.cross(v)*dir-v*.58)*.24,.045,LILAC,dust)
	for i in 12:
		var points := PackedVector3Array()
		for k in 73:
			var u := k/72.
			var a := TAU*i/12.+u*TAU*(.46+snap*.83)-t*(1.93+snap*2.05)
			var r := (1.22+rand01(i)*1.65)*tunnel*(1.-sin(u*PI)*snap*.65)
			points.append(far.lerp(mouth,u)+Vector3(0.,r*cos(a),r*sin(a)))
		ribbon(points,.044+.052*rand01(i+53),ION if i%4==0 else VIOLET,tunnel*(.3+.65*snap),.51,.75,.12)
	blink(hulls[1],mouth,1.15,1.44,VIOLET,LILAC,2,.36)
	var pinch := smoothstep(1.15,1.5,t)
	overlay(hulls[1],far,ION,.67*window(t,1.14,1.17,1.37,1.5),pinch,true,1.-pinch)
	var age := t-1.44
	if age < 0.:
		return
	var power := exp(-age*4.78)
	cross_flare(mouth+Vector3.UP*.54,3.84,LILAC,power*1.62)
	shield(mouth,Vector3(2.61,1.37,1.49),ION,1.36*power,age*2.16,0,0)
	burst(mouth,age/.81,LILAC,62,3.51,129)
	var priority := window(age,.005,.125,1.69,1.96)*(.91+.09*cos(age*5.6))
	var lock_size := 2.71+.43*(1.-smoothstep(.0,.27,age))
	priority_lock(mouth,lock_size,priority)
	flash(mouth+Vector3(.0,1.6,.4),FIRE,priority*1.62,4.)


func _enhanced_drone() -> void:
	follow(Vector3(3.87,.26,.0),4.25,smoothstep(1.25,2.04,t))
	var bay := mounts[0]
	var launch := window(t,.0,.28,.51,.83)
	flash(bay+Vector3.UP*.6,JADE,launch*3.4,4.)
	sigil(bay,.84+.48*launch,JADE,launch*.54,4,-t*.67)
	flare(bay,2.86,JADE,launch*1.41)
	burst(bay,(t-.25)/.55,TEAL,28,2.2,61,Vector3.UP*.96)
	blink(hulls[0],hive_entry,.79,HIVE_ARRIVAL,TEAL,JADE,2,.35,true)
	_fly_drone()
	var radius := combat.cell() if live else CELL
	var area := window(t,.44,.81,2.13,3.53)
	sigil(ground(hive),radius*1.1,ION,area*.46,3,t*.093)
	# Let the jump corona open before the blue EMP expands.
	var age := t-HIVE_ARRIVAL-.13
	if age < 0.:
		return
	var u := 1.-exp(-age*7.58)
	var power := exp(-age*2.74)
	dome(ground(hive),radius*1.29*u,4.21*u,ION,1.22*power)
	ring(hive,radius*1.41*u,ION,power*2.03,1,t*.13)
	ring(ground(hive),radius*2.29*(1.-exp(-age*4.17)),TEAL,1.67*power,1)
	flash(hive_entry+Vector3.UP*1.51,TEAL,power*4.,5.)
	for i in enemies.size():
		var p := enemies[i]
		var point := p+Vector3.UP*.47
		var life := window(age,.04,.12,.96,1.29)
		stun(p,life,i,.94,ION)
		fork(hive_entry+Vector3.UP*.77,point,i,.107,ION,life*(.43+power))
		fork(point,enemies[(i+1)%enemies.size()]+Vector3.UP*.54,i+17,.067,SKY,life*.63)
		burst(point,(age-.082)/.81,ION,29,2.22,78+i)
		flash(point+Vector3.UP*.3,SKY,life*1.57,2.7)
		flare(point,1.64,ION,power)


func _drone_orbit(time: float) -> Vector3:
	var angle := (time-1.13)*2.27-PI*.5
	return hive_entry+Vector3(4.41*cos(angle),2.74+.46*cos(2.*angle),3.69*sin(angle))


func _flight(time: float) -> Vector3:
	if time < 1.13:
		return Drone.transfer(mounts[0],mounts[0]+Vector3(1.87,3.64,-2.81),
				_drone_orbit,1.13,.94,maxf(0.,(time-.19)/.94))
	return _drone_orbit(time)


func _fly_drone() -> void:
	drone.fly(self,t,.32)
	if not drone.visible:
		return
	sigil(drone.position-Vector3.UP*.39,1.57,JADE,.46*smoothstep(.19,.4,t),4,t*.81)
	for i in 2:
		var side := 2.*i-1.
		for k: int in FIRE_MS[i].size():
			var fire: float = FIRE_MS[i][k]*.001
			var age := t-fire-FLIGHT
			if t < fire:
				break
			if age > .25:
				continue
			var hit := enemies[(i+k/3)%enemies.size()]+Vector3(.23*cos(k*2.4),.4,.18*sin(k*2.4))
			if age < 0.:
				var u := (t-fire)/FLIGHT
				var gun := drone.port(drone.pose_at(fire),side)
				flare(drone.port(drone.transform,side),.85,WHITE,2.4*exp(-u*5.))
				var tip := gun.lerp(hit,u)
				var tail := gun.lerp(hit,maxf(0.,u-.46))
				segment(tail,tip,.148,JADE,1.62)
				segment(tail,tip,.052,WHITE,2.73,.29)
				flare(tip,.48,TEAL,1.7)
			else:
				var power := exp(-age*18.)
				flare(hit,1.38,JADE,power*2.2)
				flash(hit+Vector3.UP*.21,TEAL,power*1.9,2.4)
				burst(hit,age/.25,TEAL,13,1.57,66+k*2+i,Vector3.UP*.44)


func _dorsal(h: Hull) -> Vector3:
	var best := -INF
	var socket := Vector3.ZERO
	for mesh in h.parts:
		for i in mesh.mesh.get_surface_count():
			var points: PackedVector3Array = mesh.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			for v in mesh.global_transform*points:
				var p: Vector3 = v-h.origin
				var score := p.y-.49*(p.x*p.x+p.z*p.z)
				if score > best:
					best = score
					socket = p
	return socket


func _repair() -> void:
	var a := mounts[1]+Vector3.UP*.15
	var unfold := window(t,.0,.54,2.69,3.28)
	var links := window(t,.55,.73,2.62,3.22)
	var pulse := fposmod(t*1.75,1.)
	var feed := unfold*(.76+.43*pow(1.-pulse,2.))
	for j in 3:
		var lift := unfold*Vector3.UP*(.24+j*.23)
		sigil(a+lift,(1.31-j*.26)*unfold,JADE,feed*.53,4,t*(.34 if j%2 else -.32))
	flare(a,2.23,JADE,feed*1.45)
	flash(a+Vector3.UP*.72,JADE,unfold*3.8,4.)
	overlay(hulls[0],caster,JADE,feed*.68,1.-pulse,false)
	for i in (combat.ids.size() if live else 3):
		if live and not combat.is_active(combat.ids[i]): continue
		var ally: Vector3 = combat.target(i) if live else enemies[i]
		var hull = hulls[mini(i+1, hulls.size()-1)]
		var radii: Vector3 = combat.radii(combat.ids[i]) if live else hull.bounds.size*.5
		if board_preview and i == 1:
			# Leave a ship-wide lane between the two hulls for the crossing Brutix.
			ally = Vector3(2.24,.05,6.1)
			hull.pose(ally)
		var emitter := mounts[i % mounts.size()]+Vector3.UP*.15
		var d := ally+Vector3.UP*.53
		var b := emitter.lerp(d,1./3.)+Vector3.UP*.22
		var c := emitter.lerp(d,2./3.)+Vector3.UP*.16
		var mark := window(t,.05+i*.079,.35+i*.084,2.52,3.16)
		var reach := radii[radii.max_axis_index()]*1.14+.34*(1.-mark)
		sigil(ally,reach,JADE,.58*mark,2,i*.7,view.basis)
		var head := smoothstep(.55+.068*i,.96+.064*i,t)
		var tail := smoothstep(2.65,3.24,t)
		if head > tail:
			_tether(emitter,b,c,d,tail,head,links,i)
		var restore := window(t,.87+.066*i,1.13+.071*i,2.72,3.58)
		var phase := fposmod((t-.89)*1.85-.118*i,1.)
		var peak := restore*(.69+.62*pow(1.-phase,2.))
		var shell_size := radii if live else radii+Vector3(.39,.62,.46)
		shield(ally,shell_size,JADE,peak,phase,1.,i)
		overlay(hull,ally,JADE,peak*.71,phase,false,1.,combat.ids[i] if live else -1)
		ring(ground(ally),1.31+phase*1.06,JADE,restore*(1.-phase)*.92,1)
		flare(d,1.74,JADE,peak)
		flash(d+Vector3.UP*.71,JADE,peak*2.2,3.63)
		motes(ally,JADE,restore,Vector3(1.83,2.61,1.17),i+9)
		if not live and i == 1:
			# Glide along the spline during contact, then clear it across Z.
			# The same point drives both the hull pose and the discharge.
			var u := (.45 if board_preview else .393)+.079*smoothstep(1.08,2.74,t)
			var touch := emitter.bezier_interpolate(b,c,d,u)
			var cross := 1.-smoothstep(.65,1.49,t)-smoothstep(2.27,3.32,t)
			var offset := Vector3(-1.24*absf(cross),0.,3.84*cross)
			if board_preview:
				offset = Vector3.FORWARD*cross*(3.84 if cross > 0. else 2.5)
			hulls[4].pose(touch-contact_vertex+offset)
			_burn(touch,touch+offset)
	if live:
		for id: int in combat.burns:
			if not combat.is_active(id): continue
			var p := combat.point(id)
			_burn(p,p+Vector3.UP*.32,id)


func _burn(touch: Vector3, socket: Vector3, victim := -1) -> void:
	var p := combat.point(victim) if live else hulls[4].center
	var age := combat.age-float(combat.burns[victim]) if live else t-1.49
	var contact := window(age,0.,.06,.73,.78)
	var heat := window(age,0.,.11,1.88,2.31)
	var flicker := .78+.23*sin(t*39.)+.11*sin(t*71.)
	var surge := fposmod(age*3.3,1.)
	if contact > .0:
		cross_flare(touch,3.04,FIRE,contact*flicker*1.25)
		flare(touch,1.85,AMBER,1.45*contact)
		ring(touch,.51+1.34*surge,AMBER,contact*1.66*(1.-surge),1,0.,view.basis)
		for i in 6:
			var v := view.basis.x.rotated(view.basis.z,i*TAU/6.+t*.77)
			fork(touch,touch+v*(1.32+.73*rand01(i+3)),i+12,.077,FIRE,contact)
	for i in 4:
		burst(touch,(age-i*.227)/.82,AMBER,42,2.51,48+i,Vector3.UP*.58)
	shield(p,Vector3(1.36,1.25,1.97),FIRE,heat*(.32+.77*contact),surge,.69,-1,victim)
	flash(socket+Vector3.UP*.71,FIRE,heat*flicker*5.,4.)
	overlay(hulls[4],p,FIRE,heat*flicker,.43+.21*sin(t*12.),false,1.,victim)
	ring(ground(p),1.51+.54*surge,FIRE,heat*(1.-surge)*.83,1)
	motes(p,AMBER,heat*1.41,Vector3(1.14,2.41,1.19),43,45)
	for i in 11:
		var v := radial(i+75)*Vector3(.84,.22,1.1)
		flare(socket+v,.42+.43*rand01(i),FIRE,heat*(.55+.5*sin(i*42.+t*21.)),.1)


func _logistics() -> void:
	var form := window(t,.02,.64,3.32,3.87)
	var wave := smoothstep(.65,1.22,t)
	var radius := 1.36+wave*8.92
	if live: radius = maxf(radius, wave*(caster.distance_to(combat.target())+1.))
	var gold_pulse := window(t,.59,.7,.98,1.27)
	var cap := window(t,1.12,1.28,2.27,2.81)
	var breathe := form*(.76+.19*cos(6.07*t))
	var center := caster+Vector3.UP*(1.54*form+.07*sin(4.75*t))
	var shroud := window(t,.0,.22,.67,1.08)
	overlay(hulls[0],caster,GOLD,1.12*shroud+.46*breathe,1.1-1.24*smoothstep(0.,.68,t),false)
	flash(center,GOLD,form*1.48+gold_pulse*4.,5.)
	for i in 3:
		var moving := smoothstep(.04+i*.07,.53+.06*i,t)
		var r := (1.39+i*.59)*moving
		var dir := 1. if i%2 else -1.
		var p := center-Vector3.UP*(.26*i)
		var axes := HORIZONTAL.rotated(Vector3.RIGHT,sin(PI*moving)*dir*.48)
		var shade := FROST if i==1 else GOLD
		sigil(p,r,shade,breathe*.66,4,t*dir*.46,axes)
	for m in mounts:
		var color := GOLD.lerp(ION,form*.85)
		var nozzle := m-Vector3.RIGHT*.06
		var thrust := .81+.89*form+.27*sin(t*6.17)
		segment(nozzle-Vector3.RIGHT*thrust,nozzle,.201,color,.42+form,.006)
		segment(nozzle-Vector3.RIGHT*thrust*.58,nozzle,.082,GOLD,.74*form)
		flare(nozzle,1.05,color,form)
		flash(nozzle+Vector3.UP*.27,ION,form*.74,1.7)
	sigil(ground(caster),3.04,GOLD,.47*breathe,0,t*.07)
	ring(caster,radius,GOLD,gold_pulse*1.92,1,t*.014)
	ring(ground(caster),radius*.96,AMBER,gold_pulse*1.34,1)
	dome(ground(caster),radius,2.84,GOLD,.65*gold_pulse)
	if gold_pulse > 0.:
		for k in 69:
			var dir := Vector3.RIGHT.rotated(Vector3.UP,rand01(k)*TAU)
			var tip := caster+dir*radius+Vector3.UP*(rand01(k+41)-.5)*1.51
			segment(tip-dir*(.17+rand01(k+6)*.74),tip,.047,GOLD,gold_pulse*1.47)
	for i in enemies.size():
		var p := enemies[i]
		var reached := smoothstep(-.7,.27,radius-p.distance_to(caster))
		var phase := fposmod((t-.82)*1.63+i*.046,1.)
		var glint := reached*window(t,.72,.9,1.12,1.87)
		var restored := reached*form
		var hull := hulls[mini(i + 1, hulls.size() - 1)]
		var size := hull.bounds.size*.5+Vector3(.38,.63,.48)
		shield(p,size,GOLD,glint*1.15+restored*.26,phase,1.,i)
		overlay(hull,p,GOLD,glint*.9+restored*.27,phase,false,1.,combat.receiver(i) if live else -1)
		sigil(ground(p),2.17,GOLD,restored*.44,5,t*.11)
		flash(p+Vector3.UP*1.2,GOLD,glint*3.28,3.7)
		flare(p+Vector3.UP*.61,1.83,GOLD,glint)
		motes(p,GOLD,.87*restored,Vector3(1.54,2.43,1.24),i+3)
		motes(p,ION,window(t,1.46,1.89,3.01,3.49),Vector3(1.87,2.16,1.48),i+78,14)
		if cap > .0:
			var dir := Vector3(p.x-caster.x,0.,p.z-caster.z).normalized()
			_capacitor(center+dir*1.98-Vector3.UP*.26,p,i,cap)


func _barrage() -> void:
	var lock := window(t,.0,.25,1.13,1.66)
	var area := window(t,1.09,1.53,2.36,3.68)
	var r := (combat.cell() if live else CELL)*2.+1.23*(1.-smoothstep(.03,.43,t))
	sigil(ground(salvo),r,FROST,lock*.61,3,t*.13)
	sigil(ground(salvo),r*.94,COBALT,lock*.39,5,-t*.28)
	sigil(ground(salvo),r,COBALT,area*.57,3,t*.064)
	var size := extent+Vector3(.54,.84,.74)
	for i in 5:
		var launch := .55+.1*i
		var impact: float = EMP_IMPACTS_MS[i]*.001
		var a := mounts[i]+Vector3.UP*.074
		var d := (combat.shot(i) if live else enemies[i])+Vector3.UP*.48
		var charge := window(t,.01+.044*i,.36+.077*i,launch,launch+.21)
		sigil(a,.22+.09*charge,SKY,charge*.52,4,t*.8)
		flare(a,1.34,ION,charge*(.94+.31*sin(26.*t+i)))
		flash(a+Vector3.UP*.23,SKY,charge*.95,1.83)
		if t < launch:
			continue
		emp_missile(i,a,d,launch,impact)
		var age := t-impact
		if age >= 0.:
			_emp_hit(i,age,d)
			restore_shield(caster,size,age,Color("32ddff"))
			overlay(hulls[0],caster,FROST,.88*exp(-age*10.),minf(1.,age/.24),false)
	var regen := window(t,1.25,1.64,combat.first.duration,combat.first.duration+.6) if live else window(t,1.25,1.64,2.48,3.77)
	var phase := fposmod((t-1.46)*1.72,1.)
	var power := regen*(.32+.13*sin(13.*t))
	shield(caster,size,SKY,power,1.-phase,1.64)
	overlay(hulls[0],caster,ION,.56*power,1.-phase,false)
	ring(ground(caster),3.34+phase,ION,(1.-phase)*.87*power,1)
	flash(caster+Vector3(.57,1.41,1.27),SKY,2.43*power,5.)
	motes(caster,ION,.81*regen,Vector3(3.4,2.04,1.53),65,38)


func _emp_hit(i: int, age: float, d: Vector3) -> void:
	var p := combat.shot(i) if live else enemies[i]
	var u := 1.-exp(-age*6.64)
	var flash_power := exp(-age*6.12)
	var after := exp(-age*3.83)
	var life := window(age,.025,.12,1.37,2.13)*window(t,1.17,1.29,3.19,3.8)
	var floor_pos := ground(p)
	dome(floor_pos,.16+3.15*u,.22+3.91*u,COBALT,after*1.72)
	ring(p,.43+u*2.53,FROST,after*1.73,1)
	ring(floor_pos,.32+u*3.54,COBALT,after*1.63,1)
	flare(d,2.46+flash_power*1.55,FROST,flash_power*1.91)
	flash(d+Vector3.UP*.7,SKY,flash_power*6.45,4.3)
	burst(d,age/.8,FROST,41,3.,91+i,Vector3.UP*.39)
	shield(p,Vector3(1.94,1.14,1.13),COBALT,after*.81,u,.72,i)
	stun(p,life*.83,i,1.1,Color(.48,.42,1.))
	for j in 2:
		var target := (combat.target(i+1+j) if live else enemies[(i+1+j)%5])+Vector3.UP*.52
		fork(d,target,i*19+j,.11,FROST,after*1.14)
	var drop := fposmod(age*1.51,1.)
	var pos := floor_pos+Vector3.UP*1.54*(1.-drop)
	sigil(pos,1.81-.18*drop,VIOLET,life*.45,5,t*.21)
	sigil(floor_pos,1.87,COBALT,life*.56,3,-t*.17)
