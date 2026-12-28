extends RefCounted

const Field := preload("../field.gd")
const FIRE := preload("burst.gdshader")
const TRANSFER := preload("burst_transfer.gdshader")
var ally := Vector3(-7.27, 0, -.94)
var enemy := Vector3(6.83, 0, -.46)
const COPPER := Color("ff7829")
const BRASS := Color("ffcc73")
const ICE := Color("61ceff")
const FIRST := .29
const INTERVAL := .091
const FLIGHT := .315
const ROUNDS := 22
enum { MUZZLE, IMPACT, SPILL, COLD, RESERVOIR, TRACER }
var port: Vector3
var mount: Vector3
var link: ShaderMaterial


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.47, .33, -.23), 17.44, -6., 34.)
	f.ship("burst", Vector3(-3.36, 0., 1.1), 2.98, Vector3.RIGHT, true)
	mount = f.hardpoint(Vector3(.98, .49, .2))
	port = f.hardpoint(Vector3(-.55, .92, -.49))
	f.ship("rifter", ally, 2.75, Vector3.RIGHT)
	f.ship("vexor", enemy, 3.03, Vector3.LEFT)
	# A ruled surface. The vertex stage carries the ribbon to the receiving ship.
	var strip := PlaneMesh.new()
	strip.subdivide_width = 87
	strip.subdivide_depth = 7
	var arc := f._instance(strip, TRANSFER)
	arc.reparent(f.fleet, false)
	arc.custom_aabb = AABB(Vector3(-10,-2,-4), Vector3(9,6,8))
	if f.live: arc.extra_cull_margin = 120.
	link = arc.material_override
	link.set_shader_parameter("start_point", port)
	link.set_shader_parameter("end_point", ally+Vector3(.47, .32, .04))


func _optic(f: Field, kind: int, p: Vector3, axes: Basis, w: float, h: float, power: float) -> void:
	if power > .001:
		var mat := f.layer(FIRE, p, axes, Vector3(w, h, 1.), power)
		mat.set_shader_parameter("mode", kind)


func draw(f: Field, t: float) -> void:
	if f.live:
		ally = f.combat.target()
		enemy = f.combat.target(1)
		link.set_shader_parameter("end_point",ally+Vector3(.47,.32,.04))
	var eye := f.view.basis
	var heat := Field.window(t, .054, FIRST, 2.23, 2.71)
	var cycle := fposmod(t-FIRST, INTERVAL)/INTERVAL
	var flash := (.48+.52*pow(1.-cycle, 2.))*heat
	var barrel := mount+Vector3.RIGHT*.17
	_optic(f, MUZZLE, barrel, eye, 1.66, 1.11, flash*1.19)
	f.flash(mount+Vector3.UP*.38, COPPER, 4.7*flash, 2.56)
	_optic(f, SPILL, Field.ground(mount), Field.HORIZONTAL, 1.69, 1.18, .61*flash)
	for i in ROUNDS:
		var age := t-FIRST-i*INTERVAL
		if age >= 0. and age < FLIGHT+.61:
			_round(f, i, age)
	_support(f, t)


func _round(f: Field, i: int, age: float) -> void:
	var a := mount+Vector3(0, cos(i*2.4), sin(i*2.4))*.142
	var b := enemy+Vector3(-1.18+.71*Field.rand01(i), .22+.32*Field.rand01(i+3), .39*sin(2.39*i)+.43)
	var u := age/FLIGHT
	# Each barrel throws one short incandescent case back over the shoulder.
	if age < .45:
		var eject := Vector3(-.89, 1.46, 1.13+Field.rand01(i))*age
		var case_pos := mount+eject+Vector3.DOWN*age*age*4.3
		f.segment(case_pos, case_pos+Field.radial(i+floori(age*15.))*.107, .041, BRASS, 1.-age/.45)
	if u < 1.195:
		var tracer := a.lerp(b, minf(1.,u))
		var tail := a.lerp(b, maxf(0.,u-.195))
		f.segment(tail, tracer, .114, COPPER, 1.58, .021)
		_optic(f, TRACER, tracer, f.view.basis, .41, .41, 1.-smoothstep(.93, 1.14, u))
		f.segment(tail.lerp(tracer, .31), tracer, .059, BRASS, 3.97, .23)
		f.segment(a.lerp(b, maxf(0.,u-.45)), tracer, .031, COPPER, .67)
		_optic(f, SPILL, Field.ground(tracer), Field.HORIZONTAL, 1.1, .41, .38)
	if u < 1.:
		return
	var dt := age-FLIGHT
	var heat := exp(-dt*10.6)
	_optic(f, IMPACT, b, f.view.basis, 1.64, 1.53, .96*heat)
	_optic(f, SPILL, Field.ground(b), Field.HORIZONTAL, 1.73, 1.11, .63*heat)
	f.flash(b+Vector3.UP*.36, COPPER, 4.72*heat, 2.74)
	for j in 23:
		var k := j+87*i
		var q := dt/(.16+.44*Field.rand01(k))
		if q > 1.:
			continue
		var v := Field.radial(k)*Vector3(1.51, 1.24, 1.02)
		v.x += .28
		v.y += .52
		var p := b+v*(1.-pow(1.-q, 2.))+Vector3.DOWN*.76*q*q
		f.segment(p-v*(.025+.25*heat), p, .028+.039*Field.rand01(k+4),
				BRASS if j%3 == 0 else COPPER, 1.1*(1.-q))


func _support(f: Field, t: float) -> void:
	var eye := f.view.basis
	var dt := t-FIRST-FLIGHT
	var pump := Field.window(dt, -.045, .094, 1.99, 2.42)
	var fill := Field.window(dt, .06, .25, 2.13, 2.77)
	f.restore_shield(ally, Vector3(1.72, .89, 1.12), dt, ICE,0)
	var beat := .5+.5*cos((dt-.29)*TAU/(INTERVAL*3.))
	f.shield(ally, Vector3(1.72, .89, 1.12), ICE, fill*(.6+.67*beat), fposmod(dt*1.6, 1.), 1.3,0)
	link.set_shader_parameter("clock", dt)
	link.set_shader_parameter("gain", pump)
	link.set_shader_parameter("normal_axis", eye.y)
	_optic(f, COLD, port, eye, 1.52, 1.35, .97*pump)
	f.flash(port+Vector3.UP*.37, ICE, pump*2.39, 2.32)
	_optic(f, COLD, ally+Vector3(.47, .32, .04), eye, 1.94, 1.57, (.64+.33*beat)*fill)
	_optic(f, RESERVOIR, Field.ground(ally), Field.HORIZONTAL, 2.28, 1.83, .57*fill)
	f.flash(ally+Vector3.UP*.83, ICE, fill*(2.68+beat*1.2), 3.16)
	for i in 5:
		var u := fposmod(dt*1.6+i*.2, 1.)
		var a := i*1.26+dt*1.97
		var path := PackedVector3Array()
		for k in 34:
			var theta := a+k*.078
			var v := u+k*.005
			var size := .62+.43*sin(v*PI)
			path.append(ally+Vector3(1.78*size*cos(theta), v*1.87-1.07, size*sin(theta)))
		f.ribbon(path, .171, ICE, .75*fill*sin(PI*u), .02)
		f.ribbon(path, .037, Color("bbefff"), .76*fill*sin(PI*u), .03)
	for j in 12:
		var offset := Field.radial(j)*.48
		var p := ally+Vector3(-.53,.21,.21)+offset
		var spark := sin(PI*fposmod(t*2.3+Field.rand01(j),1.))
		f.segment(p, p+offset*.47, .039, COPPER, spark*(1.-smoothstep(.66,.97,t)))
