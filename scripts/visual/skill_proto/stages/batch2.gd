extends "res://scripts/visual/skill_proto/field.gd"

const SHIPS := ["tempest","scorpion","maelstrom","hurricane","megathron","hyperion"]
const LENGTHS := [3.5,3.6,4.2,3.2,3.6,3.6]
const PASSES := [
	preload("res://scripts/visual/skill_proto/batch2/tempest.gd"),
	preload("res://scripts/visual/skill_proto/batch2/scorpion.gd"),
	preload("res://scripts/visual/skill_proto/batch2/maelstrom.gd"),
	preload("res://scripts/visual/skill_proto/batch2/hurricane.gd"),
	preload("res://scripts/visual/skill_proto/batch2/megathron.gd"),
	preload("res://scripts/visual/skill_proto/batch2/hyperion.gd")
]

const Geometry := preload("res://scripts/visual/skill_proto/batch2/geometry.gd")

var skill := -1
var effect: Geometry
var playing := true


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
		effect = PASSES[skill].new()
		effect.build(self)
	t = 0.
	playing = true
	advance(0.)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match event.keycode:
		KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6:
			select_skill(event.keycode-KEY_1)
		KEY_SPACE:
			select_skill(skill)
		KEY_R:
			select_skill(skill)
			playing = false


func _process(delta: float) -> void:
	if playing:
		advance(delta)


func advance(delta: float) -> void:
	t = minf(t+delta,combat.length if live else LENGTHS[skill])
	playing = t < LENGTHS[skill]
	begin_frame()
	effect.render(t)
	end_frame()


func hulls_clear() -> bool:
	return effect.hulls_clear()
