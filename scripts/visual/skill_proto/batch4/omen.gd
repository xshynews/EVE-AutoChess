extends RefCounted

const Field := preload("../field.gd")
const SOLAR := preload("omen.gdshader")
const HONEY := Color("ffaf34")
const IVORY := Color("fff0ab")
var leaf := ShaderMaterial.new()


func arrange(f: Field) -> void:
	f.ship(&"omen", Vector3.ZERO, 2.7, Vector3.RIGHT, true)
	leaf.shader = SOLAR
	leaf.set_shader_parameter("pass_id", 2)
	f.skin(f.fleet.get_child(-1), leaf)
	f.ship(&"ferox", Vector3(2.23, 0, -.87), 1.56, Vector3.LEFT)
	f.ship(&"rifter", Vector3(1.04, .03, -2.16) if f.board_preview else Vector3(-2.32, .03, -.56),
			1.34, Vector3.LEFT if f.board_preview else Vector3.RIGHT)
	f.ship(&"drake", Vector3(1.49, 0, 1.91) if f.board_preview else Vector3(.55, 0, 2.29), 1.56, Vector3.LEFT)
	f.frame_camera(Vector3(0, -.22, 0), 9.96, -11, 36)


func draw(f: Field, t: float) -> void:
	var live := f.window(t, .05, .39, 5.05, 5.55)
	var beat := fposmod(t - .12, 1.)
	var crest := f.window(beat, .27, .47, .56, .95)
	leaf.set_shader_parameter("gain", live)
	leaf.set_shader_parameter("clock", t)
	if live <= 0.:
		return
	# The caustic on the board stays at one cell. Plasma rolls just below the keel.
	for level in 2:
		var center := Vector3.UP * (-.39 if level else f.FLOOR_Y + .025)
		var disc := f.layer(SOLAR, center, f.HORIZONTAL, Vector3.ONE * (f.combat.cell() if f.live else f.CELL) * 1.32,
				live if level else .48 * live)
		disc.set_shader_parameter("pass_id", level)
	f.flash(Vector3(0, .86, 0), HONEY, live * (.16 + crest * .43), 3.)
	for i in f.enemies.size():
		var p := f.enemies[i]
		var heat := live * (.18 + .82 * crest)
		var plume := f.layer(SOLAR, p + Vector3.UP * .24, f.view.basis, Vector3(1.12, 1.32, 1), heat)
		plume.set_shader_parameter("pass_id", 3)
		plume.set_shader_parameter("seed", i * 2.41)
		f.flash(p + Vector3.UP * .62, HONEY, heat * 2., 1.9)
		f.flare(p + p.direction_to(f.caster) * .42 + Vector3.UP * .16, .96, HONEY, .89 * heat)
		for j in 31:
			var k := i * 51 + j
			var u := fposmod(t * (.83 + f.rand01(k)) + f.rand01(k + 8), 1.)
			var pos := p + f.radial(k) * .56 + Vector3.UP * (1.45 * u - .34)
			var wind := Vector3(.27 * sin(k + u * 5.), 1., .2 * cos(k))
			f.segment(pos, pos + wind * (.02 + .18 * f.rand01(k + 3)), .029,
					IVORY if j % 4 == 0 else HONEY, heat * 1.6 * sin(PI * u))
	# Torn, curling prominences lift off the moving front.
	for i in 19:
		var age := fposmod(beat + f.rand01(i) * .54, 1.)
		var arc := PackedVector3Array()
		var radius := (1.1 + age * 1.32) * (f.combat.cell()/f.CELL if f.live else 1.)
		for j in 21:
			var u := j / 20.
			var angle := t * .84 + i * 2.4 + u * (.36 + f.rand01(i + 9))
			var r := radius + .22 * sin(PI * u + i)
			arc.append(Vector3(r * cos(angle), -.4 + sin(u * PI) * (.18 + .52 * f.rand01(i)), r * sin(angle)))
		f.ribbon(arc, .032, HONEY, live * sin(PI * age) * .9, .02, .87, .18)
		f.flare(arc[17], .42, IVORY, live * sin(PI * age) * .78)
