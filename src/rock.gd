extends WorldDestroyable
class_name FoliageRock

@onready var rock_mesh: MeshInstance3D = $Body/MeshInstance3D
@export var for_scale : Vector3 = Vector3.ONE

func _ready() -> void:
	setup()
	
	rock_mesh.scale.x = randf_range(1.0, 1.75) * for_scale.x
	rock_mesh.scale.z = randf_range(1.0, 1.75) * for_scale.z
	rock_mesh.scale.y = randf_range(0.9, 1.3) * for_scale.y
	rock_mesh.rotation_degrees = Vector3(randf_range(0.0, 360.0), randf_range(0.0, 30.0), 0.0)
