extends Placeable
class_name DebugPlaceable

const SCENE : PackedScene = preload("res://scene/pig.tscn")

func place() -> void:
	var s : Node3D = SCENE.instantiate()
	
	get_parent().add_child(s)
	s.global_position = global_position + Vector3.UP
