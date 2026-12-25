extends Control
class_name GameStart

func _ready() -> void:
	
	_F.setup()
	_G.set_init_flags()

	await get_tree().create_timer(1.0).timeout
	
	_G.set_aspect()
	
	get_tree().change_scene_to_file("res://scene/menu.tscn")
