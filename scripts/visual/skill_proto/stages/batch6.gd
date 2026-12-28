extends "res://scripts/visual/skill_proto/field.gd"

const SHIPS := ["punisher", "inquisitor", "executioner", "incursus", "tristan", "navitas"]
const SKILLS := [
	preload("res://scripts/visual/skill_proto/batch6/punisher.gd"),
	preload("res://scripts/visual/skill_proto/batch6/inquisitor.gd"),
	preload("res://scripts/visual/skill_proto/batch6/executioner.gd"),
	preload("res://scripts/visual/skill_proto/batch6/incursus.gd"),
	preload("res://scripts/visual/skill_proto/batch6/tristan.gd"),
	preload("res://scripts/visual/skill_proto/batch6/navitas.gd"),
]
const LENGTHS := [3.2, 7.45, 4.55, 2.45, 21.0, 5.75]

var skill := -1
var effect: RefCounted
var playing := true


func _ready() -> void:
	if live: return
	build_field()
	select_skill(0)


func select_skill(index: int) -> void:
	if index != skill:
		for node in fleet.get_children():
			fleet.remove_child(node)
			node.queue_free()
		enemies.clear()
		skill = index
		effect = SKILLS[skill].new()
		effect.arrange(self)
	t = 0.0
	advance(0.0)


func advance(delta: float) -> void:
	t = minf(t + delta, LENGTHS[skill])
	if LENGTHS[skill] - t < 1e-9:
		t = LENGTHS[skill]
	playing = t < LENGTHS[skill]
	begin_frame()
	effect.draw(self, t)
	end_frame()


func _process(delta: float) -> void:
	if playing:
		advance(delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_6:
			select_skill(event.keycode - KEY_1)
		elif event.keycode in [KEY_R, KEY_SPACE]:
			select_skill(skill)
			playing = event.keycode == KEY_SPACE
