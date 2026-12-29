extends Node

## Debug pause switch for the Star Chess battle scene.
## F10 or the small top-right button freezes the SceneTree; the pause
## button, hover caption layer and settings stay usable via PROCESS_MODE_ALWAYS.
signal pause_changed(paused: bool)

const PAUSE_KEY := KEY_F10
var paused := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == PAUSE_KEY or event.physical_keycode == PAUSE_KEY):
		var vp := get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		toggle()


func toggle() -> void:
	paused = not paused
	var tree := get_tree()
	if tree != null:
		tree.paused = paused
	pause_changed.emit(paused)


func _exit_tree() -> void:
	if paused:
		paused = false
		var tree := get_tree()
		if tree != null:
			tree.paused = false
