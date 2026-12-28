extends "res://scripts/visual/skill_proto/field.gd"

const Shot := preload("res://scripts/visual/skill_proto/batch3/shot.gd")
const SHIPS := ["armageddon","harbinger","prophecy","brutix","myrmidon","drake","ferox","cyclone"]
const LENGTHS := [4.4,6.4,3.5,5.2,5.8,4.5,4.1,3.65]
const PASSES := [
	preload("res://scripts/visual/skill_proto/batch3/armageddon.gd"),
	preload("res://scripts/visual/skill_proto/batch3/harbinger.gd"),
	preload("res://scripts/visual/skill_proto/batch3/prophecy.gd"),
	preload("res://scripts/visual/skill_proto/batch3/brutix.gd"),
	preload("res://scripts/visual/skill_proto/batch3/myrmidon.gd"),
	preload("res://scripts/visual/skill_proto/batch3/drake.gd"),
	preload("res://scripts/visual/skill_proto/batch3/ferox.gd"),
	preload("res://scripts/visual/skill_proto/batch3/cyclone.gd"),
]

var skill := -1
var playing := false
var effect: Shot


func _ready() -> void:
	if live: return
	build_field()
	select_skill(0)


func select_skill(index: int) -> void:
	if index != skill:
		for child in fleet.get_children():
			fleet.remove_child(child)
			child.queue_free()
		enemies.clear()
		skill = index
		effect = PASSES[index].new()
		effect.f = self
		effect.arrange()
		effect.vertices.clear()
	t = 0.
	advance(0.)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_8:
		select_skill(event.keycode-KEY_1)
	elif event.keycode in [KEY_SPACE, KEY_R]:
		select_skill(skill)
		playing = event.keycode == KEY_SPACE


func _process(delta: float) -> void:
	if playing:
		advance(delta)


func advance(delta: float) -> void:
	t = minf(t+delta, LENGTHS[skill])
	playing = t < LENGTHS[skill]
	begin_frame()
	effect.draw(t)
	end_frame()


func hulls_clear() -> bool:
	return effect.hulls_clear()
