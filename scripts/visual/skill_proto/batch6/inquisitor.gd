extends RefCounted

enum Layer { GLINT, DROP, BEACON, HALO }

const Field := preload("../field.gd")
const LIGHT := preload("inquisitor.gdshader")
const Drone := preload("../drone.gd")
const HONEY := Color("ffc659")
var mark := Vector3(5.15, 0., -.5)
const BOOST := 2.06
# Two emitter tracks, changing from a 440 ms to a 275 ms mean period.
const FIRE_MS := [
	[740, 1180, 1620, 2060, 2346, 2608, 2905, 3166, 3422, 3699, 3971, 4265, 4524, 4818, 5075, 5359, 5645, 5901, 6172, 6444, 6731, 7010],
	[987, 1386, 1861, 2181, 2462, 2764, 3023, 3310, 3539, 3852, 4108, 4387, 4684, 4935, 5229, 5474, 5782, 6059, 6284, 6598, 6879, 7125],
]
var drone := Drone.new("sunesis",2.44,Color("ffdf9c"),HONEY)
var guide: Vector3


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(.12, .38, 0), 18.05, -12., 31.)
	f.ship("inquisitor", Vector3(-6.85, 0, .15), 3.85, Vector3.RIGHT, true)
	guide = f.hardpoint(Vector3(.55, .6, .32))
	f.ship("slasher", Vector3(2.24, -.1, -3.23), 2.15, Vector3(-.8, 0, .7))
	f.ship("drake", mark, 3.88, Vector3(-1., 0, .46))
	f.fleet.add_child(drone)
	drone.route(_track,.51,7.41,.18)


func _track(t: float) -> Vector3:
	# Integrate a gentle throttle transition, including the boost at 2.06 s.
	var dt := t-BOOST
	var boosted := .5*(dt+sqrt(dt*dt+.04))
	var u := t-.51
	var a := 3.07-.52*(u-.17*(1.-exp(-u/.19)))-.38*boosted
	return mark+Vector3(3.57*cos(a),.84+.51*sin(2.*a+.58),3.65*sin(a))


func _light(f: Field, mode: int, p: Vector3, axes: Basis, w: float, h: float, power: float) -> void:
	if power > .002:
		var m := f.layer(LIGHT, p, axes, Vector3(w, h, 1), power)
		m.set_shader_parameter("mode", mode)


func draw(f: Field, t: float) -> void:
	if f.live:
		mark = f.combat.target()
	var eye := f.view.basis
	var point := _track(.54)
	var prime := Field.window(t, .03, .27, .56, .94)
	_light(f, Layer.GLINT, guide, eye, 1.18, .83, prime)
	_light(f, Layer.BEACON, Field.ground(point), Field.HORIZONTAL, 1.56, 1.56, prime*.64)
	var height := 6.4 * (1.-smoothstep(.14, .54, t))
	var foot := point + Vector3.UP * height
	var right := Vector3.UP.cross(eye.z).normalized()
	var vertical := Basis(right, Vector3.UP, right.cross(Vector3.UP))
	_light(f, Layer.DROP, foot + Vector3.UP*4., vertical, .58, 4., Field.window(t, .1, .36, .59, .99))
	_light(f, Layer.GLINT, foot, eye, 2., 1.3, Field.window(t, .16, .53, .61, .92))
	for i in 36:
		var a := Field.rand01(i)*TAU
		var q := (t-.46-.18*Field.rand01(i+14))/.68
		if q > 0. and q < 1.:
			var p := point + Vector3(cos(a)*.82*q, (1.9*Field.rand01(i+9)-.5)*q, sin(a)*.82*q)
			f.segment(p, p+Vector3.UP*.18*(1.-q), .034, HONEY, 1.-q)
	var throttle := Field.window(t, BOOST-.2, BOOST, BOOST+4.82, BOOST+5.)
	drone.fly(f,t,.48,1.+.61*throttle)
	if not drone.visible:
		return
	var pos := drone.position
	var body := Field.window(t,.51,.69,7.10,7.41)
	var halo := Basis(Vector3.RIGHT, -.32)*Field.HORIZONTAL
	_light(f, Layer.HALO, pos, halo, 1.61, 1.61, throttle*(.76+.22*sin(19.*t)))
	_light(f, Layer.BEACON, Field.ground(pos), Field.HORIZONTAL, 1.72, 1.72, .25*body)
	for i in FIRE_MS.size():
		for n: int in FIRE_MS[i].size():
			var fire: float = FIRE_MS[i][n]*.001
			var age := t-fire
			if age < 0.:
				break
			if age > .26:
				continue
			var aperture := drone.port(drone.transform,1.-2.*i)
			var hit := mark+(_track(fire)-mark).normalized()*.91+Vector3.UP*.21
			var beam := Field.window(age,0.,.012,.043,.109)
			f.segment(aperture,hit,.071,Color("ffab28"),beam*2.49,1.)
			_light(f,Layer.GLINT,aperture,eye,.84,.56,beam)
			_light(f,Layer.GLINT,hit,eye,1.14,.82,exp(-age*17.))
			f.flash(hit+Vector3.UP*.34,HONEY,beam*2.12,2.6)
			f.burst(hit,age/.26,HONEY,12,1.13,n*2+i,Vector3.UP*.38)
