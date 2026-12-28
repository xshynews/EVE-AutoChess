extends RefCounted

const Field := preload("../field.gd")
const CUT := preload("maller.gdshader")
const SLAG := Color("ff5826")
const HOT := Color("ffbf65")
var vents: Array[Vector3] = []
var scars: Array[ShaderMaterial] = []


func arrange(f: Field) -> void:
	f.ship(&"maller", Vector3(-6.72, .07, 0), 3.24, Vector3.RIGHT, true)
	for side in [-1., 1.]:
		vents.append(f.hardpoint(Vector3(.65, .52, side * .66)))
	for i in (f.combat.ids.size() if f.live else 3):
		var p := Vector3(1.99 + 2.72 * i, f.muzzle.y - .31, 0)
		f.ship([&"drake", &"brutix", &"ferox"][i%3], p, 2.44, Vector3(-.89, 0, -.48))
		var mat := ShaderMaterial.new()
		mat.shader = CUT
		mat.set_shader_parameter("surface", 1)
		scars.append(mat)
		f.skin(f.fleet.get_child(-1), mat)
	f.frame_camera(Vector3(0, .04, 0), 16.5, -9, 29)


func draw(f: Field, t: float) -> void:
	var cut := f.window(t, .45, .54, 3.45, 3.57)
	var pressure := f.window(t, .08, .46, 3.45, 3.89)
	var port := f.muzzle
	var axis := Vector3(1, .017 * sin(t * 3.2), .036 * sin(t * 2.6)).normalized()
	var span := 15.36
	if f.live:
		axis = f.combat.shot_frame().x
		span = 0.
		for p in f.enemies: span = maxf(span,port.distance_to(p)+2.)
	var length := span * smoothstep(.45, .61, t)
	var side := axis.cross(f.view.origin - port).normalized()
	var roll := Basis(axis, side, axis.cross(side))
	if cut > 0.:
		var center := port + axis * length * .5
		var size := Vector3(length * .5, .59, 1)
		f.layer(CUT, center, roll, size, cut).set_shader_parameter("surface", 0)
		f.layer(CUT, f.ground(center), f.combat.shot_frame()*f.HORIZONTAL if f.live else f.HORIZONTAL, size, cut * .23).set_shader_parameter("surface", 2)
	f.flare(port, 1.75, HOT, pressure * 1.76, 1.)
	f.flash(port + Vector3.RIGHT * .39, SLAG, pressure * 3.3, 3.4)
	# Copper vanes peel away from each cheek as the barrel slews.
	for i in 6:
		var angle := (i % 3 - 1) * .42 + .62 * sin(t * 2.4) + (PI if i >= 3 else 0.)
		var normal := Vector3(0, sin(angle), cos(angle))
		var from := vents[floori(i / 3.)]
		var stream := PackedVector3Array()
		for j in 24:
			var u := j / 23.
			stream.append(from.lerp(port + axis * (1.26 + .68 * sin(t * 3.)), u)
					+ normal * (.69 * sin(PI * u) + .04 * sin(u * 14. - t * 23.)))
		f.ribbon(stream, .094, SLAG, pressure * 1.22, 1., .03, -.1)
		f.flare(from, .58, SLAG, pressure)
	for i in f.enemies.size():
		var p := f.enemies[i]
		var delay := .45 + .16 * (p-port).dot(axis) / span
		var heat := f.window(t, delay, delay + .09, 3.49, 4.14)
		var point := f.combat.contact(i) if f.live else port + axis * (p.x - port.x - .28) + Vector3(0, .13, .25)
		scars[i].set_shader_parameter("contact", point)
		scars[i].set_shader_parameter("gain", heat)
		scars[i].set_shader_parameter("clock", t)
		var boil := .83 + .17 * sin(20. * PI * (t - delay))
		f.flash(point + Vector3.UP * .4, SLAG, heat * boil * 2.18, 2.1)
		f.flare(point, 1.18, SLAG, heat * boil * 1.9)
		var splash := point + Vector3.DOWN * .13
		f.burst(splash, fposmod(t * 3. + i * .4, 1.), HOT, roundi(34 * heat), 1.14, i, Vector3(.23, .53, .42))
		for j in 65:
			var k := j + i * 87
			var a := fposmod(t * (1.05 + f.rand01(k)) + f.rand01(k + 42), 1.)
			var v := f.radial(k) * 1.37 + Vector3(.56, 1.08, .44)
			var head := point + v * a + Vector3.DOWN * (2.35 * a * a)
			var drop := v + Vector3.DOWN * (4.7 * a)
			f.segment(head - drop * (.036 + f.rand01(k + 6) * .081), head, .036,
					SLAG if a > .41 else HOT, (1. - a) * heat * 1.65)
			if j % 7 == 0:
				f.flare(head, .19, HOT, heat * (1. - a), .06)
