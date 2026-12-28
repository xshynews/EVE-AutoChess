extends RefCounted

enum Layer { PULSE, GLINT, SPILL, SCORCH, CROWN }

const Field := preload("../field.gd")
const PULSE := preload("punisher.gdshader")
const BRASS := Color("ffb531")
const SHOT := .27
var guns: Array[Vector3] = []
var hits: Array[Vector3] = []
var hull: Node3D
var rest: Vector3


func arrange(f: Field) -> void:
	f.frame_camera(Vector3(-.65, 0, 0), 17.82, -19., 29.)
	f.ship("punisher", Vector3(-6.73, 0, 0), 3.94, Vector3.RIGHT, true)
	hull = f.fleet.get_child(0)
	rest = hull.position
	f.ship("brutix", Vector3(6.59, -.1, 0), 3.85, Vector3(-1, 0, .34))
	for side in [-1., 1.]:
		guns.append(f.hardpoint(Vector3(.82, .1, .6 * side)))
		hits.append(f.enemies[0] + Vector3(-1.33, .48, .4 + side * .18))


func _plate(f: Field, mode: int, p: Vector3, axes: Basis, w: float, h: float, gain: float) -> void:
	if gain > .001:
		var mat := f.layer(PULSE, p, axes, Vector3(w, h, 1), gain)
		mat.set_shader_parameter("mode", mode)


func draw(f: Field, t: float) -> void:
	if f.live:
		for i in hits.size():
			hits[i] = f.combat.contact(0,Vector3(-1.33,.48,.4+(i*2.-1.)*.18))
	var recoil := 0.
	var heat := 0.
	var eye := f.view.basis
	for b in 2:
		var v := guns[b].direction_to(hits[b])
		var up := eye.z.cross(v).normalized()
		var axis := Basis(v, up, v.cross(up))
		var aim := Field.window(t, .04, .3, 2.3, 2.68)
		f.segment(guns[b], hits[b], .019, BRASS, .48 * aim, .75)
		_plate(f, Layer.GLINT, guns[b], eye, .88, .78, .49 * aim)
		# Two independently recoiling chambers, four alternating doublets.
		for pair in 4:
			var a := t - .36 - .51 * pair - .125 * b
			var kick := Field.window(a, -.09, .0, .028, .16)
			recoil += kick * .075
			_plate(f, Layer.GLINT, guns[b], eye, 1.82, 1.31, kick)
			f.flash(guns[b] + Vector3.UP * .23, BRASS, kick * 2.3, 2.1)
			if a >= 0. and a < SHOT:
				var tip := guns[b].lerp(hits[b], a / SHOT)
				var length := minf(2.25, tip.distance_to(guns[b]) + .08)
				_plate(f, Layer.PULSE, tip - v * (.39 * length), axis, length * .61, .295, 1.)
				_plate(f, Layer.SPILL, Field.ground(tip), Field.HORIZONTAL, 1.9, .69, .32)
				f.segment(guns[b], tip, .04, Color("ffe4a1"), .8)
			var age := t - (.36 + .51 * pair + .125 * b + SHOT)
			if age < 0. or age > .88:
				continue
			var hot := exp(-age * 4.1)
			heat += hot
			_plate(f, Layer.GLINT, hits[b], eye, 2.35, 2.15, hot * 1.2)
			for n in 42:
				var k := n + 63 * b + 138 * pair
				var q := age / (.23 + .54 * Field.rand01(k))
				if q >= 1.:
					continue
				var dir := Field.radial(k + 67) + Vector3(-.46, .22, .31)
				var throw_len := (.5 + 1.85 * Field.rand01(k + 85)) * (1. - pow(1. - q, 2.8))
				var p := hits[b] + dir * throw_len + Vector3.DOWN * q * q * 1.28
				var tint := Color("ff741a").lerp(Color("fff6aa"), Field.rand01(k+12) * (1. - q))
				f.segment(p - dir * (.089 + .34 * pow(1.-q, 3.)), p, .036 + .052 * Field.rand01(k+9), tint, 1.1 * (1.-q*q))
	hull.position = rest + Vector3.LEFT * recoil
	var scorch := f.combat.contact(0) if f.live else f.enemies[0] + Vector3(-1.2, .52, .45)
	_plate(f, Layer.SCORCH, scorch, eye, 1.5, 1.36, minf(1., heat * .77))
	_plate(f, Layer.SPILL, Field.ground(scorch), Field.HORIZONTAL, 2.55, 1.9, minf(.61, heat * .53))
	f.flash(scorch + Vector3(-.2, .52, .33), Color("ff9122"), 3.5 * heat, 3.35)
	var reset := Field.window(t, 2.32, 2.43, 2.56, 2.98)
	_plate(f, Layer.CROWN, f.caster + Vector3.UP * (1.23 + .35 * smoothstep(2.3, 2.76, t)), eye, .89, .52, reset)
	f.flash(f.caster + Vector3.UP, BRASS, reset * 1.4, 2.4)
