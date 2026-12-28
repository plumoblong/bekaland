extends Control
class_name PauseMenu

var _captured : bool = false

func open() -> void:
	show()
	_C.set_captured(false)
	
func close() -> void:
	hide()
	_C.set_captured(true)

func is_open() -> bool:
	return visible

func _on_continue_pressed() -> void:
	_captured = _C.is_captured
	close()

func _on_quit_pressed() -> void:
	_G.game.save_world(true)
	get_tree().change_scene_to_file("res://scene/menu.tscn")
	_G.clear_alerts()
